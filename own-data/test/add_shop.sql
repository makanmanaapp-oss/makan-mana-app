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
create function pg_temp.shop(name text,more jsonb default '{}') returns jsonb language sql as $$
  select jsonb_build_object('name',name,'category','Gerai','lat',3.2,'lng',101.45)||more $$;
create function pg_temp.send(u text,name text,more jsonb default '{}',email text default '') returns text language sql as $$
  select public.own_data_shop_submit_v1(u,email,pg_temp.shop(name,more))->>'status' $$;
create function pg_temp.mine(u text) returns jsonb language sql as $$ select public.own_data_shop_mine_v1(u,'')->'shops'->0 $$;
create function pg_temp.decide(u text,action text,reason text default null) returns jsonb language sql as $$
  select public.own_data_shop_decide_v1('Admin@Example.test ',(pg_temp.mine(u)->>'id')::uuid,action,reason) $$;
create function pg_temp.place(u text) returns text language sql as $$ select 'src-'||(pg_temp.mine(u)->>'id') $$;
create function pg_temp.on_map(term text) returns text language sql as $$
  select string_agg(display_name||'|'||primary_category||'|'||review_state,',') from public.own_data_nearby_v1(3.2,101.45,2000,50,term) $$;

insert into auth.users(id,email) select ('00000000-0000-4000-8000-00000000000'||n)::uuid,e from (values(1,'admin@example.test'),(2,'bekas@example.test'),(3,'pembantu@example.test')) x(n,e);
insert into public.admin_profiles(id,email,role,status) values('00000000-0000-4000-8000-000000000001','admin@example.test','admin','active'),
  ('00000000-0000-4000-8000-000000000002','bekas@example.test','owner','disabled'),('00000000-0000-4000-8000-000000000003','pembantu@example.test','support','active')
  on conflict(id) do update set email=excluded.email,role=excluded.role,status=excluded.status;
insert into public.users_mirror(firebase_uid,account_status) values('jahat','suspended');
set local role service_role;
select public.own_data_source_load_v1('00000000-0000-4000-8000-000000000001','2026-12-16.0',(select jsonb_agg(jsonb_build_object(
  'id','00000000-0000-4000-8000-'||lpad(n::text,12,'0'),'name','Kedai '||n,'area',case when n<6 then 'Puncak Alam' else 'Kuching' end,
  'state',case when n<6 then 'Selangor' else 'Sarawak' end,'lat',case when n<6 then 3.2+n*0.001 else 1.55 end,'lng',case when n<6 then 101.45 else 110.34+n*0.001 end,
  'category','Kafe','confidence',case when n=5 then 0.1 else 0.9 end,'dataset','meta','license','CDLA-Permissive-2.0')) from generate_series(1,12) n));
select public.own_data_source_show_v1('00000000-0000-4000-8000-000000000001',a,true) from unnest(array['Puncak Alam','Kuching']) a;

-- Sending.
select pg_temp.ok(pg_temp.send('a',E' Burger\n  Bakar   Abang ','{"address":"Tepi Petronas, 42300 Puncak Alam","hours":[null,null,null,null,[[1200,1620]],[[1200,1620]],null]}')='sent','a shop can be sent');
select pg_temp.ok(pg_temp.mine('a')->>'name'='Burger Bakar Abang' and pg_temp.mine('a')->>'area'='Puncak Alam' and pg_temp.mine('a')->>'status'='pending','name tidied, town found, waiting');
select pg_temp.ok(pg_temp.on_map('burger') is null,'and nobody sees it on the map yet');
select pg_temp.ok(pg_temp.send('a','burger bakar abang')='sent' and jsonb_array_length(public.own_data_shop_mine_v1('a','')->'shops')=1,'sending twice is one submission');
select pg_temp.ok(jsonb_array_length(public.own_data_shop_mine_v1('b','')->'shops')=0,'others do not see it in their list');
select pg_temp.ok(public.own_data_shop_submit_v1('a','',pg_temp.shop('KEDAI-2'))->'place'->>'name'='Kedai 2','a shop already shown is pointed out');
select pg_temp.ok(pg_temp.send('a','Kedai 2','{"lat":3.21}')='sent','the same name further away is another shop');
select pg_temp.ok(pg_temp.send('jauh','Gerai Bario','{"lat":3.73,"lng":115.48}')='sent','a shop far away');
select pg_temp.ok(pg_temp.mine('jauh')->>'area'='Sarawak','far from any town: only the state');
select pg_temp.fails($q$select pg_temp.send('jahat','Kedai Baharu')$q$,'shop_blocked');
select pg_temp.fails($q$select pg_temp.send('','Kedai Baharu')$q$,'shop_invalid');
select pg_temp.fails(format('select pg_temp.send(''a'',''Kedai Baharu'',%L)',m),'shop_invalid') from unnest(array['{"name":"x"}','{"name":"--- !!"}','{"name":5}','{"name":null}',
  '{"category":"Judi"}','{"category":null}','{"lat":"3.2"}','{"lat":null}','{"lat":48.8,"lng":2.3}','{"address":["x"]}','{"hours":"24 jam"}','{"hours":[[],[]]}']) m;
select pg_temp.fails(format('select pg_temp.send(''a'',%L)',repeat('x',121)),'shop_invalid');
select pg_temp.fails($q$select public.own_data_shop_submit_v1('a','','[]')$q$,'shop_invalid');
select pg_temp.fails($q$select public.own_data_shop_submit_v1('a','',null)$q$,'shop_invalid');
select pg_temp.ok(pg_temp.send('a','Tiada Waktu','{"hours":[null,null,null,null,null,null,null],"lat":3.25}')='sent','an empty week counts as no hours');
select pg_temp.ok(count(*)=60,'sixty in a day') from (select pg_temp.send('rajin','Gerai '||n,jsonb_build_object('lat',3+n*0.01)) from generate_series(1,60) n) x;
select pg_temp.fails($q$select pg_temp.send('rajin','Gerai 61')$q$,'shop_limit');

-- Only an active owner or admin decides.
select pg_temp.fails(format('select public.own_data_shop_queue_v1(%L)',e),'not_admin'),pg_temp.fails(format('select public.own_data_shop_decide_v1(%L,%L,''approve'')',e,pg_temp.mine('a')->>'id'),'not_admin'),
  pg_temp.ok(public.own_data_shop_mine_v1('x',e)->>'admin'='false' and public.own_data_shop_mine_v1('x',e)->>'pending'='0','not an admin: '||coalesce(e,'null'))
  from unnest(array['','  ',null,'orang@example.test','bekas@example.test','pembantu@example.test','%']) e;
select pg_temp.ok(q->>'pending'='64' and jsonb_array_length(q->'shops')=20 and q->'shops'->0->>'name'='Burger Bakar Abang' and q->'shops'->0->>'state'='Selangor'
  and q->'shops'->0->'near'->0->>'name'='Kedai 1' and jsonb_array_length(q->'shops'->0->'near')=1,'the queue shows the oldest first, with what is next to it')
  from public.own_data_shop_queue_v1('admin@example.test') q;

-- Approving, with hours past midnight on Friday.
select pg_temp.send('b','Burger Bakar Abang!','{"lat":3.2005}');
create function pg_temp.first(u text) returns uuid language sql as $$ select (x.value->>'id')::uuid from jsonb_array_elements(public.own_data_shop_mine_v1(u,'')->'shops') x where x.value->>'name'='Burger Bakar Abang' $$;
select pg_temp.ok(public.own_data_shop_decide_v1('admin@example.test',pg_temp.first('a'),'approve')->>'status'='approved','approved');
select pg_temp.ok(pg_temp.on_map('burger')='Burger Bakar Abang|Gerai|source','on the map, still labelled as not verified');
select pg_temp.ok((select area='Puncak Alam' and state='Selangor' and postcode='42300' and night='type' and license='User-Submission' and confidence>0.9
  from public.own_data_source_places where source_place_id='src-'||pg_temp.first('a')),'with its town, postcode and kind of night');
select pg_temp.ok((select origin='makanmana' and hours->4='[[1200,1620]]' from public.own_data_hours_v1(array['src-'||pg_temp.first('a')])),'and its hours');
select pg_temp.ok((select night_evidence='hours' from public.own_data_night_v1(3.2,101.45,1000,10,0,true,4)),'so it is open late on Friday');
select pg_temp.ok(pg_temp.mine('b')->>'reason'='exists','the other person who sent it hears it is there');
select pg_temp.fails(format('select public.own_data_shop_decide_v1(''admin@example.test'',%L,''approve'')',pg_temp.first('a')),'unavailable');
select pg_temp.ok(pg_temp.send('c','Burger Bakar Abang')='exists','and it cannot be sent again');

-- Loading open data later: no second copy, and showing the area again keeps it.
select public.own_data_source_load_v1('00000000-0000-4000-8000-000000000001','2027-01-16.0','[{"id":"00000000-0000-4000-8000-000000000999","name":"BURGER BAKAR ABANG","area":"Puncak Alam","lat":3.2002,"lng":101.45,"category":"Burger","confidence":0.9,"dataset":"meta","license":"CDLA-Permissive-2.0"}]');
select public.own_data_source_show_v1('00000000-0000-4000-8000-000000000001','Puncak Alam',true,0.9);
select pg_temp.ok(pg_temp.on_map('burger')='Burger Bakar Abang|Gerai|source','a later load brings no second copy');

-- Taking it back, and approving once more.
select public.own_data_shop_decide_v1('admin@example.test',pg_temp.first('a'),'undo');
select pg_temp.ok(pg_temp.on_map('burger') is null and (select count(*)=0 from public.own_data_hours_v1(array['src-'||pg_temp.first('a')])),'undo takes it off the map');
select public.own_data_shop_decide_v1('admin@example.test',pg_temp.first('a'),'approve');
select pg_temp.ok(pg_temp.on_map('burger')='Burger Bakar Abang|Gerai|source' and (select count(*)=1 from public.own_data_hours_v1(array['src-'||pg_temp.first('a')])),'and it can come back');

-- Rejecting.
select pg_temp.fails(format('select pg_temp.decide(''jauh'',%L,%L)',a,r),'shop_invalid') from (values('reject',null),('reject','lain'),('approve','exists'),('padam',null),(null,null)) x(a,r);
select pg_temp.fails($q$select pg_temp.decide('jauh','undo')$q$,'unavailable');
select pg_temp.fails($q$select public.own_data_shop_decide_v1('admin@example.test',gen_random_uuid(),'approve')$q$,'unavailable');
select pg_temp.decide('jauh','reject','not_found');
select pg_temp.ok(pg_temp.mine('jauh')->>'status'='rejected' and pg_temp.mine('jauh')->>'reason'='not_found' and pg_temp.on_map('bario') is null,'rejected, with the reason');
select pg_temp.decide('jauh','undo');
select pg_temp.ok(pg_temp.mine('jauh')->>'status'='pending' and pg_temp.mine('jauh')->>'reason' is null,'and back to waiting');

-- A hidden weak copy gives way; an admin's own shop goes straight on the map.
select pg_temp.ok(pg_temp.send('bos','Kedai 5','{"lat":3.2051}','admin@example.test')='approved','an admin''s own shop needs no approval');
select pg_temp.ok((select string_agg(status,',' order by status)='rejected,visible' from public.own_data_source_places where display_name='Kedai 5'),'one copy only');
select pg_temp.ok((select count(*)>=6 from public.audit_logs where action like 'own_data_source.submission_%' and actor_admin_id='00000000-0000-4000-8000-000000000001'),'decisions are on record');
select public.own_data_source_promote_v1('00000000-0000-4000-8000-000000000001','src-'||pg_temp.first('a'));
select pg_temp.fails(format('select public.own_data_shop_decide_v1(''admin@example.test'',%L,''undo'')',pg_temp.first('a')),'unavailable');

-- The public can neither read nor call any of it.
set local role anon;
select pg_temp.fails(q,'permission denied') from unnest(array['select * from own_data_private.shop_submissions','select public.own_data_shop_mine_v1(''a'','''')',
  'select public.own_data_shop_queue_v1(''admin@example.test'')','select public.own_data_shop_submit_v1(''a'','''',''{}'')',
  'select public.own_data_shop_decide_v1(''admin@example.test'',gen_random_uuid(),''approve'')']) q;
set local role authenticated;
select pg_temp.fails(q,'permission denied') from unnest(array['select * from own_data_private.shop_submissions','select public.own_data_shop_queue_v1(''admin@example.test'')']) q;
rollback;
