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
create function pg_temp.r(n integer,p jsonb default '{}') returns jsonb language sql as $$ select jsonb_build_object(
  'id','00000000-0000-4000-8000-'||lpad(n::text,12,'0'),'name','Kedai '||n,'address','No '||n,'area','Kota Bharu','state','Kelantan','postcode','15000',
  'lat',6.1+n*0.001,'lng',102.2,'category','Restoran','terms','','confidence',0.9,'dataset','meta','license','CDLA-Permissive-2.0')||p $$;
create function pg_temp.id(n integer) returns text language sql as $$ select 'src-00000000-0000-4000-8000-'||lpad(n::text,12,'0') $$;
create function pg_temp.week(monday jsonb,rest jsonb default 'null') returns jsonb language sql as $$ select jsonb_build_array(monday,rest,rest,rest,rest,rest,rest) $$;
-- Each shop with the first letter of its evidence, nearest first.
create function pg_temp.night(p_day integer,p_confirmed boolean default false,p_radius double precision default 10000,p_limit integer default 50,p_offset integer default 0) returns text
language sql as $$ select string_agg(ltrim(right(canonical_place_id,12),'0')||left(night_evidence,1),',' order by distance_m)
  from public.own_data_night_v1(6.1,102.2,p_radius,p_limit,p_offset,p_confirmed,p_day) $$;
create function pg_temp.map(p_day integer,p_term text default '',p_halal boolean default false,p_after text default '',p_limit integer default 50) returns text
language sql as $$ select string_agg(ltrim(right(canonical_place_id,12),'0'),',' order by canonical_place_id collate "C")
  from public.own_data_area_v2(6,6.5,102,102.5,p_after,p_limit,p_term,null,p_halal,true,p_day) $$;
insert into auth.users(id,email) values('00000000-0000-4000-8000-000000000001','admin@example.test');
insert into public.admin_profiles(id,email,role,status) values ('00000000-0000-4000-8000-000000000001','admin@example.test','admin','active')
  on conflict(id) do update set role=excluded.role,status=excluded.status;

select pg_temp.ok(public.own_data_open_late_v1('[[[1080,1560]],[[0,1440]],[[360,1440]],[],null,[[600,840],[1080,1441]],[[600,1320]]]',d)
  is not distinct from (array[true,true,false,false,null,true,false])[d+1],'open late, day '||d) from generate_series(0,6) d;
select pg_temp.ok(public.own_data_open_late_v1(null,0) is null and public.own_data_night_day_v1() between 0 and 6,'no hours is not known');

set local role service_role;
select pg_temp.ok(public.own_data_source_load_v1('00000000-0000-4000-8000-000000000001','2026-12-16.0',jsonb_build_array(
  pg_temp.r(1),pg_temp.r(2,'{"night":"type","name":"Burger Pak Din"}'),pg_temp.r(3,'{"night":"name","name":"Restoran 24 Jam"}'),
  pg_temp.r(4,'{"night":"type"}'),pg_temp.r(5),pg_temp.r(6,'{"night":"type","confidence":0.4}'),pg_temp.r(7,'{"night":"type","lat":6.3}'),
  pg_temp.r(8)-'state'-'night'))->>'new'='8','load with state and night');
select pg_temp.fails($q$select public.own_data_source_load_v1('00000000-0000-4000-8000-000000000001','2026-12-16.0',jsonb_build_array(pg_temp.r(9,'{"state":"Narathiwat"}')))$q$,'state');
select pg_temp.fails($q$select public.own_data_source_load_v1('00000000-0000-4000-8000-000000000001','2026-12-16.0',jsonb_build_array(pg_temp.r(9,'{"night":"maybe"}')))$q$,'night');
select pg_temp.ok((select state='Selangor' and night='' from public.own_data_source_places where source_place_id=pg_temp.id(8)),'an older file still loads');
set local role anon;
select pg_temp.ok(pg_temp.night(0) is null and pg_temp.map(0) is null,'hidden shops are not listed');
set local role service_role;
select public.own_data_source_show_v1('00000000-0000-4000-8000-000000000001','Kota Bharu',true);
reset role;
-- 4 usually opens late but its own hours say otherwise on Monday; 5 is known to be open late on Monday only.
insert into public.own_data_hours(place_id,hours,origin) values (pg_temp.id(4),pg_temp.week('[[600,1320]]'),'makanmana'),
  (pg_temp.id(5),pg_temp.week('[[1080,1560]]','[[600,1320]]'),'community'),(pg_temp.id(1),pg_temp.week('[]','[[0,1440]]'),'community');
set local role anon;
select pg_temp.ok(pg_temp.night(0)='2t,3n,5h','Monday: evidence, nearest first, known early closing removes a guess');
select pg_temp.ok(pg_temp.night(1)='1h,2t,3n,4t','Tuesday: 24 hours counts, an unknown day falls back to the guess');
select pg_temp.ok(pg_temp.night(0,true)='5h' and pg_temp.night(1,true)='1h','confirmed only');
select pg_temp.ok(pg_temp.night(0,false,50000)='2t,3n,5h,7t','radius');
select pg_temp.ok(pg_temp.night(0,false,10000,2)='2t,3n' and pg_temp.night(0,false,10000,2,2)='5h','pages');
select pg_temp.ok((select min(total)=3 and max(total)=3 and bool_and(review_state='source') and count(hours)=1 from public.own_data_night_v1(6.1,102.2,10000,50,0,false,0)),'total, state and hours');
select pg_temp.ok(pg_temp.map(0)='2,3,5,7' and pg_temp.map(1)='1,2,3,4,7','the map filter agrees');
select pg_temp.ok(pg_temp.map(0,'burger')='2' and pg_temp.map(0,'burger jam') is null and pg_temp.map(0,'',true) is null,'with the other filters');
select pg_temp.ok(pg_temp.map(0,'',false,'',2)='2,3' and pg_temp.map(0,'',false,pg_temp.id(3))='5,7','map pages');
select pg_temp.ok((select count(*)=7 from public.own_data_area_v2(6,6.5,102,102.5)) and (select count(*)=7 from public.own_data_area_v2(
  p_south=>6,p_north=>6.5,p_west=>102,p_east=>102.5,p_after=>'',p_limit=>50,p_term=>'',p_verified_halal=>false)),'calls from installed apps are unchanged');
select pg_temp.fails('select * from public.own_data_night_v1(null,102)','own_data_invalid_viewport');
select pg_temp.fails('select * from public.own_data_night_v1(6,102,60000)','own_data_invalid_viewport');
select pg_temp.fails('select * from public.own_data_night_v1(6,102,1000,101)','own_data_invalid_filter');
select pg_temp.fails('select * from public.own_data_night_v1(6,102,1000,50,-1)','own_data_invalid_filter');
select pg_temp.fails('select * from public.own_data_night_v1(6,102,1000,50,0,false,7)','own_data_invalid_filter');
select pg_temp.fails('select * from public.own_data_area_v2(6,6.5,102,102.5,p_night=>null)','own_data_invalid_filter');

set local role service_role;
create temp table t as select public.own_data_source_promote_v1('00000000-0000-4000-8000-000000000001',pg_temp.id(2)) id;
select pg_temp.ok((select state='Kelantan' and registry_status='draft' from public.place_registry_master m join t using(id)),'a draft keeps its state');
reset role;
rollback;
