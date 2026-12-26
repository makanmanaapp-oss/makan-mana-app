-- Run like open_sources.sql: disposable local database only.
begin;
create function pg_temp.ok(c boolean,what text) returns void language plpgsql as $$
begin if c is not true then raise exception 'FAILED: %',what; end if; raise notice 'ok: %',what; end $$;
create function pg_temp.fails(q text,expected text) returns void language plpgsql as $$
begin
  begin execute q; exception when others then
    if sqlerrm not like '%'||expected||'%' then raise exception 'FAILED: % gave %',q,sqlerrm; end if;
    raise notice 'ok: refused (%)',expected; return; end;
  raise exception 'FAILED: allowed %',q; end $$;
-- Shop n is n*99 m north of 3.10,101.60.
create function pg_temp.src(n integer,p jsonb default '{}') returns jsonb language sql as $$ select jsonb_build_object(
  'id','00000000-0000-4000-8000-'||lpad(n::text,12,'0'),'name','Kedai '||n,'address','No '||n,'area','Ujian','postcode','40000',
  'lat',3.1+n*99/111194.9,'lng',101.6,'category','Kafe','terms','coffee shop','confidence',0.9,'dataset','meta','license','CDLA-Permissive-2.0')||p $$;
create function pg_temp.ids(r double precision default 3000,l integer default 120,term text default '',seed text default null) returns text language sql as $$
  select string_agg(ltrim(right(canonical_place_id,12),'0'),',' order by o) from public.own_data_nearby_v1(3.1,101.6,r,l,term,seed)
    with ordinality x(a,canonical_place_id,b,c,d,e,f,g,h,i,j,k,m,n,o) $$;

insert into auth.users(id,email) values('00000000-0000-4000-8000-000000000001','admin@example.test');
insert into public.admin_profiles(id,email,role,status) values('00000000-0000-4000-8000-000000000001','admin@example.test','admin','active')
  on conflict(id) do update set role=excluded.role,status=excluded.status;
set local role service_role;
select public.own_data_source_load_v1('00000000-0000-4000-8000-000000000001','2026-12-16.0',
  (select jsonb_agg(pg_temp.src(n,case n when 7 then '{"name":"Nasi 100% Sedap","category":"Mamak","terms":"restaurant"}'::jsonb
    when 40 then '{"name":"Nasi Jauh"}'::jsonb when 5 then '{"confidence":0.3}'::jsonb else '{}'::jsonb end)) from generate_series(1,60) n));
select public.own_data_source_show_v1('00000000-0000-4000-8000-000000000001','Ujian',true);

set local role anon;
select pg_temp.ok(pg_temp.ids(1000)='1,2,3,4,6,7,8,9,10','within the radius, nearest first, hidden shop left out');
select pg_temp.ok((select count(*)=29 and max(distance_m)<=3000 and min(distance_m) between 98 and 100 from public.own_data_nearby_v1(3.1,101.6)),'distance in metres');
select pg_temp.ok((select bool_and(halal_status='unknown' and price_range is null and review_state='source') from public.own_data_nearby_v1(3.1,101.6)),'nothing guessed');
select pg_temp.ok(pg_temp.ids(3000,4)='1,2,3,4','limit keeps the nearest');
select pg_temp.ok(pg_temp.ids(3000,120,'nasi')='7' and pg_temp.ids(3000,120,'100%')='7' and pg_temp.ids(3000,120,'mamak ujian')='7' and pg_temp.ids(1000,2,'coffee')='1,2','search inside the radius');
select pg_temp.ok(pg_temp.ids(null,120,'nasi')='7,40','search with no radius limit');
select pg_temp.ok((select string_agg(display_name,',') from public.own_data_nearby_v1(null,null,null,1,'nasi jauh'))='Nasi Jauh'
  and (select bool_and(distance_m is null) from public.own_data_nearby_v1(null,null,null,20,'nasi')),'search without a point');
-- 50 shops in 5.2 km; ask for 10: the nearest 5, then 5 picked by the seed.
select pg_temp.ok(pg_temp.ids(5200,10,'','a') like '1,2,3,4,6,%' and pg_temp.ids(5200,10,'','a')=pg_temp.ids(5200,10,'','a')
  and pg_temp.ids(5200,10,'','a')<>pg_temp.ids(5200,10,'','b'),'the seed varies the far half only');
select pg_temp.ok((select count(distinct canonical_place_id)=10 from public.own_data_nearby_v1(3.1,101.6,5200,10,'','a')),'no shop twice');
select pg_temp.fails('select public.own_data_nearby_v1(3.1,101.6,3000,301)','invalid_filter');
select pg_temp.fails('select public.own_data_nearby_v1(3.1,101.6,60000)','invalid_viewport');
select pg_temp.fails('select public.own_data_nearby_v1(3.1,101.6,null)','invalid_filter');
select pg_temp.fails('select public.own_data_nearby_v1(3.1,null)','invalid_filter');
select pg_temp.fails('select public.own_data_nearby_v1(''NaN'',101.6)','invalid_viewport');
select pg_temp.fails('select public.own_data_nearby_v1(null,null,null,20,'' '')','invalid_filter');
reset role;

-- Shop 5 is a weak record (0.3). Once its area is shown that low, it comes after every surer shop.
set local role service_role;
select public.own_data_source_show_v1('00000000-0000-4000-8000-000000000001','Ujian',true,0.3);
set local role anon;
select pg_temp.ok(pg_temp.ids(1000)='1,2,3,4,6,7,8,9,10,5' and pg_temp.ids(1000,9)='1,2,3,4,6,7,8,9,10','a weak record goes last');
select pg_temp.ok(pg_temp.ids(1000,120,'kafe')='1,2,3,4,6,8,9,10,5' and pg_temp.ids(1000,120,'kedai 5')='5','but a search still finds it');
select pg_temp.ok(pg_temp.ids(5200,60,'','a') like '%,5','also when the far half is picked by the seed');
reset role;

-- A reviewed shop replaces its source and always comes first.
set local role service_role;
create temp table t as select public.own_data_source_promote_v1('00000000-0000-4000-8000-000000000001','src-00000000-0000-4000-8000-000000000020') id;
reset role;
update public.place_registry_master set registry_status='published',canonical_place_id='CCM-000000000020',published_at=now(),halal_status='muslim_owned' where id=(select id from t);
set local role service_role;
select public.own_data_publish_v1(id,public.own_data_review_v1(id)->>'source_sha256','Lawatan','00000000-0000-4000-8000-000000000001',gen_random_uuid()) from t;
set local role anon;
select pg_temp.ok(pg_temp.ids(3000,3)='20,1,2' and pg_temp.ids(3000,4,'','a') like '20,1,2,%','reviewed shop first');
select pg_temp.ok((select count(*)=1 and bool_and(review_state='reviewed' and halal_status='muslim_owned') from public.own_data_nearby_v1(3.1,101.6,3000,120,'kedai 20')),'and only once');
reset role;
rollback;
