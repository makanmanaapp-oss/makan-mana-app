-- "Tambah kedai": people send a shop that is not on the map, an admin decides.
--
--   pending    waiting; only the sender and an admin can see it
--   approved   copied to own_data_source_places under the ID 'src-<submission id>'
--   rejected   with a reason the sender can read
--
-- An admin is someone whose app sign-in has the verified email of an active
-- owner/admin of the Control Center. The Edge Function "tambah-kedai" checks the
-- sign-in and is the only caller; nothing here is open to the public.
begin;

-- The types a person can choose, the words they are searched by, and whether such
-- a shop is usually open past midnight (see own_data_night_v1).
create table own_data_private.shop_kinds (category text primary key,terms text not null,night boolean not null default false);
insert into own_data_private.shop_kinds(category,terms,night) values
  ('Gerai','gerai stall',false),('Burger','burger restaurant',true),('Mamak','mamak indian muslim restaurant',true),
  ('Restoran','restaurant',false),('Masakan Malaysia','malaysian restaurant',false),('Medan selera','food court',false),
  ('Pasar malam','pasar gerai night market food stalls',false),('Kafe','cafe',false),('Kopi','coffee shop',false),
  ('Kopitiam','kopitiam coffee shop',false),('Thai','thai restaurant tomyam',false),('Lok-lok','lok-lok stall',true),
  ('Bakar-bakar','barbecue restaurant',false),('Makanan laut','seafood restaurant',false),('Ayam','chicken restaurant',false),
  ('Mi','noodle restaurant',false),('Cina','chinese restaurant',false),('India','indian restaurant',false),
  ('Arab','arabian restaurant',false),('Barat','western restaurant',false),('Makanan segera','fast food restaurant',false),
  ('Bakeri','bakery',false),('Pencuci mulut','dessert shop',false),('Aiskrim','ice cream shop',false),('Teh susu','bubble tea shop',false);

create table own_data_private.shop_submissions (
  id uuid primary key default gen_random_uuid(),
  -- A hash of the account ID, as for opening hours.
  sender text not null check (sender ~ '^[0-9a-f]{64}$'),
  display_name text not null check (length(display_name) between 2 and 120),
  primary_category text not null references own_data_private.shop_kinds(category),
  address text check (length(address) between 1 and 300),
  area text not null check (length(area) between 1 and 80),
  state text not null,
  latitude double precision not null check (latitude between 0.8 and 7.6),
  longitude double precision not null check (longitude between 99.5 and 119.4),
  hours jsonb check (hours is null or own_data_private.hours_valid(hours) and not own_data_private.hours_empty(hours)),
  status text not null default 'pending' check (status in ('pending','approved','rejected')),
  reason text check (reason in ('exists','not_found','wrong')),
  created_at timestamptz not null default clock_timestamp(),
  decided_at timestamptz,
  check ((status='rejected')=(reason is not null)),
  check ((status='pending')=(decided_at is null))
);
create index shop_submissions_sender_idx on own_data_private.shop_submissions(sender,created_at desc);
create index shop_submissions_queue_idx on own_data_private.shop_submissions(created_at) where status='pending';

alter table own_data_private.shop_kinds enable row level security;
alter table own_data_private.shop_submissions enable row level security;
revoke all on own_data_private.shop_kinds,own_data_private.shop_submissions from public,anon,authenticated;
grant select on own_data_private.shop_kinds to service_role;
grant select,insert,update on own_data_private.shop_submissions to service_role;

alter table public.own_data_source_places drop constraint own_data_source_places_license_check;
alter table public.own_data_source_places add constraint own_data_source_places_license_check check (
  license ~ '^(CDLA-Permissive-2\.0|Apache-2\.0|CC0-1\.0)( AND (CDLA-Permissive-2\.0|Apache-2\.0|CC0-1\.0))*$'
  or (license='Official-Site' and dataset ~ '^official:[a-z0-9-]+(\.[a-z0-9-]+)+$')
  or (license='Owner-List' and dataset ~ '^list:[a-z0-9-]+$')
  or (license='User-Submission' and dataset='pengguna'));

-- A later open-data load must not bring a second copy of a shop people added.
create or replace function own_data_private.source_is_covered(p_name text,p_lat double precision,p_lng double precision)
returns boolean language sql stable security invoker set search_path = '' as $$
  select exists (select 1 from public.own_data_publications p
    join public.own_data_publication_heads h on h.publication_id=p.publication_id and h.active
    where own_data_private.import_name_key(p.display_name)=own_data_private.import_name_key(p_name)
      and own_data_private.import_metres(p.latitude,p.longitude,p_lat,p_lng)<200)
  or exists (select 1 from public.own_data_source_places s
    where s.license='User-Submission' and s.status='visible'
      and own_data_private.import_name_key(s.display_name)=own_data_private.import_name_key(p_name)
      and own_data_private.import_metres(s.latitude,s.longitude,p_lat,p_lng)<200);
$$;

-- As before, except that the draft names people or our own list as its source.
create or replace function public.own_data_source_promote_v1(p_admin_id uuid,p_source_place_id text) returns uuid
language plpgsql security invoker set search_path = '' as $$
declare s public.own_data_source_places%rowtype; v_id uuid;
begin
  perform public.merchant_assert_active_admin(p_admin_id);
  select * into s from public.own_data_source_places where source_place_id=p_source_place_id for update;
  if not found or s.status not in ('hidden','visible') then raise exception 'own_data_source_unavailable'; end if;
  if s.registry_id is not null then return s.registry_id; end if;
  v_id := (public.control_center_place_registry_save(p_admin_id,jsonb_strip_nulls(jsonb_build_object(
    'official_name',s.display_name,'display_name',s.display_name,'address_line1',s.address,'locality',s.area,'postcode',s.postcode,
    'state',s.state,'latitude',s.latitude::text,'longitude',s.longitude::text,'primary_category',s.primary_category,
    'price_range','unknown','halal_status','unknown','registry_status','draft',
    'source_snapshot',jsonb_build_object('source','own_data_open_source','source_place_id',s.source_place_id,'dataset',s.dataset,
      'license',s.license,'release',s.release,
      'rights_reference',case when s.dataset like 'official:%' then 'Laman rasmi '||substr(s.dataset,10)||' '||s.release||' ('||s.license||')'
        when s.license='Owner-List' then 'Senarai pemilik MakanMana '||s.release||' ('||s.dataset||')'
        when s.license='User-Submission' then 'Dihantar oleh pengguna MakanMana '||s.release
        else 'Data terbuka Overture Maps '||s.release||' ('||s.dataset||', '||s.license||')' end)
  )),'Draft from open data source')->>'id')::uuid;
  update public.own_data_source_places set registry_id=v_id where source_place_id=s.source_place_id;
  return v_id;
end;
$$;

create function own_data_private.shop_sender(p_uid text) returns text
language sql immutable security invoker set search_path = '' as $$
  select encode(sha256(convert_to('own-data-shop:'||p_uid,'UTF8')),'hex');
$$;

-- p_email is empty unless the sign-in says the address is verified.
create function own_data_private.shop_admin(p_email text) returns uuid
language sql stable security invoker set search_path = '' as $$
  select a.id from public.admin_profiles a where btrim(coalesce(p_email,''))<>'' and lower(btrim(a.email))=lower(btrim(p_email))
    and a.status='active' and a.role in ('owner','admin') order by a.created_at limit 1;
$$;

-- What the map already shows around a point, nearest first.
create function own_data_private.shops_near(p_lat double precision,p_lng double precision,p_metres double precision)
returns table(place_id text,display_name text,metres double precision)
language sql stable security invoker set search_path = '' as $$
  select x.* from (
    select s.source_place_id,s.display_name,own_data_private.import_metres(s.latitude,s.longitude,p_lat,p_lng) as m
      from public.own_data_source_places s where s.status='visible' and point(s.longitude,s.latitude) <@
        box(point(p_lng-p_metres/100000,p_lat-p_metres/100000),point(p_lng+p_metres/100000,p_lat+p_metres/100000))
    union all
    select p.canonical_place_id,p.display_name,own_data_private.import_metres(p.latitude,p.longitude,p_lat,p_lng)
      from public.own_data_publications p join public.own_data_publication_heads h on h.publication_id=p.publication_id and h.active
  ) x where x.m<=p_metres order by x.m,x.source_place_id;
$$;

create function own_data_private.shop_exists(p_name text,p_lat double precision,p_lng double precision,p_except text default '')
returns table(place_id text,display_name text,metres double precision)
language sql stable security invoker set search_path = '' as $$
  select n.* from own_data_private.shops_near(p_lat,p_lng,300) n
    where own_data_private.import_name_key(n.display_name)=own_data_private.import_name_key(p_name) and n.place_id<>p_except limit 1;
$$;

create function public.own_data_shop_decide_v1(p_email text,p_id uuid,p_action text,p_reason text default null) returns jsonb
language plpgsql security invoker set search_path = '' as $$
declare v_admin uuid := own_data_private.shop_admin(p_email); s own_data_private.shop_submissions%rowtype;
  k own_data_private.shop_kinds%rowtype; v_place text; v_key text; v_now timestamptz := clock_timestamp();
begin
  if v_admin is null then raise exception 'own_data_shop_not_admin'; end if;
  if p_id is null or p_action is null or p_action not in ('approve','reject','undo')
    or (p_action='reject')<>coalesce(p_reason in ('exists','not_found','wrong'),false) then raise exception 'own_data_shop_invalid'; end if;
  -- One decision at a time, so the same shop sent twice cannot be approved twice.
  perform pg_advisory_xact_lock(hashtextextended('own-data-shop-decide',0));
  select * into s from own_data_private.shop_submissions where id=p_id for update;
  if not found or (s.status='pending')=(p_action='undo') then raise exception 'own_data_shop_unavailable'; end if;
  v_place := 'src-'||s.id;

  if p_action='approve' then
    if exists (select 1 from own_data_private.shop_exists(s.display_name,s.latitude,s.longitude,v_place)) then
      raise exception 'own_data_shop_exists'; end if;
    select * into strict k from own_data_private.shop_kinds where category=s.primary_category;
    v_key := own_data_private.import_name_key(s.display_name);
    -- A weak open-data copy that was never shown gives way for good.
    update public.own_data_source_places p set status='rejected' where p.status='hidden' and p.source_place_id<>v_place
      and own_data_private.import_name_key(p.display_name)=v_key
      and own_data_private.import_metres(p.latitude,p.longitude,s.latitude,s.longitude)<200;
    insert into public.own_data_source_places as p (source_place_id,display_name,address,area,state,postcode,latitude,longitude,
        primary_category,search_terms,confidence,dataset,license,release,night,status)
      values(v_place,s.display_name,s.address,s.area,s.state,substring(s.address from '\m[0-9]{5}\M'),s.latitude,s.longitude,
        s.primary_category,k.terms,0.95,'pengguna','User-Submission',to_char(v_now at time zone 'Asia/Kuala_Lumpur','YYYY-MM-DD')||'.0',
        case when s.display_name ~* '\m24 ?(jam|hours?|hrs?)\M|(tengah|larut|lewat) malam|midnight|sampai pagi' then 'name'
          when k.night or s.display_name ~* 'burger|mamak|nasi kandar|tom ?yam|lok-? ?lok' then 'type' else '' end,'visible')
      on conflict (source_place_id) do update set status='visible',loaded_at=excluded.loaded_at where p.registry_id is null;
    if not found then raise exception 'own_data_shop_unavailable'; end if;
    if s.hours is not null then perform public.own_data_hours_set_v1(v_admin,v_place,s.hours); end if;
    update own_data_private.shop_submissions set status='approved',decided_at=v_now where id=s.id;
    -- The same shop sent by someone else needs no second look.
    update own_data_private.shop_submissions o set status='rejected',reason='exists',decided_at=v_now
      where o.status='pending' and own_data_private.import_name_key(o.display_name)=v_key
        and own_data_private.import_metres(o.latitude,o.longitude,s.latitude,s.longitude)<300;
  elsif p_action='reject' then
    update own_data_private.shop_submissions set status='rejected',reason=p_reason,decided_at=v_now where id=s.id;
  else
    if s.status='approved' then
      -- Once somebody made a registry record of it, that record decides.
      update public.own_data_source_places set status='rejected' where source_place_id=v_place and status in ('hidden','visible') and registry_id is null;
      if not found then raise exception 'own_data_shop_unavailable'; end if;
      if s.hours is not null then perform public.own_data_hours_set_v1(v_admin,v_place,null); end if;
    end if;
    update own_data_private.shop_submissions set status='pending',reason=null,decided_at=null where id=s.id;
  end if;
  perform own_data_private.source_audit(v_admin,'submission_'||p_action,v_place,jsonb_strip_nulls(jsonb_build_object('name',s.display_name,'reason',p_reason)));
  return jsonb_build_object('status',case p_action when 'approve' then 'approved' when 'reject' then 'rejected' else 'pending' end,'place_id',v_place);
end;
$$;

-- Returns {"status":"sent"}, {"status":"approved"} when an admin sent it, or
-- {"status":"exists","place":{...}} when the map already shows that shop.
create function public.own_data_shop_submit_v1(p_uid text,p_email text,p_shop jsonb) returns jsonb
language plpgsql security invoker set search_path = '' as $$
declare v_sender text; v_name text; v_address text; v_lat double precision; v_lng double precision; v_hours jsonb;
  v_area text; v_state text; v_id uuid; v_place jsonb;
begin
  if p_uid is null or length(p_uid) not between 1 and 128 or jsonb_typeof(p_shop) is distinct from 'object'
    or jsonb_typeof(p_shop->'name') is distinct from 'string' or jsonb_typeof(p_shop->'lat') is distinct from 'number'
    or jsonb_typeof(p_shop->'lng') is distinct from 'number' or jsonb_typeof(coalesce(p_shop->'address','""')) not in ('string','null') then
    raise exception 'own_data_shop_invalid'; end if;
  v_name := btrim(regexp_replace(p_shop->>'name','[[:cntrl:][:space:]]+',' ','g'));
  v_address := nullif(btrim(regexp_replace(coalesce(p_shop->>'address',''),'[[:cntrl:][:space:]]+',' ','g')),'');
  v_lat := (p_shop->>'lat')::double precision; v_lng := (p_shop->>'lng')::double precision;
  v_hours := nullif(p_shop->'hours','null'::jsonb);
  if length(v_name) not between 2 and 120 or own_data_private.import_name_key(v_name)='' or length(v_address)>300
    or not(v_lat between 0.8 and 7.6 and v_lng between 99.5 and 119.4)
    or not exists (select 1 from own_data_private.shop_kinds k where k.category=p_shop->>'category')
    or (v_hours is not null and own_data_private.hours_valid(v_hours) is not true) then raise exception 'own_data_shop_invalid'; end if;
  if v_hours is not null and own_data_private.hours_empty(v_hours) then v_hours := null; end if;
  if exists (select 1 from public.users_mirror u where u.firebase_uid=p_uid and lower(u.account_status) in ('suspended','deleted')) then
    raise exception 'own_data_shop_blocked'; end if;
  v_sender := own_data_private.shop_sender(p_uid);
  perform pg_advisory_xact_lock(hashtextextended(v_sender,0));

  select jsonb_build_object('place_id',e.place_id,'name',e.display_name,'metres',round(e.metres)) into v_place
    from own_data_private.shop_exists(v_name,v_lat,v_lng) e;
  if v_place is not null then return jsonb_build_object('status','exists','place',v_place); end if;
  -- Sent again after a lost reply: still one submission.
  select o.id into v_id from own_data_private.shop_submissions o where o.sender=v_sender and o.status='pending'
    and own_data_private.import_name_key(o.display_name)=own_data_private.import_name_key(v_name)
    and own_data_private.import_metres(o.latitude,o.longitude,v_lat,v_lng)<300 limit 1;
  if v_id is null then
    if (select count(*) from own_data_private.shop_submissions o where o.sender=v_sender and o.created_at>clock_timestamp()-interval '1 day')>=60 then
      raise exception 'own_data_shop_limit'; end if;
    -- Town and state of the shops around it; far from all of them, only the state.
    select mode() within group (order by n.state),mode() within group (order by n.area) filter (where n.metres<10000) into v_state,v_area
      from (select s.state,s.area,own_data_private.import_metres(s.latitude,s.longitude,v_lat,v_lng) as metres
        from public.own_data_source_places s where s.status='visible'
        order by point(s.longitude,s.latitude) operator(pg_catalog.<->) point(v_lng,v_lat) limit 7) n;
    if v_state is null then raise exception 'own_data_shop_invalid'; end if;
    insert into own_data_private.shop_submissions(sender,display_name,primary_category,address,area,state,latitude,longitude,hours)
      values(v_sender,v_name,p_shop->>'category',v_address,coalesce(v_area,v_state),v_state,v_lat,v_lng,v_hours) returning id into v_id;
  end if;
  if own_data_private.shop_admin(p_email) is not null then return public.own_data_shop_decide_v1(p_email,v_id,'approve'); end if;
  return jsonb_build_object('status','sent');
end;
$$;

-- The sender's own list, and for an admin how many are waiting.
create function public.own_data_shop_mine_v1(p_uid text,p_email text) returns jsonb
language sql stable security invoker set search_path = '' as $$
  select jsonb_build_object('admin',a.id is not null,
    'pending',case when a.id is not null then (select count(*) from own_data_private.shop_submissions where status='pending') else 0 end,
    'shops',coalesce((select jsonb_agg(jsonb_build_object('id',m.id,'name',m.display_name,'category',m.primary_category,'area',m.area,
        'status',m.status,'reason',m.reason,'created_at',m.created_at) order by m.created_at desc,m.id)
      from (select * from own_data_private.shop_submissions o where o.sender=own_data_private.shop_sender(p_uid)
        order by o.created_at desc,o.id limit 50) m),'[]'::jsonb))
  from (select own_data_private.shop_admin(p_email) as id) a;
$$;

-- Oldest first, 20 at a time: those decided leave the list. "near" is what the
-- map already shows within 150 m, to spot the same shop under another name.
create function public.own_data_shop_queue_v1(p_email text) returns jsonb
language plpgsql stable security invoker set search_path = '' as $$
begin
  if own_data_private.shop_admin(p_email) is null then raise exception 'own_data_shop_not_admin'; end if;
  return jsonb_build_object('pending',(select count(*) from own_data_private.shop_submissions where status='pending'),
    'shops',coalesce((select jsonb_agg(jsonb_build_object('id',q.id,'name',q.display_name,'category',q.primary_category,'address',q.address,
        'area',q.area,'state',q.state,'lat',q.latitude,'lng',q.longitude,'hours',q.hours,'created_at',q.created_at,
        'near',coalesce((select jsonb_agg(jsonb_build_object('name',n.display_name,'metres',round(n.metres)) order by n.metres)
          from (select * from own_data_private.shops_near(q.latitude,q.longitude,150) limit 5) n),'[]'::jsonb)) order by q.created_at,q.id)
      from (select * from own_data_private.shop_submissions where status='pending' order by created_at,id limit 20) q),'[]'::jsonb));
end;
$$;

revoke all on function own_data_private.shop_sender(text),own_data_private.shop_admin(text),
  own_data_private.shops_near(double precision,double precision,double precision),
  own_data_private.shop_exists(text,double precision,double precision,text),
  public.own_data_shop_decide_v1(text,uuid,text,text),public.own_data_shop_submit_v1(text,text,jsonb),
  public.own_data_shop_mine_v1(text,text),public.own_data_shop_queue_v1(text) from public,anon,authenticated;
grant execute on function own_data_private.shop_sender(text),own_data_private.shop_admin(text),
  own_data_private.shops_near(double precision,double precision,double precision),
  own_data_private.shop_exists(text,double precision,double precision,text),
  public.own_data_shop_decide_v1(text,uuid,text,text),public.own_data_shop_submit_v1(text,text,jsonb),
  public.own_data_shop_mine_v1(text,text),public.own_data_shop_queue_v1(text) to service_role;

notify pgrst,'reload schema';
commit;
