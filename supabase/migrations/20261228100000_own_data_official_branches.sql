-- Branches taken from a restaurant chain's own website (ambil_cawangan.py). They
-- sit beside the open-data shops and follow the same rules: hidden until shown,
-- labelled "source", never called verified, rejected rows stay rejected.
--
-- "Official-Site" is not an open licence. It says the row holds plain facts (name,
-- address, position) the chain publishes about its own branch, and nothing else.
begin;

alter table public.own_data_source_places drop constraint own_data_source_places_license_check;
alter table public.own_data_source_places add constraint own_data_source_places_license_check check (
  license ~ '^(CDLA-Permissive-2\.0|Apache-2\.0|CC0-1\.0)( AND (CDLA-Permissive-2\.0|Apache-2\.0|CC0-1\.0))*$'
  or (license='Official-Site' and dataset ~ '^official:[a-z0-9-]+(\.[a-z0-9-]+)+$'));

-- Loads the "places" of cawangan-rasmi.json. A branch the same website no longer
-- lists goes back to hidden, below the confidence that is ever shown.
create function public.own_data_official_load_v1(p_admin_id uuid,p_release text,p_rows jsonb) returns jsonb
language plpgsql security invoker set search_path = '' as $$
declare v_done jsonb; v_gone integer;
begin
  perform public.merchant_assert_active_admin(p_admin_id);
  if jsonb_typeof(p_rows) is distinct from 'array'
    or exists (select 1 from jsonb_array_elements(p_rows) r where (r.value->>'dataset') is null or r.value->>'dataset' not like 'official:%') then
    raise exception 'own_data_source_invalid'; end if;
  v_done := public.own_data_source_load_v1(p_admin_id,p_release,p_rows);
  update public.own_data_source_places s set confidence=0.1,status='hidden'
    where s.dataset in (select r.value->>'dataset' from jsonb_array_elements(p_rows) r) and s.status in ('hidden','visible')
      and s.source_place_id not in (select 'src-'||(r.value->>'id') from jsonb_array_elements(p_rows) r);
  get diagnostics v_gone = row_count;
  if v_gone>0 then perform own_data_private.source_audit(p_admin_id,'withdrawn',p_release,jsonb_build_object('rows',v_gone)); end if;
  return v_done||jsonb_build_object('withdrawn',v_gone);
end;
$$;

-- Same as before, except that the draft names the chain's website as its source.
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
    'state','Selangor','latitude',s.latitude::text,'longitude',s.longitude::text,'primary_category',s.primary_category,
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

revoke all on function public.own_data_official_load_v1(uuid,text,jsonb) from public,anon,authenticated;
grant execute on function public.own_data_official_load_v1(uuid,text,jsonb) to service_role;
commit;
