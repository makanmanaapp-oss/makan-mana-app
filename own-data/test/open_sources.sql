-- Run like place_import_and_search.sql: disposable local database only.
begin;
create function pg_temp.ok(c boolean,what text) returns void language plpgsql as $$
begin if c is not true then raise exception 'FAILED: %',what; end if; raise notice 'ok: %',what; end $$;
create function pg_temp.fails(q text,expected text) returns void language plpgsql as $$
begin
  begin execute q; exception when others then
    if sqlerrm not like '%'||expected||'%' then raise exception 'FAILED: % gave %',q,sqlerrm; end if;
    raise notice 'ok: refused (%)',expected; return; end;
  raise exception 'FAILED: allowed %',q; end $$;
create function pg_temp.src(n integer,p jsonb default '{}') returns jsonb language sql as $$ select jsonb_build_object(
  'id','00000000-0000-4000-8000-'||lpad(n::text,12,'0'),'name','Kedai '||n,'address','No '||n,'area','Ujian','postcode','40000',
  'lat',3.1+n*0.001,'lng',101.6,'category','Kafe','terms','coffee shop','confidence',0.9,'dataset','meta','license','CDLA-Permissive-2.0')||p $$;
create function pg_temp.ids(term text default '') returns text language sql as $$
  select string_agg(ltrim(right(canonical_place_id,12),'0')||left(review_state,1),',') from public.own_data_area_v2(3,3.5,101.5,102,p_term=>term) $$;

insert into auth.users(id,email) values('00000000-0000-4000-8000-000000000001','admin@example.test'),
  ('00000000-0000-4000-8000-000000000002','support@example.test');
insert into public.admin_profiles(id,email,role,status) values
  ('00000000-0000-4000-8000-000000000001','admin@example.test','admin','active'),
  ('00000000-0000-4000-8000-000000000002','support@example.test','support','active')
  on conflict(id) do update set role=excluded.role,status=excluded.status;

set local role service_role;
select pg_temp.ok(public.own_data_source_load_v1('00000000-0000-4000-8000-000000000001','2026-12-16.0',jsonb_build_array(
  pg_temp.src(1),pg_temp.src(2,'{"confidence":0.4}'),pg_temp.src(3),pg_temp.src(4,'{"name":"Nasi 100% Sedap"}'),pg_temp.src(5)))='{"new":5,"rows":5}','load');
set local role anon;
select pg_temp.ok(pg_temp.ids() is null,'nothing is public after loading');
set local role service_role;
select pg_temp.ok(public.own_data_source_show_v1('00000000-0000-4000-8000-000000000001','Ujian',true)=4,'show skips weak rows');
set local role anon;
select pg_temp.ok(pg_temp.ids()='1s,3s,4s,5s','public sees them, marked as source');
select pg_temp.ok((select bool_and(halal_status='unknown' and price_range is null) from public.own_data_area_v2(3,3.5,101.5,102)),'halal and price never guessed');
select pg_temp.ok(pg_temp.ids('coffee')='1s,3s,4s,5s' and pg_temp.ids('ujian kafe')='1s,3s,4s,5s' and pg_temp.ids('100%')='4s' and pg_temp.ids('%')='4s','search by type, area and literal text');
select pg_temp.ok((select count(*)=0 from public.own_data_area_v2(3,3.5,101.5,102,p_verified_halal=>true)),'halal filter excludes unverified');
select pg_temp.ok((select count(*)=0 from public.own_data_area_v2(3,3.5,101.5,102,p_price_range=>'budget')),'price filter excludes unverified');
select pg_temp.ok((select string_agg(right(canonical_place_id,1),'') from public.own_data_area_v2(3,3.5,101.5,102,'src-00000000-0000-4000-8000-000000000003',1))='4','paging');
select pg_temp.ok((select count(*)=0 from public.own_data_detail_v2('src-00000000-0000-4000-8000-000000000002')),'hidden row has no detail');
select pg_temp.fails('update public.own_data_source_places set status=''visible''','permission denied');
select pg_temp.fails('select public.own_data_source_summary_v1()','permission denied');
select pg_temp.fails('select public.own_data_source_load_v1(null,'''',''[]'')','permission denied');
set local role authenticated;
select pg_temp.fails('select public.own_data_source_show_v1(null,''Ujian'',true)','permission denied');

set local role service_role;
select pg_temp.fails($q$select public.own_data_source_show_v1('00000000-0000-4000-8000-000000000002','Ujian',true)$q$,'merchant_admin_required');
select pg_temp.fails($q$select public.own_data_source_load_v1('00000000-0000-4000-8000-000000000001','2026-12-16.0',jsonb_build_array(pg_temp.src(9,'{"license":"Google"}')))$q$,'license');
select pg_temp.fails($q$select public.own_data_source_load_v1('00000000-0000-4000-8000-000000000001','2026-12-16.0',jsonb_build_array(pg_temp.src(9,'{"lat":13.7}')))$q$,'latitude');
-- A rejected shop stays rejected through a reload and a new "show".
select public.own_data_source_reject_v1('00000000-0000-4000-8000-000000000001','src-00000000-0000-4000-8000-000000000005',true);
select pg_temp.ok(public.own_data_source_load_v1('00000000-0000-4000-8000-000000000001','2027-01-20.0',jsonb_build_array(pg_temp.src(1,'{"name":"Kedai Satu"}'),pg_temp.src(5)))->>'new'='0','reload updates');
select pg_temp.ok(public.own_data_source_show_v1('00000000-0000-4000-8000-000000000001','Ujian',true)=3,'rejected stays off');
select pg_temp.ok((select display_name='Kedai Satu' and status='visible' from public.own_data_source_places where source_place_id like '%1'),'reload refreshes facts, keeps status');

-- Promote -> draft -> publish.
create temp table t as select public.own_data_source_promote_v1('00000000-0000-4000-8000-000000000001','src-00000000-0000-4000-8000-000000000001') id;
select pg_temp.ok((select id from t)=public.own_data_source_promote_v1('00000000-0000-4000-8000-000000000001','src-00000000-0000-4000-8000-000000000001'),'promoting twice makes one draft');
select pg_temp.ok((select registry_status='draft' and halal_status='unknown' and canonical_place_id is null and source_snapshot->>'license'='CDLA-Permissive-2.0'
  from public.place_registry_master m join t using(id)),'draft keeps its licence');
reset role;
update public.place_registry_master set registry_status='published',canonical_place_id='CCM-000000000001',published_at=now(),halal_status='muslim_owned' where id=(select id from t);
set local role service_role;
select public.own_data_publish_v1(id,public.own_data_review_v1(id)->>'source_sha256','Lawatan','00000000-0000-4000-8000-000000000001',gen_random_uuid()) from t;
set local role anon;
select pg_temp.ok(pg_temp.ids()='1r,3s,4s','reviewed place replaces its source');
select pg_temp.ok((select review_state='reviewed' and halal_status='muslim_owned' and canonical_place_id like 'src-%' from public.own_data_detail_v2('src-00000000-0000-4000-8000-000000000001')),'old bookmark leads to the reviewed facts');
reset role;
update public.place_registry_master set registry_status='draft' where id=(select id from t);
set local role service_role;
select public.own_data_source_show_v1('00000000-0000-4000-8000-000000000001','Ujian',true);
set local role anon;
select pg_temp.ok(pg_temp.ids()='3s,4s','unpublishing does not bring the unverified copy back');
select pg_temp.ok((select count(*)=0 from public.own_data_detail_v2('src-00000000-0000-4000-8000-000000000001')),'and its detail is gone too');
reset role;
-- A draft from a source that turns out to be closed.
set local role service_role;
create temp table t3 as select public.own_data_source_promote_v1('00000000-0000-4000-8000-000000000001','src-00000000-0000-4000-8000-000000000003') id;
reset role;
update public.place_registry_master set business_status='permanently_closed' where id=(select id from t3);
set local role service_role;
select pg_temp.ok(public.own_data_source_show_v1('00000000-0000-4000-8000-000000000001','Ujian',true)=1,'closed shop leaves the map');
select pg_temp.ok(public.own_data_source_show_v1('00000000-0000-4000-8000-000000000001','Ujian',false)=0,'hide an area');
-- OpenStreetMap rows must name their object, and a draft keeps the credit.
create function pg_temp.osm(n integer,ds text,lic text) returns jsonb language sql as $$ select public.own_data_source_load_v1('00000000-0000-4000-8000-000000000001','2026-12-26.0',jsonb_build_array(
  jsonb_build_object('id','00000000-0000-5000-8000-'||lpad(n::text,12,'0'),'name','Mamak OSM '||n,'address','','area','Ujian OSM','state','Perak','postcode','','lat',4.6+n*0.01,'lng',101.1,
    'category','Mamak','terms','mamak','confidence',0.6,'dataset',ds,'license',lic,'night','type'))) $$;
select pg_temp.osm(1,'openstreetmap:node/123','ODbL-1.0'),pg_temp.osm(2,'openstreetmap:way/9','ODbL-1.0');
do $$ declare c text[]; begin
  foreach c slice 1 in array array[['openstreetmap','ODbL-1.0'],['openstreetmap:node/0','ODbL-1.0'],['meta','ODbL-1.0'],['openstreetmap:node/5','CC-BY-SA-4.0'],['meta','ODbL-1.0 AND CC0-1.0']] loop
    begin perform pg_temp.osm(3,c[1],c[2]); raise exception 'FAILED: allowed %',c; exception when check_violation then raise notice 'ok: refused %',c; end;
  end loop; end $$;
select pg_temp.ok(public.own_data_source_show_v1('00000000-0000-4000-8000-000000000001','Ujian OSM',true)=2,'OpenStreetMap shops can be shown');
create temp table t4 as select public.own_data_source_promote_v1('00000000-0000-4000-8000-000000000001','src-00000000-0000-5000-8000-000000000001') id;
reset role;
select pg_temp.ok((select source_snapshot->>'rights_reference'='© OpenStreetMap contributors 2026-12-26.0 (node/123, ODbL-1.0)' and state='Perak' from public.place_registry_master where id=(select id from t4)),'a draft from OpenStreetMap keeps the credit');
set local role service_role;
select pg_temp.ok((select count(*)>=8 from public.audit_logs where action like 'own_data_source.%'),'every change is in the audit log');
reset role;
rollback;
