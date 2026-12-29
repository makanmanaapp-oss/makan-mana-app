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
create function pg_temp.names(r jsonb) returns text language sql as $$
  select string_agg((x->>'name')||case when x->>'saved_at' is not null then '+S' else '' end||case when x->>'visited_at' is not null then '+V' else '' end,',' order by x->>'name')
    from jsonb_array_elements(r->'shops') x $$;

insert into auth.users(id,email) values('00000000-0000-4000-8000-000000000001','admin@example.test') on conflict do nothing;
insert into public.admin_profiles(id,email,role,status) values('00000000-0000-4000-8000-000000000001','admin@example.test','admin','active')
  on conflict(id) do update set email=excluded.email,role=excluded.role,status=excluded.status;
insert into public.users_mirror(firebase_uid,account_status) values('jahat','suspended');
set local role service_role;
select public.own_data_source_load_v1('00000000-0000-4000-8000-000000000001','2026-12-16.0',(select jsonb_agg(jsonb_build_object(
  'id','00000000-0000-4000-8000-'||lpad(n::text,12,'0'),'name','Kedai '||n,'area','Ujian','state','Selangor','lat',3.2+n*0.003,'lng',101.45,
  'category','Kafe','confidence',0.9,'dataset','meta','license','CDLA-Permissive-2.0')) from generate_series(1,600) n));
select public.own_data_source_show_v1('00000000-0000-4000-8000-000000000001','Ujian',true);

-- Saving and "been there" are two marks on one shop.
select pg_temp.ok(pg_temp.act('a','list')='{"shops":[],"links":[]}','nothing at first');
select pg_temp.ok(pg_temp.on_shop('a','save',1)->>'added'='true' and pg_temp.names(pg_temp.act('a','list'))='Kedai 1+S','saved, named by the map');
select pg_temp.ok(pg_temp.on_shop('a','save',1)->>'added'='false' and jsonb_array_length(pg_temp.act('a','list')->'shops')=1,'saving again changes nothing');
select pg_temp.ok(pg_temp.names(pg_temp.on_shop('a','visit',1))='Kedai 1+S+V','been there');
select pg_temp.ok(pg_temp.names(pg_temp.on_shop('a','unsave',1))='Kedai 1+V','unsaved, still been there');
select pg_temp.ok(pg_temp.names(pg_temp.on_shop('a','save',1))='Kedai 1+S+V','and saved again');
select pg_temp.ok(pg_temp.names(pg_temp.on_shop('a','unvisit',1))='Kedai 1+S','not been there after all');
select pg_temp.ok(pg_temp.names(pg_temp.on_shop('a','unsave',1)) is null,'no mark left, no record left');
select pg_temp.ok(pg_temp.names(pg_temp.on_shop('a','unsave',9)) is null,'removing what is not there is fine');
select pg_temp.ok(pg_temp.act('b','list')='{"shops":[],"links":[]}','others see none of it');

-- A shop that leaves the map keeps its name in the list.
select pg_temp.on_shop('a','save',2);
select public.own_data_source_reject_v1('00000000-0000-4000-8000-000000000001','src-00000000-0000-4000-8000-000000000002',true);
select pg_temp.ok(pg_temp.names(pg_temp.on_shop('a','visit',2))='Kedai 2+S+V','a withdrawn shop can still be marked');
select pg_temp.fails($q$select pg_temp.on_shop('b','save',2)$q$,'mine_unavailable');
select pg_temp.fails($q$select pg_temp.on_shop('b','visit',2)$q$,'mine_unavailable');
select pg_temp.fails($q$select pg_temp.on_shop('b','vouch',2)$q$,'mine_unavailable');

-- Links.
select pg_temp.ok(pg_temp.act('a','link','{"url":"https://example.test/x?y=1"}')->>'added'='true' and pg_temp.act('a','link','{"url":"https://example.test/x?y=1"}')->>'added'='false','a link is kept once');
create function pg_temp.link(u text) returns jsonb language sql as $$ select public.own_data_mine_v1(u,'list')->'links'->0 $$;
select pg_temp.ok(pg_temp.link('a')->>'id'=encode(sha256('https://example.test/x?y=1'),'hex') and pg_temp.link('a')->>'place_id' is null,'known by the hash of its address');
select pg_temp.act('a','match',jsonb_build_object('id',pg_temp.link('a')->>'id','place_id','src-00000000-0000-4000-8000-000000000003'));
select pg_temp.ok(pg_temp.link('a')->>'name'='Kedai 3','matched to a shop');
select pg_temp.fails(format('select pg_temp.act(''a'',''match'',%L)',jsonb_build_object('id',pg_temp.link('a')->>'id')),'mine_unavailable');
select pg_temp.fails(format('select pg_temp.act(''b'',''match'',%L)',jsonb_build_object('id',pg_temp.link('a')->>'id','place_id','src-00000000-0000-4000-8000-000000000003')),'mine_unavailable');
select pg_temp.act('b','unlink',jsonb_build_object('id',pg_temp.link('a')->>'id'));
select pg_temp.ok(pg_temp.link('a')->>'name'='Kedai 3','nobody else can touch it');
select pg_temp.act('a','unmatch',jsonb_build_object('id',pg_temp.link('a')->>'id'));
select pg_temp.ok(pg_temp.link('a')->>'name' is null and pg_temp.link('a')->>'url' is not null,'and back to only a link');
select pg_temp.fails(format('select pg_temp.act(''a'',''link'',%L)',x),'mine_invalid') from unnest(array['{}','{"url":5}','{"url":"ftp://x"}','{"url":"https://a b"}','{"url":"javascript:alert(1)"}','{"url":null}']) x;
select pg_temp.fails(format('select pg_temp.act(''a'',''link'',%L)',jsonb_build_object('url','https://x/'||repeat('a',2048))),'mine_invalid');
select pg_temp.ok(count(*)=200,'two hundred links') from (select pg_temp.act('pautan','link',jsonb_build_object('url','https://example.test/'||n)) from generate_series(1,200) n) x;
select pg_temp.fails($q$select pg_temp.act('pautan','link','{"url":"https://example.test/201"}')$q$,'mine_limit');
select pg_temp.ok(pg_temp.act('pautan','link','{"url":"https://example.test/7"}')->>'added'='false','one that is already there is still recognised');

-- Recommendations: one each, counted per shop.
create function pg_temp.vouch(u text,v text) returns jsonb language sql as $$
  select public.own_data_mine_v1(u,'vouch','{"id":"src-00000000-0000-4000-8000-000000000004"}'||v::jsonb) $$;
select pg_temp.ok(pg_temp.vouch('a','{"recommend":true,"tags":["tasty","fast","tasty"]}')='{"mine":{"recommend":true,"tags":["fast","tasty"]},"stats":{"up":1,"down":0,"tags":{"fast":1,"tasty":1}}}','recommended');
select pg_temp.ok(pg_temp.vouch('b','{"recommend":true,"tags":["tasty"]}')->'stats'='{"up":2,"down":0,"tags":{"fast":1,"tasty":2}}','by two people');
select pg_temp.ok(pg_temp.vouch('a','{"recommend":false}')='{"mine":{"recommend":false,"tags":[]},"stats":{"up":1,"down":1,"tags":{"tasty":1}}}','a change of mind replaces the first answer');
select pg_temp.ok(pg_temp.on_shop('c','vouches',4)='{"mine":null,"stats":{"up":1,"down":1,"tags":{"tasty":1}}}','everyone sees the count, not who');
select pg_temp.ok(pg_temp.on_shop('a','unvouch',4)->'stats'->>'down'='0','and it can be taken back');
select pg_temp.fails(format('select pg_temp.vouch(''a'',%L)',x),'mine_invalid') from unnest(array['{}','{"recommend":"ya"}','{"recommend":true,"tags":["murah"]}','{"recommend":false,"tags":["fast"]}','{"recommend":true,"tags":"fast"}']) x;

-- A reviewed shop takes over what was said about its open-data copy.
create function pg_temp.publish(n integer) returns text language plpgsql as $$
declare v uuid; c text := 'CCM-'||lpad(n::text,12,'0');
begin
  v := public.own_data_source_promote_v1('00000000-0000-4000-8000-000000000001','src-00000000-0000-4000-8000-'||lpad(n::text,12,'0'));
  update public.place_registry_master set registry_status='published',canonical_place_id=c,published_at=now() where id=v;
  perform public.own_data_publish_v1(v,public.own_data_review_v1(v)->>'source_sha256','Lawatan','00000000-0000-4000-8000-000000000001',gen_random_uuid());
  return c;
end $$;
select pg_temp.on_shop('b','save',4),pg_temp.publish(4);
select pg_temp.ok(pg_temp.act('b','vouches','{"id":"CCM-000000000004"}')='{"mine":{"recommend":true,"tags":["tasty"]},"stats":{"up":1,"down":0,"tags":{"tasty":1}}}','recommendations follow the shop');
select pg_temp.ok(pg_temp.act('b','save','{"id":"CCM-000000000004"}')->>'added'='true' and pg_temp.names(pg_temp.on_shop('b','unsave',4))='Kedai 4+S','an old bookmark can still be removed');

-- Limits, blocked accounts, nonsense.
select pg_temp.ok(count(*)=500,'five hundred shops') from (select pg_temp.on_shop('rajin','save',n) from generate_series(3,502) n) x;
select pg_temp.fails($q$select pg_temp.on_shop('rajin','save',503)$q$,'mine_limit');
select pg_temp.ok(pg_temp.on_shop('rajin','visit',3)->>'added'='true','a full list can still be marked');
select pg_temp.fails($q$select pg_temp.on_shop('jahat','save',3)$q$,'mine_blocked');
select pg_temp.fails(format('select pg_temp.act(%L,%L,%L)',u,a,i),'mine_invalid') from (values('','list','{}'),(null,'list','{}'),(repeat('x',129),'list','{}'),('a','padam','{}'),('a',null,'{}'),('a','save','{}'),
  ('a','save','{"id":5}'),('a','save','{"id":""}'),('a','save','[]'),('a','list',null)) x(u,a,i);

-- "Forget me" leaves nothing, and still works for a blocked account.
create function pg_temp.hours(u text) returns jsonb language sql as $$ select public.own_data_hours_submit_v1(u,'src-00000000-0000-4000-8000-000000000005','[[[480,1320]],null,null,null,null,null,null]') $$;
select pg_temp.hours(u) from unnest(array['a','b']) u;
select pg_temp.ok(answers=2 and hours->0<>'null','two people agree on the hours') from public.own_data_hours_v1(array['src-00000000-0000-4000-8000-000000000005']);
create function pg_temp.sent(u text,name text) returns uuid language sql as $$
  select public.own_data_shop_submit_v1(u,'',jsonb_build_object('name',name,'category','Gerai','lat',3.1,'lng',101.45));
  select (x->>'id')::uuid from jsonb_array_elements(public.own_data_shop_mine_v1(u,'')->'shops') x where x->>'name'=name $$;
select pg_temp.sent('a','Gerai Menunggu'),public.own_data_shop_decide_v1('admin@example.test',pg_temp.sent('a','Gerai Xyzzy Lulus'),'approve'),pg_temp.sent('b','Gerai Lain');
select pg_temp.vouch('a','{"recommend":true}'),pg_temp.act('a','forget'),pg_temp.act('jahat','forget');
select pg_temp.ok(pg_temp.act('a','list')='{"shops":[],"links":[]}' and pg_temp.on_shop('a','vouches',4)->'mine'='null' and pg_temp.on_shop('a','vouches',4)->'stats'->>'up'='1','everything of one person is gone, others stay');
select pg_temp.ok(answers=1 and hours->0='null','their opening hours no longer count') from public.own_data_hours_v1(array['src-00000000-0000-4000-8000-000000000005']);
select pg_temp.ok(public.own_data_shop_mine_v1('a','')->'shops'='[]' and jsonb_array_length(public.own_data_shop_mine_v1('b','')->'shops')=1,'nothing says who sent the shops');
select pg_temp.ok((select string_agg(display_name,',')='Gerai Xyzzy Lulus' from public.own_data_nearby_v1(3.1,101.45,2000,50,'xyzzy')) and
  (select count(*)=0 from own_data_private.shop_submissions where display_name='Gerai Menunggu'),'the published shop stays, the waiting one is gone');
select pg_temp.ok(jsonb_array_length(pg_temp.act('rajin','list')->'shops')=500,'the others keep theirs');

-- The public can neither read nor call any of it.
set local role anon;
select pg_temp.fails(q,'permission denied') from unnest(array['select * from own_data_private.my_shops','select * from own_data_private.my_links',
  'select * from own_data_private.shop_vouches','select public.own_data_mine_v1(''a'',''list'')']) q;
set local role authenticated;
select pg_temp.fails(q,'permission denied') from unnest(array['select * from own_data_private.my_shops','select public.own_data_mine_v1(''a'',''list'')']) q;
rollback;
