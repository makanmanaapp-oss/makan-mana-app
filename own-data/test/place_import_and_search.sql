-- Run against a DISPOSABLE local database that has the Control Center
-- migrations and this repository's supabase/migrations applied:
--   psql -v ON_ERROR_STOP=1 -d <local db> -f own-data/test/place_import_and_search.sql
-- Synthetic data only; everything is rolled back.
begin;
create function pg_temp.ok(c boolean,what text) returns void language plpgsql as $$
begin if c is not true then raise exception 'FAILED: %',what; end if; raise notice 'ok: %',what; end $$;
create function pg_temp.fails(q text,expected text) returns void language plpgsql as $$
begin
  begin execute q; exception when others then
    if sqlerrm not like '%'||expected||'%' then raise exception 'FAILED: % gave %',q,sqlerrm; end if;
    raise notice 'ok: refused (%)',expected; return; end;
  raise exception 'FAILED: allowed %',q; end $$;
create function pg_temp.shop(p jsonb) returns jsonb language sql as $$ select jsonb_build_object('display_name','Warung A',
  'address_line1','No 1, Jalan X','state','Selangor','latitude','3.1000','longitude','101.6000',
  'primary_category','Melayu','data_source','own_visit')||p $$;

insert into auth.users(id,email) values('00000000-0000-4000-8000-000000000001','admin@example.test'),
  ('00000000-0000-4000-8000-000000000002','support@example.test');
insert into public.admin_profiles(id,email,role,status) values
  ('00000000-0000-4000-8000-000000000001','admin@example.test','admin','active'),
  ('00000000-0000-4000-8000-000000000002','support@example.test','support','active')
  on conflict(id) do update set role=excluded.role,status=excluded.status;
create temp table base as select count(*) n from public.place_registry_master;
create temp table t(batch uuid);
grant all on t,base to service_role;

set local role service_role;
insert into t select public.own_data_import_create_v1('00000000-0000-4000-8000-000000000001',
  '10000000-0000-4000-8000-000000000001','ujian','Lawatan pasukan',jsonb_build_array(
  pg_temp.shop('{"price_range":"budget","cuisine_tags":"nasi; sambal"}'),
  pg_temp.shop('{"display_name":"WARUNG  A.","address_line1":"Lain","latitude":"3.1005"}'),  -- ~56 m
  pg_temp.shop('{"display_name":"Warung A","address_line1":"Cawangan jauh","latitude":"3.2000"}'), -- ~11 km
  pg_temp.shop('{"display_name":"B","halal_status":"verified_halal"}'),
  pg_temp.shop('{"display_name":"C","data_source":"google"}'),
  pg_temp.shop('{"display_name":"D","halal_verified_on":"2027-02-31"}'),
  pg_temp.shop('{"display_name":"E","latitude":"abc"}'),
  pg_temp.shop('{"display_name":"F","registry_status":"published"}'),
  pg_temp.shop('{"display_name":"G","halal_status":"verified_halal","halal_source":"SIJIL-UJIAN","halal_verified_on":"2026-01-31"}')));
select pg_temp.ok((select array_agg(status order by row_number) from t,public.own_data_import_check_v1(batch))
  =array['ready','duplicate','ready','error','error','error','error','error','ready'],'row statuses');
select pg_temp.ok((select problems from t,public.own_data_import_check_v1(batch) where row_number=8)
  =array['unknown_or_invalid_field'],'a list cannot set published');
select pg_temp.ok((public.own_data_import_apply_v1((select batch from t),'00000000-0000-4000-8000-000000000001')
  ->>'drafts_created')='3','three drafts');
select pg_temp.ok((public.own_data_import_apply_v1((select batch from t),'00000000-0000-4000-8000-000000000001')
  ->>'drafts_created')='0','second apply creates nothing');
select pg_temp.ok((select count(*)=3 and bool_and(m.registry_status='draft' and m.canonical_place_id is null
  and m.published_at is null and m.source_snapshot->>'source'='own_data_import') from public.place_registry_master m
  join own_data_private.place_import_rows r on r.registry_id=m.id),'imports are drafts without canonical ID');
select pg_temp.ok((select cuisine_tags='["nasi","sambal"]'::jsonb from public.place_registry_master m
  join own_data_private.place_import_rows r on r.registry_id=m.id where r.row_number=1),'tags split');
select public.own_data_import_decide_v1((select batch from t),2,'not_duplicate','00000000-0000-4000-8000-000000000001');
select pg_temp.ok((public.own_data_import_apply_v1((select batch from t),'00000000-0000-4000-8000-000000000001')
  ->>'drafts_created')='1','a person can clear a false duplicate');
select pg_temp.fails($q$select public.own_data_import_create_v1('00000000-0000-4000-8000-000000000001',
  '10000000-0000-4000-8000-000000000001','ujian','Lawatan pasukan','[{}]')$q$,'own_data_idempotency_conflict');
select pg_temp.fails($q$select public.own_data_import_apply_v1((select batch from t),
  '00000000-0000-4000-8000-000000000002')$q$,'merchant_admin_required');
reset role;
select pg_temp.ok((select count(*) from public.place_registry_master)=(select n+4 from base),'nothing else created');
select pg_temp.ok((select count(*)=0 from public.own_data_publications),'nothing published');

-- Publish through the existing reviewed path. Setting the status directly
-- stands in for the Control Center publish command.
update public.place_registry_master m set registry_status='published',canonical_place_id='CCM-'||r.row_number,published_at=now()
  from own_data_private.place_import_rows r where r.registry_id=m.id and r.row_number in (1,3,9);
set local role service_role;
select public.own_data_publish_v1(m.id,public.own_data_review_v1(m.id)->>'source_sha256','Lawatan pasukan',
  '00000000-0000-4000-8000-000000000001',gen_random_uuid())
  from public.place_registry_master m where m.canonical_place_id like 'CCM-_';
reset role;

set local role anon;
select pg_temp.ok((select array_agg(canonical_place_id) from public.own_data_search_area_v1(3,3.5,101.5,102))
  =array['CCM-1','CCM-3','CCM-9'],'public sees the published three only');
select pg_temp.ok((select array_agg(canonical_place_id) from public.own_data_search_area_v1(3,3.5,101.5,102,'CCM-1',1))
  =array['CCM-3'],'paging');
select pg_temp.ok((select array_agg(canonical_place_id) from public.own_data_search_area_v1(3,3.5,101.5,102,p_term=>' jauh  WARUNG '))
  =array['CCM-3'],'words in any order');
select pg_temp.ok((select count(*)=0 from public.own_data_search_area_v1(3,3.5,101.5,102,p_term=>'%')),'percent is literal');
select pg_temp.ok((select count(*)=0 from public.own_data_search_area_v1(3,3.5,101.5,102,p_term=>'warung_a')),'underscore is literal');
select pg_temp.ok((select array_agg(canonical_place_id) from public.own_data_search_area_v1(3,3.5,101.5,102,p_price_range=>'budget'))
  =array['CCM-1'],'price filter');
select pg_temp.ok((select array_agg(canonical_place_id) from public.own_data_search_area_v1(3,3.5,101.5,102,p_verified_halal=>true))
  =array['CCM-9'],'halal filter');
select pg_temp.fails('select public.own_data_search_area_v1(3,5,101,102)','own_data_invalid_viewport');
select pg_temp.fails($q$select public.own_data_search_area_v1(3,3.5,101.5,102,p_price_range=>'x')$q$,'own_data_invalid_filter');
select pg_temp.fails('select * from own_data_private.place_import_rows','permission denied');
select pg_temp.fails($q$select public.own_data_import_create_v1(null,null,'','','[]')$q$,'permission denied');
select pg_temp.fails('select * from public.own_data_import_check_v1(gen_random_uuid())','permission denied');
select pg_temp.fails('delete from public.own_data_publications','permission denied');
reset role;
set local role authenticated;
select pg_temp.fails('select public.own_data_import_apply_v1(gen_random_uuid(),gen_random_uuid())','permission denied');
select pg_temp.fails('select * from own_data_private.place_import_batches','permission denied');
reset role;
rollback;
