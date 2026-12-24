-- Filtered viewport search used by the app when a term, price or halal filter
-- is active. Additive to 20261102181343_own_data_publication_boundary.sql.
-- Reads the same published rows as own_data_area_v1; it never sees drafts.
begin;
create function public.own_data_search_area_v1(p_south double precision,p_north double precision,
  p_west double precision,p_east double precision,p_after text default '',p_limit integer default 50,
  p_term text default '',p_price_range text default null,p_verified_halal boolean default false)
returns setof public.own_data_publications
language plpgsql stable security invoker set search_path = '' as $$
declare words text[];
begin
  if p_south is null or p_north is null or p_west is null or p_east is null or p_limit is null or p_after is null
    or not(p_south>=-90 and p_north<=90 and p_west>=-180 and p_east<=180
      and p_north>p_south and p_east>p_west and p_north-p_south<=1 and p_east-p_west<=1)
    or p_limit not between 1 and 100 or length(p_after)>256 then raise exception 'own_data_invalid_viewport'; end if;
  if p_term is null or length(p_term)>80 or p_verified_halal is null
    or (p_price_range is not null and p_price_range not in ('budget','mid','premium','luxury')) then
    raise exception 'own_data_invalid_filter'; end if;
  -- Every word must appear somewhere, in any order. strpos() is a literal
  -- match, so % and _ typed by a user are ordinary characters.
  words := regexp_split_to_array(lower(btrim(p_term)),'\s+');
  return query select p.* from public.own_data_publications p
    where point(p.longitude,p.latitude) <@ box(point(p_west,p_south),point(p_east,p_north))
      and p.canonical_place_id collate "C">p_after collate "C"
      and (p_price_range is null or p.price_range=p_price_range)
      and (not p_verified_halal or p.halal_status='verified_halal')
      and not exists (select 1 from unnest(words) w where strpos(
        lower(concat_ws(' ',p.display_name,p.branch_name,p.primary_category,p.address)),w)=0)
      and exists (
        select 1 from public.own_data_publication_heads h where h.publication_id=p.publication_id and h.active)
    order by p.canonical_place_id collate "C" limit p_limit;
end;
$$;
revoke all on function public.own_data_search_area_v1(double precision,double precision,double precision,
  double precision,text,integer,text,text,boolean) from public,anon,authenticated;
grant execute on function public.own_data_search_area_v1(double precision,double precision,double precision,
  double precision,text,integer,text,text,boolean) to anon,authenticated,service_role;
commit;
