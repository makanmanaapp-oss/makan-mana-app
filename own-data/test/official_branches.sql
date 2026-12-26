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
create function pg_temp.br(n integer,p jsonb default '{}') returns jsonb language sql as $$ select jsonb_build_object(
  'id','00000000-0000-5000-8000-'||lpad(n::text,12,'0'),'name','Kopi '||n,'address','No '||n,'area','Ujian','postcode','40000',
  'lat',3.1+n*0.001,'lng',101.6,'category','Kopi','terms','kopi','confidence',0.95,'dataset','official:kopi.example.my','license','Official-Site')||p $$;
create function pg_temp.load(release text,variadic r jsonb[]) returns jsonb language sql as $$
  select public.own_data_official_load_v1('00000000-0000-4000-8000-000000000001',release,to_jsonb(r)) $$;
create function pg_temp.show() returns integer language sql as $$ select public.own_data_source_show_v1('00000000-0000-4000-8000-000000000001','Ujian',true) $$;
create function pg_temp.ids() returns text language sql as $$
  select string_agg(ltrim(right(canonical_place_id,12),'0')||left(review_state,1),',') from public.own_data_area_v2(3,3.5,101.5,102) $$;
insert into auth.users(id,email) values('00000000-0000-4000-8000-000000000001','admin@example.test'),('00000000-0000-4000-8000-000000000002','support@example.test');
insert into public.admin_profiles(id,email,role,status) values ('00000000-0000-4000-8000-000000000001','admin@example.test','admin','active'),
  ('00000000-0000-4000-8000-000000000002','support@example.test','support','active') on conflict(id) do update set role=excluded.role,status=excluded.status;

set local role service_role;
select pg_temp.ok(pg_temp.load('2026-12-19.0',pg_temp.br(1),pg_temp.br(2),pg_temp.br(3,'{"dataset":"official:roti.example.my"}'))='{"new":3,"rows":3,"withdrawn":0}','load');
set local role anon;
select pg_temp.ok(pg_temp.ids() is null,'nothing is public after loading');
select pg_temp.fails('select public.own_data_official_load_v1(null,'''',''[]'')','permission denied');
set local role authenticated;
select pg_temp.fails('select public.own_data_official_load_v1(null,'''',''[]'')','permission denied');
set local role service_role;
select pg_temp.ok(pg_temp.show()=3,'show');
set local role anon;
select pg_temp.ok(pg_temp.ids()='1s,2s,3s','public sees them, never as reviewed');
set local role service_role;
select pg_temp.fails($q$select public.own_data_official_load_v1('00000000-0000-4000-8000-000000000002','2026-12-19.0',jsonb_build_array(pg_temp.br(9)))$q$,'merchant_admin_required');
select pg_temp.fails($q$select pg_temp.load('2026-12-19.0',pg_temp.br(9,'{"dataset":"meta"}'))$q$,'own_data_source_invalid');
select pg_temp.fails($q$select pg_temp.load('2026-12-19.0',pg_temp.br(9,'{"dataset":null}'))$q$,'own_data_source_invalid');
select pg_temp.fails($q$select pg_temp.load('2026-12-19.0',pg_temp.br(9,'{"license":"Google"}'))$q$,'license');
select pg_temp.fails($q$select public.own_data_source_load_v1('00000000-0000-4000-8000-000000000001','2026-12-19.0',jsonb_build_array(pg_temp.br(9,'{"license":"Owner-List"}')))$q$,'license');
select pg_temp.ok((public.own_data_source_load_v1('00000000-0000-4000-8000-000000000001','2026-12-19.0',
  jsonb_build_array(pg_temp.br(99,'{"license":"Owner-List","dataset":"list:zus-coffee","area":"Lain","state":"Johor"}')))->>'new')::integer=1,'a list from the owner is accepted under its own label');
select pg_temp.fails($q$select public.own_data_source_load_v1('00000000-0000-4000-8000-000000000001','2026-12-19.0',jsonb_build_array(pg_temp.br(9,'{"dataset":"meta"}')))$q$,'license');
select pg_temp.fails($q$select public.own_data_official_load_v1('00000000-0000-4000-8000-000000000001','2026-12-19.0','[]')$q$,'own_data_source_invalid');

-- The website drops branch 2. Another website's branch is not touched.
select pg_temp.ok(pg_temp.load('2027-01-20.0',pg_temp.br(1))='{"new":0,"rows":1,"withdrawn":1}','a dropped branch is withdrawn');
select pg_temp.ok(pg_temp.show()=2 and pg_temp.ids()='1s,3s','and stays off when the area is shown again');
select pg_temp.ok(pg_temp.load('2027-02-17.0',pg_temp.br(1),pg_temp.br(2))->>'new'='0' and pg_temp.show()=3,'it returns when the website lists it again');
select public.own_data_source_reject_v1('00000000-0000-4000-8000-000000000001','src-00000000-0000-5000-8000-000000000001',true);
select pg_temp.ok(pg_temp.load('2027-03-17.0',pg_temp.br(1),pg_temp.br(2)) is not null and pg_temp.show()=2,'an admin rejection survives');
select pg_temp.ok((select count(*)=1 from public.audit_logs where action='own_data_source.withdrawn'),'withdrawal is in the audit log');

create temp table t as select public.own_data_source_promote_v1('00000000-0000-4000-8000-000000000001','src-00000000-0000-5000-8000-000000000002') id;
select pg_temp.ok((select registry_status='draft' and halal_status='unknown' and source_snapshot->>'rights_reference' like 'Laman rasmi kopi.example.my %'
  from public.place_registry_master m join t using(id)),'a draft names the website it came from');
reset role;
rollback;
