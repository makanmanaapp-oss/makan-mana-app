-- Additive overlay for the EXISTING Control Center schema, not a fresh project baseline.
-- No backfill, automatic ID assignment, provider import, or live cutover.
begin;
create schema if not exists own_data_private;
revoke all on schema own_data_private from public, anon, authenticated;
grant usage on schema own_data_private to service_role;

-- Abort on ambiguous IDs instead of silently merging or resetting recommendation history.
create unique index own_data_master_canonical_uidx
  on public.place_registry_master(canonical_place_id)
  where canonical_place_id is not null and btrim(canonical_place_id) <> '';

create table public.own_data_publications (
  publication_id uuid primary key default gen_random_uuid(),
  registry_id uuid not null references public.place_registry_master(id),
  canonical_place_id text not null check (length(canonical_place_id) between 1 and 256 and btrim(canonical_place_id)=canonical_place_id),
  display_name text not null check (length(btrim(display_name)) between 1 and 200),
  branch_name text,
  address text,
  latitude double precision not null check (latitude between -90 and 90),
  longitude double precision not null check (longitude between -180 and 180),
  primary_category text,
  price_range text,
  halal_status text not null,
  business_status text not null check (business_status in ('active','temporarily_closed')),
  published_at timestamptz not null default clock_timestamp(),
  check (latitude <> 0 or longitude <> 0),
  unique (publication_id, registry_id, canonical_place_id)
);
create index own_data_publication_geo_idx on public.own_data_publications
  using gist (point(longitude,latitude));
create table public.own_data_publication_heads (
  canonical_place_id text primary key,
  registry_id uuid not null unique references public.place_registry_master(id),
  publication_id uuid not null unique,
  active boolean not null default true,
  foreign key (publication_id,registry_id,canonical_place_id)
    references public.own_data_publications(publication_id,registry_id,canonical_place_id)
);
create table own_data_private.publication_receipts (
  request_id uuid primary key,
  registry_id uuid not null,
  publication_id uuid not null references public.own_data_publications(publication_id),
  source_sha256 text not null,
  rights_reference text not null,
  actor_admin_id uuid not null,
  created_at timestamptz not null default clock_timestamp()
);
alter table public.own_data_publications enable row level security;
alter table public.own_data_publication_heads enable row level security;
alter table own_data_private.publication_receipts enable row level security;
revoke all on public.own_data_publications, public.own_data_publication_heads,
  own_data_private.publication_receipts from public,anon,authenticated;
grant select on public.own_data_publications,public.own_data_publication_heads to anon,authenticated;
grant select,insert,update on public.own_data_publications,public.own_data_publication_heads,
  own_data_private.publication_receipts to service_role;
create policy current_heads on public.own_data_publication_heads for select to anon,authenticated using (active);
create policy current_publications on public.own_data_publications for select to anon,authenticated using (
  exists (select 1 from public.own_data_publication_heads h where h.publication_id=own_data_publications.publication_id and h.active)
);

create function own_data_private.immutable_publication() returns trigger
language plpgsql security invoker set search_path = '' as $$
begin raise exception 'own_data_immutable_publication'; end;
$$;
create trigger immutable_own_publication before update or delete on public.own_data_publications
  for each row execute function own_data_private.immutable_publication();
create trigger immutable_own_receipt before update or delete on own_data_private.publication_receipts
  for each row execute function own_data_private.immutable_publication();

create function own_data_private.master_visibility_guard() returns trigger
language plpgsql security invoker set search_path = '' as $$
begin
  if new.canonical_place_id is distinct from old.canonical_place_id and exists (
    select 1 from public.own_data_publications where registry_id=old.id
  ) then raise exception 'own_data_canonical_rekey_requires_migration'; end if;
  if new.registry_status <> 'published' or new.business_status='permanently_closed' then
    update public.own_data_publication_heads set active=false where registry_id=new.id and active;
  end if;
  return new;
end;
$$;
create trigger own_data_master_visibility after update on public.place_registry_master
  for each row execute function own_data_private.master_visibility_guard();

-- Service-only review and publication. The API layer must authenticate its admin
-- before passing p_admin_id. Never expose the service key to the consumer app.
create function public.own_data_review_v1(p_registry_id uuid) returns jsonb
language sql stable security invoker set search_path = '' as $$
  select jsonb_build_object('source_sha256',encode(sha256(convert_to(to_jsonb(m)::text,'UTF8')),'hex'),
    'public_snapshot',jsonb_build_object('canonical_place_id',m.canonical_place_id,
      'display_name',m.display_name,'branch_name',m.branch_name,
      'address',nullif(concat_ws(', ',m.address_line1,m.address_line2,m.city,m.postcode,m.state),''),
      'latitude',m.latitude,'longitude',m.longitude,'primary_category',m.primary_category,
      'price_range',m.price_range,'halal_status',m.halal_status,'business_status',m.business_status))
  from public.place_registry_master m where m.id=p_registry_id;
$$;
create function public.own_data_publish_v1(p_registry_id uuid,p_expected_sha256 text,
  p_rights_reference text,p_admin_id uuid,p_request_id uuid) returns uuid
language plpgsql security invoker set search_path = '' as $$
declare m public.place_registry_master%rowtype; receipt own_data_private.publication_receipts%rowtype;
  actual_hash text; new_publication uuid;
begin
  if p_registry_id is null or p_admin_id is null or p_request_id is null or p_expected_sha256 is null
    or p_expected_sha256 !~ '^[0-9a-f]{64}$' or p_rights_reference is null
    or length(btrim(p_rights_reference)) not between 1 and 1024 then raise exception 'own_data_invalid_review'; end if;
  perform public.merchant_assert_active_admin(p_admin_id);
  select * into m from public.place_registry_master where id=p_registry_id for update;
  if not found then raise exception 'own_data_registry_missing'; end if;
  select * into receipt from own_data_private.publication_receipts where request_id=p_request_id;
  if found then
    if receipt.registry_id<>p_registry_id or receipt.source_sha256<>p_expected_sha256
      or receipt.rights_reference<>p_rights_reference or receipt.actor_admin_id<>p_admin_id then
      raise exception 'own_data_idempotency_conflict'; end if;
    return receipt.publication_id; -- A retry never reactivates a withdrawn head.
  end if;
  actual_hash := encode(sha256(convert_to(to_jsonb(m)::text,'UTF8')),'hex');
  if actual_hash<>p_expected_sha256 then raise exception 'own_data_stale_review'; end if;
  if m.registry_status<>'published' or m.business_status='permanently_closed' then
    raise exception 'own_data_not_publishable'; end if;
  insert into public.own_data_publications(registry_id,canonical_place_id,display_name,branch_name,address,
    latitude,longitude,primary_category,price_range,halal_status,business_status)
    values(m.id,m.canonical_place_id,m.display_name,m.branch_name,
      nullif(concat_ws(', ',m.address_line1,m.address_line2,m.city,m.postcode,m.state),''),
      m.latitude,m.longitude,m.primary_category,m.price_range,m.halal_status,m.business_status)
    returning publication_id into new_publication;
  insert into public.own_data_publication_heads(canonical_place_id,registry_id,publication_id,active)
    values(m.canonical_place_id,m.id,new_publication,true)
    on conflict(canonical_place_id) do update set publication_id=excluded.publication_id, active=true;
  insert into own_data_private.publication_receipts(request_id,registry_id,publication_id,source_sha256,rights_reference,actor_admin_id)
    values(p_request_id,m.id,new_publication,p_expected_sha256,p_rights_reference,p_admin_id);
  return new_publication;
end;
$$;

-- Bounded viewport search, canonical-ID keyset order, not distance ranking.
-- A crossing-antimeridian viewport must be split by the future map client.
create function public.own_data_area_v1(p_south double precision,p_north double precision,
  p_west double precision,p_east double precision,p_after text default '',p_limit integer default 50)
returns setof public.own_data_publications
language plpgsql stable security invoker set search_path = '' as $$
begin
  if p_south is null or p_north is null or p_west is null or p_east is null or p_limit is null or p_after is null
    or not(p_south>=-90 and p_north<=90 and p_west>=-180 and p_east<=180
      and p_north>p_south and p_east>p_west and p_north-p_south<=1 and p_east-p_west<=1)
    or p_limit not between 1 and 100 or length(p_after)>256 then raise exception 'own_data_invalid_viewport'; end if;
  return query select p.* from public.own_data_publications p
    where point(p.longitude,p.latitude) <@ box(point(p_west,p_south),point(p_east,p_north))
      and p.canonical_place_id collate "C">p_after collate "C" and exists (
        select 1 from public.own_data_publication_heads h where h.publication_id=p.publication_id and h.active)
    order by p.canonical_place_id collate "C" limit p_limit;
end;
$$;
create function public.own_data_detail_v1(p_canonical_place_id text)
returns setof public.own_data_publications language sql stable security invoker set search_path = '' as $$
  select p.* from public.own_data_publications p join public.own_data_publication_heads h
    on h.publication_id=p.publication_id and h.active
    where h.canonical_place_id=p_canonical_place_id limit 1;
$$;
revoke all on all functions in schema own_data_private from public,anon,authenticated;
revoke all on function public.own_data_review_v1(uuid),public.own_data_publish_v1(uuid,text,text,uuid,uuid),
  public.own_data_area_v1(double precision,double precision,double precision,double precision,text,integer),
  public.own_data_detail_v1(text) from public,anon,authenticated;
grant execute on function public.own_data_review_v1(uuid),public.own_data_publish_v1(uuid,text,text,uuid,uuid) to service_role;
grant execute on function public.own_data_area_v1(double precision,double precision,double precision,double precision,text,integer),
  public.own_data_detail_v1(text) to anon,authenticated,service_role;
grant execute on all functions in schema own_data_private to service_role;
commit;
