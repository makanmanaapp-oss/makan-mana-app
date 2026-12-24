-- Bulk intake of our own shop list. Additive overlay; no data is inserted here.
--
--   create  -> rows wait in a private table, nothing public changes
--   check   -> every row is reported as ready / error / duplicate
--   apply   -> ready rows become DRAFT master rows through the existing audited
--              control_center_place_registry_save
--
-- An import never publishes and never assigns a canonical ID: the existing
-- Control Center publish command remains the only issuer of both.
begin;

create table own_data_private.place_import_batches (
  id uuid primary key default gen_random_uuid(),
  request_id uuid not null unique,
  label text not null check (length(btrim(label)) between 1 and 200),
  rights_reference text not null check (length(btrim(rights_reference)) between 8 and 1024),
  rows_sha256 text not null,
  created_by uuid not null references public.admin_profiles(id),
  created_at timestamptz not null default clock_timestamp()
);
create table own_data_private.place_import_rows (
  batch_id uuid not null references own_data_private.place_import_batches(id),
  row_number integer not null check (row_number between 1 and 1000),
  input jsonb not null check (jsonb_typeof(input)='object'),
  decision text not null default 'pending' check (decision in ('pending','not_duplicate','skip')),
  decided_by uuid references public.admin_profiles(id),
  registry_id uuid unique references public.place_registry_master(id),
  imported_at timestamptz,
  primary key (batch_id,row_number),
  check ((registry_id is null)=(imported_at is null)),
  check ((decision='pending')=(decided_by is null))
);
alter table own_data_private.place_import_batches enable row level security;
alter table own_data_private.place_import_rows enable row level security;
revoke all on own_data_private.place_import_batches,own_data_private.place_import_rows from public,anon,authenticated;
grant select,insert on own_data_private.place_import_batches,own_data_private.place_import_rows to service_role;
grant update (decision,decided_by,registry_id,imported_at) on own_data_private.place_import_rows to service_role;

-- "Restoran Ali" and "RESTORAN  ALI." are the same name.
create function own_data_private.import_name_key(p text) returns text
language sql immutable security invoker set search_path = '' as $$
  select regexp_replace(lower(coalesce(p,'')),'[[:space:][:punct:]]+','','g');
$$;

create function own_data_private.import_metres(lat1 double precision,lng1 double precision,
  lat2 double precision,lng2 double precision) returns double precision
language sql immutable security invoker set search_path = '' as $$
  select 12742000*asin(least(1,sqrt(power(sin(radians(lat2-lat1)/2),2)
    +cos(radians(lat1))*cos(radians(lat2))*power(sin(radians(lng2-lng1)/2),2))));
$$;

-- All problems of one row, so a list can be corrected in a single pass.
-- CASE keeps each cast behind its own format check.
create function own_data_private.import_problems(r jsonb) returns text[]
language sql stable security invoker set search_path = '' as $$
  select array_remove(array[
    case when exists (select 1 from jsonb_each(r) e where e.key not in ('display_name','branch_name',
        'address_line1','locality','city','postcode','state','latitude','longitude','primary_category','cuisine_tags',
        'price_range','halal_status','halal_source','halal_verified_on','phone','instagram','tiktok',
        'business_status','data_source')
        or jsonb_typeof(e.value) not in ('string','null') or length(e.value#>>'{}')>500) then 'unknown_or_invalid_field' end,
    case when length(btrim(coalesce(r->>'display_name',''))) not between 1 and 200 then 'display_name_required' end,
    case when btrim(coalesce(r->>'address_line1',''))='' then 'address_required' end,
    case when btrim(coalesce(r->>'primary_category',''))='' then 'category_required' end,
    case when coalesce(r->>'state','') not in ('Johor','Kedah','Kelantan','Melaka','Negeri Sembilan','Pahang','Perak',
        'Perlis','Pulau Pinang','Sabah','Sarawak','Selangor','Terengganu','Kuala Lumpur','Labuan','Putrajaya')
      then 'state_invalid' end,
    case when coalesce(r->>'postcode','')<>'' and r->>'postcode' !~ '^[0-9]{5}$' then 'postcode_invalid' end,
    case when coalesce(r->>'latitude','') !~ '^[0-9]{1,3}\.[0-9]{4,12}$'
        or coalesce(r->>'longitude','') !~ '^[0-9]{1,3}\.[0-9]{4,12}$' then 'coordinates_required'
      when not ((r->>'latitude')::double precision between 0.8 and 7.6
        and (r->>'longitude')::double precision between 99.5 and 119.4) then 'coordinates_outside_malaysia' end,
    case when coalesce(r->>'price_range','unknown') not in ('budget','mid','premium','luxury','unknown') then 'price_invalid' end,
    case when coalesce(r->>'halal_status','unknown') not in ('verified_halal','muslim_owned','pork_free','not_halal','unknown')
        then 'halal_invalid'
      -- "Verified" needs the certificate reference and the day it was checked.
      when r->>'halal_status'='verified_halal' and (btrim(coalesce(r->>'halal_source',''))=''
        or coalesce(r->>'halal_verified_on','')='') then 'halal_evidence_required' end,
    case when coalesce(r->>'halal_verified_on','')='' then null
      when not pg_input_is_valid(r->>'halal_verified_on','date') or r->>'halal_verified_on' !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$'
        then 'halal_date_invalid'
      when (r->>'halal_verified_on')::date>current_date then 'halal_date_invalid' end,
    case when coalesce(r->>'business_status','active') not in ('active','temporarily_closed') then 'business_status_invalid' end,
    -- Own network only: nothing copied from a map or review provider.
    case when coalesce(r->>'data_source','') not in ('own_visit','owner_submitted') then 'data_source_invalid' end
  ],null);
$$;

create function public.own_data_import_create_v1(p_admin_id uuid,p_request_id uuid,p_label text,
  p_rights_reference text,p_rows jsonb) returns uuid
language plpgsql security invoker set search_path = '' as $$
declare b own_data_private.place_import_batches%rowtype; h text;
begin
  perform public.merchant_assert_active_admin(p_admin_id);
  if p_request_id is null or p_rows is null or jsonb_typeof(p_rows)<>'array' then
    raise exception 'own_data_import_invalid'; end if;
  if jsonb_array_length(p_rows) not between 1 and 1000
    or exists (select 1 from jsonb_array_elements(p_rows) e where jsonb_typeof(e)<>'object') then
    raise exception 'own_data_import_invalid'; end if;
  h := encode(sha256(convert_to(p_rows::text,'UTF8')),'hex');
  insert into own_data_private.place_import_batches(request_id,label,rights_reference,rows_sha256,created_by)
    values(p_request_id,p_label,p_rights_reference,h,p_admin_id)
    on conflict(request_id) do nothing returning * into b;
  if b.id is null then
    select * into b from own_data_private.place_import_batches where request_id=p_request_id;
    if b.rows_sha256<>h or b.label<>p_label or b.rights_reference<>p_rights_reference or b.created_by<>p_admin_id then
      raise exception 'own_data_idempotency_conflict'; end if;
    return b.id;
  end if;
  insert into own_data_private.place_import_rows(batch_id,row_number,input)
    select b.id,e.ordinality,e.value from jsonb_array_elements(p_rows) with ordinality e;
  return b.id;
end;
$$;

-- A shop counts as a possible duplicate when a shop of the same name is within
-- 200 m, or has the same name and address. It is reported, never merged.
create function public.own_data_import_check_v1(p_batch_id uuid)
returns table(row_number integer,display_name text,status text,problems text[],duplicate_of text)
language sql stable security invoker set search_path = '' as $$
  with r as materialized (
    select i.*,own_data_private.import_problems(i.input) as issues from own_data_private.place_import_rows i
    where i.batch_id=p_batch_id
  ), v as materialized (
    select r.row_number,r.registry_id,r.decision,own_data_private.import_name_key(r.input->>'display_name') as name_key,
      own_data_private.import_name_key(r.input->>'address_line1') as address_key,
      (r.input->>'latitude')::double precision as lat,(r.input->>'longitude')::double precision as lng
    from r where cardinality(r.issues)=0
  ), m as materialized ( -- normalise each existing name once, keep only names in this list
    select * from (select p.id,own_data_private.import_name_key(p.display_name) as name_key,p.address_line1,
      p.latitude,p.longitude from public.place_registry_master p where p.registry_status<>'archived') p
    where p.name_key in (select v.name_key from v)
  )
  select r.row_number,r.input->>'display_name',
    case when r.registry_id is not null then 'imported' when r.decision='skip' then 'skipped'
      when cardinality(r.issues)>0 then 'error'
      when d.ref is not null and r.decision<>'not_duplicate' then 'duplicate' else 'ready' end,
    r.issues,d.ref
  from r left join v on v.row_number=r.row_number
  left join lateral (
    select x.ref from (
      select 0 as o,'registry:'||m.id as ref from m
        where v.registry_id is null and m.name_key=v.name_key
          and (own_data_private.import_metres(m.latitude,m.longitude,v.lat,v.lng)<200
            or own_data_private.import_name_key(m.address_line1)=v.address_key)
      union all
      select w.row_number,'row:'||w.row_number from v w
        where v.registry_id is null and w.row_number<v.row_number and w.registry_id is null and w.decision<>'skip'
          and w.name_key=v.name_key
          and (own_data_private.import_metres(w.lat,w.lng,v.lat,v.lng)<200 or w.address_key=v.address_key)
    ) x order by x.o,x.ref limit 1
  ) d on true
  order by r.row_number;
$$;

create function public.own_data_import_decide_v1(p_batch_id uuid,p_row_number integer,p_decision text,p_admin_id uuid)
returns void language plpgsql security invoker set search_path = '' as $$
begin
  perform public.merchant_assert_active_admin(p_admin_id);
  if p_decision is null or p_decision not in ('not_duplicate','skip') then
    raise exception 'own_data_import_invalid_decision'; end if;
  update own_data_private.place_import_rows set decision=p_decision,decided_by=p_admin_id
    where batch_id=p_batch_id and row_number=p_row_number and registry_id is null;
  if not found then raise exception 'own_data_import_row_unavailable'; end if;
end;
$$;

-- Creates drafts for ready rows only. Safe to run again: finished rows are
-- skipped, and corrected or decided rows are picked up.
create function public.own_data_import_apply_v1(p_batch_id uuid,p_admin_id uuid) returns jsonb
language plpgsql security invoker set search_path = '' as $$
declare b own_data_private.place_import_batches%rowtype; c record; r jsonb; saved jsonb; made integer := 0;
begin
  perform public.merchant_assert_active_admin(p_admin_id);
  select * into b from own_data_private.place_import_batches where id=p_batch_id;
  if not found then raise exception 'own_data_import_missing'; end if;
  -- One import at a time, so two batches cannot both create the same shop.
  perform pg_advisory_xact_lock(hashtextextended('own_data_place_import',0));
  for c in select k.row_number from public.own_data_import_check_v1(p_batch_id) k where k.status='ready' loop
    select i.input into r from own_data_private.place_import_rows i
      where i.batch_id=p_batch_id and i.row_number=c.row_number;
    saved := public.control_center_place_registry_save(p_admin_id,jsonb_strip_nulls(jsonb_build_object(
      'official_name',btrim(r->>'display_name'),'display_name',btrim(r->>'display_name'),'branch_name',r->>'branch_name',
      'address_line1',r->>'address_line1','locality',r->>'locality','city',r->>'city','postcode',r->>'postcode',
      'state',r->>'state','latitude',r->>'latitude','longitude',r->>'longitude',
      'primary_category',r->>'primary_category',
      'cuisine_tags',(select coalesce(jsonb_agg(btrim(t)),'[]'::jsonb)
        from regexp_split_to_table(coalesce(r->>'cuisine_tags',''),';') t where btrim(t)<>''),
      'price_range',coalesce(nullif(r->>'price_range',''),'unknown'),
      'halal_status',coalesce(nullif(r->>'halal_status',''),'unknown'),'halal_source',r->>'halal_source',
      'halal_verified_at',nullif(r->>'halal_verified_on',''),
      'phone',r->>'phone','instagram',r->>'instagram','tiktok',r->>'tiktok',
      'business_status',coalesce(nullif(r->>'business_status',''),'active'),'registry_status','draft',
      'source_snapshot',jsonb_build_object('source','own_data_import','data_source',r->>'data_source',
        'rights_reference',b.rights_reference,'import_batch_id',b.id,'import_row',c.row_number)
    )),'Own data import: '||b.label);
    update own_data_private.place_import_rows set registry_id=(saved->>'id')::uuid,imported_at=clock_timestamp()
      where batch_id=p_batch_id and row_number=c.row_number;
    made := made+1;
  end loop;
  return jsonb_build_object('drafts_created',made,'rows',(select jsonb_object_agg(s.status,s.n) from
    (select k.status,count(*) n from public.own_data_import_check_v1(p_batch_id) k group by k.status) s));
end;
$$;

revoke all on function own_data_private.import_name_key(text),own_data_private.import_problems(jsonb),
  own_data_private.import_metres(double precision,double precision,double precision,double precision),
  public.own_data_import_create_v1(uuid,uuid,text,text,jsonb),public.own_data_import_check_v1(uuid),
  public.own_data_import_decide_v1(uuid,integer,text,uuid),public.own_data_import_apply_v1(uuid,uuid)
  from public,anon,authenticated;
grant execute on function own_data_private.import_name_key(text),own_data_private.import_problems(jsonb),
  own_data_private.import_metres(double precision,double precision,double precision,double precision),
  public.own_data_import_create_v1(uuid,uuid,text,text,jsonb),public.own_data_import_check_v1(uuid),
  public.own_data_import_decide_v1(uuid,integer,text,uuid),public.own_data_import_apply_v1(uuid,uuid)
  to service_role;
commit;
