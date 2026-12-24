-- Shops from openly licensed datasets (Overture Maps), kept apart from the
-- reviewed registry. Nothing here creates a registry record, a canonical ID or
-- a publication by itself.
--
--   hidden      loaded, not public (every new row starts here)
--   visible     on the public map, always labelled "source" (not verified)
--   rejected    an admin said it is not a real/open shop; reloads keep it so
--   superseded  a reviewed MakanMana place covers it; never shown again
begin;

create table public.own_data_source_places (
  source_place_id text primary key check (source_place_id ~ '^src-[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$'),
  publication_id uuid not null unique generated always as (substr(source_place_id,5)::uuid) stored,
  display_name text not null check (length(btrim(display_name)) between 1 and 200),
  address text check (length(address) between 1 and 500),
  area text not null check (length(area) between 1 and 80),
  postcode text check (postcode ~ '^[0-9]{5}$'),
  latitude double precision not null check (latitude between 0.8 and 7.6),
  longitude double precision not null check (longitude between 99.5 and 119.4),
  primary_category text not null check (length(primary_category) between 1 and 80),
  search_terms text not null default '' check (length(search_terms) <= 200),
  confidence real not null check (confidence between 0 and 1),
  dataset text not null check (length(dataset) between 1 and 80),
  -- Only licences that allow reuse in our own app are accepted.
  license text not null check (license ~ '^(CDLA-Permissive-2\.0|Apache-2\.0|CC0-1\.0)( AND (CDLA-Permissive-2\.0|Apache-2\.0|CC0-1\.0))*$'),
  release text not null check (release ~ '^20[0-9]{2}-[0-9]{2}-[0-9]{2}\.[0-9]+$'),
  status text not null default 'hidden' check (status in ('hidden','visible','rejected','superseded')),
  registry_id uuid unique references public.place_registry_master(id),
  loaded_at timestamptz not null default clock_timestamp()
);
create index own_data_source_geo_idx on public.own_data_source_places
  using gist (point(longitude,latitude)) where status='visible';
create index own_data_source_area_idx on public.own_data_source_places(area,status,confidence desc);
create index own_data_source_name_idx on public.own_data_source_places(own_data_private.import_name_key(display_name));

alter table public.own_data_source_places enable row level security;
revoke all on public.own_data_source_places from public,anon,authenticated;
grant select on public.own_data_source_places to anon,authenticated;
grant select,insert,update on public.own_data_source_places to service_role;
-- A superseded row stays readable while its reviewed replacement is public, so
-- own_data_detail_v2 can lead an old bookmark to it.
create policy visible_sources on public.own_data_source_places for select to anon,authenticated
  using (status='visible' or (status='superseded' and exists (
    select 1 from public.own_data_publication_heads h where h.registry_id=own_data_source_places.registry_id and h.active)));

-- Same name within 200 m of a place we publish ourselves.
create function own_data_private.source_is_covered(p_name text,p_lat double precision,p_lng double precision)
returns boolean language sql stable security invoker set search_path = '' as $$
  select exists (select 1 from public.own_data_publications p
    join public.own_data_publication_heads h on h.publication_id=p.publication_id and h.active
    where own_data_private.import_name_key(p.display_name)=own_data_private.import_name_key(p_name)
      and own_data_private.import_metres(p.latitude,p.longitude,p_lat,p_lng)<200);
$$;

-- Publishing a reviewed place retires its source copy for good, so taking the
-- reviewed place off the map later cannot bring the unverified one back.
create function own_data_private.retire_source_on_publish() returns trigger
language plpgsql security invoker set search_path = '' as $$
begin
  if new.active then
    update public.own_data_source_places s set status='superseded'
      from public.own_data_publications p
      where p.publication_id=new.publication_id and s.status<>'superseded' and (s.registry_id=new.registry_id
        or (own_data_private.import_name_key(s.display_name)=own_data_private.import_name_key(p.display_name)
          and own_data_private.import_metres(p.latitude,p.longitude,s.latitude,s.longitude)<200));
  end if;
  return new;
end;
$$;
create trigger own_data_retire_source after insert or update on public.own_data_publication_heads
  for each row execute function own_data_private.retire_source_on_publish();

-- Archiving a draft made from a source, or marking it closed for good, also
-- removes the source.
create function own_data_private.reject_source_with_master() returns trigger
language plpgsql security invoker set search_path = '' as $$
begin
  update public.own_data_source_places set status='rejected'
    where registry_id=new.id and status in ('hidden','visible');
  return new;
end;
$$;
create trigger own_data_reject_source after update on public.place_registry_master for each row
  when (new.registry_status='archived' or new.business_status='permanently_closed')
  execute function own_data_private.reject_source_with_master();

create function own_data_private.source_audit(p_admin_id uuid,p_action text,p_resource text,p_after jsonb)
returns void language sql security invoker set search_path = '' as $$
  insert into public.audit_logs(actor_admin_id,action,resource_type,resource_id,after_snapshot,reason)
    values(p_admin_id,'own_data_source.'||p_action,'own_data_source_places',p_resource,p_after,'Own data open sources');
$$;

-- Up to 1,000 rows a call. Loading a newer release refreshes the facts and
-- keeps every admin decision.
create function public.own_data_source_load_v1(p_admin_id uuid,p_release text,p_rows jsonb) returns jsonb
language plpgsql security invoker set search_path = '' as $$
declare v_new integer; v_total integer;
begin
  perform public.merchant_assert_active_admin(p_admin_id);
  if p_rows is null or jsonb_typeof(p_rows)<>'array' then raise exception 'own_data_source_invalid'; end if;
  if jsonb_array_length(p_rows) not between 1 and 1000 then raise exception 'own_data_source_invalid'; end if;
  with r as (
    select distinct on (x.id) x.* from jsonb_to_recordset(p_rows) as x(id text,name text,address text,area text,postcode text,
      lat double precision,lng double precision,category text,terms text,confidence real,dataset text,license text)
      order by x.id
  ), w as (
    insert into public.own_data_source_places as s (source_place_id,display_name,address,area,postcode,latitude,longitude,
        primary_category,search_terms,confidence,dataset,license,release,status)
      select 'src-'||r.id,r.name,nullif(btrim(r.address),''),r.area,nullif(r.postcode,''),r.lat,r.lng,r.category,coalesce(r.terms,''),
        r.confidence,r.dataset,r.license,p_release,
        case when own_data_private.source_is_covered(r.name,r.lat,r.lng) then 'superseded' else 'hidden' end
      from r
      on conflict (source_place_id) do update set display_name=excluded.display_name,address=excluded.address,area=excluded.area,
        postcode=excluded.postcode,latitude=excluded.latitude,longitude=excluded.longitude,
        primary_category=excluded.primary_category,search_terms=excluded.search_terms,confidence=excluded.confidence,
        dataset=excluded.dataset,license=excluded.license,release=excluded.release,loaded_at=clock_timestamp()
      returning (xmax=0) as fresh
  ) select count(*) filter (where fresh),count(*) into v_new,v_total from w;
  perform own_data_private.source_audit(p_admin_id,'loaded',p_release,jsonb_build_object('rows',v_total,'new',v_new));
  return jsonb_build_object('rows',v_total,'new',v_new);
end;
$$;

-- Show or hide one area. Showing takes a minimum confidence: rows below it are
-- hidden, so the call always leaves the area exactly as asked.
create function public.own_data_source_show_v1(p_admin_id uuid,p_area text,p_visible boolean,p_min_confidence real default 0.6)
returns integer language plpgsql security invoker set search_path = '' as $$
declare v_count integer;
begin
  perform public.merchant_assert_active_admin(p_admin_id);
  if p_area is null or p_visible is null or p_min_confidence is null or p_min_confidence not between 0 and 1 then
    raise exception 'own_data_source_invalid'; end if;
  update public.own_data_source_places s set status=case when p_visible and s.confidence>=p_min_confidence then 'visible' else 'hidden' end
    where s.area=p_area and s.status in ('hidden','visible')
      and s.status<>case when p_visible and s.confidence>=p_min_confidence then 'visible' else 'hidden' end;
  select count(*) into v_count from public.own_data_source_places where area=p_area and status='visible';
  perform own_data_private.source_audit(p_admin_id,case when p_visible then 'shown' else 'hidden' end,p_area,
    jsonb_build_object('visible',v_count,'min_confidence',p_min_confidence));
  return v_count;
end;
$$;

create function public.own_data_source_reject_v1(p_admin_id uuid,p_source_place_id text,p_rejected boolean) returns void
language plpgsql security invoker set search_path = '' as $$
begin
  perform public.merchant_assert_active_admin(p_admin_id);
  update public.own_data_source_places set status=case when p_rejected then 'rejected' else 'hidden' end
    where source_place_id=p_source_place_id and status=any(case when p_rejected then array['hidden','visible'] else array['rejected'] end);
  if not found then raise exception 'own_data_source_unavailable'; end if;
  perform own_data_private.source_audit(p_admin_id,case when p_rejected then 'rejected' else 'restored' end,p_source_place_id,null);
end;
$$;

-- Turn one source into a DRAFT registry record for a person to check and
-- complete. The existing publish steps apply from there.
create function public.own_data_source_promote_v1(p_admin_id uuid,p_source_place_id text) returns uuid
language plpgsql security invoker set search_path = '' as $$
declare s public.own_data_source_places%rowtype; v_id uuid;
begin
  perform public.merchant_assert_active_admin(p_admin_id);
  select * into s from public.own_data_source_places where source_place_id=p_source_place_id for update;
  if not found or s.status not in ('hidden','visible') then raise exception 'own_data_source_unavailable'; end if;
  if s.registry_id is not null then return s.registry_id; end if;
  v_id := (public.control_center_place_registry_save(p_admin_id,jsonb_strip_nulls(jsonb_build_object(
    'official_name',s.display_name,'display_name',s.display_name,'address_line1',s.address,'locality',s.area,'postcode',s.postcode,
    'state','Selangor','latitude',s.latitude::text,'longitude',s.longitude::text,'primary_category',s.primary_category,
    'price_range','unknown','halal_status','unknown','registry_status','draft',
    'source_snapshot',jsonb_build_object('source','own_data_open_source','source_place_id',s.source_place_id,'dataset',s.dataset,
      'license',s.license,'release',s.release,
      'rights_reference','Data terbuka Overture Maps '||s.release||' ('||s.dataset||', '||s.license||')')
  )),'Draft from open data source')->>'id')::uuid;
  update public.own_data_source_places set registry_id=v_id where source_place_id=s.source_place_id;
  return v_id;
end;
$$;

create function public.own_data_source_summary_v1() returns table(area text,total bigint,visible bigint,hidden bigint,
  rejected bigint,superseded bigint,strong bigint)
language sql stable security invoker set search_path = '' as $$
  select s.area,count(*),count(*) filter (where s.status='visible'),count(*) filter (where s.status='hidden'),
    count(*) filter (where s.status='rejected'),count(*) filter (where s.status='superseded'),count(*) filter (where s.confidence>=0.6)
  from public.own_data_source_places s group by s.area order by count(*) desc,s.area;
$$;

-- One read for the app map, in canonical-ID keyset order. Our own 'CCM-' IDs sort
-- before 'src-', so reviewed places come first. Every row says which it is.
create function public.own_data_area_v2(p_south double precision,p_north double precision,p_west double precision,p_east double precision,
  p_after text default '',p_limit integer default 50,p_term text default '',p_price_range text default null,p_verified_halal boolean default false)
returns table(publication_id uuid,canonical_place_id text,display_name text,branch_name text,address text,latitude double precision,
  longitude double precision,primary_category text,price_range text,halal_status text,business_status text,published_at timestamptz,
  review_state text)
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
  words := regexp_split_to_array(lower(btrim(p_term)),'\s+');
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

-- A bookmark made on a source keeps working after we review that shop: the old
-- ID then returns the reviewed facts.
create function public.own_data_detail_v2(p_canonical_place_id text)
returns table(publication_id uuid,canonical_place_id text,display_name text,branch_name text,address text,latitude double precision,
  longitude double precision,primary_category text,price_range text,halal_status text,business_status text,published_at timestamptz,
  review_state text)
language sql stable security invoker set search_path = '' as $$
  select d.publication_id,d.canonical_place_id,d.display_name,d.branch_name,d.address,d.latitude,d.longitude,d.primary_category,
      d.price_range,d.halal_status,d.business_status,d.published_at,'reviewed'::text
    from public.own_data_detail_v1(p_canonical_place_id) d
  union all
  select s.publication_id,s.source_place_id,s.display_name,null,s.address,s.latitude,s.longitude,s.primary_category,
      null,'unknown','active',s.loaded_at,'source'
    from public.own_data_source_places s where s.source_place_id=p_canonical_place_id and s.status='visible'
  union all
  select p.publication_id,s.source_place_id,p.display_name,p.branch_name,p.address,p.latitude,p.longitude,p.primary_category,
      p.price_range,p.halal_status,p.business_status,p.published_at,'reviewed'
    from public.own_data_source_places s
    join public.own_data_publication_heads h on h.registry_id=s.registry_id and h.active
    join public.own_data_publications p on p.publication_id=h.publication_id
    where s.source_place_id=p_canonical_place_id and s.status='superseded'
  limit 1;
$$;

revoke all on function own_data_private.source_is_covered(text,double precision,double precision),
  own_data_private.retire_source_on_publish(),own_data_private.reject_source_with_master(),
  own_data_private.source_audit(uuid,text,text,jsonb),
  public.own_data_source_load_v1(uuid,text,jsonb),public.own_data_source_show_v1(uuid,text,boolean,real),
  public.own_data_source_reject_v1(uuid,text,boolean),public.own_data_source_promote_v1(uuid,text),
  public.own_data_source_summary_v1(),
  public.own_data_area_v2(double precision,double precision,double precision,double precision,text,integer,text,text,boolean),
  public.own_data_detail_v2(text) from public,anon,authenticated;
grant execute on function own_data_private.source_is_covered(text,double precision,double precision),
  own_data_private.retire_source_on_publish(),own_data_private.reject_source_with_master(),
  own_data_private.source_audit(uuid,text,text,jsonb),
  public.own_data_source_load_v1(uuid,text,jsonb),public.own_data_source_show_v1(uuid,text,boolean,real),
  public.own_data_source_reject_v1(uuid,text,boolean),public.own_data_source_promote_v1(uuid,text),
  public.own_data_source_summary_v1() to service_role;
grant execute on function
  public.own_data_area_v2(double precision,double precision,double precision,double precision,text,integer,text,text,boolean),
  public.own_data_detail_v2(text) to anon,authenticated,service_role;
commit;
