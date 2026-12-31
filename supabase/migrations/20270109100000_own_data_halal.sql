-- Halal status for shops that nobody of MakanMana has checked, each with where it
-- comes from. Nothing here is guessed from a name or a menu:
--   certified    the certificate was seen in the shop, or the Halal Malaysia
--                directory (JAKIM) lists one for this very premises; the
--                directory's answer ends on the day the certificate does
--   claimed      the shop, its company or OpenStreetMap says halal; nobody checked
--   muslim_owned, pork_free, not_halal
-- An admin's answer counts at once. Three equal answers of people make a status
-- public. Two people saying "not halal" take a claim away without replacing it.
-- Only an admin's certificate is sent as "verified_halal".
-- Also here: where an address comes from when a shop had none, and the shops
-- nearby that still miss something.
begin;

alter table public.own_data_source_places
  add column halal text not null default 'unknown' check (halal in ('verified_halal','muslim_owned','pork_free','not_halal','unknown')),
  -- Set when the address was worked out from the map: "openstreetmap:way/123" or "area".
  add column address_from text check (length(address_from) between 1 and 80);

create table own_data_private.halal_votes (
  place_id text not null check (length(place_id) between 1 and 256),
  voter text not null check (voter ~ '^[0-9a-f]{64}$'),
  answer text not null check (answer in ('certified','muslim_owned','pork_free','not_halal')),
  updated_at timestamptz not null default clock_timestamp(),
  primary key (place_id,voter)
);
create index halal_votes_voter_idx on own_data_private.halal_votes(voter,updated_at);

create table own_data_private.halal_sources (
  place_id text not null check (length(place_id) between 1 and 256),
  origin text not null check (origin in ('jakim','website','page','openstreetmap')),
  status text not null check (status in ('certified','claimed','not_halal')),
  source text not null check (length(source) between 1 and 120),
  checked_on date not null,
  expires_on date, -- The last day of the certificate.
  primary key (place_id,origin),
  check ((origin='jakim')=(status='certified') and (origin='jakim')=(expires_on is not null))
);

create table public.own_data_halal (
  place_id text primary key check (length(place_id) between 1 and 256),
  status text not null check (status in ('certified','claimed','muslim_owned','pork_free','not_halal')),
  origin text not null check (origin in ('jakim','website','page','openstreetmap','community','makanmana')),
  source text,
  answers integer not null default 0,
  checked_on date not null,
  expires_on date check ((expires_on is not null)=(origin='jakim')),
  updated_at timestamptz not null default clock_timestamp()
);
alter table own_data_private.halal_votes enable row level security;
alter table own_data_private.halal_sources enable row level security;
alter table public.own_data_halal enable row level security;
revoke all on own_data_private.halal_votes,own_data_private.halal_sources,public.own_data_halal from public,anon,authenticated;
grant select on public.own_data_halal to anon,authenticated;
grant select,insert,update,delete on own_data_private.halal_votes,own_data_private.halal_sources,public.own_data_halal to service_role;
create policy public_halal on public.own_data_halal for select to anon,authenticated using (true);

create function own_data_private.halal_today() returns date
language sql stable security invoker set search_path = '' as $$ select (now() at time zone 'Asia/Kuala_Lumpur')::date $$;
-- What every reader uses: a certificate that has ended says nothing.
create view public.own_data_halal_now with (security_invoker=true) as
  select * from public.own_data_halal where expires_on is null or expires_on>=(now() at time zone 'Asia/Kuala_Lumpur')::date;
revoke all on public.own_data_halal_now from public,anon,authenticated;
grant select on public.own_data_halal_now to anon,authenticated,service_role;

create function own_data_private.halal_recount(p_place_id text) returns void
language plpgsql security invoker set search_path = '' as $$
declare v public.own_data_halal; v_no integer; v_yes integer; v_answer text;
begin
  select count(*) filter (where w.answer='not_halal') into v_no from own_data_private.halal_votes w where w.place_id=p_place_id;
  -- Between two answers with as many people, the one that promises less.
  select w.answer,count(*) into v_answer,v_yes from own_data_private.halal_votes w where w.place_id=p_place_id and w.answer<>'not_halal'
    group by w.answer order by count(*) desc,array_position(array['pork_free','muslim_owned','certified'],w.answer) limit 1;
  v_yes := coalesce(v_yes,0);

  select * into v from public.own_data_halal h where h.place_id=p_place_id and h.origin='makanmana';
  if v.place_id is null then
    -- Sources that contradict each other say nothing; nor does an ended certificate.
    select x.status,x.origin,x.source,x.checked_on,x.expires_on into v.status,v.origin,v.source,v.checked_on,v.expires_on from own_data_private.halal_sources x
      where x.place_id=p_place_id and (x.expires_on is null or x.expires_on>=own_data_private.halal_today())
        and (select count(distinct y.status='not_halal') from own_data_private.halal_sources y where y.place_id=p_place_id
          and (y.expires_on is null or y.expires_on>=own_data_private.halal_today()))=1
      order by array_position(array['jakim','website','page','openstreetmap'],x.origin) limit 1;
    v.answers := 0;
    if v.origin='jakim' then
      -- People do not overrule the directory, but three who disagree silence it.
      if v_no>=3 and v_no>=v_yes then v.status := null; end if;
    elsif v_no>=3 and v_no>=v_yes then
      v.status := 'not_halal'; v.origin := 'community'; v.source := null; v.answers := v_no; v.checked_on := current_date;
    elsif v_yes>=3 and v_no*3<=v_yes then
      v.status := v_answer; v.origin := 'community'; v.source := null; v.answers := v_yes; v.checked_on := current_date;
    elsif v.status='claimed' and v_no>=2 then v.status := null; end if;
  end if;

  if v.status is null then delete from public.own_data_halal where place_id=p_place_id;
  else
    insert into public.own_data_halal as h (place_id,status,origin,source,answers,checked_on,expires_on)
      values(p_place_id,v.status,v.origin,v.source,coalesce(v.answers,0),v.checked_on,v.expires_on)
      on conflict (place_id) do update set status=excluded.status,origin=excluded.origin,source=excluded.source,answers=excluded.answers,expires_on=excluded.expires_on,
        checked_on=case when (h.status,h.origin)=(excluded.status,excluded.origin) and h.origin='community' then h.checked_on else excluded.checked_on end,
        updated_at=clock_timestamp()
      where (h.status,h.origin,h.source,h.answers,h.checked_on,h.expires_on)
        is distinct from (excluded.status,excluded.origin,excluded.source,excluded.answers,excluded.checked_on,excluded.expires_on);
  end if;
  -- What every list sends. An app from before this file knows only these words.
  update public.own_data_source_places s set halal=x.word from (select case
      when v.status='certified' and v.origin='makanmana' then 'verified_halal'
      when v.status in ('muslim_owned','pork_free','not_halal') then v.status else 'unknown' end as word) x
    where s.source_place_id=p_place_id and s.halal<>x.word;
end;
$$;

create function public.own_data_halal_v1(p_place_ids text[])
returns table(place_id text,status text,origin text,source text,answers integer,checked_on date,expires_on date)
language sql stable security invoker set search_path = '' as $$
  select h.place_id,h.status,h.origin,h.source,h.answers,h.checked_on,h.expires_on from public.own_data_halal_now h where h.place_id=any(p_place_ids[1:100]);
$$;

-- Loads what one kind of source says: [{"id":"src-...","status":"claimed","source":"zuscoffee.com","checked_on":"2026-12-31"},...].
-- The JAKIM directory: status "certified" and "expires_on", one row for each premises.
-- Shops of that kind that are not in the list lose it.
create function public.own_data_halal_load_v1(p_admin_id uuid,p_origin text,p_rows jsonb) returns jsonb
language plpgsql security invoker set search_path = '' as $$
declare v_places text[]; v_gone text[]; v_place text;
begin
  perform public.merchant_assert_active_admin(p_admin_id);
  if p_origin is null or p_origin not in ('jakim','website','page','openstreetmap') or jsonb_typeof(p_rows) is distinct from 'array'
    or jsonb_array_length(p_rows)>20000 or exists (select 1 from jsonb_array_elements(p_rows) r
      where jsonb_typeof(r.value->'id') is distinct from 'string' or (p_origin='jakim' and (r.value->>'status' is distinct from 'certified' or coalesce(r.value->>'expires_on','') !~ '^20\d\d-\d\d-\d\d$'))
        or (p_origin<>'jakim' and (coalesce(r.value->>'status','') not in ('claimed','not_halal') or r.value?'expires_on'))
        or coalesce(length(r.value->>'source'),0) not between 1 and 120 or coalesce(r.value->>'checked_on','') !~ '^20\d\d-\d\d-\d\d$') then
    raise exception 'own_data_halal_invalid'; end if;
  perform pg_advisory_xact_lock(hashtextextended('own-data-halal-load',0));
  with rows as (
    select distinct on (x.place_id) x.* from (select own_data_private.hours_place(r.value->>'id') as place_id,r.value->>'status' as status,
        r.value->>'source' as source,(r.value->>'checked_on')::date as checked_on,(r.value->>'expires_on')::date as expires_on from jsonb_array_elements(p_rows) r) x
      where x.place_id is not null order by x.place_id,(x.status='not_halal') desc,x.expires_on desc
  ), saved as (
    insert into own_data_private.halal_sources(place_id,origin,status,source,checked_on,expires_on)
      select r.place_id,p_origin,r.status,r.source,r.checked_on,r.expires_on from rows r
      on conflict (place_id,origin) do update set status=excluded.status,source=excluded.source,checked_on=excluded.checked_on,expires_on=excluded.expires_on returning place_id
  ) select coalesce(array_agg(s.place_id order by s.place_id),'{}') into v_places from saved s;
  with gone as (delete from own_data_private.halal_sources x where x.origin=p_origin and x.place_id<>all(v_places) returning x.place_id)
    select coalesce(array_agg(g.place_id order by g.place_id),'{}') into v_gone from gone g;
  -- Where a certificate ended, another source may speak again.
  for v_place in select unnest(v_places||v_gone) union select h.place_id from public.own_data_halal h where h.expires_on<own_data_private.halal_today() loop
    perform own_data_private.halal_recount(v_place); end loop;
  perform own_data_private.source_audit(p_admin_id,'halal_loaded',p_origin,jsonb_build_object('loaded',cardinality(v_places),'removed',cardinality(v_gone)));
  return jsonb_build_object('rows',jsonb_array_length(p_rows),'loaded',cardinality(v_places),'removed',cardinality(v_gone));
end;
$$;

-- An address for shops that have none: "Berhampiran <road>, <area>" from the
-- nearest named road, or only the area. A real address is never replaced.
create function public.own_data_address_load_v1(p_admin_id uuid,p_rows jsonb) returns jsonb
language plpgsql security invoker set search_path = '' as $$
declare v_done integer;
begin
  perform public.merchant_assert_active_admin(p_admin_id);
  if jsonb_typeof(p_rows) is distinct from 'array' or jsonb_array_length(p_rows) not between 1 and 20000
    or exists (select 1 from jsonb_array_elements(p_rows) r where jsonb_typeof(r.value->'id') is distinct from 'string'
      or coalesce(length(btrim(r.value->>'address')),0) not between 1 and 200 or coalesce(r.value->>'from','') !~ '^(area|openstreetmap:way/\d{1,12})$') then
    raise exception 'own_data_address_invalid'; end if;
  update public.own_data_source_places s set address=btrim(r.address),address_from=r."from"
    from (select distinct on (x.id) x.* from jsonb_to_recordset(p_rows) as x(id text,address text,"from" text) order by x.id) r
    where s.source_place_id=r.id and (s.address is null or s.address_from is not null)
      and (s.address,s.address_from) is distinct from (btrim(r.address),r."from");
  get diagnostics v_done = row_count;
  perform own_data_private.source_audit(p_admin_id,'address_loaded','nearest_road',jsonb_build_object('rows',jsonb_array_length(p_rows),'changed',v_done));
  return jsonb_build_object('rows',jsonb_array_length(p_rows),'changed',v_done);
end;
$$;

-- Everything a signed-in person does with these facts. Called only by the Edge
-- Function "kedai-saya", which has checked who it is. p_email is the verified
-- address of the sign-in, used only to recognise an admin.
--   read   {id}         own answer
--   halal  {id,answer}  an answer; null takes it back
--   hours  {id,hours}   as own_data_hours_submit_v1, and at once for an admin
--   near   {lat,lng}    shops nearby whose halal status or hours are missing
create function public.own_data_facts_v1(p_uid text,p_email text,p_action text,p_item jsonb default '{}') returns jsonb
language plpgsql security invoker set search_path = '' as $$
declare v_id text := p_item->>'id'; v_answer text := p_item->>'answer'; v_voter text; v_hours text; v_admin uuid; v_lat double precision; v_lng double precision;
begin
  if p_uid is null or length(p_uid) not between 1 and 128 or p_action is null or p_action not in ('read','halal','hours','near')
    or jsonb_typeof(p_item) is distinct from 'object'
    or (p_action<>'near' and (jsonb_typeof(p_item->'id') is distinct from 'string' or length(v_id) not between 1 and 256))
    or (p_action='near' and (jsonb_typeof(p_item->'lat') is distinct from 'number' or jsonb_typeof(p_item->'lng') is distinct from 'number'))
    or (p_action='halal' and (not p_item?'answer' or v_answer not in ('certified','muslim_owned','pork_free','not_halal'))) then
    raise exception 'own_data_mine_invalid'; end if;
  if exists (select 1 from public.users_mirror u where u.firebase_uid=p_uid and lower(u.account_status) in ('suspended','deleted')) then
    raise exception 'own_data_mine_blocked'; end if;
  v_voter := encode(sha256(convert_to('own-data-halal:'||p_uid,'UTF8')),'hex');
  v_hours := encode(sha256(convert_to('own-data-hours:'||p_uid,'UTF8')),'hex');
  v_admin := own_data_private.shop_admin(p_email);

  if p_action='near' then
    v_lat := (p_item->>'lat')::double precision; v_lng := (p_item->>'lng')::double precision;
    if not(v_lat between -89 and 89 and v_lng between -180 and 180) then raise exception 'own_data_mine_invalid'; end if;
    return jsonb_build_object('admin',v_admin is not null,'shops',coalesce((select jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
        'id',n.id,'name',n.name,'address',n.address,'metres',round(n.m),'needs',n.needs)) order by n.m,n.id) from (
      select s.source_place_id as id,s.display_name as name,s.address,x.m,
          array_remove(array[case when h.place_id is null and hv.place_id is null then 'halal' end,
            case when o.place_id is null and ov.place_id is null then 'hours' end],null) as needs
        from public.own_data_source_places s
        cross join lateral (select own_data_private.import_metres(s.latitude,s.longitude,v_lat,v_lng) as m) x
        left join public.own_data_halal_now h on h.place_id=s.source_place_id
        left join public.own_data_hours o on o.place_id=s.source_place_id and not own_data_private.hours_empty(o.hours)
        left join own_data_private.halal_votes hv on hv.place_id=s.source_place_id and hv.voter=v_voter
        left join own_data_private.hours_votes ov on ov.place_id=s.source_place_id and ov.voter=v_hours
        where s.status='visible' and x.m<=1500 and point(s.longitude,s.latitude) <@ box(
          point(v_lng-0.0137/cosd(v_lat),v_lat-0.0137),point(v_lng+0.0137/cosd(v_lat),v_lat+0.0137))
          and ((h.place_id is null and hv.place_id is null) or (o.place_id is null and ov.place_id is null))
        order by x.m,s.source_place_id limit 20) n),'[]'));
  end if;

  if p_action='hours' then
    if v_admin is not null then
      if own_data_private.hours_valid(p_item->'hours') is not true or own_data_private.hours_empty(p_item->'hours') then raise exception 'own_data_mine_invalid'; end if;
      perform public.own_data_hours_set_v1(v_admin,v_id,p_item->'hours');
    else perform public.own_data_hours_submit_v1(p_uid,v_id,p_item->'hours'); end if;
    return coalesce((select to_jsonb(r) from public.own_data_hours_v1(array[v_id]) r),'{}');
  end if;

  if p_action='halal' then
    if not exists (select 1 from public.own_data_source_places s where s.source_place_id=v_id and s.status='visible')
      and not exists (select 1 from public.own_data_publication_heads h where h.canonical_place_id=v_id and h.active) then
      raise exception 'own_data_mine_unavailable'; end if;
    perform pg_advisory_xact_lock(hashtextextended(v_voter,0));
    perform pg_advisory_xact_lock(hashtextextended('own-data-halal-place:'||v_id,0));
    if v_answer is null then delete from own_data_private.halal_votes where place_id=v_id and voter=v_voter;
    else
      if (select count(*) from own_data_private.halal_votes v where v.voter=v_voter and v.place_id<>v_id
          and v.updated_at>clock_timestamp()-interval '1 day')>=(case when v_admin is null then 60 else 1000 end) then raise exception 'own_data_mine_limit'; end if;
      insert into own_data_private.halal_votes(place_id,voter,answer) values(v_id,v_voter,v_answer)
        on conflict (place_id,voter) do update set answer=excluded.answer,updated_at=excluded.updated_at;
    end if;
    if v_admin is not null then
      delete from public.own_data_halal where place_id=v_id;
      if v_answer is not null then
        insert into public.own_data_halal(place_id,status,origin,answers,checked_on) values(v_id,v_answer,'makanmana',1,current_date);
      end if;
      perform own_data_private.source_audit(v_admin,'halal_set',v_id,jsonb_build_object('answer',v_answer));
    end if;
    perform own_data_private.halal_recount(v_id);
  end if;
  return jsonb_strip_nulls(jsonb_build_object('admin',v_admin is not null,
    'mine',(select v.answer from own_data_private.halal_votes v where v.place_id=v_id and v.voter=v_voter),
    'halal',(select to_jsonb(r)-'place_id' from public.own_data_halal_v1(array[v_id]) r)));
end;
$$;

-- Publishing a reviewed shop takes the answers of its open-data copy along.
create function own_data_private.halal_on_publish() returns trigger
language plpgsql security invoker set search_path = '' as $$
begin
  if not new.active then return new; end if;
  insert into own_data_private.halal_votes(place_id,voter,answer,updated_at)
    select distinct on (v.voter) new.canonical_place_id,v.voter,v.answer,v.updated_at from own_data_private.halal_votes v
      where v.place_id<>new.canonical_place_id and own_data_private.hours_place(v.place_id)=new.canonical_place_id order by v.voter,v.updated_at desc
    on conflict (place_id,voter) do nothing;
  insert into own_data_private.halal_sources(place_id,origin,status,source,checked_on,expires_on)
    select distinct on (x.origin) new.canonical_place_id,x.origin,x.status,x.source,x.checked_on,x.expires_on from own_data_private.halal_sources x
      where x.place_id<>new.canonical_place_id and own_data_private.hours_place(x.place_id)=new.canonical_place_id order by x.origin,x.checked_on desc
    on conflict (place_id,origin) do nothing;
  perform own_data_private.halal_recount(new.canonical_place_id);
  return new;
end;
$$;
-- The name keeps it after the trigger that retires the copy.
create trigger own_data_retire_source_vouches_halal after insert or update on public.own_data_publication_heads
  for each row execute function own_data_private.halal_on_publish();

-- The lists said "unknown" for every open-data shop; now they send what is known.
-- Only the named words change, and the change stops if a function is not as expected.
do $do$
declare r record; v_text text; v_n integer;
begin
  for r in select * from (values
    ('own_data_detail_v2',$a$'unknown'$a$,'s.halal',1),
    ('own_data_area_v2',$a$'unknown'$a$,'s.halal',2),
    ('own_data_nearby_v1',$a$'unknown'$a$,'s.halal',1),
    ('own_data_meal_v1',$a$'unknown'$a$,'s.halal',1),
    ('own_data_taste_v1',$a$'unknown'$a$,'s.halal',1),
    ('own_data_map_v1',$a$'halal_status','unknown'$a$,$b$'halal_status',s.halal,'halal',(select jsonb_build_object('status',h.status,'origin',h.origin,'answers',h.answers)
          from public.own_data_halal_now h where h.place_id=s.source_place_id)$b$,1),
    -- The filter "Halal": a certificate, a claim or a Muslim owner. The card says which.
    ('own_data_area_v2','and not p_verified_halal',$b$and (not p_verified_halal or exists (select 1 from public.own_data_halal_now h
          where h.place_id=s.source_place_id and h.status in ('certified','claimed','muslim_owned')))$b$,2),
    ('own_data_map_v1','and not p_verified_halal',$b$and (not p_verified_halal or exists (select 1 from public.own_data_halal_now h
          where h.place_id=s.source_place_id and h.status in ('certified','claimed','muslim_owned')))$b$,1),
    -- The spin learns of a claim, or of a listed certificate, through a tag; its columns stay the same.
    ('own_data_taste_v1','d.review_state,c.tags,',$b$d.review_state,c.tags||coalesce((select case when h.origin='jakim' then '{halal_claimed,halal_jakim}'::text[]
          else '{halal_claimed}'::text[] end from public.own_data_halal_now h where h.place_id=c.id and h.status in ('certified','claimed')),'{}'),$b$,1),
    -- A newer release without an address keeps the one worked out from the map.
    ('own_data_source_load_v1','address=excluded.address,',$b$address=coalesce(excluded.address,case when s.address_from is not null then s.address end),
        address_from=case when excluded.address is null then s.address_from end,$b$,1),
    -- Deleting an account also takes these answers.
    ('own_data_mine_v1',$a$v_owner := encode(sha256(convert_to('own-data-hours:'||p_uid,'UTF8')),'hex');$a$,
      $b$v_owner := encode(sha256(convert_to('own-data-halal:'||p_uid,'UTF8')),'hex');
    for v_place in select v.place_id from own_data_private.halal_votes v where v.voter=v_owner order by v.place_id loop
      perform pg_advisory_xact_lock(hashtextextended('own-data-halal-place:'||v_place,0));
      delete from own_data_private.halal_votes where voter=v_owner and place_id=v_place;
      perform own_data_private.halal_recount(v_place);
    end loop;
    v_owner := encode(sha256(convert_to('own-data-hours:'||p_uid,'UTF8')),'hex');$b$,1)
  ) as t(name,old,new,times) loop
    select pg_get_functiondef(p.oid) into strict v_text from pg_proc p where p.pronamespace='public'::regnamespace and p.proname=r.name;
    v_n := (length(v_text)-length(replace(v_text,r.old,'')))/length(r.old);
    if v_n<>r.times then raise exception '% has % times: %',r.name,v_n,r.old; end if;
    execute replace(v_text,r.old,r.new);
  end loop;
end $do$;

revoke all on function own_data_private.halal_today(),own_data_private.halal_recount(text),own_data_private.halal_on_publish(),public.own_data_halal_v1(text[]),
  public.own_data_halal_load_v1(uuid,text,jsonb),public.own_data_address_load_v1(uuid,jsonb),public.own_data_facts_v1(text,text,text,jsonb) from public,anon,authenticated;
grant execute on function own_data_private.halal_today(),own_data_private.halal_recount(text),own_data_private.halal_on_publish(),
  public.own_data_halal_load_v1(uuid,text,jsonb),public.own_data_address_load_v1(uuid,jsonb),public.own_data_facts_v1(text,text,text,jsonb) to service_role;
grant execute on function public.own_data_halal_v1(text[]) to anon,authenticated,service_role;

notify pgrst,'reload schema';
commit;
