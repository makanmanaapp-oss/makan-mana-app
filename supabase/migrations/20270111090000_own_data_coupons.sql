-- Coupons in our own database: a code gives Plus or Pro for some days.
--
-- Reached only through the Edge Function "kedai-saya", which proves who is
-- asking. A wrong code is answered, not raised, so that the try is counted.
begin;

create table own_data_private.coupons (
  code text primary key check (code ~ '^[A-Z0-9_-]{3,40}$'),
  plan text not null check (plan in ('plus','pro')),
  days integer not null check (days between 1 and 365),
  max_uses integer not null check (max_uses between 1 and 100000),
  -- Kept as a number: a deleted account takes its own record with it.
  uses integer not null default 0 check (uses>=0),
  until timestamptz,
  active boolean not null default true,
  note text check (length(note)<=300),
  created_at timestamptz not null default clock_timestamp()
);

create table own_data_private.coupon_uses (
  -- The same hash of the account ID as own_data_private.my_shops.
  owner text not null check (owner ~ '^[0-9a-f]{64}$'),
  code text not null references own_data_private.coupons(code),
  at timestamptz not null default clock_timestamp(),
  expires_at timestamptz not null,
  primary key (owner,code)
);
create index coupon_uses_code_idx on own_data_private.coupon_uses(code);

create table own_data_private.coupon_tries (
  owner text not null check (owner ~ '^[0-9a-f]{64}$'),
  at timestamptz not null default clock_timestamp()
);
create index coupon_tries_owner_idx on own_data_private.coupon_tries(owner,at);

alter table own_data_private.coupons enable row level security;
alter table own_data_private.coupon_uses enable row level security;
alter table own_data_private.coupon_tries enable row level security;
revoke all on own_data_private.coupons,own_data_private.coupon_uses,own_data_private.coupon_tries from public,anon,authenticated;
grant select,insert,update,delete on own_data_private.coupons,own_data_private.coupon_uses,own_data_private.coupon_tries to service_role;

-- The codes in use until now, and who has used them. One that was meant for
-- certain people only is left out: the copy does not say for whom.
insert into own_data_private.coupons(code,plan,days,max_uses,uses,until,active,note,created_at)
  select distinct on (upper(regexp_replace(c.code,'\s+','','g'))) upper(regexp_replace(c.code,'\s+','','g')),c.plan,c.duration_days,c.max_redemptions,
      coalesce(c.redeemed_count,0),c.valid_until,coalesce(c.active,false),left(c.note,300),coalesce(c.created_at,clock_timestamp())
    from public.coupons_mirror c where upper(regexp_replace(c.code,'\s+','','g')) ~ '^[A-Z0-9_-]{3,40}$' and c.plan in ('plus','pro') and c.duration_days between 1 and 365
      and c.max_redemptions between 1 and 100000 and coalesce(c.allowed_email_count,0)=0 and coalesce(c.allowed_uid_count,0)=0
    order by upper(regexp_replace(c.code,'\s+','','g')),c.active desc;
insert into own_data_private.coupon_uses(owner,code,at,expires_at)
  select encode(sha256(convert_to('own-data-mine:'||r.firebase_uid,'UTF8')),'hex'),k.code,coalesce(r.redeemed_at,r.expires_at,clock_timestamp()),coalesce(r.expires_at,r.redeemed_at,clock_timestamp())
    from public.coupon_redemptions_mirror r join public.coupons_mirror c on c.coupon_key=r.coupon_key
    join own_data_private.coupons k on k.code=upper(regexp_replace(c.code,'\s+','','g')) where length(r.firebase_uid) between 1 and 128
  on conflict do nothing;

create function own_data_private.coupon_of(p_owner text) returns jsonb
language sql stable security invoker set search_path = '' as $$
  select coalesce((select jsonb_build_object('plan',c.plan,'code',c.code,'expires_at',u.expires_at) from own_data_private.coupon_uses u join own_data_private.coupons c on c.code=u.code
      where u.owner=p_owner and u.expires_at>clock_timestamp() order by c.plan='pro' desc,u.expires_at desc limit 1),
    jsonb_build_object('plan',null,'expires_at',(select max(u.expires_at) from own_data_private.coupon_uses u where u.owner=p_owner)));
$$;

-- "mine" and "redeem" are for everybody, "all" and "set" for admins.
create function public.own_data_coupons_v1(p_uid text,p_email text,p_action text,p_item jsonb default '{}') returns jsonb
language plpgsql security invoker set search_path = '' as $$
declare v_owner text; v_code text; v_admin uuid; v_problem text; c own_data_private.coupons%rowtype;
begin
  if p_uid is null or length(p_uid) not between 1 and 128 or p_action is null or jsonb_typeof(p_item) is distinct from 'object'
    or p_action not in ('mine','redeem','all','set') then raise exception 'own_data_mine_invalid'; end if;
  v_owner := encode(sha256(convert_to('own-data-mine:'||p_uid,'UTF8')),'hex');
  v_code := upper(regexp_replace(coalesce(p_item->>'code',''),'\s+','','g'));
  if p_action='mine' then return own_data_private.coupon_of(v_owner); end if;

  if p_action in ('all','set') then
    v_admin := own_data_private.shop_admin(p_email);
    if v_admin is null then raise exception 'own_data_mine_not_admin'; end if;
    if p_action='set' then
      begin
        insert into own_data_private.coupons as k (code,plan,days,max_uses,until,active,note)
          values(v_code,coalesce(p_item->>'plan','pro'),coalesce((p_item->>'days')::integer,30),coalesce((p_item->>'max')::integer,100),
            (p_item->>'until')::timestamptz,coalesce((p_item->>'active')::boolean,true),nullif(btrim(p_item->>'note'),''))
          on conflict (code) do update set plan=excluded.plan,days=excluded.days,max_uses=excluded.max_uses,until=excluded.until,active=excluded.active,note=excluded.note
          returning * into c;
      exception when check_violation or not_null_violation or invalid_text_representation or invalid_datetime_format or datetime_field_overflow or numeric_value_out_of_range then
        raise exception 'own_data_mine_invalid'; end;
      perform own_data_private.source_audit(v_admin,'coupon_set',c.code,jsonb_build_object('plan',c.plan,'days',c.days,'max',c.max_uses,'active',c.active));
    end if;
    return jsonb_build_object('coupons',coalesce((select jsonb_agg(jsonb_build_object('code',k.code,'plan',k.plan,'days',k.days,'max',k.max_uses,'uses',k.uses,'until',k.until,
        'active',k.active,'note',k.note,'running',(select count(*) from own_data_private.coupon_uses u where u.code=k.code and u.expires_at>clock_timestamp())) order by k.active desc,k.created_at desc)
      from own_data_private.coupons k),'[]'));
  end if;

  if exists (select 1 from public.users_mirror u where u.firebase_uid=p_uid and lower(u.account_status) in ('suspended','deleted')) then
    raise exception 'own_data_mine_blocked'; end if;
  perform pg_advisory_xact_lock(hashtextextended(v_owner,0));
  delete from own_data_private.coupon_tries where owner=v_owner and at<clock_timestamp()-interval '1 hour';
  -- Ten wrong codes an hour: nobody finds one by trying.
  if (select count(*) from own_data_private.coupon_tries where owner=v_owner)>=10 then raise exception 'own_data_mine_limit'; end if;

  select * into c from own_data_private.coupons k where k.code=v_code for update;
  if c.code is null or not c.active then
    insert into own_data_private.coupon_tries(owner) values(v_owner);
    return '{"problem":"unknown"}';
  end if;
  v_problem := case when exists (select 1 from own_data_private.coupon_uses u where u.owner=v_owner and u.code=v_code) then 'used'
    when exists (select 1 from own_data_private.coupon_uses u where u.owner=v_owner and u.expires_at>clock_timestamp()) then 'running'
    when c.until<clock_timestamp() then 'ended' when c.uses>=c.max_uses then 'full' end;
  if v_problem is not null then return jsonb_build_object('problem',v_problem); end if;
  insert into own_data_private.coupon_uses(owner,code,expires_at) values(v_owner,v_code,clock_timestamp()+make_interval(days=>c.days));
  update own_data_private.coupons set uses=uses+1 where code=v_code;
  return own_data_private.coupon_of(v_owner)||jsonb_build_object('days',c.days);
end;
$$;

revoke all on function own_data_private.coupon_of(text),public.own_data_coupons_v1(text,text,text,jsonb) from public,anon,authenticated;
grant execute on function own_data_private.coupon_of(text),public.own_data_coupons_v1(text,text,text,jsonb) to service_role;

notify pgrst,'reload schema';
commit;
