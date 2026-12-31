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
create function pg_temp.meal(p_meal text,p_day integer,p_confirmed boolean default false,p_radius double precision default 10000,p_limit integer default 50,p_offset integer default 0) returns text
language sql as $$ select string_agg(ltrim(right(canonical_place_id,12),'0')||left(evidence,1),',' order by distance_m)
  from public.own_data_meal_v1(p_meal,6.1,102.2,p_radius,p_limit,p_offset,p_confirmed,p_day) $$;
create function pg_temp.map(p_meal text,p_day integer,p_term text default '') returns text
language sql as $$ select string_agg(ltrim(right(canonical_place_id,12),'0'),',' order by canonical_place_id collate "C")
  from public.own_data_area_v2(6,6.5,102,102.5,'',50,p_term,null,false,false,p_day,p_meal) $$;
insert into auth.users(id,email) values('00000000-0000-4000-8000-000000000001','admin@example.test');
insert into public.admin_profiles(id,email,role,status) values ('00000000-0000-4000-8000-000000000001','admin@example.test','admin','active')
  on conflict(id) do update set role=excluded.role,status=excluded.status;

-- What a name and a kind say.
select pg_temp.ok(public.own_data_meal_guess_v1('breakfast',n,a)=b and public.own_data_meal_guess_v1('lunch',n,a)=l,n||' / '||a) from (values
  ('Warung Sarapan Pagi Kak Limah','Gerai','name',''),('Restoran Al-Haj 24 Jam','Restoran','name','name'),('Kopitiam Siang Malam','','name','name'),
  ('Kak Yah','Sarapan breakfast and brunch restaurant sarapan','type',''),('Pak Mat Roti Canai','Restoran','type',''),('茶餐室 Ah Seng','Cina','type',''),
  ('Sate 7 Pagi','Sarapan breakfast and brunch restaurant sarapan','type',''),('Sate Kajang','Restoran nasi lemak','',''),
  ('Nasi Kandar Line','Mamak','type','type'),('Nasi Ayam Hainan','Ayam','','type'),('Nasi Berlauk Kelantan','Gerai','type','type'),
  ('Restoran Beriani Gam','Restoran','','type'),('Briyani House','','','type'),('Kedai Makan Tengah Hari','','','name'),('Selera D','Restoran tengah hari lunch','','type'),
  ('Medan Selera Seksyen 7','Medan selera','','type'),('Nasi Lemak Tengah Malam','Gerai nasi lemak','',''),('Nasi Ayam Supper','Ayam nasi ayam','',''),
  ('Tomyam Kung','Thai tomyam','',''),('Burger Nasi Lemak','Burger','',''),('Kedai Baju','','',''),('Barber 24','','',''),('Lunchbox','','','name')) v(n,a,b,l);

-- Open for at least half an hour in the window; a day that is not known stays unknown.
select pg_temp.ok(public.own_data_meal_open_v1('breakfast',jsonb_build_array(h),0) is not distinct from b and public.own_data_meal_open_v1('lunch',jsonb_build_array(h),0) is not distinct from l
  and public.own_data_meal_open_v1('night',jsonb_build_array(h),0) is not distinct from n,'hours '||h::text) from (values
  ('[[0,1440]]'::jsonb,true,true,true),('[[570,600]]',true,false,false),('[[571,1320]]',false,true,false),('[[300,389]]',false,false,false),('[[300,390]]',true,false,false),
  ('[[420,720]]',true,false,false),('[[420,749]]',true,false,false),('[[420,750]]',true,true,false),('[[810,1320]]',false,true,false),('[[811,1320]]',false,false,false),
  ('[[420,660],[1080,1500]]',true,false,true),('[]',false,false,false),('null',null::boolean,null::boolean,null::boolean)) v(h,b,l,n);
select pg_temp.ok(public.own_data_meal_open_v1('lunch',null,0) is null and public.own_data_night_day_v1()=public.own_data_meal_day_v1('night')
  and public.own_data_meal_day_v1('breakfast')=extract(isodow from (now() at time zone 'Asia/Kuala_Lumpur')+interval '13 hours')::integer-1
  and public.own_data_meal_day_v1('lunch')=extract(isodow from (now() at time zone 'Asia/Kuala_Lumpur')+interval '9 hours')::integer-1,'no hours is not known; the day turns over after the meal');

set local role service_role;
select pg_temp.ok(public.own_data_source_load_v1('00000000-0000-4000-8000-000000000001','2026-12-16.0',jsonb_build_array(
  pg_temp.r(1),pg_temp.r(2,'{"name":"Warung Nasi Dagang"}'),pg_temp.r(3,'{"name":"Sarapan Pagi","night":"type"}'),pg_temp.r(4,'{"terms":"roti canai"}'),
  pg_temp.r(5),pg_temp.r(6,'{"name":"Nasi Ayam Mak"}'),pg_temp.r(7,'{"name":"Nasi Kandar Jauh","lat":6.3}')))->>'new'='7','an old file still loads, without the new columns');
select pg_temp.ok((select string_agg(breakfast||'/'||lunch,' ' order by source_place_id)='/ type/ name/ type/ / /type type/type' from public.own_data_source_places
  where source_place_id between pg_temp.id(1) and pg_temp.id(7)),'the guess is worked out on load');
set local role anon;
select pg_temp.ok(pg_temp.meal('breakfast',0) is null and pg_temp.map('breakfast',0) is null,'hidden shops are not listed');
set local role service_role;
select public.own_data_source_show_v1('00000000-0000-4000-8000-000000000001','Kota Bharu',true);
reset role;
update public.own_data_source_places set display_name='Kopitiam 1' where source_place_id=pg_temp.id(1);
select pg_temp.ok((select breakfast='type' from public.own_data_source_places where source_place_id=pg_temp.id(1)),'a new name gives a new guess');
update public.own_data_source_places set display_name='Kedai 1' where source_place_id=pg_temp.id(1);
-- 4 sells roti canai but its own hours start at noon on Monday; 5 is known to open early on Monday only.
insert into public.own_data_hours(place_id,hours,origin) values (pg_temp.id(4),pg_temp.week('[[720,1320]]'),'makanmana'),
  (pg_temp.id(5),pg_temp.week('[[420,660]]','[[600,1320]]'),'community'),(pg_temp.id(1),pg_temp.week('[]','[[0,1440]]'),'community');
set local role anon;
select pg_temp.ok(pg_temp.meal('breakfast',0)='2t,3n,5h','breakfast on Monday: evidence, nearest first, known late opening removes a guess');
select pg_temp.ok(pg_temp.meal('breakfast',1)='1h,2t,3n,4t','breakfast on Tuesday: 24 hours counts, an unknown day falls back to the guess');
select pg_temp.ok(pg_temp.meal('lunch',0)='4h,6t' and pg_temp.meal('lunch',1)='1h,5h,6t','lunch');
select pg_temp.ok(pg_temp.meal('night',0)='3t' and pg_temp.meal('night',1)='1h,3t','night is still its own list');
select pg_temp.ok(pg_temp.meal('breakfast',0,true)='5h' and pg_temp.meal('lunch',0,true)='4h','confirmed only');
select pg_temp.ok(pg_temp.meal('lunch',0,false,50000)='4h,6t,7t' and pg_temp.meal('breakfast',0,false,10000,2)='2t,3n' and pg_temp.meal('breakfast',0,false,10000,2,2)='5h','radius and pages');
select pg_temp.ok((select min(total)=2 and max(total)=2 and min(day)=0 and max(day)=0 and count(hours)=1 from public.own_data_meal_v1('lunch',6.1,102.2,10000,50,0,false,0))
  and (select min(day)=public.own_data_meal_day_v1('lunch') from public.own_data_meal_v1('lunch',6.1,102.2)),'total, day and hours');
select pg_temp.ok(pg_temp.map('breakfast',0)='2,3,5,7' and pg_temp.map('lunch',0)='4,6,7' and pg_temp.map('lunch',0,'ayam')='6' and pg_temp.map('night',0)='3','the map filter agrees');
select pg_temp.ok((select count(*)=7 from public.own_data_area_v2(6,6.5,102,102.5)) and (select count(*)=1 from public.own_data_area_v2(6,6.5,102,102.5,p_night=>true,p_day=>0))
  and (select string_agg(night_evidence,',')='type' from public.own_data_night_v1(6.1,102.2,10000,50,0,false,0)),'calls from installed apps are unchanged');
reset role;
update public.own_data_source_places set primary_category='Kedai serbaneka' where source_place_id=pg_temp.id(1);
set local role anon;
select pg_temp.ok((select (array_agg(canonical_place_id))[1]=pg_temp.id(5) and (array_agg(canonical_place_id))[count(*)]=pg_temp.id(1) and max(total)=3
  from public.own_data_meal_v1('lunch',6.1,102.2,10000,50,0,false,1)),'a convenience store comes after the places to eat, and still counts');
select pg_temp.ok((select (array_agg(canonical_place_id))[count(*)]=pg_temp.id(1) from public.own_data_nearby_v1(6.1,102.2,10000,50)),'also near me');
select pg_temp.fails('select * from public.own_data_meal_v1(null,6,102)','own_data_invalid_filter');
select pg_temp.fails($q$select * from public.own_data_meal_v1('dinner',6,102)$q$,'own_data_invalid_filter');
select pg_temp.fails($q$select * from public.own_data_meal_v1('lunch',6,102,60000)$q$,'own_data_invalid_viewport');
select pg_temp.fails($q$select * from public.own_data_meal_v1('lunch',6,102,1000,101)$q$,'own_data_invalid_filter');
select pg_temp.fails($q$select * from public.own_data_meal_v1('lunch',6,102,1000,50,0,false,7)$q$,'own_data_invalid_filter');
select pg_temp.fails($q$select * from public.own_data_area_v2(6,6.5,102,102.5,p_meal=>'dinner')$q$,'own_data_invalid_filter');
reset role;
rollback;
