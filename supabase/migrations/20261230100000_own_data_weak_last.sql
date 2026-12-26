-- Weak records go last.
--
-- Areas with few shops also show open-data records of confidence 0.3 to 0.6:
-- mostly small stalls known from one page only, some of them gone by now. They
-- belong on the map and in a search, but a suggestion must not start with one
-- while a surer shop is in range. Same name, same columns, so installed apps
-- need no change. Only the order differs from the first version.
begin;

create or replace function public.own_data_nearby_v1(
  p_lat double precision,p_lng double precision,p_radius_m double precision default 3000,
  p_limit integer default 120,p_term text default '',p_seed text default null
) returns table(publication_id uuid,canonical_place_id text,display_name text,branch_name text,address text,
  latitude double precision,longitude double precision,primary_category text,search_terms text,price_range text,
  halal_status text,business_status text,review_state text,distance_m double precision)
language plpgsql stable security invoker set search_path = '' as $$
declare
  words text[]; q text; v_dlat double precision; v_dlng double precision; v_box box;
begin
  if p_limit is null or p_limit not between 1 and 300 or p_term is null or length(p_term)>80 or length(p_seed)>100
    or (p_lat is null)<>(p_lng is null) then raise exception 'own_data_invalid_filter'; end if;
  q := lower(btrim(p_term));
  if p_lat is null then
    if length(q)<2 or p_radius_m is not null then raise exception 'own_data_invalid_filter'; end if;
  else
    if not(p_lat between -89 and 89 and p_lng between -180 and 180) then raise exception 'own_data_invalid_viewport'; end if;
    if p_radius_m is null then
      if length(q)<2 then raise exception 'own_data_invalid_filter'; end if;
    else
      if not(p_radius_m between 100 and 50000) then raise exception 'own_data_invalid_viewport'; end if;
      v_dlat := p_radius_m/110000; v_dlng := v_dlat/cos(radians(p_lat));
      v_box := box(point(p_lng-v_dlng,p_lat-v_dlat),point(p_lng+v_dlng,p_lat+v_dlat));
    end if;
  end if;
  words := regexp_split_to_array(q,'\s+');
  return query
  with found as (
    select p.publication_id,p.canonical_place_id,p.display_name,p.branch_name,p.address,p.latitude,p.longitude,
        p.primary_category,''::text as search_terms,p.price_range,p.halal_status,p.business_status,'reviewed'::text as review_state,false as weak
      from public.own_data_publications p
      join public.own_data_publication_heads h on h.publication_id=p.publication_id and h.active
      where (v_box is null or point(p.longitude,p.latitude) <@ v_box)
        and not exists (select 1 from unnest(words) w where strpos(
          lower(concat_ws(' ',p.display_name,p.branch_name,p.primary_category,p.address)),w)=0)
    union all
    select s.publication_id,s.source_place_id,s.display_name,null,s.address,s.latitude,s.longitude,
        s.primary_category,s.search_terms,null,'unknown','active','source',s.confidence<0.6
      from public.own_data_source_places s
      where s.status='visible' and (v_box is null or point(s.longitude,s.latitude) <@ v_box)
        and not exists (select 1 from unnest(words) w where strpos(
          lower(concat_ws(' ',s.display_name,s.primary_category,s.search_terms,s.address,s.area)),w)=0)
  ), near as (
    select f.*,case when p_lat is not null then
        12742000*asin(sqrt(least(1,power(sin(radians(f.latitude-p_lat)/2),2)
          +cos(radians(p_lat))*cos(radians(f.latitude))*power(sin(radians(f.longitude-p_lng)/2),2)))) end as metres
      from found f
  ), ranked as (
    select n.*,row_number() over (order by (n.weak and q=''),n.metres,n.canonical_place_id collate "C") as by_distance
      from near n where p_radius_m is null or p_lat is null or n.metres<=p_radius_m
  )
  select r.publication_id,r.canonical_place_id,r.display_name,r.branch_name,r.address,r.latitude,r.longitude,
      r.primary_category,r.search_terms,r.price_range,r.halal_status,r.business_status,r.review_state,r.metres
    from ranked r
    order by
      -- A search puts the shop with that name first.
      case when q='' then 0 when lower(r.display_name)=q then 0 when strpos(lower(r.display_name),q)=1 then 1
        when strpos(lower(r.display_name),q)>0 then 2 else 3 end,
      r.weak,
      case when r.review_state='reviewed' then 0 when p_seed is null or r.by_distance<=p_limit/2 then 1 else 2 end,
      case when p_seed is not null and r.by_distance>p_limit/2 then md5(p_seed||r.canonical_place_id) end nulls first,
      r.by_distance
    limit p_limit;
end;
$$;

-- A list of branches the owner of MakanMana supplied, not taken from a website.
alter table public.own_data_source_places drop constraint own_data_source_places_license_check;
alter table public.own_data_source_places add constraint own_data_source_places_license_check check (
  license ~ '^(CDLA-Permissive-2\.0|Apache-2\.0|CC0-1\.0)( AND (CDLA-Permissive-2\.0|Apache-2\.0|CC0-1\.0))*$'
  or (license='Official-Site' and dataset ~ '^official:[a-z0-9-]+(\.[a-z0-9-]+)+$')
  or (license='Owner-List' and dataset ~ '^list:[a-z0-9-]+$'));

commit;
