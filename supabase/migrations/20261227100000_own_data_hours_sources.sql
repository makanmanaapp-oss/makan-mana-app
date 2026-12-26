-- Opening hours a chain publishes on its own website (own-data/sources/ambil_waktu.py).
-- They fill the days people have not agreed on yet. Two people who give the same
-- answer still win over the website, and an admin answer wins over both.
begin;

create table own_data_private.hours_sources (
  place_id text primary key check (length(place_id) between 1 and 256),
  hours jsonb not null check (own_data_private.hours_valid(hours) and not own_data_private.hours_empty(hours)),
  source text not null check (source ~ '^[a-z0-9.-]{4,80}$'), -- The website, e.g. kfc.com.my
  updated_at timestamptz not null default clock_timestamp()
);
alter table own_data_private.hours_sources enable row level security;
revoke all on own_data_private.hours_sources from public,anon,authenticated;
grant select,insert,update,delete on own_data_private.hours_sources to service_role;

alter table public.own_data_hours drop constraint own_data_hours_origin_check;
alter table public.own_data_hours add constraint own_data_hours_origin_check check (origin in ('community','website','makanmana'));

create or replace function own_data_private.hours_recount(p_place_id text) returns void
language plpgsql security invoker set search_path = '' as $$
declare v_answers integer; v_votes jsonb; v_site jsonb; v_hours jsonb; v_origin text;
begin
  select count(*) into v_answers from own_data_private.hours_votes where place_id=p_place_id;
  select w.hours into v_site from own_data_private.hours_sources w where w.place_id=p_place_id;
  select jsonb_agg(coalesce((
      select v.hours->d.i from own_data_private.hours_votes v
        where v.place_id=p_place_id and jsonb_typeof(v.hours->d.i)<>'null'
        group by v.hours->d.i having count(*)>=2 order by count(*) desc,max(v.updated_at) desc limit 1
    ),'null'::jsonb) order by d.i) into v_votes from generate_series(0,6) d(i);
  if v_answers=0 and v_site is null then
    delete from public.own_data_hours where place_id=p_place_id and origin<>'makanmana';
    update public.own_data_hours set answers=0 where place_id=p_place_id;
    return;
  end if;
  v_origin := case when v_site is null or not own_data_private.hours_empty(v_votes) then 'community' else 'website' end;
  select jsonb_agg(case when jsonb_typeof(v_votes->d.i)<>'null' then v_votes->d.i else coalesce(v_site->d.i,'null'::jsonb) end order by d.i)
    into v_hours from generate_series(0,6) d(i);
  insert into public.own_data_hours as h (place_id,hours,origin,answers) values(p_place_id,v_hours,v_origin,v_answers)
    on conflict (place_id) do update set answers=excluded.answers,
      hours=case when h.origin<>'makanmana' then excluded.hours else h.hours end,
      origin=case when h.origin<>'makanmana' then excluded.origin else h.origin end,
      updated_at=case when h.origin<>'makanmana' then excluded.updated_at else h.updated_at end;
end;
$$;

-- Where hours for an open-data shop belong: the reviewed shop that replaced it,
-- or itself. Null when the shop is gone.
create function own_data_private.hours_place(p_place_id text) returns text
language sql stable security invoker set search_path = '' as $$
  select case when s.status='superseded' then (
      select h.canonical_place_id from public.own_data_publication_heads h
        join public.own_data_publications p on p.publication_id=h.publication_id
        where h.active and (h.registry_id=s.registry_id
          or (own_data_private.import_name_key(p.display_name)=own_data_private.import_name_key(s.display_name)
            and own_data_private.import_metres(p.latitude,p.longitude,s.latitude,s.longitude)<200))
        order by (h.registry_id=s.registry_id) desc nulls last,own_data_private.import_metres(p.latitude,p.longitude,s.latitude,s.longitude) limit 1)
    when s.status<>'rejected' then s.source_place_id end
    from public.own_data_source_places s where s.source_place_id=p_place_id;
$$;

-- Loads the file made by ambil_waktu.py: [{"id":"src-...","hours":[...],"source":"kfc.com.my"},...].
-- For every website in the file, shops it no longer lists lose those hours.
create function public.own_data_hours_load_v1(p_rows jsonb) returns jsonb
language plpgsql security invoker set search_path = '' as $$
declare v_places text[]; v_gone text[]; v_total integer; v_place text;
begin
  if jsonb_typeof(p_rows) is distinct from 'array' or jsonb_array_length(p_rows) not between 1 and 20000
    or exists (select 1 from jsonb_array_elements(p_rows) r where jsonb_typeof(r.value->'id') is distinct from 'string'
      or jsonb_typeof(r.value->'source') is distinct from 'string' or own_data_private.hours_valid(r.value->'hours') is not true
      or own_data_private.hours_empty(r.value->'hours')) then raise exception 'own_data_hours_invalid'; end if;
  v_total := jsonb_array_length(p_rows);
  perform pg_advisory_xact_lock(hashtextextended('own-data-hours-load',0));
  with rows as (
    select distinct on (x.place_id) x.place_id,x.hours,x.source
      from (select own_data_private.hours_place(r.value->>'id') as place_id,r.value->'hours' as hours,r.value->>'source' as source,r.n
        from jsonb_array_elements(p_rows) with ordinality r(value,n)) x
      where x.place_id is not null order by x.place_id,x.n
  ), saved as (
    insert into own_data_private.hours_sources(place_id,hours,source) select place_id,hours,source from rows
      on conflict (place_id) do update set hours=excluded.hours,source=excluded.source,updated_at=excluded.updated_at
      returning place_id
  ) select coalesce(array_agg(place_id order by place_id),'{}') into v_places from saved;
  with gone as (
    delete from own_data_private.hours_sources w where w.source in (select r.value->>'source' from jsonb_array_elements(p_rows) r)
      and w.place_id<>all(v_places) returning w.place_id
  ) select coalesce(array_agg(place_id order by place_id),'{}') into v_gone from gone;
  foreach v_place in array v_places||v_gone loop
    perform pg_advisory_xact_lock(hashtextextended('own-data-hours-place:'||v_place,0));
    perform own_data_private.hours_recount(v_place);
  end loop;
  return jsonb_build_object('rows',v_total,'loaded',cardinality(v_places),'removed',cardinality(v_gone));
end;
$$;

-- "Pending" now also means: someone disagrees with the website.
create or replace function public.own_data_hours_review_v1(p_pending_only boolean default true,p_limit integer default 50,p_offset integer default 0)
returns table(place_id text,display_name text,area text,address text,hours jsonb,origin text,answers integer,votes jsonb,total bigint)
language sql stable security invoker set search_path = '' as $$
  with v as (
    select x.place_id,jsonb_agg(jsonb_build_object('hours',x.hours,'people',x.n) order by x.n desc,x.last desc) as votes,max(x.last) as last
      from (select w.place_id,w.hours,count(*) as n,max(w.updated_at) as last from own_data_private.hours_votes w group by w.place_id,w.hours) x
      group by x.place_id
  )
  select h.place_id,coalesce(p.display_name,s.display_name),s.area,coalesce(p.address,s.address),h.hours,h.origin,h.answers,v.votes,count(*) over ()
    from v join public.own_data_hours h on h.place_id=v.place_id
    left join public.own_data_source_places s on s.source_place_id=h.place_id
    left join public.own_data_publication_heads ph on ph.canonical_place_id=h.place_id and ph.active
    left join public.own_data_publications p on p.publication_id=ph.publication_id
    where not coalesce(p_pending_only,true) or (h.origin<>'makanmana' and exists (
      select 1 from generate_series(0,6) d(i) join own_data_private.hours_votes w on w.place_id=h.place_id
        where jsonb_typeof(w.hours->d.i)<>'null'
          and (jsonb_typeof(h.hours->d.i)='null' or h.origin='website' and w.hours->d.i<>h.hours->d.i)))
    order by h.answers desc,v.last desc,h.place_id
    limit least(greatest(coalesce(p_limit,50),1),100) offset greatest(coalesce(p_offset,0),0);
$$;

-- As before, plus the website hours.
create or replace function own_data_private.hours_on_publish() returns trigger
language plpgsql security invoker set search_path = '' as $$
declare v_hours jsonb;
begin
  if not new.active then return new; end if;
  insert into own_data_private.hours_votes(place_id,voter,hours,updated_at)
    select distinct on (v.voter) new.canonical_place_id,v.voter,v.hours,v.updated_at
      from own_data_private.hours_votes v
      join public.own_data_source_places s on s.source_place_id=v.place_id and s.status='superseded'
      join public.own_data_publications p on p.publication_id=new.publication_id
      where s.registry_id=new.registry_id
        or (own_data_private.import_name_key(s.display_name)=own_data_private.import_name_key(p.display_name)
          and own_data_private.import_metres(p.latitude,p.longitude,s.latitude,s.longitude)<200)
      order by v.voter,v.updated_at desc
    on conflict (place_id,voter) do nothing;
  insert into own_data_private.hours_sources(place_id,hours,source,updated_at)
    select new.canonical_place_id,w.hours,w.source,w.updated_at from own_data_private.hours_sources w
      where own_data_private.hours_place(w.place_id)=new.canonical_place_id and w.place_id<>new.canonical_place_id
      order by w.updated_at desc limit 1
    on conflict (place_id) do update set hours=excluded.hours,source=excluded.source,updated_at=excluded.updated_at;
  perform own_data_private.hours_recount(new.canonical_place_id);
  select own_data_private.hours_from_registry(r.opening_hours) into v_hours from public.place_registry_master r where r.id=new.registry_id;
  if v_hours is not null then
    insert into public.own_data_hours(place_id,hours,origin) values(new.canonical_place_id,v_hours,'makanmana')
      on conflict (place_id) do update set hours=excluded.hours,origin=excluded.origin,updated_at=excluded.updated_at;
  end if;
  return new;
end;
$$;

revoke all on function own_data_private.hours_place(text),public.own_data_hours_load_v1(jsonb) from public,anon,authenticated;
grant execute on function own_data_private.hours_place(text),public.own_data_hours_load_v1(jsonb) to service_role;

commit;
