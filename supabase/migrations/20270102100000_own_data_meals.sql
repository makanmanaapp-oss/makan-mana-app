-- Breakfast and lunch, next to the shops open past midnight.
--
-- A shop is listed for a meal when its known hours cover it, or, when the hours
-- of that day are not known, when its name or its kind says so. Known hours
-- always win. The windows are the ones used in the owner's own lists: open for
-- at least half an hour between 6 and 10 in the morning (so opening at 9:30 is
-- the latest), or between 12 and 2 in the afternoon.
--
-- breakfast and lunch are a guess, like night, and the app must say so:
--   name  its own name says it ("Sarapan Pagi", "24 Jam")
--   type  its kind or a dish is usually served then (roti canai, nasi campur)
-- The words were checked against the shops whose hours are known. Tom yam shops
-- are left out of lunch: only one in three of them is open by then.
begin;
set local lock_timeout = '10s';

create function public.own_data_meal_guess_v1(p_meal text,p_name text,p_about text) returns text
language sql immutable parallel safe security invoker set search_path = '' as $$
  select case
    when p_name ~* '\y24 ?(jam|hours?|hrs?|h)\y|24 ?/ ?7\y|siang (dan |& ?)?malam|day (and|&|n) night|24小时' then 'name'
    when p_name ~* case p_meal when 'breakfast' then 'sarapan|breakfast|brunch|makan pagi|早餐|早点|早點' else '\ylunch|tengah ?hari|午餐' end then 'name'
    when p_name ~* 'malam|\ynight|supper|burung hantu|宵夜|夜宵' then ''
    when p_about ~* case p_meal when 'breakfast' then 'sarapan|breakfast' else 'tengah hari|\ylunch' end then 'type'
    when p_meal='breakfast' and p_name ~* 'burger|tom ?yam|steamboat|\ybar\y|\ypub\y|satay|\ysate\y' then ''
    when p_name||' '||p_about ~* case p_meal
      when 'breakfast' then 'nasi lemak|roti (canai|chanai|bakar)|nasi (kerabu|dagang|berlauk|tumpang)|lontong|lempeng|\ycakoi|yau char|you ?tiao|油条|油條|'
        'kaya toast|thosai|\ytosai|\ydosa\y|\yidli|pulut pagi|kopitiam|茶室|茶餐室|dim ?sum|点心|點心|mamak|nasi kandar'
      else 'nasi (ayam|campur|kandar|kukus|padang|mandi|mandy|dalcha|ganja|ambeng|daging|buluh|berlauk|arab|b[ei]?r[iy]+ani)|b[ei]?r[iy]+ani|chicken rice|mixed rice|economy rice|鸡饭|雞飯|杂饭|雜飯|经济饭|經濟飯|'
        'ikan bakar|ayam (penyet|gepuk|kampung)|gepuk|asam pedas|(masakan|lauk) kampung|kepala ikan|fish head|tempoyak|\ypatin|kak wok|daun pisang|banana leaf|'
        'mamak|medan selera|food ?court|\ykantin|\ycanteen' end then 'type'
    else '' end;
$$;

-- Always up to date: worked out from the name, category and terms of every row,
-- also of shops loaded or sent in later.
alter table public.own_data_source_places
  add column breakfast text not null generated always as (public.own_data_meal_guess_v1('breakfast',display_name,primary_category||' '||search_terms)) stored,
  add column lunch text not null generated always as (public.own_data_meal_guess_v1('lunch',display_name,primary_category||' '||search_terms)) stored;

-- Do these hours cover the meal on that day (0 = Monday)? Null when the day is not known.
create function public.own_data_meal_open_v1(p_meal text,p_hours jsonb,p_day integer) returns boolean
language sql immutable security invoker set search_path = '' as $$
  select case when jsonb_typeof(p_hours->p_day)='array' then exists (select 1 from jsonb_array_elements(p_hours->p_day) s
    cross join lateral (select (s.value->>0)::integer as f,(s.value->>1)::integer as t) x
    where case p_meal when 'breakfast' then least(x.t,600)-greatest(x.f,360)>=30 when 'lunch' then least(x.t,840)-greatest(x.f,720)>=30
      else x.t>1440 or (x.f=0 and x.t=1440) end) end;
$$;
create or replace function public.own_data_open_late_v1(p_hours jsonb,p_day integer) returns boolean
language sql immutable security invoker set search_path = '' as $$ select public.own_data_meal_open_v1('night',p_hours,p_day) $$;

-- The day a meal belongs to, Malaysia time: tomorrow's once today's is over
-- (breakfast from 11, lunch from 3), and for a night see own_data_night_day_v1.
create function public.own_data_meal_day_v1(p_meal text) returns integer
language sql stable security invoker set search_path = '' as $$
  select case when p_meal in ('breakfast','lunch') then extract(isodow from now() at time zone 'Asia/Kuala_Lumpur'
    +case p_meal when 'breakfast' then interval '13 hours' else interval '9 hours' end)::integer-1 else public.own_data_night_day_v1() end;
$$;

-- Shops for one meal around a point, nearest first. evidence is 'hours' (known to
-- be open for it on that day), 'name' or 'type'; p_confirmed keeps only the first.
create function public.own_data_meal_v1(p_meal text,p_lat double precision,p_lng double precision,p_radius_m double precision default 10000,
  p_limit integer default 50,p_offset integer default 0,p_confirmed boolean default false,p_day integer default null)
returns table(publication_id uuid,canonical_place_id text,display_name text,branch_name text,address text,latitude double precision,
  longitude double precision,primary_category text,price_range text,halal_status text,business_status text,published_at timestamptz,
  review_state text,evidence text,hours jsonb,day integer,distance_m double precision,total bigint)
language plpgsql stable security invoker set search_path = '' as $$
declare v_day integer := coalesce(p_day,public.own_data_meal_day_v1(p_meal)); v_dlat double precision; v_dlng double precision; v_box box;
begin
  if p_lat is null or p_lng is null or p_radius_m is null or not(p_lat between -89 and 89 and p_lng between -180 and 180)
    or not(p_radius_m between 100 and 50000) then raise exception 'own_data_invalid_viewport'; end if;
  if p_limit is null or p_limit not between 1 and 100 or p_offset is null or p_offset not between 0 and 5000 or p_confirmed is null
    or v_day not between 0 and 6 or p_meal is null or p_meal not in ('breakfast','lunch','night') then raise exception 'own_data_invalid_filter'; end if;
  v_dlat := p_radius_m/110000; v_dlng := v_dlat/cos(radians(p_lat));
  v_box := box(point(p_lng-v_dlng,p_lat-v_dlat),point(p_lng+v_dlng,p_lat+v_dlat));
  return query
  with known as materialized (
    select h.place_id,h.hours,public.own_data_meal_open_v1(p_meal,h.hours,v_day) as open from public.own_data_hours h
  ), found as (
    select p.publication_id,p.canonical_place_id,p.display_name,p.branch_name,p.address,p.latitude,p.longitude,p.primary_category,
        p.price_range,p.halal_status,p.business_status,p.published_at,'reviewed'::text as review_state,k.hours,
        case when k.open then 'hours' when k.open is null then (select case p_meal when 'breakfast' then s.breakfast when 'lunch' then s.lunch else s.night end
          from public.own_data_source_places s where s.registry_id=h.registry_id) end as evidence
      from public.own_data_publications p
      join public.own_data_publication_heads h on h.publication_id=p.publication_id and h.active
      left join known k on k.place_id=p.canonical_place_id
      where point(p.longitude,p.latitude) <@ v_box and p.business_status='active'
    union all
    select s.publication_id,s.source_place_id,s.display_name,null,s.address,s.latitude,s.longitude,s.primary_category,
        null,'unknown','active',s.loaded_at,'source',k.hours,
        case when k.open then 'hours' when k.open is null then case p_meal when 'breakfast' then s.breakfast when 'lunch' then s.lunch else s.night end end
      from public.own_data_source_places s left join known k on k.place_id=s.source_place_id
      where s.status='visible' and point(s.longitude,s.latitude) <@ v_box
  ), near as (
    select f.*,12742000*asin(sqrt(least(1,power(sin(radians(f.latitude-p_lat)/2),2)
        +cos(radians(p_lat))*cos(radians(f.latitude))*power(sin(radians(f.longitude-p_lng)/2),2)))) as metres
      from found f where case when p_confirmed then f.evidence='hours' else f.evidence<>'' end
  )
  select n.publication_id,n.canonical_place_id,n.display_name,n.branch_name,n.address,n.latitude,n.longitude,n.primary_category,
      n.price_range,n.halal_status,n.business_status,n.published_at,n.review_state,n.evidence,n.hours,v_day,n.metres,count(*) over ()
    from near n where n.metres<=p_radius_m
    order by n.metres,n.canonical_place_id collate "C" limit p_limit offset p_offset;
end;
$$;

-- The first version, kept for apps already installed.
create or replace function public.own_data_night_v1(p_lat double precision,p_lng double precision,p_radius_m double precision default 10000,
  p_limit integer default 50,p_offset integer default 0,p_confirmed boolean default false,p_day integer default null)
returns table(publication_id uuid,canonical_place_id text,display_name text,branch_name text,address text,latitude double precision,
  longitude double precision,primary_category text,price_range text,halal_status text,business_status text,published_at timestamptz,
  review_state text,night_evidence text,hours jsonb,distance_m double precision,total bigint)
language sql stable security invoker set search_path = '' as $$
  select m.publication_id,m.canonical_place_id,m.display_name,m.branch_name,m.address,m.latitude,m.longitude,m.primary_category,m.price_range,
    m.halal_status,m.business_status,m.published_at,m.review_state,m.evidence,m.hours,m.distance_m,m.total
  from public.own_data_meal_v1('night',p_lat,p_lng,p_radius_m,p_limit,p_offset,p_confirmed,p_day) m;
$$;

-- The map read with one more filter, p_meal. Apps already installed send p_night
-- or neither, and keep getting exactly what they got.
drop function public.own_data_area_v2(double precision,double precision,double precision,double precision,text,integer,text,text,boolean,boolean,integer);
create function public.own_data_area_v2(p_south double precision,p_north double precision,p_west double precision,p_east double precision,
  p_after text default '',p_limit integer default 50,p_term text default '',p_price_range text default null,p_verified_halal boolean default false,
  p_night boolean default false,p_day integer default null,p_meal text default null)
returns table(publication_id uuid,canonical_place_id text,display_name text,branch_name text,address text,latitude double precision,
  longitude double precision,primary_category text,price_range text,halal_status text,business_status text,published_at timestamptz,
  review_state text)
language plpgsql stable security invoker set search_path = '' as $$
declare words text[]; v_meal text := case when p_night then 'night' else p_meal end; v_day integer := coalesce(p_day,public.own_data_meal_day_v1(v_meal));
begin
  if p_south is null or p_north is null or p_west is null or p_east is null or p_limit is null or p_after is null
    or not(p_south>=-90 and p_north<=90 and p_west>=-180 and p_east<=180
      and p_north>p_south and p_east>p_west and p_north-p_south<=1 and p_east-p_west<=1)
    or p_limit not between 1 and 100 or length(p_after)>256 then raise exception 'own_data_invalid_viewport'; end if;
  if p_term is null or length(p_term)>80 or p_verified_halal is null or p_night is null or v_day not between 0 and 6
    or v_meal not in ('breakfast','lunch','night')
    or (p_price_range is not null and p_price_range not in ('budget','mid','premium','luxury')) then
    raise exception 'own_data_invalid_filter'; end if;
  words := regexp_split_to_array(lower(btrim(p_term)),'\s+');
  if v_meal is not null then
    return query
    with known as materialized (
      select h.place_id,public.own_data_meal_open_v1(v_meal,h.hours,v_day) as open from public.own_data_hours h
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
          and coalesce(k.open,(select case v_meal when 'breakfast' then s.breakfast when 'lunch' then s.lunch else s.night end<>'' from public.own_data_source_places s
            where s.registry_id=h.registry_id),false)
          and not exists (select 1 from unnest(words) w where strpos(
            lower(concat_ws(' ',p.display_name,p.branch_name,p.primary_category,p.address)),w)=0)
      union all
      select s.publication_id,s.source_place_id,s.display_name,null,s.address,s.latitude,s.longitude,s.primary_category,
          null,'unknown','active',s.loaded_at,'source'
        from public.own_data_source_places s left join known k on k.place_id=s.source_place_id
        where s.status='visible' and p_price_range is null and not p_verified_halal
          and point(s.longitude,s.latitude) <@ box(point(p_west,p_south),point(p_east,p_north))
          and s.source_place_id collate "C">p_after collate "C" and coalesce(k.open,case v_meal when 'breakfast' then s.breakfast when 'lunch' then s.lunch else s.night end<>'')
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

revoke all on function public.own_data_meal_guess_v1(text,text,text),public.own_data_meal_open_v1(text,jsonb,integer),public.own_data_meal_day_v1(text),
  public.own_data_meal_v1(text,double precision,double precision,double precision,integer,integer,boolean,integer),
  public.own_data_area_v2(double precision,double precision,double precision,double precision,text,integer,text,text,boolean,boolean,integer,text)
  from public,anon,authenticated;
grant execute on function public.own_data_meal_guess_v1(text,text,text),public.own_data_meal_open_v1(text,jsonb,integer),public.own_data_meal_day_v1(text),
  public.own_data_meal_v1(text,double precision,double precision,double precision,integer,integer,boolean,integer),
  public.own_data_area_v2(double precision,double precision,double precision,double precision,text,integer,text,text,boolean,boolean,integer,text)
  to anon,authenticated,service_role;

notify pgrst,'reload schema';
commit;
