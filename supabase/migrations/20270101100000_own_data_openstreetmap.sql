-- Shops and hours from OpenStreetMap (own-data/sources/ambil_rekod.py --osm).
--
-- OpenStreetMap is ODbL-1.0: credit "© OpenStreetMap contributors", and a list
-- that mixes its shops with other shops of the same area has to be offered under
-- the same licence. The owner accepted that on 2026-12-26. Every such row names
-- the exact object it came from, so all of them can be found, credited, handed
-- over or taken out again:
--   select * from public.own_data_source_places where license='ODbL-1.0';
begin;
set local lock_timeout='5s';

alter table public.own_data_source_places drop constraint own_data_source_places_license_check;
alter table public.own_data_source_places add constraint own_data_source_places_license_check check (
  license ~ '^(CDLA-Permissive-2\.0|Apache-2\.0|CC0-1\.0)( AND (CDLA-Permissive-2\.0|Apache-2\.0|CC0-1\.0))*$'
  or (license='Official-Site' and dataset ~ '^official:[a-z0-9-]+(\.[a-z0-9-]+)+$')
  or (license='Owner-List' and dataset ~ '^list:[a-z0-9-]+$')
  or (license='User-Submission' and dataset='pengguna')
  or (license='ODbL-1.0' and dataset ~ '^openstreetmap:(node|way|relation)/[1-9][0-9]*$'));

-- As before, except that a draft made from OpenStreetMap says so.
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
        when s.license='ODbL-1.0' then '© OpenStreetMap contributors '||s.release||' ('||substr(s.dataset,15)||', '||s.license||')'
        else 'Data terbuka Overture Maps '||s.release||' ('||s.dataset||', '||s.license||')' end)
  )),'Draft from open data source')->>'id')::uuid;
  update public.own_data_source_places set registry_id=v_id where source_place_id=s.source_place_id;
  return v_id;
end;
$$;

-- Hours from OpenStreetMap are not from the shop's own website, and must not say so.
alter table public.own_data_hours drop constraint own_data_hours_origin_check;
alter table public.own_data_hours add constraint own_data_hours_origin_check
  check (origin in ('community','website','openstreetmap','makanmana'));

create or replace function own_data_private.hours_recount(p_place_id text) returns void
language plpgsql security invoker set search_path = '' as $$
declare v_answers integer; v_votes jsonb; v_site jsonb; v_source text; v_hours jsonb; v_origin text;
begin
  select count(*) into v_answers from own_data_private.hours_votes where place_id=p_place_id;
  select w.hours,w.source into v_site,v_source from own_data_private.hours_sources w where w.place_id=p_place_id;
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
  v_origin := case when v_site is null or not own_data_private.hours_empty(v_votes) then 'community'
    when v_source='openstreetmap.org' then 'openstreetmap' else 'website' end;
  select jsonb_agg(case when jsonb_typeof(v_votes->d.i)<>'null' then v_votes->d.i else coalesce(v_site->d.i,'null'::jsonb) end order by d.i)
    into v_hours from generate_series(0,6) d(i);
  insert into public.own_data_hours as h (place_id,hours,origin,answers) values(p_place_id,v_hours,v_origin,v_answers)
    on conflict (place_id) do update set answers=excluded.answers,
      hours=case when h.origin<>'makanmana' then excluded.hours else h.hours end,
      origin=case when h.origin<>'makanmana' then excluded.origin else h.origin end,
      updated_at=case when h.origin<>'makanmana' then excluded.updated_at else h.updated_at end;
end;
$$;

-- "Pending" also means: someone disagrees with OpenStreetMap.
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
          and (jsonb_typeof(h.hours->d.i)='null' or h.origin in ('website','openstreetmap') and w.hours->d.i<>h.hours->d.i)))
    order by h.answers desc,v.last desc,h.place_id
    limit least(greatest(coalesce(p_limit,50),1),100) offset greatest(coalesce(p_offset,0),0);
$$;

notify pgrst,'reload schema';
commit;
