-- Shops around a point, for the suggestion server. Read only, and it returns
-- nothing that own_data_area_v2 does not already show the public.
begin;

-- With p_seed: every reviewed shop, the nearest half, then a spread of the rest
-- picked by the seed, so suggestions are not always the same closest shops.
-- Without it: nearest first. Without a point, a search term is required.
create function public.own_data_nearby_v1(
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
        p.primary_category,''::text as search_terms,p.price_range,p.halal_status,p.business_status,'reviewed'::text as review_state
      from public.own_data_publications p
      join public.own_data_publication_heads h on h.publication_id=p.publication_id and h.active
      where (v_box is null or point(p.longitude,p.latitude) <@ v_box)
        and not exists (select 1 from unnest(words) w where strpos(
          lower(concat_ws(' ',p.display_name,p.branch_name,p.primary_category,p.address)),w)=0)
    union all
    select s.publication_id,s.source_place_id,s.display_name,null,s.address,s.latitude,s.longitude,
        s.primary_category,s.search_terms,null,'unknown','active','source'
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
    select n.*,row_number() over (order by n.metres,n.canonical_place_id collate "C") as by_distance
      from near n where p_radius_m is null or p_lat is null or n.metres<=p_radius_m
  )
  select r.publication_id,r.canonical_place_id,r.display_name,r.branch_name,r.address,r.latitude,r.longitude,
      r.primary_category,r.search_terms,r.price_range,r.halal_status,r.business_status,r.review_state,r.metres
    from ranked r
    order by
      -- A search puts the shop with that name first.
      case when q='' then 0 when lower(r.display_name)=q then 0 when strpos(lower(r.display_name),q)=1 then 1
        when strpos(lower(r.display_name),q)>0 then 2 else 3 end,
      case when r.review_state='reviewed' then 0 when p_seed is null or r.by_distance<=p_limit/2 then 1 else 2 end,
      case when p_seed is not null and r.by_distance>p_limit/2 then md5(p_seed||r.canonical_place_id) end nulls first,
      r.by_distance
    limit p_limit;
end;
$$;

revoke all on function public.own_data_nearby_v1(double precision,double precision,double precision,integer,text,text)
  from public,anon,authenticated;
grant execute on function public.own_data_nearby_v1(double precision,double precision,double precision,integer,text,text)
  to anon,authenticated,service_role;

commit;
