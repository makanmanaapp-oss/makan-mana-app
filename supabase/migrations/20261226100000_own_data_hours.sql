-- Opening hours filled in by people who use the app. No outside provider.
--
-- hours is an array of seven days, Monday first. A day is
--   null                     not known
--   []                       closed
--   [[600,1320]]             open 10:00 to 22:00, in minutes from midnight (Malaysia time)
--   [[1080,1560]]            18:00 to 02:00 the next day
--   [[0,1440]]               24 hours
--
-- One person has one vote per shop. A day becomes public only when two people
-- gave exactly the same answer, or when an admin (or a published registry
-- record) set it. Votes themselves are never public.
begin;

create function own_data_private.hours_valid(p jsonb) returns boolean
language plpgsql immutable security invoker set search_path = '' as $$
declare d jsonb; s jsonb; v_open integer; v_close integer; v_last integer;
begin
  if p is null or jsonb_typeof(p)<>'array' or jsonb_array_length(p)<>7 then return false; end if;
  for d in select value from jsonb_array_elements(p) loop
    if jsonb_typeof(d)='null' then continue; end if;
    if jsonb_typeof(d)<>'array' or jsonb_array_length(d)>2 then return false; end if;
    v_last := 0;
    for s in select value from jsonb_array_elements(d) loop
      if jsonb_typeof(s)<>'array' or jsonb_array_length(s)<>2
        or (s->>0) !~ '^[0-9]{1,4}$' or (s->>1) !~ '^[0-9]{1,4}$' then return false; end if;
      v_open := (s->>0)::integer; v_close := (s->>1)::integer;
      if v_open<v_last or v_open>1439 or v_close<=v_open or v_close-v_open>1440 then return false; end if;
      v_last := v_close;
    end loop;
  end loop;
  return true;
end;
$$;

create function own_data_private.hours_empty(p jsonb) returns boolean
language sql immutable security invoker set search_path = '' as $$
  select not exists (select 1 from jsonb_array_elements(p) d where jsonb_typeof(d.value)<>'null');
$$;

create table own_data_private.hours_votes (
  place_id text not null check (length(place_id) between 1 and 256),
  -- A hash of the account ID, so this table does not say who answered.
  voter text not null check (voter ~ '^[0-9a-f]{64}$'),
  hours jsonb not null check (own_data_private.hours_valid(hours) and not own_data_private.hours_empty(hours)),
  updated_at timestamptz not null default clock_timestamp(),
  primary key (place_id,voter)
);
create index hours_votes_voter_idx on own_data_private.hours_votes(voter,updated_at);

create table public.own_data_hours (
  place_id text primary key check (length(place_id) between 1 and 256),
  hours jsonb not null check (own_data_private.hours_valid(hours)),
  origin text not null check (origin in ('community','makanmana')),
  answers integer not null default 0 check (answers>=0),
  updated_at timestamptz not null default clock_timestamp()
);

alter table own_data_private.hours_votes enable row level security;
alter table public.own_data_hours enable row level security;
revoke all on own_data_private.hours_votes,public.own_data_hours from public,anon,authenticated;
grant select on public.own_data_hours to anon,authenticated;
grant select,insert,update,delete on own_data_private.hours_votes,public.own_data_hours to service_role;
create policy public_hours on public.own_data_hours for select to anon,authenticated using (true);

-- Rebuild the public row of one shop from its votes. An admin answer stays.
create function own_data_private.hours_recount(p_place_id text) returns void
language plpgsql security invoker set search_path = '' as $$
declare v_answers integer; v_hours jsonb;
begin
  select count(*) into v_answers from own_data_private.hours_votes where place_id=p_place_id;
  select jsonb_agg(coalesce((
      select v.hours->d.i from own_data_private.hours_votes v
        where v.place_id=p_place_id and jsonb_typeof(v.hours->d.i)<>'null'
        group by v.hours->d.i having count(*)>=2 order by count(*) desc,max(v.updated_at) desc limit 1
    ),'null'::jsonb) order by d.i) into v_hours from generate_series(0,6) d(i);
  if v_answers=0 then
    delete from public.own_data_hours where place_id=p_place_id and origin='community';
    update public.own_data_hours set answers=0 where place_id=p_place_id;
  else
    insert into public.own_data_hours as h (place_id,hours,origin,answers) values(p_place_id,v_hours,'community',v_answers)
      on conflict (place_id) do update set answers=excluded.answers,
        hours=case when h.origin='community' then excluded.hours else h.hours end,
        updated_at=case when h.origin='community' then excluded.updated_at else h.updated_at end;
  end if;
end;
$$;

-- What the app reads. Up to 100 shops a call.
create function public.own_data_hours_v1(p_place_ids text[])
returns table(place_id text,hours jsonb,origin text,answers integer,updated_at timestamptz)
language sql stable security invoker set search_path = '' as $$
  select h.place_id,h.hours,h.origin,h.answers,h.updated_at from public.own_data_hours h
    where h.place_id=any(p_place_ids[1:100]);
$$;

-- Called only by the Edge Function "waktu-kedai", after it has checked the sign-in.
create function public.own_data_hours_submit_v1(p_uid text,p_place_id text,p_hours jsonb) returns jsonb
language plpgsql security invoker set search_path = '' as $$
declare v_voter text;
begin
  if p_uid is null or length(p_uid) not between 1 and 128 or p_place_id is null
    or own_data_private.hours_valid(p_hours) is not true then raise exception 'own_data_hours_invalid'; end if;
  if own_data_private.hours_empty(p_hours) then raise exception 'own_data_hours_invalid'; end if;
  if exists (select 1 from public.users_mirror u where u.firebase_uid=p_uid and lower(u.account_status) in ('suspended','deleted')) then
    raise exception 'own_data_hours_blocked'; end if;
  if not exists (select 1 from public.own_data_source_places s where s.source_place_id=p_place_id and s.status='visible')
    and not exists (select 1 from public.own_data_publication_heads h where h.canonical_place_id=p_place_id and h.active) then
    raise exception 'own_data_hours_unavailable'; end if;
  v_voter := encode(sha256(convert_to('own-data-hours:'||p_uid,'UTF8')),'hex');
  -- One vote at a time per person (the daily limit) and per shop (the count).
  perform pg_advisory_xact_lock(hashtextextended(v_voter,0));
  perform pg_advisory_xact_lock(hashtextextended('own-data-hours-place:'||p_place_id,0));
  if (select count(*) from own_data_private.hours_votes v where v.voter=v_voter and v.place_id<>p_place_id
      and v.updated_at>clock_timestamp()-interval '1 day')>=30 then raise exception 'own_data_hours_limit'; end if;
  insert into own_data_private.hours_votes(place_id,voter,hours) values(p_place_id,v_voter,p_hours)
    on conflict (place_id,voter) do update set hours=excluded.hours,updated_at=excluded.updated_at;
  perform own_data_private.hours_recount(p_place_id);
  return (select to_jsonb(r) from public.own_data_hours_v1(array[p_place_id]) r);
end;
$$;

-- Admin: shops with answers. "Pending" means a day people answered is not public yet.
create function public.own_data_hours_review_v1(p_pending_only boolean default true,p_limit integer default 50,p_offset integer default 0)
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
    where not coalesce(p_pending_only,true) or (h.origin='community' and exists (
      select 1 from generate_series(0,6) d(i) where jsonb_typeof(h.hours->d.i)='null'
        and exists (select 1 from own_data_private.hours_votes w where w.place_id=h.place_id and jsonb_typeof(w.hours->d.i)<>'null')))
    order by h.answers desc,v.last desc,h.place_id
    limit least(greatest(coalesce(p_limit,50),1),100) offset greatest(coalesce(p_offset,0),0);
$$;

-- Admin: set the hours, hide them (seven nulls), or hand them back to the votes (null).
create function public.own_data_hours_set_v1(p_admin_id uuid,p_place_id text,p_hours jsonb) returns jsonb
language plpgsql security invoker set search_path = '' as $$
declare v_before jsonb;
begin
  perform public.merchant_assert_active_admin(p_admin_id);
  if p_hours is not null and own_data_private.hours_valid(p_hours) is not true then raise exception 'own_data_hours_invalid'; end if;
  if not exists (select 1 from public.own_data_source_places s where s.source_place_id=p_place_id)
    and not exists (select 1 from public.own_data_publication_heads h where h.canonical_place_id=p_place_id) then
    raise exception 'own_data_hours_unavailable'; end if;
  perform pg_advisory_xact_lock(hashtextextended('own-data-hours-place:'||p_place_id,0));
  select to_jsonb(h) into v_before from public.own_data_hours h where h.place_id=p_place_id;
  if p_hours is null then
    delete from public.own_data_hours where place_id=p_place_id;
    perform own_data_private.hours_recount(p_place_id);
  else
    insert into public.own_data_hours(place_id,hours,origin,answers)
      values(p_place_id,p_hours,'makanmana',(select count(*) from own_data_private.hours_votes v where v.place_id=p_place_id))
      on conflict (place_id) do update set hours=excluded.hours,origin=excluded.origin,updated_at=excluded.updated_at;
  end if;
  insert into public.audit_logs(actor_admin_id,action,resource_type,resource_id,before_snapshot,after_snapshot,reason)
    values(p_admin_id,'own_data_hours.set','own_data_hours',p_place_id,v_before,
      (select to_jsonb(h) from public.own_data_hours h where h.place_id=p_place_id),'Own data opening hours');
  return (select to_jsonb(r) from public.own_data_hours_v1(array[p_place_id]) r);
end;
$$;

-- Registry format {"monday":{"closed":false,"all_day":false,"sessions":[{"open":"09:00","close":"14:00"}]},...}.
create function own_data_private.hours_from_registry(p jsonb) returns jsonb
language plpgsql immutable security invoker set search_path = '' as $$
declare v jsonb;
begin
  select jsonb_agg(case
      when d.day is null or jsonb_typeof(d.day)<>'object' then 'null'::jsonb
      when d.day->'closed'='true'::jsonb then '[]'::jsonb
      when d.day->'all_day'='true'::jsonb then '[[0,1440]]'::jsonb
      else coalesce((
        select jsonb_agg(jsonb_build_array(t.o,case when t.c<=t.o then t.c+1440 else t.c end) order by t.o)
          from (select extract(epoch from (s->>'open')::time)::integer/60 as o,extract(epoch from (s->>'close')::time)::integer/60 as c
            from jsonb_array_elements(coalesce(d.day->'sessions','[]'::jsonb)) s) t),'null'::jsonb) end order by d.i)
    into v from (select n.i,p->n.name as day from unnest(array['monday','tuesday','wednesday','thursday','friday','saturday','sunday'])
      with ordinality n(name,i)) d;
  return case when own_data_private.hours_valid(v) and not own_data_private.hours_empty(v) then v end;
exception when others then return null; -- Odd registry hours are simply not shown.
end;
$$;

-- Publishing a reviewed shop brings its registry hours along, and the answers
-- people gave while it was still an open-data shop. The name makes it run
-- after own_data_retire_source.
create function own_data_private.hours_on_publish() returns trigger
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
  perform own_data_private.hours_recount(new.canonical_place_id);
  select own_data_private.hours_from_registry(r.opening_hours) into v_hours from public.place_registry_master r where r.id=new.registry_id;
  if v_hours is not null then
    insert into public.own_data_hours(place_id,hours,origin) values(new.canonical_place_id,v_hours,'makanmana')
      on conflict (place_id) do update set hours=excluded.hours,origin=excluded.origin,updated_at=excluded.updated_at;
  end if;
  return new;
end;
$$;
create trigger own_data_retire_source_hours after insert or update on public.own_data_publication_heads
  for each row execute function own_data_private.hours_on_publish();

revoke all on function own_data_private.hours_valid(jsonb),own_data_private.hours_empty(jsonb),own_data_private.hours_recount(text),
  own_data_private.hours_from_registry(jsonb),own_data_private.hours_on_publish(),
  public.own_data_hours_v1(text[]),public.own_data_hours_submit_v1(text,text,jsonb),
  public.own_data_hours_review_v1(boolean,integer,integer),public.own_data_hours_set_v1(uuid,text,jsonb) from public,anon,authenticated;
grant execute on function own_data_private.hours_valid(jsonb),own_data_private.hours_empty(jsonb),own_data_private.hours_recount(text),
  own_data_private.hours_from_registry(jsonb),own_data_private.hours_on_publish(),
  public.own_data_hours_submit_v1(text,text,jsonb),public.own_data_hours_review_v1(boolean,integer,integer),
  public.own_data_hours_set_v1(uuid,text,jsonb) to service_role;
grant execute on function public.own_data_hours_v1(text[]) to anon,authenticated,service_role;

commit;
