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
create function pg_temp.id(n int) returns text language sql as $$ select 'src-00000000-0000-4000-8000-'||lpad(n::text,12,'0') $$;
create function pg_temp.f(u text,action text,n int,item jsonb default '{}',email text default '') returns jsonb language sql as $$
  select public.own_data_facts_v1(u,email,action,jsonb_build_object('id',pg_temp.id(n))||item) $$;
create function pg_temp.say(u text,n int,answer text,email text default '') returns jsonb language sql as $$
  select pg_temp.f(u,'halal',n,jsonb_build_object('answer',answer),email) $$;
-- What is public, and the word every list sends.
create function pg_temp.shown(n int) returns text language sql as $$
  select coalesce((select h.status||' '||h.origin||' '||h.answers from public.own_data_halal_v1(array[pg_temp.id(n)]) h),'-')||' '||s.halal
    from public.own_data_source_places s where s.source_place_id=pg_temp.id(n) $$;
create function pg_temp.load(origin text,variadic said text[]) returns jsonb language sql as $$
  select public.own_data_halal_load_v1('00000000-0000-4000-8000-000000000001',origin,coalesce((select jsonb_agg(jsonb_build_object('id',pg_temp.id(split_part(x,' ',1)::int),
    'status',split_part(x,' ',2),'source',origin||'.test','checked_on','2026-12-31')) from unnest(said) x where x<>''),'[]')) $$;

insert into auth.users(id,email) values('00000000-0000-4000-8000-000000000001','admin@example.test') on conflict do nothing;
insert into public.admin_profiles(id,email,role,status) values('00000000-0000-4000-8000-000000000001','admin@example.test','admin','active')
  on conflict(id) do update set email=excluded.email,role=excluded.role,status=excluded.status;
insert into public.users_mirror(firebase_uid,account_status) values('jahat','suspended');
set local role service_role;
-- Shop n stands at 3.2+n*0.003, 101.45; every third one has an address.
create function pg_temp.rows(p_from int,p_to int,p_address text default null) returns jsonb language sql as $$
  select jsonb_agg(jsonb_build_object('id','00000000-0000-4000-8000-'||lpad(n::text,12,'0'),'name','Kedai '||n,'area','Ujian','state','Selangor','lat',3.2+n*0.003,'lng',101.45,
    'address',coalesce(p_address,case when n%3=0 then 'No '||n||', Jalan Asal' end),'category','Kafe','terms','cafe','confidence',0.9,'dataset','meta','license','CDLA-Permissive-2.0'))
    from generate_series(p_from,p_to) n $$;
select public.own_data_source_load_v1('00000000-0000-4000-8000-000000000001','2026-12-16.0',pg_temp.rows(1,80));
select public.own_data_source_show_v1('00000000-0000-4000-8000-000000000001','Ujian',true);

select pg_temp.ok(pg_temp.shown(1)='- unknown','nothing is known at first');
select pg_temp.ok(pg_temp.say('a',1,'certified')='{"admin":false,"mine":"certified"}','an answer is kept but one person shows nothing');
select pg_temp.say('a',1,'certified'),pg_temp.say('b',1,'certified');
select pg_temp.ok(pg_temp.shown(1)='- unknown','the same person twice is one, and two are not enough');
select pg_temp.say('c',1,'certified');
select pg_temp.ok(pg_temp.shown(1)='certified community 3 unknown','three saw the certificate; the lists do not call that verified');
select pg_temp.say('d',1,'not_halal'),pg_temp.say('e',1,'not_halal');
select pg_temp.ok(pg_temp.shown(1)='- unknown','people who disagree make it unknown again');
select pg_temp.say('f',1,'not_halal');
select pg_temp.ok(pg_temp.shown(1)='not_halal community 3 not_halal','three against three: the careful answer');
select pg_temp.say(u,1,null) from unnest(array['d','e','f']) u;
select pg_temp.ok(pg_temp.shown(1)='certified community 3 unknown' and pg_temp.f('d','read',1)->'mine' is null,'an answer can be taken back');
select pg_temp.say(u,2,'muslim_owned') from unnest(array['a','b','c']) u;
select pg_temp.ok(pg_temp.shown(2)='muslim_owned community 3 muslim_owned','a Muslim owner reaches the lists');

select pg_temp.ok(pg_temp.load('website','3 claimed','4 claimed')->>'loaded'='2' and pg_temp.shown(3)='claimed website 0 unknown','a claim is shown as a claim, and is unknown to an old app');
select pg_temp.load('openstreetmap','3 claimed','4 not_halal','5 not_halal');
select pg_temp.ok(pg_temp.shown(3)='claimed website 0 unknown','the company goes before the map');
select pg_temp.ok(pg_temp.shown(4)='- unknown','sources that contradict each other say nothing');
select pg_temp.ok(pg_temp.shown(5)='not_halal openstreetmap 0 not_halal','not halal according to the map');
select pg_temp.say('a',3,'not_halal');
select pg_temp.ok(pg_temp.shown(3)='claimed website 0 unknown','one person does not undo a claim');
select pg_temp.say('b',3,'not_halal');
select pg_temp.ok(pg_temp.shown(3)='- unknown','two take it away, without saying the opposite');
select pg_temp.ok(pg_temp.load('openstreetmap','4 not_halal')='{"rows":1,"loaded":1,"removed":2}' and pg_temp.shown(5)='- unknown','what a source no longer says goes away');
select pg_temp.ok(pg_temp.load('website','')->>'removed'='2' and pg_temp.shown(4)='not_halal openstreetmap 0 not_halal','and the other source remains');
select pg_temp.load('page','6 claimed','7 claimed','8 claimed');

-- Certificates in the JAKIM directory end by themselves.
create function pg_temp.jakim(variadic said text[]) returns jsonb language sql as $$
  select public.own_data_halal_load_v1('00000000-0000-4000-8000-000000000001','jakim',(select jsonb_agg(jsonb_build_object('id',pg_temp.id(split_part(x,' ',1)::int),
    'status','certified','source','halal.gov.my','checked_on','2026-12-30','expires_on',(own_data_private.halal_today()+split_part(x,' ',2)::int)::text)) from unnest(said) x)) $$;
select pg_temp.ok(pg_temp.jakim('8 0','72 30','73 -1','74 9')->>'loaded'='4','certificates are loaded');
select pg_temp.ok(pg_temp.shown(8)='certified jakim 0 unknown'
  and (select expires_on=own_data_private.halal_today()+30 and source='halal.gov.my' from public.own_data_halal_v1(array[pg_temp.id(72)])),'a listed certificate, also on its last day, goes before the shop''s own page');
select pg_temp.ok(pg_temp.shown(73)='- unknown','an ended certificate says nothing');
select pg_temp.say(u,72,'pork_free') from unnest(array['a','b','c']) u;
select pg_temp.say(u,74,'not_halal') from unnest(array['a','b']) u;
select pg_temp.ok(pg_temp.shown(72)='certified jakim 0 unknown' and pg_temp.shown(74)='certified jakim 0 unknown','people do not overrule the directory');
select pg_temp.say('c',74,'not_halal');
select pg_temp.ok(pg_temp.shown(74)='- unknown','three who disagree silence it, without saying the opposite');
reset role;
update public.own_data_halal set expires_on=own_data_private.halal_today()-1 where place_id=pg_temp.id(8);
update own_data_private.halal_sources set expires_on=own_data_private.halal_today()-1 where place_id=pg_temp.id(8) and origin='jakim';
set local role service_role;
select pg_temp.ok(pg_temp.shown(8)='- unknown','the day after, it is gone by itself');
select pg_temp.load('page','6 claimed','7 claimed','8 claimed');
select pg_temp.ok(pg_temp.shown(8)='claimed page 0 unknown','and another source speaks again at the next load');
select pg_temp.jakim('6 5');
select pg_temp.ok(pg_temp.shown(6)='certified jakim 0 unknown' and pg_temp.shown(72)='pork_free community 3 pork_free','what the directory drops goes away');
select pg_temp.fails($q$select public.own_data_halal_load_v1('00000000-0000-4000-8000-000000000001','jakim','[{"id":"x","status":"certified","source":"x","checked_on":"2026-12-31"}]')$q$,'halal_invalid');
select pg_temp.fails($q$select public.own_data_halal_load_v1('00000000-0000-4000-8000-000000000001','page','[{"id":"x","status":"claimed","source":"x","checked_on":"2026-12-31","expires_on":"2027-12-31"}]')$q$,'halal_invalid');

select pg_temp.ok(pg_temp.say('bos',7,'certified','Admin@example.test ')->'halal'->>'origin'='makanmana' and pg_temp.shown(7)='certified makanmana 1 verified_halal','an admin counts at once');
select pg_temp.say(u,7,'not_halal') from unnest(array['a','b','c','d']) u;
select pg_temp.ok(pg_temp.shown(7)='certified makanmana 1 verified_halal','and is not outvoted');
select pg_temp.say('bos',7,null,'admin@example.test');
select pg_temp.ok(pg_temp.shown(7)='not_halal community 4 not_halal','until the answer is taken back');
select pg_temp.ok(pg_temp.say('x',9,'certified','other@example.test')->>'admin'='false' and pg_temp.shown(9)='- unknown','another address is not an admin');

-- The lists.
select pg_temp.say('bos',10,'certified','admin@example.test');
create function pg_temp.map(p_halal boolean) returns jsonb language sql as $$
  select public.own_data_map_v1(3.2,3.24,101.4,101.5,3.2,101.45,30,0,true,'',null,p_halal) $$;
select pg_temp.ok((pg_temp.map(false)->>'total')::int=13 and (select string_agg(x->>'halal_status'||coalesce(':'||(x->'halal'->>'status')||':'||(x->'halal'->>'origin'),''),' ' order by n)
  from jsonb_array_elements(pg_temp.map(false)->'places') with ordinality y(x,n))
  ='unknown:certified:community muslim_owned:muslim_owned:community unknown not_halal:not_halal:openstreetmap unknown unknown:certified:jakim not_halal:not_halal:community unknown:claimed:page unknown verified_halal:certified:makanmana unknown unknown unknown','the map says what and from whom');
select pg_temp.ok((select string_agg(x->>'display_name',',' order by n) from jsonb_array_elements(pg_temp.map(true)->'places') with ordinality y(x,n))='Kedai 1,Kedai 2,Kedai 6,Kedai 8,Kedai 10','the halal filter: certificate, claim or Muslim owner');
select pg_temp.ok((select count(*)=5 from public.own_data_area_v2(3.2,3.24,101.4,101.5,'',50,'',null,true)),'the same in the area list');
select pg_temp.ok((select halal_status from public.own_data_detail_v2(pg_temp.id(10)))='verified_halal','the shop itself');
select pg_temp.ok((select string_agg(canonical_place_id||halal_status,',' order by distance_m)=pg_temp.id(1)||'unknown,'||pg_temp.id(2)||'muslim_owned' from public.own_data_nearby_v1(3.2,101.45,700)),'shops nearby');
select pg_temp.ok((select array_agg('halal_claimed'=any(t.tags) order by t.distance_m)='{true,false,false,false,false,true,false,true,false,true}' from public.own_data_taste_v1(3.2,101.45,3350) t),'the spin hears of a claim');
select pg_temp.ok((select string_agg(canonical_place_id,',')=pg_temp.id(6) from public.own_data_taste_v1(3.2,101.45,3350) t where 'halal_jakim'=any(t.tags)),'and of a listed certificate');
set local role anon;
select pg_temp.ok((select count(*)=1 from public.own_data_halal_v1(array[pg_temp.id(10)])),'everybody may read');
select pg_temp.fails($q$select public.own_data_facts_v1('a','','read','{"id":"x"}')$q$,'permission denied');
select pg_temp.fails($q$select public.own_data_halal_load_v1(null,'page','[]')$q$,'permission denied');
select pg_temp.fails($q$insert into public.own_data_halal(place_id,status,origin,checked_on) values('x','certified','makanmana',current_date)$q$,'permission denied');
set local role service_role;

-- Refusals.
select pg_temp.fails($q$select pg_temp.say('jahat',11,'certified')$q$,'mine_blocked');
select pg_temp.fails($q$select pg_temp.say('a',99,'certified')$q$,'mine_unavailable');
select pg_temp.fails($q$select pg_temp.say('a',11,'claimed')$q$,'mine_invalid');
select pg_temp.fails($q$select pg_temp.f('a','halal',11)$q$,'mine_invalid');
select pg_temp.fails($q$select public.own_data_facts_v1('a','','halal','[]')$q$,'mine_invalid');
select pg_temp.fails($q$select public.own_data_facts_v1('a','','near','{"lat":"3","lng":101}')$q$,'mine_invalid');
select pg_temp.fails($q$select public.own_data_halal_load_v1('00000000-0000-4000-8000-000000000001','page','[{"id":"x","status":"certified","source":"x","checked_on":"2026-12-31"}]')$q$,'halal_invalid');
select pg_temp.fails($q$select public.own_data_halal_load_v1('00000000-0000-4000-8000-000000000009','page','[]')$q$,'admin');
select pg_temp.say('rajin',n,'pork_free') from generate_series(11,70) n;
select pg_temp.fails($q$select pg_temp.say('rajin',71,'pork_free')$q$,'mine_limit');

-- Hours: as before for people, at once for an admin.
select pg_temp.ok(pg_temp.f('a','hours',12,'{"hours":[[[600,1320]],[],[],[],[],[],[]]}')->>'origin'='community','hours from a person');
select pg_temp.ok(pg_temp.f('bos','hours',12,'{"hours":[[[600,1320]],[],[],[],[],[],[]]}','admin@example.test')->>'origin'='makanmana','hours from an admin');
select pg_temp.fails($q$select pg_temp.f('a','hours',12,'{"hours":[1]}')$q$,'hours_invalid');
select pg_temp.fails($q$select pg_temp.f('bos','hours',12,'{"hours":[null,null,null,null,null,null,null]}','admin@example.test')$q$,'mine_invalid');

-- What is still missing nearby.
create function pg_temp.near(u text) returns text language sql as $$
  select string_agg(substr(x->>'name',7)||':'||(x->'needs'->>0)||coalesce('+'||(x->'needs'->>1),''),' ' order by n)
    from jsonb_array_elements(public.own_data_facts_v1(u,'','near','{"lat":3.2359,"lng":101.45}')->'shops') with ordinality y(x,n) where (x->>'metres')::int<800 $$;
select pg_temp.ok(pg_temp.near('baru')='12:halal 11:halal+hours 13:halal+hours 10:hours 14:halal+hours','shops with something missing, nearest first');
select pg_temp.say('baru',13,'pork_free'),pg_temp.f('baru','hours',13,'{"hours":[[],[],[],[],[],[],[]]}'),pg_temp.say('baru',14,'pork_free');
select pg_temp.ok(pg_temp.near('baru')='12:halal 11:halal+hours 10:hours 14:hours','what I answered is not asked again');

-- Addresses.
create function pg_temp.at(n int) returns text language sql as $$ select coalesce(address,'-')||'|'||coalesce(address_from,'-') from public.own_data_source_places where source_place_id=pg_temp.id(n) $$;
select pg_temp.ok(public.own_data_address_load_v1('00000000-0000-4000-8000-000000000001',(select jsonb_agg(jsonb_build_object('id',pg_temp.id(n),'address','Berhampiran Jalan Ujian, Ujian','from','openstreetmap:way/12'))
  from generate_series(1,6) n))='{"rows":6,"changed":4}' and pg_temp.at(1)='Berhampiran Jalan Ujian, Ujian|openstreetmap:way/12' and pg_temp.at(3)='No 3, Jalan Asal|-','only shops without an address');
select public.own_data_source_load_v1('00000000-0000-4000-8000-000000000001','2027-01-16.0',pg_temp.rows(1,1)||pg_temp.rows(2,2,'No 2, Jalan Betul'));
select pg_temp.ok(pg_temp.at(1)='Berhampiran Jalan Ujian, Ujian|openstreetmap:way/12' and pg_temp.at(2)='No 2, Jalan Betul|-' and pg_temp.shown(2)='muslim_owned community 3 muslim_owned','a newer release: a real address wins, the rest stays');
select pg_temp.fails($q$select public.own_data_address_load_v1('00000000-0000-4000-8000-000000000001','[{"id":"x","address":"y","from":"google"}]')$q$,'address_invalid');

-- Deleting an account.
select public.own_data_mine_v1('c','forget');
select pg_temp.ok(pg_temp.shown(1)='- unknown' and pg_temp.shown(2)='- unknown' and not exists (select 1 from own_data_private.halal_votes where voter=encode(sha256(convert_to('own-data-halal:c','UTF8')),'hex')),'the answers go with the account');
rollback;
