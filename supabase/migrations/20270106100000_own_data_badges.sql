-- Badges: twelve of them, each with a goal for "Pemula", "Pertengahan" and
-- "Legend".
--
-- The phone counts what only it can read (posts, comments, bills, spending);
-- what is recorded here (visits, recommendations, approved shops) is counted
-- here. A count never goes down and a level is never taken back. Private to that
-- person, except for the badges they choose to show, three at most. Reached
-- through the Edge Function "kedai-saya", which checks the sign-in.
begin;

create table own_data_private.badge_goals (
  badge text primary key,
  place smallint not null unique,
  goals integer[] not null check (cardinality(goals)=3 and goals[1]>0 and goals[1]<goals[2] and goals[2]<goals[3])
);
insert into own_data_private.badge_goals(badge,place,goals) values
  ('kakiMakan',1,'{5,25,100}'),
  ('kelawarMakan',2,'{1,5,20}'),
  ('ayamBerkokok',3,'{1,10,30}'),
  ('tunaiJanji',4,'{1,10,30}'),
  ('penjejakGerai',5,'{1,5,20}'),
  ('lidahJujur',6,'{3,15,50}'),
  ('kameraDulu',7,'{3,15,50}'),
  ('kataOrangSedap',8,'{10,50,200}'),
  ('rajinSembang',9,'{10,50,200}'),
  ('adilTongTong',10,'{1,5,15}'),
  ('ikutTakdir',11,'{5,25,100}'),
  ('jimatBijak',12,'{7,30,100}');

create table own_data_private.badges (
  -- The same hash of the account ID as own_data_private.my_shops.
  owner text not null check (owner ~ '^[0-9a-f]{64}$'),
  badge text not null references own_data_private.badge_goals(badge),
  done integer not null default 0 check (done between 0 and 1000000),
  -- When each level was reached, in order: one to three entries, or none yet.
  reached timestamptz[] not null default '{}' check (cardinality(reached)<=3),
  -- The level its owner has already been congratulated on.
  seen smallint not null default 0 check (seen between 0 and cardinality(reached)),
  -- Place on the food profile, or null when it is not shown to anyone.
  shown smallint check (shown is null or (shown between 1 and 3 and cardinality(reached)>0)),
  primary key (owner,badge),
  unique (owner,shown)
);
alter table own_data_private.badge_goals enable row level security;
alter table own_data_private.badges enable row level security;
revoke all on own_data_private.badge_goals,own_data_private.badges from public,anon,authenticated;
grant select on own_data_private.badge_goals to service_role;
grant select,insert,update,delete on own_data_private.badges to service_role;

create function own_data_private.badges_of(p_owner text) returns jsonb
language sql stable security invoker set search_path = '' as $$
  select jsonb_build_object('badges',jsonb_agg(jsonb_build_object('id',g.badge,'goals',g.goals,'done',coalesce(b.done,0),
      'reached',coalesce(b.reached,'{}'),'seen',coalesce(b.seen,0),'shown',b.shown) order by g.place))
    from own_data_private.badge_goals g left join own_data_private.badges b on b.badge=g.badge and b.owner=p_owner;
$$;

-- "sync" takes the counts of the phone, "seen" ends the congratulations, "show"
-- chooses what others see, and "of" reads what another person has chosen.
create function public.own_data_badges_v1(p_uid text,p_action text,p_item jsonb default '{}') returns jsonb
language plpgsql security invoker set search_path = '' as $$
declare v_owner text; v_counts jsonb := coalesce(p_item->'counts','{}'); v_show text[]; v_id text := p_item->>'id';
begin
  if p_uid is null or length(p_uid) not between 1 and 128 or p_action is null or jsonb_typeof(p_item) is distinct from 'object'
    or p_action not in ('sync','seen','show','of') then raise exception 'own_data_mine_invalid'; end if;
  if p_action='of' then
    if jsonb_typeof(p_item->'id') is distinct from 'string' or length(v_id) not between 1 and 128 then raise exception 'own_data_mine_invalid'; end if;
    return jsonb_build_object('badges',coalesce((select jsonb_agg(jsonb_build_object('id',b.badge,'level',cardinality(b.reached)) order by b.shown)
      from own_data_private.badges b where b.owner=encode(sha256(convert_to('own-data-mine:'||v_id,'UTF8')),'hex') and b.shown is not null
        and not exists (select 1 from public.users_mirror u where u.firebase_uid=v_id and lower(u.account_status) in ('suspended','deleted'))),'[]'::jsonb));
  end if;
  if exists (select 1 from public.users_mirror u where u.firebase_uid=p_uid and lower(u.account_status) in ('suspended','deleted')) then
    raise exception 'own_data_mine_blocked'; end if;
  v_owner := encode(sha256(convert_to('own-data-mine:'||p_uid,'UTF8')),'hex');
  perform pg_advisory_xact_lock(hashtextextended(v_owner,0));

  if p_action='sync' then
    if jsonb_typeof(v_counts)<>'object' or exists (select 1 from jsonb_each(v_counts) c left join own_data_private.badge_goals g on g.badge=c.key
        where g.badge is null or c.value::text !~ '^[0-9]{1,6}$') then raise exception 'own_data_mine_invalid'; end if;
    insert into own_data_private.badges as b (owner,badge,done,reached)
      select v_owner,x.badge,x.done,array(select clock_timestamp() from unnest(x.goals) goal where goal<=x.done)
        from (select g.badge,g.goals,least(999999,case g.badge
            when 'kakiMakan' then greatest(n.told,(select count(*) from own_data_private.my_shops s where s.owner=v_owner and s.visited_at is not null))
            when 'tunaiJanji' then (select count(*) from own_data_private.my_shops s where s.owner=v_owner and s.visited_at>s.saved_at)
            when 'penjejakGerai' then (select count(*) from own_data_private.shop_submissions s where s.sender=own_data_private.shop_sender(p_uid) and s.status='approved')
            when 'lidahJujur' then n.told+(select count(*) from own_data_private.shop_vouches s where s.owner=v_owner)
            else n.told end)::integer as done
          from own_data_private.badge_goals g cross join lateral (select coalesce((v_counts->>g.badge)::bigint,0) as told) n) x
        where x.done>0
      on conflict (owner,badge) do update set done=excluded.done,reached=b.reached||excluded.reached[cardinality(b.reached)+1:]
        where excluded.done>b.done;
  elsif p_action='seen' then
    update own_data_private.badges set seen=cardinality(reached) where owner=v_owner and seen<cardinality(reached);
  else
    if jsonb_typeof(p_item->'badges') is distinct from 'array' then raise exception 'own_data_mine_invalid'; end if;
    v_show := array(select x from jsonb_array_elements_text(p_item->'badges') with ordinality t(x,n) order by n);
    if cardinality(v_show)>3 or (select count(*) from own_data_private.badges where owner=v_owner and badge=any(v_show) and cardinality(reached)>0)<>cardinality(v_show) then
      raise exception 'own_data_mine_invalid'; end if;
    update own_data_private.badges set shown=null where owner=v_owner and shown is not null;
    update own_data_private.badges set shown=array_position(v_show,badge) where owner=v_owner and badge=any(v_show);
  end if;
  return own_data_private.badges_of(v_owner);
end;
$$;

-- As before, and deleting an account now also forgets its badges.
create or replace function public.own_data_mine_v1(p_uid text,p_action text,p_item jsonb default '{}') returns jsonb
language plpgsql security invoker set search_path = '' as $$
declare v_owner text; v_id text := p_item->>'id'; v_place text; v_name text; v_branch text; v_tags text[]; v_added boolean := true;
begin
  if p_uid is null or length(p_uid) not between 1 and 128 or p_action is null or jsonb_typeof(p_item) is distinct from 'object'
    or p_action not in ('list','save','unsave','visit','unvisit','link','unlink','match','unmatch','vouches','vouch','unvouch','forget')
    or (p_action not in ('list','link','forget') and (jsonb_typeof(p_item->'id') is distinct from 'string' or length(v_id) not between 1 and 256)) then
    raise exception 'own_data_mine_invalid'; end if;
  v_owner := encode(sha256(convert_to('own-data-mine:'||p_uid,'UTF8')),'hex');
  if p_action='list' then return own_data_private.my_list(v_owner); end if;
  if p_action='vouches' then return own_data_private.vouches_of(v_owner,v_id); end if;
  perform pg_advisory_xact_lock(hashtextextended(v_owner,0));

  if p_action='forget' then
    delete from own_data_private.my_shops where owner=v_owner;
    delete from own_data_private.my_links where owner=v_owner;
    delete from own_data_private.shop_vouches where owner=v_owner;
    delete from own_data_private.badges where owner=v_owner;
    v_owner := own_data_private.shop_sender(p_uid);
    delete from own_data_private.shop_submissions where sender=v_owner and status<>'approved';
    update own_data_private.shop_submissions set sender=encode(sha256(convert_to(gen_random_uuid()::text,'UTF8')),'hex') where sender=v_owner;
    v_owner := encode(sha256(convert_to('own-data-hours:'||p_uid,'UTF8')),'hex');
    perform pg_advisory_xact_lock(hashtextextended(v_owner,0));
    for v_place in select v.place_id from own_data_private.hours_votes v where v.voter=v_owner order by v.place_id loop
      perform pg_advisory_xact_lock(hashtextextended('own-data-hours-place:'||v_place,0));
      delete from own_data_private.hours_votes where voter=v_owner and place_id=v_place;
      perform own_data_private.hours_recount(v_place);
    end loop;
    return own_data_private.my_list(v_owner);
  end if;
  if exists (select 1 from public.users_mirror u where u.firebase_uid=p_uid and lower(u.account_status) in ('suspended','deleted')) then
    raise exception 'own_data_mine_blocked'; end if;

  -- The name always comes from the map, never from the phone.
  if p_action in ('save','visit','match','vouch') then
    v_place := case when p_action='match' then p_item->>'place_id' else v_id end;
    select d.display_name,d.branch_name into v_name,v_branch from public.own_data_detail_v2(v_place) d;
    if v_name is null and p_action='visit' then
      select s.display_name,s.branch_name into v_name,v_branch from own_data_private.my_shops s where s.owner=v_owner and s.place_id=v_place;
    end if;
    if v_name is null then raise exception 'own_data_mine_unavailable'; end if;
  end if;

  if p_action in ('save','visit') then
    if (select count(*) from own_data_private.my_shops where owner=v_owner)>=500
      and not exists (select 1 from own_data_private.my_shops where owner=v_owner and place_id=v_place) then raise exception 'own_data_mine_limit'; end if;
    insert into own_data_private.my_shops as s (owner,place_id,display_name,branch_name,saved_at,visited_at)
      values(v_owner,v_place,v_name,v_branch,case when p_action='save' then clock_timestamp() end,case when p_action='visit' then clock_timestamp() end)
      on conflict (owner,place_id) do update set saved_at=coalesce(s.saved_at,excluded.saved_at),visited_at=coalesce(s.visited_at,excluded.visited_at)
        where (p_action='save' and s.saved_at is null) or (p_action='visit' and s.visited_at is null);
    v_added := found;
  elsif p_action in ('unsave','unvisit') then
    delete from own_data_private.my_shops where owner=v_owner and place_id=v_id
      and (case when p_action='unsave' then visited_at else saved_at end) is null;
    update own_data_private.my_shops set saved_at=case when p_action='unsave' then null else saved_at end,
        visited_at=case when p_action='unvisit' then null else visited_at end
      where owner=v_owner and place_id=v_id;
  elsif p_action='link' then
    if jsonb_typeof(p_item->'url') is distinct from 'string' or length(p_item->>'url')>2048 or p_item->>'url' !~ '^https?://[!-~]+$' then
      raise exception 'own_data_mine_invalid'; end if;
    if (select count(*) from own_data_private.my_links where owner=v_owner)>=200
      and not exists (select 1 from own_data_private.my_links where owner=v_owner and url=p_item->>'url') then raise exception 'own_data_mine_limit'; end if;
    insert into own_data_private.my_links(owner,link_id,url)
      values(v_owner,encode(sha256(convert_to(p_item->>'url','UTF8')),'hex'),p_item->>'url') on conflict do nothing;
    v_added := found;
  elsif p_action='unlink' then
    delete from own_data_private.my_links where owner=v_owner and link_id=v_id;
  elsif p_action in ('match','unmatch') then
    update own_data_private.my_links set place_id=v_place,display_name=v_name,branch_name=v_branch where owner=v_owner and link_id=v_id;
    if not found then raise exception 'own_data_mine_unavailable'; end if;
  elsif p_action='vouch' then
    if jsonb_typeof(p_item->'recommend') is distinct from 'boolean' or jsonb_typeof(coalesce(p_item->'tags','[]'))<>'array' then
      raise exception 'own_data_mine_invalid'; end if;
    select coalesce(array_agg(distinct t order by t),'{}') into v_tags from jsonb_array_elements_text(coalesce(p_item->'tags','[]')) t;
    if not v_tags <@ array['tasty','worth_price','fast','friendly','clean'] or (v_tags<>'{}' and not (p_item->>'recommend')::boolean) then
      raise exception 'own_data_mine_invalid'; end if;
    insert into own_data_private.shop_vouches(place_id,owner,recommend,tags) values(v_place,v_owner,(p_item->>'recommend')::boolean,v_tags)
      on conflict (place_id,owner) do update set recommend=excluded.recommend,tags=excluded.tags,updated_at=clock_timestamp();
    return own_data_private.vouches_of(v_owner,v_place);
  elsif p_action='unvouch' then
    delete from own_data_private.shop_vouches where owner=v_owner and place_id=v_id;
    return own_data_private.vouches_of(v_owner,v_id);
  end if;
  return own_data_private.my_list(v_owner)||jsonb_build_object('added',v_added);
end;
$$;

revoke all on function own_data_private.badges_of(text),public.own_data_badges_v1(text,text,jsonb) from public,anon,authenticated;
grant execute on function own_data_private.badges_of(text),public.own_data_badges_v1(text,text,jsonb) to service_role;

notify pgrst,'reload schema';
commit;
