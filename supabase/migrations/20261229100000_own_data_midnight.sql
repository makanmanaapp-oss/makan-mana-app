-- Shops open past midnight, and the state each source shop is in.
--
-- night says why a shop without known hours may be open late. It is a guess and
-- the app must say so:
--   name  its own name says it ("24 Jam", "Burger Larut Malam")
--   type  its kind usually opens at night (burger stall, mamak, tom yam)
-- Known opening hours always win, also when they say the shop closes early.
begin;

alter table public.own_data_source_places
  add column state text not null default 'Selangor' check (state in ('Johor','Kedah','Kelantan','Melaka','Negeri Sembilan','Pahang','Perak',
    'Perlis','Pulau Pinang','Sabah','Sarawak','Selangor','Terengganu','Kuala Lumpur','Labuan','Putrajaya')),
  add column night text not null default '' check (night in ('','name','type'));

-- As before, plus state and night. A file without them loads as it always did.
create or replace function public.own_data_source_load_v1(p_admin_id uuid,p_release text,p_rows jsonb) returns jsonb
language plpgsql security invoker set search_path = '' as $$
declare v_new integer; v_total integer;
begin
  perform public.merchant_assert_active_admin(p_admin_id);
  if p_rows is null or jsonb_typeof(p_rows)<>'array' then raise exception 'own_data_source_invalid'; end if;
  if jsonb_array_length(p_rows) not between 1 and 1000 then raise exception 'own_data_source_invalid'; end if;
  with r as (
    select distinct on (x.id) x.* from jsonb_to_recordset(p_rows) as x(id text,name text,address text,area text,state text,postcode text,
      lat double precision,lng double precision,category text,terms text,confidence real,dataset text,license text,night text)
      order by x.id
  ), w as (
    insert into public.own_data_source_places as s (source_place_id,display_name,address,area,state,postcode,latitude,longitude,
        primary_category,search_terms,confidence,dataset,license,release,night,status)
      select 'src-'||r.id,r.name,nullif(btrim(r.address),''),r.area,coalesce(r.state,'Selangor'),nullif(r.postcode,''),r.lat,r.lng,
        r.category,coalesce(r.terms,''),r.confidence,r.dataset,r.license,p_release,coalesce(r.night,''),
        case when own_data_private.source_is_covered(r.name,r.lat,r.lng) then 'superseded' else 'hidden' end
      from r
      on conflict (source_place_id) do update set display_name=excluded.display_name,address=excluded.address,area=excluded.area,
        state=excluded.state,postcode=excluded.postcode,latitude=excluded.latitude,longitude=excluded.longitude,
        primary_category=excluded.primary_category,search_terms=excluded.search_terms,confidence=excluded.confidence,
        dataset=excluded.dataset,license=excluded.license,release=excluded.release,night=excluded.night,loaded_at=clock_timestamp()
      returning (xmax=0) as fresh
  ) select count(*) filter (where fresh),count(*) into v_new,v_total from w;
  perform own_data_private.source_audit(p_admin_id,'loaded',p_release,jsonb_build_object('rows',v_total,'new',v_new));
  return jsonb_build_object('rows',v_total,'new',v_new);
end;
$$;

-- As before, except that the draft is in the shop's own state.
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
        else 'Data terbuka Overture Maps '||s.release||' ('||s.dataset||', '||s.license||')' end)
  )),'Draft from open data source')->>'id')::uuid;
  update public.own_data_source_places set registry_id=v_id where source_place_id=s.source_place_id;
  return v_id;
end;
$$;

-- Do these hours go past midnight on that day (0 = Monday)? Null when the day is not known.
create function public.own_data_open_late_v1(p_hours jsonb,p_day integer) returns boolean
language sql immutable security invoker set search_path = '' as $$
  select case when jsonb_typeof(p_hours->p_day)='array' then exists (select 1 from jsonb_array_elements(p_hours->p_day) s
    where (s.value->>1)::integer>1440 or ((s.value->>0)::integer=0 and (s.value->>1)::integer=1440)) end;
$$;

-- The day a night belongs to: until 6 in the morning it is still last night, Malaysia time.
create function public.own_data_night_day_v1() returns integer
language sql stable security invoker set search_path = '' as $$
  select extract(isodow from now() at time zone 'Asia/Kuala_Lumpur'-interval '6 hours')::integer-1;
$$;

-- Night shops around a point, nearest first. night_evidence is 'hours' (known to be
-- open past midnight tonight), 'name' or 'type'; p_confirmed keeps only the first.
create function public.own_data_night_v1(p_lat double precision,p_lng double precision,p_radius_m double precision default 10000,
  p_limit integer default 50,p_offset integer default 0,p_confirmed boolean default false,p_day integer default null)
returns table(publication_id uuid,canonical_place_id text,display_name text,branch_name text,address text,latitude double precision,
  longitude double precision,primary_category text,price_range text,halal_status text,business_status text,published_at timestamptz,
  review_state text,night_evidence text,hours jsonb,distance_m double precision,total bigint)
language plpgsql stable security invoker set search_path = '' as $$
declare v_day integer := coalesce(p_day,public.own_data_night_day_v1()); v_dlat double precision; v_dlng double precision; v_box box;
begin
  if p_lat is null or p_lng is null or p_radius_m is null or not(p_lat between -89 and 89 and p_lng between -180 and 180)
    or not(p_radius_m between 100 and 50000) then raise exception 'own_data_invalid_viewport'; end if;
  if p_limit is null or p_limit not between 1 and 100 or p_offset is null or p_offset not between 0 and 5000 or p_confirmed is null
    or v_day not between 0 and 6 then raise exception 'own_data_invalid_filter'; end if;
  v_dlat := p_radius_m/110000; v_dlng := v_dlat/cos(radians(p_lat));
  v_box := box(point(p_lng-v_dlng,p_lat-v_dlat),point(p_lng+v_dlng,p_lat+v_dlat));
  return query
  with known as materialized (
    select h.place_id,h.hours,public.own_data_open_late_v1(h.hours,v_day) as late from public.own_data_hours h
  ), found as (
    select p.publication_id,p.canonical_place_id,p.display_name,p.branch_name,p.address,p.latitude,p.longitude,p.primary_category,
        p.price_range,p.halal_status,p.business_status,p.published_at,'reviewed'::text as review_state,k.hours,
        case when k.late then 'hours' when k.late is null then (select s.night from public.own_data_source_places s
          where s.registry_id=h.registry_id) end as evidence
      from public.own_data_publications p
      join public.own_data_publication_heads h on h.publication_id=p.publication_id and h.active
      left join known k on k.place_id=p.canonical_place_id
      where point(p.longitude,p.latitude) <@ v_box and p.business_status='active'
    union all
    select s.publication_id,s.source_place_id,s.display_name,null,s.address,s.latitude,s.longitude,s.primary_category,
        null,'unknown','active',s.loaded_at,'source',k.hours,case when k.late then 'hours' when k.late is null then s.night end
      from public.own_data_source_places s left join known k on k.place_id=s.source_place_id
      where s.status='visible' and point(s.longitude,s.latitude) <@ v_box
  ), near as (
    select f.*,12742000*asin(sqrt(least(1,power(sin(radians(f.latitude-p_lat)/2),2)
        +cos(radians(p_lat))*cos(radians(f.latitude))*power(sin(radians(f.longitude-p_lng)/2),2)))) as metres
      from found f where case when p_confirmed then f.evidence='hours' else f.evidence<>'' end
  )
  select n.publication_id,n.canonical_place_id,n.display_name,n.branch_name,n.address,n.latitude,n.longitude,n.primary_category,
      n.price_range,n.halal_status,n.business_status,n.published_at,n.review_state,n.evidence,n.hours,n.metres,count(*) over ()
    from near n where n.metres<=p_radius_m
    order by n.metres,n.canonical_place_id collate "C" limit p_limit offset p_offset;
end;
$$;

-- The map read with one more filter. Same name and same columns, so apps already
-- installed, which do not send p_night, keep getting exactly what they got.
drop function public.own_data_area_v2(double precision,double precision,double precision,double precision,text,integer,text,text,boolean);
create function public.own_data_area_v2(p_south double precision,p_north double precision,p_west double precision,p_east double precision,
  p_after text default '',p_limit integer default 50,p_term text default '',p_price_range text default null,p_verified_halal boolean default false,
  p_night boolean default false,p_day integer default null)
returns table(publication_id uuid,canonical_place_id text,display_name text,branch_name text,address text,latitude double precision,
  longitude double precision,primary_category text,price_range text,halal_status text,business_status text,published_at timestamptz,
  review_state text)
language plpgsql stable security invoker set search_path = '' as $$
declare words text[]; v_day integer := coalesce(p_day,public.own_data_night_day_v1());
begin
  if p_south is null or p_north is null or p_west is null or p_east is null or p_limit is null or p_after is null
    or not(p_south>=-90 and p_north<=90 and p_west>=-180 and p_east<=180
      and p_north>p_south and p_east>p_west and p_north-p_south<=1 and p_east-p_west<=1)
    or p_limit not between 1 and 100 or length(p_after)>256 then raise exception 'own_data_invalid_viewport'; end if;
  if p_term is null or length(p_term)>80 or p_verified_halal is null or p_night is null or v_day not between 0 and 6
    or (p_price_range is not null and p_price_range not in ('budget','mid','premium','luxury')) then
    raise exception 'own_data_invalid_filter'; end if;
  words := regexp_split_to_array(lower(btrim(p_term)),'\s+');
  if p_night then
    return query
    with known as materialized (
      select h.place_id,public.own_data_open_late_v1(h.hours,v_day) as late from public.own_data_hours h
    )
    select u.* from (
      select p.publication_id,p.canonical_place_id,p.display_name,p.branch_name,p.address,p.latitude,p.longitude,p.primary_category,
          p.price_range,p.halal_status,p.business_status,p.published_at,'reviewed'::text
        from public.own_data_publications p
        join public.own_data_publication_heads h on h.publication_id=p.publication_id and h.active
        left join known k on k.place_id=p.canonical_place_id
        where point(p.longitude,p.latitude) <@ box(point(p_west,p_south),point(p_east,p_north))
          and p.canonical_place_id collate "C">p_after collate "C" and p.business_status='active'
          and (p_price_range is null or p.price_range=p_price_range) and (not p_verified_halal or p.halal_status='verified_halal')
          and coalesce(k.late,(select s.night<>'' from public.own_data_source_places s where s.registry_id=h.registry_id),false)
          and not exists (select 1 from unnest(words) w where strpos(
            lower(concat_ws(' ',p.display_name,p.branch_name,p.primary_category,p.address)),w)=0)
      union all
      select s.publication_id,s.source_place_id,s.display_name,null,s.address,s.latitude,s.longitude,s.primary_category,
          null,'unknown','active',s.loaded_at,'source'
        from public.own_data_source_places s left join known k on k.place_id=s.source_place_id
        where s.status='visible' and p_price_range is null and not p_verified_halal
          and point(s.longitude,s.latitude) <@ box(point(p_west,p_south),point(p_east,p_north))
          and s.source_place_id collate "C">p_after collate "C" and coalesce(k.late,s.night<>'')
          and not exists (select 1 from unnest(words) w where strpos(
            lower(concat_ws(' ',s.display_name,s.primary_category,s.search_terms,s.address,s.area)),w)=0)
    ) u order by u.canonical_place_id collate "C" limit p_limit;
    return;
  end if;
  return query select u.* from (
    select r.publication_id,r.canonical_place_id,r.display_name,r.branch_name,r.address,r.latitude,r.longitude,r.primary_category,
        r.price_range,r.halal_status,r.business_status,r.published_at,'reviewed'::text
      from public.own_data_search_area_v1(p_south,p_north,p_west,p_east,p_after,p_limit,p_term,p_price_range,p_verified_halal) r
    union all
    -- Price and halal are unknown for a source, so those filters exclude it.
    (select s.publication_id,s.source_place_id,s.display_name,null::text,s.address,s.latitude,s.longitude,s.primary_category,
        null::text,'unknown'::text,'active'::text,s.loaded_at,'source'::text
      from public.own_data_source_places s
      where s.status='visible' and p_price_range is null and not p_verified_halal
        and point(s.longitude,s.latitude) <@ box(point(p_west,p_south),point(p_east,p_north))
        and s.source_place_id collate "C">p_after collate "C"
        and not exists (select 1 from unnest(words) w where strpos(
          lower(concat_ws(' ',s.display_name,s.primary_category,s.search_terms,s.address,s.area)),w)=0)
      order by s.source_place_id collate "C" limit p_limit)
  ) u order by u.canonical_place_id collate "C" limit p_limit;
end;
$$;

revoke all on function public.own_data_open_late_v1(jsonb,integer),public.own_data_night_day_v1(),
  public.own_data_night_v1(double precision,double precision,double precision,integer,integer,boolean,integer),
  public.own_data_area_v2(double precision,double precision,double precision,double precision,text,integer,text,text,boolean,boolean,integer)
  from public,anon,authenticated;
grant execute on function public.own_data_open_late_v1(jsonb,integer),public.own_data_night_day_v1(),
  public.own_data_night_v1(double precision,double precision,double precision,integer,integer,boolean,integer),
  public.own_data_area_v2(double precision,double precision,double precision,double precision,text,integer,text,text,boolean,boolean,integer)
  to anon,authenticated,service_role;

notify pgrst,'reload schema';
commit;
