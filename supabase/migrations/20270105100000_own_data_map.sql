-- One answer for the Explore map: how many shops are in the area on screen, where they are, and the nearest ones.
--
-- own_data_area_v2 walks an area in ID order and stops at the caller's page limit. In a dense town the app therefore showed
-- 300 arbitrary shops out of 1,400 and counted only those. Here the total is exact, the list starts with the nearest shop,
-- and the area can be a street or the whole country. The filters mean the same as in own_data_area_v2.
begin;

-- An unfiltered count of a whole state reads only this index.
create index own_data_source_map_idx on public.own_data_source_places (latitude,longitude) include (source_place_id)
  where status='visible';

-- p_lat/p_lng: nearest first from here; without them, from the middle of the area.
-- marks: up to 400 shops each on its own point. More than that: one mark per grid cell with its number of shops, about 20
-- to 40 cells along the longer side, at the average position of its shops. The marks always add up to the total.
create function public.own_data_map_v1(p_south double precision,p_north double precision,p_west double precision,p_east double precision,
  p_lat double precision default null,p_lng double precision default null,p_limit integer default 30,p_offset integer default 0,
  p_marks boolean default true,p_term text default '',p_price_range text default null,p_verified_halal boolean default false,
  p_meal text default null,p_day integer default null)
returns jsonb
language plpgsql stable security invoker set search_path = '' set plan_cache_mode = 'force_custom_plan' set work_mem = '16MB' as $$
declare
  words text[] := regexp_split_to_array(nullif(lower(btrim(p_term)),''),'\s+');
  v_day integer := coalesce(p_day,public.own_data_meal_day_v1(p_meal));
  v_lat double precision := coalesce(p_lat,(p_south+p_north)/2);
  v_lng double precision := coalesce(p_lng,(p_west+p_east)/2);
  v_cell double precision;
  answer jsonb;
begin
  if p_south is null or p_north is null or p_west is null or p_east is null or p_limit is null or p_offset is null or p_marks is null
    or not(p_south>=-90 and p_north<=90 and p_west>=-180 and p_east<=180 and p_north>p_south and p_east>p_west)
    or (p_lat is null)<>(p_lng is null) or not(v_lat between -90 and 90 and v_lng between -180 and 180)
    or p_limit not between 0 and 100 or p_offset not between 0 and 1000 then raise exception 'own_data_invalid_viewport'; end if;
  if p_term is null or length(p_term)>80 or p_verified_halal is null or v_day not between 0 and 6
    or p_meal not in ('breakfast','lunch','night')
    or (p_price_range is not null and p_price_range not in ('budget','mid','premium','luxury')) then
    raise exception 'own_data_invalid_filter'; end if;
  -- A power of two, so the cells keep their place while the map moves.
  v_cell := power(2,ceil(log(2,(greatest(p_north-p_south,p_east-p_west)/40)::numeric)));

  with hits as materialized (
    -- Price and halal are unknown for a source, so those filters exclude it.
    select s.source_place_id as id,s.latitude as lat,s.longitude as lng,false as reviewed
      from public.own_data_source_places s
      where s.status='visible' and p_price_range is null and not p_verified_halal
        and s.latitude between p_south and p_north and s.longitude between p_west and p_east
        and (words is null or not exists (select 1 from unnest(words) w where strpos(
          lower(concat_ws(' ',s.display_name,s.primary_category,s.search_terms,s.address,s.area)),w)=0))
        -- Known hours decide; without them, what the name and the kind of shop say.
        and (p_meal is null or coalesce(
          (select public.own_data_meal_open_v1(p_meal,h.hours,v_day) from public.own_data_hours h where h.place_id=s.source_place_id),
          case p_meal when 'breakfast' then s.breakfast when 'lunch' then s.lunch else s.night end<>''))
    union all
    select p.canonical_place_id,p.latitude,p.longitude,true
      from public.own_data_publications p
      join public.own_data_publication_heads a on a.publication_id=p.publication_id and a.active
      where p.latitude between p_south and p_north and p.longitude between p_west and p_east
        and (p_price_range is null or p.price_range=p_price_range) and (not p_verified_halal or p.halal_status='verified_halal')
        and (words is null or not exists (select 1 from unnest(words) w where strpos(
          lower(concat_ws(' ',p.display_name,p.branch_name,p.primary_category,p.address)),w)=0))
        and (p_meal is null or (p.business_status='active' and coalesce(
          (select public.own_data_meal_open_v1(p_meal,h.hours,v_day) from public.own_data_hours h where h.place_id=p.canonical_place_id),
          (select case p_meal when 'breakfast' then s.breakfast when 'lunch' then s.lunch else s.night end<>''
            from public.own_data_source_places s where s.registry_id=a.registry_id),false)))
  ), amount as (
    select count(*)::integer as n from hits
  ), near as (
    select h.id,h.reviewed,row_number() over (order by h.away,h.id collate "C") as place from (
      select id,reviewed,(lat-v_lat)*(lat-v_lat)+((lng-v_lng)*cosd(v_lat))*((lng-v_lng)*cosd(v_lat)) as away from hits
    ) h order by h.away,h.id collate "C" limit p_limit offset p_offset
  ), listed as (
    select n.place,jsonb_build_object('publication_id',s.publication_id,'canonical_place_id',s.source_place_id,'display_name',s.display_name,
        'address',s.address,'latitude',s.latitude,'longitude',s.longitude,'primary_category',s.primary_category,
        'halal_status','unknown','business_status','active','published_at',s.loaded_at,'review_state','source') as shop
      from near n join public.own_data_source_places s on s.source_place_id=n.id where not n.reviewed
    union all
    select n.place,jsonb_build_object('publication_id',p.publication_id,'canonical_place_id',p.canonical_place_id,'display_name',p.display_name,
        'branch_name',p.branch_name,'address',p.address,'latitude',p.latitude,'longitude',p.longitude,'primary_category',p.primary_category,
        'price_range',p.price_range,'halal_status',p.halal_status,'business_status',p.business_status,'published_at',p.published_at,
        'review_state','reviewed')
      from near n join public.own_data_publications p on p.canonical_place_id=n.id
      join public.own_data_publication_heads a on a.publication_id=p.publication_id and a.active where n.reviewed
  )
  select jsonb_build_object(
    'total',(select n from amount),
    -- Nothing has a checked price or halal status until the first shop is reviewed.
    'reviewed',exists(select 1 from public.own_data_publication_heads a where a.active),
    'places',coalesce((select jsonb_agg(jsonb_strip_nulls(l.shop) order by l.place) from listed l),'[]'),
    'marks',coalesce(case when not p_marks then '[]'
      when (select n from amount)<=400 then (
        select jsonb_agg(jsonb_strip_nulls(jsonb_build_object('lat',h.lat,'lng',h.lng,'n',1,'id',h.id,'reviewed',h.reviewed,
            'name',coalesce(s.display_name,p.display_name),'category',coalesce(s.primary_category,p.primary_category))) order by h.id collate "C")
          from hits h
          left join public.own_data_source_places s on not h.reviewed and s.source_place_id=h.id
          left join (public.own_data_publications p join public.own_data_publication_heads a on a.publication_id=p.publication_id and a.active)
            on h.reviewed and p.canonical_place_id=h.id)
      else (
        select jsonb_agg(jsonb_strip_nulls(jsonb_build_object('lat',round(c.lat::numeric,6),'lng',round(c.lng::numeric,6),'n',c.n,
            'id',case when c.n=1 then c.id end,'reviewed',case when c.n=1 then c.reviewed end)) order by c.row,c.col)
          from (select floor(lat/v_cell) as row,floor(lng/v_cell) as col,count(*) as n,avg(lat) as lat,avg(lng) as lng,min(id) as id,
              bool_or(reviewed) as reviewed from hits group by 1,2) c)
      end,'[]')
  ) into answer;
  return answer;
end;
$$;
revoke all on function public.own_data_map_v1(double precision,double precision,double precision,double precision,double precision,double precision,
  integer,integer,boolean,text,text,boolean,text,integer) from public,anon,authenticated;
grant execute on function public.own_data_map_v1(double precision,double precision,double precision,double precision,double precision,double precision,
  integer,integer,boolean,text,text,boolean,text,integer) to anon,authenticated,service_role;
notify pgrst,'reload schema';
commit;
