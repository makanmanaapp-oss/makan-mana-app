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
create function pg_temp.tags(n text,c text default '',t text default '') returns text language sql as $$ select ' '||array_to_string(public.own_data_taste_tags_v1(n,c,t),' ')||' ' $$;
-- Shop numbers, nearest first. Monday 28 December 2026, 1 pm in Malaysia, unless told otherwise.
create function pg_temp.pool(p_want text[] default '{}',p_meal text default null,p_limit integer default 240,p_at timestamptz default '2026-12-28 05:00+00',p_radius double precision default 10000,p_seed text default null)
returns text language sql as $$ select string_agg(ltrim(right(canonical_place_id,12),'0'),',' order by distance_m)
  from public.own_data_taste_v1(6.1,102.2,p_radius,p_want,p_meal,p_seed,p_limit,p_at) $$;
insert into auth.users(id,email) values('00000000-0000-4000-8000-000000000001','admin@example.test');
insert into public.admin_profiles(id,email,role,status) values ('00000000-0000-4000-8000-000000000001','admin@example.test','admin','active')
  on conflict(id) do update set role=excluded.role,status=excluded.status;

-- Every tag in the third list is there and none of the fourth.
select pg_temp.ok((select coalesce(bool_and(strpos(pg_temp.tags(n,c),' '||w||' ')>0),true) from unnest(string_to_array(yes,' ')) w)
  and not exists (select 1 from unnest(string_to_array(no,' ')) w where strpos(pg_temp.tags(n,c),' '||w||' ')>0),n||' ['||c||'] '||pg_temp.tags(n,c)) from (values
  ('Restoran Nasi Kandar Pelita','Mamak','mamak indian_muslim penang rice spicy heavy cheap','nonhalal halal_unsure chinese'),
  ('Din Tomyam Seafood','Thai','thai spicy soupy sour seafood has_shellfish has_fish','has_nuts malay'),
  ('Warung Nasi Dagang Mek Yah','Gerai','malay terengganu rice street_food cheap','kelantan spicy'),
  ('Ayam Gepuk Pak Gembus','Ayam','indonesian ayam_gepuk spicy fried','penang'),
  ('Mandy Hadramawt','Arab','arab middle_eastern heavy group','nonhalal'),
  ('Sate Kajang Haji Samuri','Masakan Malaysia','malay street_food grilled has_nuts','halal'),
  ('Sushi King','Jepun','japanese has_fish light halal_unsure','nonhalal'),
  ('新明茶室','Kopitiam','malaysian_chinese chinese coffee cheap halal_unsure','malay nonhalal'),
  ('Ah Seng Bak Kut Teh','Cina','malaysian_chinese chinese soupy nonhalal halal_unsure','halal'),
  ('阿明猪肉粉','Mi','nonhalal chinese noodles','halal'),
  ('Chow Kitchen No Pork No Lard','Cina','chinese halal_unsure','nonhalal halal'),
  ('Pork Free Dim Sum','Dim sum','cantonese chinese halal_unsure','nonhalal'),
  ('Dolly Dim Sum Halal','Dim sum','halal chinese','nonhalal halal_unsure'),
  ('Kedai Non-Halal Uncle','Restoran','nonhalal','halal'),
  ('Beerland Corner','Restoran','','nonhalal'),('Hamid Corner','Restoran','','nonhalal'),('Piggy Bank Cafe','Kafe','cafe','nonhalal'),
  ('The Barn Wine & Dine','Barat','western nonhalal','halal'),('Syed Bistro','Mamak','mamak','halal_unsure'),('Corner Bistro','Restoran','western halal_unsure','nonhalal'),
  ('Loving Vegan','Vegetarian','vegetarian vegan healthy_food light','nonhalal'),('素食之家','Vegetarian','vegetarian chinese','nonhalal'),
  ('Secret Recipe Cake House','Bakeri','bakery dessert sweet snacks has_egg has_gluten','spicy'),
  ('ZUS Coffee','Kopi','cafe coffee drinks','dessert spicy'),('Tealive','Teh susu','drinks sweet has_dairy','rice'),
  ('Domino''s Pizza','Pizza','italian western fast_food creamy has_dairy has_gluten','pricey'),
  ('Wagyu Steakhouse','Stik','western grilled pricey heavy','cheap'),('Kolo Mee Sarawak','Mi','sarawak noodles has_gluten','sabah'),
  ('Katering Mak Teh','Restoran','skip',''),('FamilyMart','Kedai serbaneka','skip',''),('Kedai Runcit Ali','Restoran','','rice skip spicy')) v(n,c,yes,no);
select pg_temp.ok(strpos(pg_temp.tags('Selera D','Restoran','tomyam seafood'),' thai ')>0 and public.own_data_taste_tags_v1('Selera D','Restoran','')='{}'
  and strpos(pg_temp.tags('Restoran Aji Kuala Terengganu','Restoran'),' terengganu ')=0,'terms count, a plain name has no tags, a town is not a dish');

-- Minutes of the day; after midnight belongs to the day before.
select pg_temp.ok(public.own_data_open_at_v1(h,d,m) is not distinct from want,h::text||' day '||d||' minute '||m) from (values
  ('[[[720,1320]],null,[],null,null,null,[[1200,1560]]]'::jsonb,0,719,false),('[[[720,1320]],null,[],null,null,null,[[1200,1560]]]',0,720,true),
  ('[[[720,1320]],null,[],null,null,null,[[1200,1560]]]',0,1320,false),('[[[720,1320]],null,[],null,null,null,[[1200,1560]]]',0,119,true),
  ('[[[720,1320]],null,[],null,null,null,[[1200,1560]]]',0,120,false),('[[[720,1320]],null,[],null,null,null,[[1200,1560]]]',1,780,null),
  ('[[[720,1320]],null,[],null,null,null,[[1200,1560]]]',2,780,false),(null,0,780,null)) v(h,d,m,want);

set local role service_role;
select public.own_data_source_load_v1('00000000-0000-4000-8000-000000000001','2026-12-16.0',jsonb_build_array(
  pg_temp.r(1),pg_temp.r(2,'{"name":"Sri Tomyam","category":"Thai"}'),pg_temp.r(3,'{"name":"Nasi Ayam Mak","category":"Ayam"}'),pg_temp.r(4,'{"name":"FamilyMart","category":"Kedai serbaneka"}'),
  pg_temp.r(5,'{"name":"Pasar Malam Wakaf","category":"Pasar malam"}'),pg_temp.r(6,'{"name":"Pasar Malam Kubang","category":"Pasar malam"}'),pg_temp.r(7,'{"name":"Kedai Tutup"}'),
  pg_temp.r(8),pg_temp.r(9,'{"confidence":0.55}'),pg_temp.r(10,'{"name":"Nasi Kandar Line","category":"Mamak"}'),pg_temp.r(11,'{"name":"Siam Tomyam","category":"Thai"}'),pg_temp.r(12,'{"name":"Sushi Ya","category":"Jepun"}'),
  pg_temp.r(13,'{"name":"Tomyam Jauh","category":"Thai","lat":6.3}')));
set local role anon;
select pg_temp.ok(pg_temp.pool() is null,'hidden shops are not listed');
set local role service_role;
select public.own_data_source_show_v1('00000000-0000-4000-8000-000000000001','Kota Bharu',true,0.3);
reset role;
-- 6 is known to be open on Monday at 1 pm, 7 is known to be closed.
insert into public.own_data_hours(place_id,hours,origin) values (pg_temp.id(6),'[[[600,1320]],[],[],[],[],[],[]]','makanmana'),(pg_temp.id(7),'[[[1080,1380]],null,null,null,null,null,null]','community');
set local role anon;
select pg_temp.ok(pg_temp.pool()='1,2,3,6,8,9,10,11,12','no shops that are closed, no markets unless known open, nothing outside the radius');
select pg_temp.ok(pg_temp.pool(p_at=>'2026-12-28 12:00+00')='1,2,3,6,7,8,9,10,11,12' and pg_temp.pool(p_at=>'2026-12-29 05:00+00')='1,2,3,7,8,9,10,11,12','eight in the evening; Tuesday');
select pg_temp.ok(pg_temp.pool(p_radius=>50000)='1,2,3,6,8,9,10,11,12,13','a wider search');
select pg_temp.ok(pg_temp.pool('{thai,japanese}',null,4)='1,2,11,12','each kind asked for has its share, next to the closest');
select pg_temp.ok(pg_temp.pool('{}',null,5)='1,2,3,6,8' and pg_temp.pool('{}','lunch',5)='1,2,3,6,10','a shop for this meal comes early');
select pg_temp.ok(strpos(','||pg_temp.pool(p_limit=>8)||',',',9,')=0,'a doubtful shop comes last');
select pg_temp.ok((select min(total)=9 and max(total)=9 and bool_and(tags is not null) and count(hours)=1 and string_agg(distinct meal,'/' order by meal)='/type'
    and bool_and(halal_status='unknown' and price_range is null and review_state='source') from public.own_data_taste_v1(6.1,102.2,10000,'{}','lunch',null,240,'2026-12-28 05:00+00')),'the columns');
select pg_temp.ok((select count(distinct x)>1 from (select pg_temp.pool(p_limit=>3,p_seed=>g::text) as x from generate_series(1,12) g) s)
  and pg_temp.pool(p_limit=>3,p_seed=>'a')=pg_temp.pool(p_limit=>3,p_seed=>'a'),'chance follows the seed');
select pg_temp.fails('select * from public.own_data_taste_v1(null,102)','own_data_invalid_viewport');
select pg_temp.fails('select * from public.own_data_taste_v1(6,102,60000)','own_data_invalid_viewport');
select pg_temp.fails($q$select * from public.own_data_taste_v1(6,102,3000,'{Thai}')$q$,'own_data_invalid_filter');
select pg_temp.fails($q$select * from public.own_data_taste_v1(6,102,3000,array_fill('thai'::text,array[25]))$q$,'own_data_invalid_filter');
select pg_temp.fails($q$select * from public.own_data_taste_v1(6,102,3000,'{}','dinner')$q$,'own_data_invalid_filter');
select pg_temp.fails($q$select * from public.own_data_taste_v1(6,102,3000,'{}',null,null,301)$q$,'own_data_invalid_filter');
select pg_temp.fails($q$select * from public.own_data_taste_v1(6,102,3000,null)$q$,'own_data_invalid_filter');
reset role;

-- A shop checked by MakanMana replaces the open-data one, with its own price and halal status, and keeps its tags.
insert into public.place_registry_master(id,official_name,display_name) values ('00000000-0000-4000-9000-000000000002','Sri Tomyam','Sri Tomyam');
update public.own_data_source_places set registry_id='00000000-0000-4000-9000-000000000002' where source_place_id=pg_temp.id(2);
insert into public.own_data_publications(registry_id,canonical_place_id,display_name,latitude,longitude,primary_category,price_range,halal_status,business_status)
  select registry_id,'mm-2','Sri Tomyam',latitude,longitude,'Thai','budget','verified_halal','active' from public.own_data_source_places where source_place_id=pg_temp.id(2);
insert into public.own_data_publication_heads(canonical_place_id,registry_id,publication_id) select canonical_place_id,registry_id,publication_id from public.own_data_publications;
set local role anon;
select pg_temp.ok((select string_agg(canonical_place_id||' '||review_state||' '||price_range||' '||halal_status||' '||('thai'=any(tags)),';') from public.own_data_taste_v1(6.1,102.2,10000,'{thai}')
  where canonical_place_id in ('mm-2',pg_temp.id(2)))='mm-2 reviewed budget verified_halal true','a checked shop comes once');
reset role;
rollback;
