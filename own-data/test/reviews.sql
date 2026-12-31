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
create function pg_temp.act(u text,action text,item jsonb default '{}') returns jsonb language sql as $$ select public.own_data_mine_v1(u,action,item) $$;
create function pg_temp.on_shop(u text,action text,n int) returns jsonb language sql as $$
  select public.own_data_mine_v1(u,action,jsonb_build_object('id','src-00000000-0000-4000-8000-'||lpad(n::text,12,'0'))) $$;




insert into auth.users(id,email) values('00000000-0000-4000-8000-000000000001','admin@example.test') on conflict do nothing;
insert into public.admin_profiles(id,email,role,status) values('00000000-0000-4000-8000-000000000001','admin@example.test','admin','active')
  on conflict(id) do update set email=excluded.email,role=excluded.role,status=excluded.status;
insert into public.users_mirror(firebase_uid,account_status) values('jahat','suspended');
set local role service_role;
select public.own_data_source_load_v1('00000000-0000-4000-8000-000000000001','2026-12-16.0',(select jsonb_agg(jsonb_build_object(
  'id','00000000-0000-4000-8000-'||lpad(n::text,12,'0'),'name','Kedai '||n,'area','Ujian','state','Selangor','lat',3.2+n*0.003,'lng',101.45,
  'category','Kafe','confidence',0.9,'dataset','meta','license','CDLA-Permissive-2.0')) from generate_series(1,600) n));
select public.own_data_source_show_v1('00000000-0000-4000-8000-000000000001','Ujian',true);


create function pg_temp.id(n int) returns text language sql as $$ select 'src-00000000-0000-4000-8000-'||lpad(n::text,12,'0') $$;
-- Shop n stands at 3.2+n*0.003, 101.45: about 334 metres from the next one.
create function pg_temp.at(n numeric) returns jsonb language sql as $$ select jsonb_build_object('lat',3.2+n*0.003,'lng',101.45) $$;
create function pg_temp.r(u text,action text,n int,item jsonb default '{}',email text default '') returns jsonb language sql as $$
  select public.own_data_reviews_v1(u,email,action,jsonb_build_object('id',pg_temp.id(n))||item) $$;
create function pg_temp.write(u text,n int,proof text,rating int default 5,words text default null) returns jsonb language sql as $$
  select pg_temp.r(u,'write',n,pg_temp.at(n)||jsonb_build_object('rating',rating,'words',words,'proof',proof,'author','Nama '||u)) $$;
create function pg_temp.waited(u text,n int,how interval) returns void language sql as $$
  update own_data_private.shop_checkins set arrived_at=clock_timestamp()-how where place_id=pg_temp.id(n)
    and owner=encode(sha256(convert_to('own-data-mine:'||u,'UTF8')),'hex') $$;
create function pg_temp.brief(r jsonb) returns text language sql as $$
  select (r->>'count')||' '||coalesce(r->>'average','-')||' '||coalesce(r->'mine'->>'status','none')||' '||coalesce(r->>'ready_in','-') $$;
create function pg_temp.badge(u text,b text,told jsonb default '{}') returns int language sql as $$
  select (x->>'done')::int from jsonb_array_elements(public.own_data_badges_v1(u,'sync',jsonb_build_object('counts',told))->'badges') x where x->>'id'=b $$;

-- Being there, waiting, writing.
select pg_temp.ok(pg_temp.brief(pg_temp.r('a','of',1))='0 - none -','nothing at first');
select pg_temp.fails($q$select pg_temp.write('a',1,'checkin')$q$,'mine_early');
select pg_temp.fails($q$select pg_temp.r('a','arrive',1,pg_temp.at(2.6))$q$,'mine_far');
select pg_temp.ok((pg_temp.r('a','arrive',1,pg_temp.at(2.4))->>'ready_in')::int between 298 and 300,'checked in within 500 metres');
select pg_temp.fails($q$select pg_temp.write('a',1,'checkin')$q$,'mine_early');
select pg_temp.waited('a',1,'4 minutes');
select pg_temp.ok((pg_temp.r('a','arrive',1,pg_temp.at(1))->>'ready_in')::int between 55 and 60,'checking in again does not start the wait again');
select pg_temp.fails($q$select pg_temp.write('a',1,'checkin')$q$,'mine_early');
select pg_temp.waited('a',1,'5 minutes 1 second');
select pg_temp.ok(pg_temp.brief(pg_temp.r('a','of',1))='0 - none 0','ready after five minutes');
select pg_temp.fails($q$select pg_temp.r('a','write',1,pg_temp.at(9)||'{"rating":5,"proof":"checkin"}')$q$,'mine_far');
select pg_temp.fails($q$select pg_temp.write('a',2,'checkin')$q$,'mine_early');
select pg_temp.ok(pg_temp.brief(pg_temp.write('a',1,'checkin',4,E'  Sedap!\n '))='1 4.0 shown -','written, and the check-in is used up');
select pg_temp.ok(pg_temp.r('b','of',1)->'reviews'->0 @> '{"author":"Nama a","rating":4,"words":"Sedap!","proof":"checkin","mine":false}' and pg_temp.r('b','of',1)->'mine'='null','others read it');
select pg_temp.ok(pg_temp.r('b','of',1)::text !~ encode(sha256('own-data-mine:a'),'hex') and pg_temp.r('a','of',1)->'reviews'->0->'mine'='true','without learning whose account it is');
select pg_temp.r('b','arrive',1,pg_temp.at(1)),pg_temp.waited('b',1,'12 hours 1 second');
select pg_temp.ok(pg_temp.r('b','of',1)->'ready_in'='null','yesterday''s check-in is worth nothing');
select pg_temp.fails($q$select pg_temp.write('b',1,'checkin')$q$,'mine_early');
select pg_temp.ok((pg_temp.r('b','arrive',1,pg_temp.at(1))->>'ready_in')::int>290,'and can be done again');

-- One per shop: writing again changes it, from anywhere.
select pg_temp.ok(pg_temp.brief(pg_temp.r('a','write',1,'{"rating":2,"words":"","proof":"checkin"}'))='1 2.0 shown -' and pg_temp.r('a','of',1)->'mine'->'words'='null','changed at home');
select pg_temp.ok(pg_temp.r('a','of',1)->'reviews'->0->>'author'='Foodie','somebody without a name');
select pg_temp.ok(pg_temp.brief(pg_temp.r('a','remove',1))='0 - none -' and pg_temp.brief(pg_temp.r('b','remove',1)) like '0 - none %','taken back');

-- From the meal history: at the phone's word. For a delivery: an admin decides.
select pg_temp.ok(pg_temp.brief(pg_temp.r('a','write',3,'{"rating":5,"proof":"meal"}'))='1 5.0 shown -','a meal needs no location');
select pg_temp.ok(pg_temp.brief(pg_temp.r('a','write',4,'{"rating":1,"proof":"delivery","words":"Sejuk"}'))='0 - waiting -','a delivery waits');
select pg_temp.ok(pg_temp.r('b','of',4)->'reviews'='[]','and nobody else sees it');
select pg_temp.fails(format('select public.own_data_reviews_v1(''a'',%L,%L,%L)',e,a,'{"id":"00000000-0000-4000-8000-000000000001","show":true}'),'mine_not_admin')
  from unnest(array['','a@example.test',null]) e,unnest(array['waiting','decide']) a;
create function pg_temp.first() returns jsonb language sql as $$ select public.own_data_reviews_v1('adm','Admin@example.test','waiting')->'reviews'->0 $$;
select pg_temp.ok(pg_temp.first() @> '{"place":"Kedai 4","author":"Foodie","rating":1,"words":"Sejuk","proof":"delivery","reports":0}','an admin sees what waits');
create function pg_temp.decide(show boolean) returns jsonb language sql as $$
  select public.own_data_reviews_v1('adm','admin@example.test','decide',jsonb_build_object('id',pg_temp.first()->>'id','show',show)) $$;
select pg_temp.ok(pg_temp.decide(true)='{"reviews":[]}' and pg_temp.brief(pg_temp.r('a','of',4))='1 1.0 shown -','shown after approval');
select pg_temp.ok(pg_temp.brief(pg_temp.r('a','write',4,'{"rating":1,"proof":"checkin","words":"Lain"}'))='0 - waiting -','new words for a delivery wait again');
select pg_temp.decide(false);
select pg_temp.ok(pg_temp.brief(pg_temp.r('a','of',4))='0 - hidden -','or are turned down');
select pg_temp.ok(pg_temp.r('a','remove',4)->'mine' @> '{"status":"hidden","words":null}','one that was turned down cannot come back as new');
select pg_temp.ok(pg_temp.brief(pg_temp.r('a','write',4,'{"rating":3,"proof":"meal"}'))='0 - waiting -','it can only ask again');
select pg_temp.decide(false);

-- Reports.
select pg_temp.write('jahil',5,'meal',1,'Kata kesat');
create function pg_temp.report(u text) returns jsonb language sql as $$
  select public.own_data_reviews_v1(u,'','report',jsonb_build_object('id',(select r.id from own_data_private.shop_reviews r where r.place_id=pg_temp.id(5)))) $$;
select pg_temp.fails($q$select pg_temp.report('jahil')$q$,'mine_invalid');
select pg_temp.report(u) from unnest(array['p','q','q','p']) u;
select pg_temp.ok(pg_temp.brief(pg_temp.r('p','of',5))='1 1.0 none -','two people, however often, hide nothing');
select pg_temp.ok(pg_temp.brief(pg_temp.report('r'))='0 - none -' and pg_temp.first()->>'reports'='3','the third hides it until an admin looks');
select pg_temp.fails($q$select pg_temp.report('s')$q$,'mine_unavailable');
select pg_temp.decide(true);
select pg_temp.report(u) from unnest(array['s','t']) u;
select pg_temp.ok(pg_temp.brief(pg_temp.r('p','of',5))='1 1.0 none -','what an admin allowed stays');
select pg_temp.write('jahil',5,'meal',1,'Lebih kesat');
select pg_temp.ok(pg_temp.brief(pg_temp.report('u'))='0 - none -','but not other words in its place');
select pg_temp.decide(false);

-- Five new ones a day; changing one is not a new one.
select pg_temp.write('rajin',n,'meal') from generate_series(11,15) n;
select pg_temp.fails($q$select pg_temp.write('rajin',16,'meal')$q$,'mine_limit');
select pg_temp.ok(pg_temp.brief(pg_temp.write('rajin',11,'meal',3))='1 3.0 shown -','a sixth is refused, a change is not');
update own_data_private.shop_reviews set created_at=clock_timestamp()-interval '25 hours' where place_id=pg_temp.id(11);
select pg_temp.ok(pg_temp.brief(pg_temp.write('rajin',16,'meal'))='1 5.0 shown -','tomorrow there is room again');

-- Badges count what is shown here, and the special one nothing else.
select pg_temp.ok(pg_temp.badge('rajin','sifuSeribu','{"sifuSeribu":900}')=6 and pg_temp.badge('rajin','lidahJujur','{"lidahJujur":2}')=8,'six reviews, whatever the phone says');
select pg_temp.ok(pg_temp.badge('a','sifuSeribu')=1 and pg_temp.badge('jahil','sifuSeribu')=0,'hidden ones do not count');
insert into own_data_private.shop_reviews(place_id,owner,author,rating,proof,status)
  select 'lain-'||n,encode(sha256('own-data-mine:sifu'),'hex'),'Sifu',5,'checkin','shown' from generate_series(1,999) n;
create function pg_temp.levels() returns int language sql as $$
  select jsonb_array_length(public.own_data_badges_v1('sifu','sync')->'badges'->12->'reached') $$;
select pg_temp.ok(pg_temp.levels()=0,'999 are not a thousand');
insert into own_data_private.shop_reviews(place_id,owner,author,rating,proof,status) values('lain-1000',encode(sha256('own-data-mine:sifu'),'hex'),'Sifu',5,'checkin','shown');
select pg_temp.ok(pg_temp.levels()=1,'a thousand are');

-- A shop that leaves the map.
select pg_temp.write('a',6,'meal');
select public.own_data_source_reject_v1('00000000-0000-4000-8000-000000000001',pg_temp.id(6),true);
select pg_temp.fails(format('select pg_temp.r(''a'',%L,6,''{"rating":5,"proof":"meal"}'')',x),'mine_unavailable') from unnest(array['of','arrive','write']) x;
select pg_temp.ok(pg_temp.brief(pg_temp.r('a','remove',6))='0 - none -','its review can still be taken back');

-- A reviewed shop takes over the reviews of its open-data copy.
create function pg_temp.publish(n integer) returns text language plpgsql as $$
declare v uuid; c text := 'CCM-'||lpad(n::text,12,'0');
begin
  v := public.own_data_source_promote_v1('00000000-0000-4000-8000-000000000001','src-00000000-0000-4000-8000-'||lpad(n::text,12,'0'));
  update public.place_registry_master set registry_status='published',canonical_place_id=c,published_at=now() where id=v;
  perform public.own_data_publish_v1(v,public.own_data_review_v1(v)->>'source_sha256','Lawatan','00000000-0000-4000-8000-000000000001',gen_random_uuid());
  return c;
end $$;
select pg_temp.write('m',7,'meal',2,'Lama');
select pg_temp.r('m','arrive',7,pg_temp.at(7));
create temp table k as select pg_temp.publish(7) as id; grant select on k to public;
select pg_temp.ok((select pg_temp.brief(public.own_data_reviews_v1('m','','of',jsonb_build_object('id',id))) from k)='1 2.0 shown -','reviews move with the shop');
select pg_temp.ok(pg_temp.r('m','of',7)->'mine'->>'words'='Lama' and pg_temp.brief(pg_temp.r('m','write',7,'{"rating":4,"proof":"meal"}'))='1 4.0 shown -','the old ID leads there');
select pg_temp.ok(pg_temp.badge('m','sifuSeribu')=1,'and it still counts once');

-- Nonsense, blocked accounts, and forgetting.
select pg_temp.fails(format('select public.own_data_reviews_v1(%L,'''',%L,%L)',u,a,i),'mine_invalid') from (values
  (null,'of','{"id":"x"}'),('','of','{"id":"x"}'),(repeat('x',129),'of','{"id":"x"}'),('a',null,'{"id":"x"}'),('a','padam','{"id":"x"}'),('a','of','{}'),('a','of','[]'),('a','of',null),
  ('a','of','{"id":5}'),('a','report','{"id":"x"}'),('a','decide','{"id":"x"}')) x(u,a,i);
select pg_temp.fails(format('select pg_temp.r(''n'',''write'',8,%L)',x),'mine_invalid') from unnest(array['{}','{"rating":5}','{"rating":0,"proof":"meal"}','{"rating":6,"proof":"meal"}','{"rating":"5","proof":"meal"}',
  '{"rating":4.5,"proof":"meal"}','{"rating":5,"proof":"kawan"}','{"rating":5,"proof":"meal","words":5}','{"rating":5,"proof":"meal","author":{}}','{"rating":5,"proof":"checkin"}','{"rating":5,"proof":"checkin","lat":"3","lng":101}','{"rating":5,"proof":"checkin","lat":91,"lng":101}']) x;
select pg_temp.fails(format('select pg_temp.r(''n'',''write'',8,%L)',jsonb_build_object('rating',5,'proof','meal','words',repeat('a',1501))),'mine_invalid');
select pg_temp.ok(length(pg_temp.r('n','write',8,jsonb_build_object('rating',5,'proof','meal','words',repeat('அ',1500),'author',repeat('b',90)))->'reviews'->0->>'author')=60,'1,500 characters in any script, and a shortened name');
select pg_temp.fails(format('select pg_temp.r(''jahat'',%L,8,pg_temp.at(8)||''{"rating":5,"proof":"meal"}'')',x),'mine_blocked') from unnest(array['arrive','write','remove']) x;
select pg_temp.r('n','arrive',9,pg_temp.at(9)),pg_temp.report('n') where false;
select public.own_data_mine_v1('n','forget'),public.own_data_mine_v1('p','forget');
select pg_temp.ok(pg_temp.r('b','of',8)->'reviews'='[]' and not exists (select 1 from own_data_private.shop_checkins where owner=encode(sha256('own-data-mine:n'),'hex'))
  and not exists (select 1 from own_data_private.shop_review_reports where reporter=encode(sha256('own-data-mine:p'),'hex')),'forgotten with the account');
select pg_temp.ok(not exists (select 1 from information_schema.columns where table_schema='own_data_private' and table_name like 'shop_%' and table_name in ('shop_checkins','shop_reviews') and column_name in ('lat','lng','latitude','longitude')),'where the phone was is not kept');

-- The public can neither read nor call any of it.
set local role anon;
select pg_temp.fails(q,'permission denied') from unnest(array['select * from own_data_private.shop_reviews','select * from own_data_private.shop_checkins',
  'select * from own_data_private.shop_review_reports','select public.own_data_reviews_v1(''a'','''',''of'',''{"id":"x"}'')']) q;
set local role authenticated;
select pg_temp.fails(q,'permission denied') from unnest(array['select * from own_data_private.shop_reviews','select public.own_data_reviews_v1(''a'','''',''of'',''{"id":"x"}'')']) q;
rollback;
