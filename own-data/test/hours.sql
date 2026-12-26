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
create function pg_temp.id(n integer) returns text language sql as $$ select 'src-00000000-0000-4000-8000-'||lpad(n::text,12,'0') $$;
-- Every day the same, except Monday (day 0) if given.
create function pg_temp.week(d text,mon text default null) returns jsonb language sql as $$
  select jsonb_agg(case when i=0 and mon is not null then mon::jsonb else d::jsonb end order by i) from generate_series(0,6) i $$;
create function pg_temp.vote(u text,n integer,h jsonb) returns jsonb language sql as $$ select public.own_data_hours_submit_v1(u,pg_temp.id(n),h) $$;
create function pg_temp.shown(p text) returns jsonb language sql as $$ select hours from public.own_data_hours_v1(array[p]) $$;

insert into auth.users(id,email) values('00000000-0000-4000-8000-000000000001','admin@example.test');
insert into public.admin_profiles(id,email,role,status) values('00000000-0000-4000-8000-000000000001','admin@example.test','admin','active')
  on conflict(id) do update set role=excluded.role,status=excluded.status;
insert into public.users_mirror(firebase_uid,account_status) values('jahat','suspended');
set local role service_role;
select public.own_data_source_load_v1('00000000-0000-4000-8000-000000000001','2026-12-16.0',(select jsonb_agg(jsonb_build_object(
  'id','00000000-0000-4000-8000-'||lpad(n::text,12,'0'),'name','Kedai '||n,'address','No '||n,'area','Ujian','postcode','40000',
  'lat',3.1+n*0.01,'lng',101.6,'category','Kafe','terms','cafe','confidence',case when n=99 then 0.1 else 0.9 end,'dataset','meta','license','CDLA-Permissive-2.0'))
  from generate_series(1,99) n));
select public.own_data_source_show_v1('00000000-0000-4000-8000-000000000001','Ujian',true);

select pg_temp.ok((pg_temp.vote('a',1,pg_temp.week('[[600,1320]]','[]')))->>'answers'='1' and pg_temp.shown(pg_temp.id(1))=pg_temp.week('null'),'one answer shows nothing');
select pg_temp.vote('a',1,pg_temp.week('[[600,1320]]','[]'));
select pg_temp.ok(pg_temp.shown(pg_temp.id(1))=pg_temp.week('null'),'the same person twice is still one answer');
select pg_temp.vote('b',1,pg_temp.week('[[600,1320]]'));
select pg_temp.ok(pg_temp.shown(pg_temp.id(1))=pg_temp.week('[[600,1320]]','null'),'only the days two people agree on');
select pg_temp.vote('c',1,pg_temp.week('null','[]'));
select pg_temp.ok(pg_temp.shown(pg_temp.id(1))=pg_temp.week('[[600,1320]]','[]'),'closed on Monday, agreed by two');
select pg_temp.ok((select origin='community' and answers=3 from public.own_data_hours_v1(array[pg_temp.id(1)])),'says it came from people');
select pg_temp.vote('d',1,pg_temp.week('[[1080,1560]]')),pg_temp.vote('e',1,pg_temp.week('[[1080,1560]]')),pg_temp.vote('b',1,pg_temp.week('[[1080,1560]]'));
select pg_temp.ok(pg_temp.shown(pg_temp.id(1))=pg_temp.week('[[1080,1560]]'),'more people win, and a person can change an answer');

select pg_temp.fails($q$select pg_temp.vote('jahat',2,pg_temp.week('[]'))$q$,'hours_blocked');
select pg_temp.fails($q$select pg_temp.vote('a',99,pg_temp.week('[]'))$q$,'hours_unavailable');
select pg_temp.fails($q$select public.own_data_hours_submit_v1('a','PLC-tiada',pg_temp.week('[]'))$q$,'hours_unavailable');
select pg_temp.fails(format('select pg_temp.vote(''a'',2,%L)',h),'hours_invalid') from unnest(array['{}','[]','null','[null,null,null,null,null,null,null]',
  '[[],[],[],[],[],[],[[600]]]','[[],[],[],[],[],[],[[600,600]]]','[[],[],[],[],[],[],[[1440,1500]]]','[[],[],[],[],[],[],[[600,2100]]]',
  '[[],[],[],[],[],[],[["x",700]]]','[[],[],[],[],[],[],[[600.5,700]]]','[[],[],[],[],[],[],[[-5,700]]]','[[],[],[],[],[],[],[[700,800],[600,650]]]',
  '[[],[],[],[],[],[],[[1,2],[3,4],[5,6]]]','[[],[],[],[],[],[],"tutup"]']) h;
select pg_temp.ok(own_data_private.hours_valid('[[[0,1440]],[[540,840],[1020,1320]],[],null,[[1439,2879]],[],[]]'),'24 hours, two sessions and past midnight are fine');
select pg_temp.vote('rajin',n,pg_temp.week('[]')) from generate_series(2,31) n;
select pg_temp.fails($q$select pg_temp.vote('rajin',32,pg_temp.week('[]'))$q$,'hours_limit');
select pg_temp.ok((pg_temp.vote('rajin',31,pg_temp.week('[[600,1320]]')))->>'answers'='1','changing an answer is not a new one');

select pg_temp.ok((select count(*)=30 and max(total)=30 from public.own_data_hours_review_v1(true,100)),'admin sees what still needs agreement');
select pg_temp.ok((select count(*)=31 from public.own_data_hours_review_v1(false,100)),'and everything on request');
select pg_temp.ok((select display_name='Kedai 1' and votes->0->>'people'='3' from public.own_data_hours_review_v1(false,1)),'with the answers');
select public.own_data_hours_set_v1('00000000-0000-4000-8000-000000000001',pg_temp.id(2),pg_temp.week('[[480,960]]'));
select pg_temp.vote('b',2,pg_temp.week('[]'));
select pg_temp.ok((select hours=pg_temp.week('[[480,960]]') and origin='makanmana' and answers=2 from public.own_data_hours_v1(array[pg_temp.id(2)])),'an admin answer stays');
select public.own_data_hours_set_v1('00000000-0000-4000-8000-000000000001',pg_temp.id(2),null);
select pg_temp.ok((select hours=pg_temp.week('[]') and origin='community' from public.own_data_hours_v1(array[pg_temp.id(2)])),'and can be handed back');
select pg_temp.fails($q$select public.own_data_hours_set_v1('00000000-0000-4000-8000-000000000009',pg_temp.id(2),null)$q$,'admin');
select pg_temp.ok((select count(*)=2 from public.audit_logs where action='own_data_hours.set'),'audited');

-- Hours from a chain's own website.
create function pg_temp.site(n integer,h jsonb,src text default 'kfc.com.my') returns jsonb language sql as $$ select jsonb_build_object('id',pg_temp.id(n),'hours',h,'source',src) $$;
select pg_temp.ok(public.own_data_hours_load_v1(jsonb_build_array(pg_temp.site(40,pg_temp.week('[[600,1320]]')),pg_temp.site(41,pg_temp.week('[[600,1320]]','null')),
  pg_temp.site(42,pg_temp.week('[[0,1440]]'),'mcdonalds.com.my'),pg_temp.site(3,pg_temp.week('[[540,1380]]')),pg_temp.site(1,pg_temp.week('[[540,1380]]')),
  jsonb_build_object('id','src-tiada','hours',pg_temp.week('[]'),'source','kfc.com.my')))='{"rows":6,"loaded":5,"removed":0}','website hours load, unknown shops do not');
select pg_temp.ok((select hours=pg_temp.week('[[600,1320]]') and origin='website' and answers=0 from public.own_data_hours_v1(array[pg_temp.id(40)])),'shown at once, and says so');
select pg_temp.ok((select hours=pg_temp.week('[[1080,1560]]') and origin='community' and answers=5 from public.own_data_hours_v1(array[pg_temp.id(1)])),'people who agree win over the website');
select pg_temp.ok((select hours=pg_temp.week('[[540,1380]]') and origin='website' and answers=1 from public.own_data_hours_v1(array[pg_temp.id(3)])),'one person alone does not');
select pg_temp.vote('a',40,pg_temp.week('null','[]'));
select pg_temp.ok((select count(*)=1 from public.own_data_hours_review_v1(true,100) where place_id=pg_temp.id(40)),'admin sees a disagreement with the website');
select pg_temp.vote('b',40,pg_temp.week('[[600,1320]]','[]'));
select pg_temp.ok((select hours=pg_temp.week('[[600,1320]]','[]') and origin='community' and answers=2 from public.own_data_hours_v1(array[pg_temp.id(40)])),'two people correct one day, the rest stays');
select public.own_data_hours_set_v1('00000000-0000-4000-8000-000000000001',pg_temp.id(42),pg_temp.week('[]'));
select pg_temp.ok(public.own_data_hours_load_v1(jsonb_build_array(pg_temp.site(42,pg_temp.week('[[480,960]]'),'mcdonalds.com.my')))='{"rows":1,"loaded":1,"removed":0}','another website is left alone');
select pg_temp.ok((select hours=pg_temp.week('[]') and origin='makanmana' from public.own_data_hours_v1(array[pg_temp.id(42)])),'an admin answer stays over the website');
select public.own_data_hours_set_v1('00000000-0000-4000-8000-000000000001',pg_temp.id(42),null);
select pg_temp.ok((select hours=pg_temp.week('[[480,960]]') and origin='website' from public.own_data_hours_v1(array[pg_temp.id(42)])),'and can be handed back to the website');
select pg_temp.ok(public.own_data_hours_load_v1(jsonb_build_array(pg_temp.site(40,pg_temp.week('[[660,1320]]')),pg_temp.site(1,pg_temp.week('[[540,1380]]')),pg_temp.site(98,pg_temp.week('[[660,1320]]'))))
  ='{"rows":3,"loaded":3,"removed":2}','a newer file replaces the old one');
select pg_temp.ok(pg_temp.shown(pg_temp.id(41)) is null and pg_temp.shown(pg_temp.id(3))=pg_temp.week('null')
  and pg_temp.shown(pg_temp.id(40))=pg_temp.week('[[660,1320]]','[]'),'gone from the website, gone here; answers remain');
select pg_temp.fails(format('select public.own_data_hours_load_v1(%L)',x),'hours_invalid') from unnest(array['{}','[]','[1]','[{"id":"src-x","source":"kfc.com.my"}]',
  '[{"id":"src-x","source":"kfc.com.my","hours":[null,null,null,null,null,null,null]}]','[{"id":1,"source":"kfc.com.my","hours":[[],[],[],[],[],[],[]]}]']) x;

set local role anon;
select pg_temp.fails('select count(*) from own_data_private.hours_sources','permission denied');
select pg_temp.fails($q$select public.own_data_hours_load_v1('[]')$q$,'permission denied');
select pg_temp.fails($q$select own_data_private.hours_place('x')$q$,'permission denied');
select pg_temp.ok((select count(*)=2 from public.own_data_hours_v1(array[pg_temp.id(1),pg_temp.id(2),pg_temp.id(97)])),'the public reads the result');
select pg_temp.fails('select count(*) from own_data_private.hours_votes','permission denied');
select pg_temp.fails('insert into public.own_data_hours values(''x'',''[[],[],[],[],[],[],[]]'',''makanmana'',1,now())','permission denied');
select pg_temp.fails($q$select public.own_data_hours_submit_v1('a','x','[]')$q$,'permission denied');
select pg_temp.fails('select public.own_data_hours_review_v1()','permission denied');
select pg_temp.fails('select public.own_data_hours_set_v1(null,null,null)','permission denied');
set local role authenticated;
select pg_temp.fails($q$select public.own_data_hours_submit_v1('a','x','[]')$q$,'permission denied');
reset role;

-- Publishing keeps the answers; registry hours win when there are any.
select pg_temp.ok(own_data_private.hours_from_registry('{"monday":{"closed":true},"tuesday":{"all_day":true},
  "wednesday":{"sessions":[{"open":"17:00","close":"01:30"},{"open":"09:00","close":"14:00"}]},"thursday":{"closed":false,"all_day":false,"sessions":[]}}')
  ='[[],[[0,1440]],[[540,840],[1020,1530]],null,null,null,null]' and own_data_private.hours_from_registry('{}') is null
  and own_data_private.hours_from_registry('"x"') is null and own_data_private.hours_from_registry(null) is null,'registry hours');
create function pg_temp.publish(n integer,h jsonb) returns text language plpgsql as $$
declare v uuid; c text := 'CCM-'||lpad(n::text,12,'0');
begin
  v := public.own_data_source_promote_v1('00000000-0000-4000-8000-000000000001',pg_temp.id(n));
  update public.place_registry_master set registry_status='published',canonical_place_id=c,published_at=now(),opening_hours=h where id=v;
  perform public.own_data_publish_v1(v,public.own_data_review_v1(v)->>'source_sha256','Lawatan','00000000-0000-4000-8000-000000000001',gen_random_uuid());
  return c;
end $$;
select pg_temp.publish(1,'{}'),pg_temp.publish(2,'{"monday":{"closed":false,"all_day":true,"sessions":[]}}');
select pg_temp.ok((select hours=pg_temp.week('[[1080,1560]]') and origin='community' and answers=5 from public.own_data_hours_v1(array['CCM-000000000001'])),'answers follow the shop');
select pg_temp.ok((select hours->0='[[0,1440]]' and hours->1='null' and origin='makanmana' and answers=2
  from public.own_data_hours_v1(array['CCM-000000000002'])),'registry hours come along');
-- OpenStreetMap hours say where they are from, and give way like the website's.
select pg_temp.ok(public.own_data_hours_load_v1(jsonb_build_array(pg_temp.site(50,pg_temp.week('[[1080,1560]]'),'openstreetmap.org'),pg_temp.site(51,pg_temp.week('[[0,1440]]'),'openstreetmap.org')))
  ='{"rows":2,"loaded":2,"removed":0}','OpenStreetMap hours load');
select pg_temp.ok((select count(*)=2 and bool_and(origin='openstreetmap') from public.own_data_hours_v1(array[pg_temp.id(50),pg_temp.id(51)])),'OpenStreetMap hours are not called the website''s');
select pg_temp.ok((select origin='website' from public.own_data_hours_v1(array[pg_temp.id(98)])),'the website''s still are');
select pg_temp.vote('osm-a',50,pg_temp.week('[[600,1320]]'));
select pg_temp.ok((select count(*)=1 from public.own_data_hours_review_v1(true,100) where place_id=pg_temp.id(50)),'admin sees a disagreement with OpenStreetMap');
select pg_temp.vote('osm-b',50,pg_temp.week('[[600,1320]]'));
select pg_temp.ok((select hours=pg_temp.week('[[600,1320]]') and origin='community' from public.own_data_hours_v1(array[pg_temp.id(50)])),'two people win over OpenStreetMap');
select pg_temp.publish(98,'{}');
select pg_temp.ok((select hours=pg_temp.week('[[660,1320]]') and origin='website' from public.own_data_hours_v1(array['CCM-000000000098'])),'website hours follow the shop');
select pg_temp.ok(public.own_data_hours_load_v1(jsonb_build_array(pg_temp.site(98,pg_temp.week('[[600,1380]]')),pg_temp.site(40,pg_temp.week('[[660,1320]]'))))->>'loaded'='2'
  and pg_temp.shown('CCM-000000000098')=pg_temp.week('[[600,1380]]') and pg_temp.shown('CCM-000000000001')=pg_temp.week('[[1080,1560]]'),'and a later file reaches the reviewed shop');
rollback;
