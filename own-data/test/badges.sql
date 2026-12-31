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
create function pg_temp.act(u text,action text,item jsonb default '{}') returns jsonb language sql as $$ select public.own_data_badges_v1(u,action,item) $$;
create function pg_temp.sync(u text,counts jsonb default '{}') returns jsonb language sql as $$ select pg_temp.act(u,'sync',jsonb_build_object('counts',counts)) $$;
-- "kakiMakan 5:1" is a count of five and the first level; "*" is not yet congratulated, "#2" is second on the profile.
create function pg_temp.brief(r jsonb) returns text language sql as $$
  select string_agg((x->>'id')||' '||(x->>'done')||':'||jsonb_array_length(x->'reached')||case when (x->>'seen')::int<jsonb_array_length(x->'reached') then '*' else '' end
      ||coalesce('#'||(x->>'shown'),''),', ' order by n) from jsonb_array_elements(r->'badges') with ordinality t(x,n) where (x->>'done')::int>0 $$;
create function pg_temp.has(u text) returns text language sql as $$
  select pg_temp.brief(own_data_private.badges_of(encode(sha256(convert_to('own-data-mine:'||u,'UTF8')),'hex'))) $$;

insert into auth.users(id,email) values('00000000-0000-4000-8000-000000000001','admin@example.test') on conflict do nothing;
insert into public.admin_profiles(id,email,role,status) values('00000000-0000-4000-8000-000000000001','admin@example.test','admin','active')
  on conflict(id) do update set email=excluded.email,role=excluded.role,status=excluded.status;
insert into public.users_mirror(firebase_uid,account_status) values('jahat','suspended');
set local role service_role;

-- Twelve badges with three goals each and the special one, nothing reached.
select pg_temp.ok(jsonb_array_length(r->'badges')=13 and pg_temp.brief(r) is null
  and (select bool_and(jsonb_array_length(x->'goals')=case when x->>'id'='sifuSeribu' then 1 else 3 end and x->'reached'='[]') from jsonb_array_elements(r->'badges') x)
  and r->'badges'->0='{"id":"kakiMakan","goals":[5,25,100],"done":0,"reached":[],"seen":0,"shown":null}','twelve badges, each with three goals, and the special one') from pg_temp.sync('a') r;
select pg_temp.ok(not exists (select 1 from own_data_private.badges),'nothing is stored for nothing done');

-- The special badge has one level only, at a thousand reviews. Only reviews
-- written here count (reviews.sql), so a phone cannot claim them.
select pg_temp.ok(pg_temp.brief(pg_temp.sync('khas','{"sifuSeribu":5000,"lidahJujur":999}'))='lidahJujur 999:3*','not at the phone''s word');
insert into own_data_private.shop_reviews(place_id,owner,author,rating,proof,status)
  select 'lain-'||n,encode(sha256('own-data-mine:khas'),'hex'),'Khas',5,'checkin','shown' from generate_series(1,1000) n;
select pg_temp.ok(pg_temp.brief(pg_temp.sync('khas'))='lidahJujur 1000:3*, sifuSeribu 1000:1*','reached at 1,000');
select pg_temp.ok(pg_temp.act('khas','show','{"badges":["sifuSeribu"]}')->'badges'->12->'shown'='1' and pg_temp.act('b','of','{"id":"khas"}')='{"badges":[{"id":"sifuSeribu","level":1}]}','it can be shown to others');
select pg_temp.ok(public.own_data_mine_v1('khas','forget','{}') is not null and pg_temp.brief(pg_temp.sync('khas')) is null,'and is forgotten with the account');

-- What the phone counted.
select pg_temp.ok(pg_temp.brief(pg_temp.sync('a','{"kameraDulu":2,"jimatBijak":7,"kataOrangSedap":200}'))='kameraDulu 2:0, kataOrangSedap 200:3*, jimatBijak 7:1*','a goal is reached exactly at its number, several at once if need be');
create temp table before on commit drop as select reached from own_data_private.badges where badge='jimatBijak';
select pg_temp.ok(pg_temp.brief(pg_temp.sync('a','{"kameraDulu":3,"jimatBijak":1}'))='kameraDulu 3:1*, kataOrangSedap 200:3*, jimatBijak 7:1*','a count never goes down');
select pg_temp.ok(pg_temp.brief(pg_temp.sync('a','{"jimatBijak":31}'))='kameraDulu 3:1*, kataOrangSedap 200:3*, jimatBijak 31:2*','the next level');
select pg_temp.ok((select b.reached[1]=x.reached[1] and b.reached[2]>=b.reached[1] from own_data_private.badges b,before x where b.badge='jimatBijak'),'keeps the date of the first');
select pg_temp.ok(pg_temp.brief(pg_temp.act('a','seen'))='kameraDulu 3:1, kataOrangSedap 200:3, jimatBijak 31:2','congratulated');
select pg_temp.ok(pg_temp.brief(pg_temp.sync('a','{"kameraDulu":15}'))='kameraDulu 15:2*, kataOrangSedap 200:3, jimatBijak 31:2','and again only for the new level');
select pg_temp.ok(pg_temp.has('b') is null,'nobody else gets them');
select pg_temp.fails(format('select pg_temp.sync(''a'',%L)',x),'mine_invalid') from unnest(array['[]','"x"','{"lain":1}','{"kameraDulu":-1}','{"kameraDulu":1.5}','{"kameraDulu":"3"}','{"kameraDulu":1000000}','{"kameraDulu":null}']) x;

-- What is recorded here is counted here, whatever the phone says.
select public.own_data_source_load_v1('00000000-0000-4000-8000-000000000001','2026-12-16.0',(select jsonb_agg(jsonb_build_object(
  'id','00000000-0000-4000-8000-'||lpad(n::text,12,'0'),'name','Kedai '||n,'area','Ujian','state','Selangor','lat',3.2+n*0.003,'lng',101.45,
  'category','Kafe','confidence',0.9,'dataset','meta','license','CDLA-Permissive-2.0')) from generate_series(1,20) n));
select public.own_data_source_show_v1('00000000-0000-4000-8000-000000000001','Ujian',true);
create function pg_temp.shop(u text,action text,n int,more jsonb default '{}') returns jsonb language sql as $$
  select public.own_data_mine_v1(u,action,jsonb_build_object('id','src-00000000-0000-4000-8000-'||lpad(n::text,12,'0'))||more) $$;
select pg_temp.ok(count(*)=5,'five shops visited') from (select pg_temp.shop('c','visit',n) from generate_series(1,5) n) x;
select pg_temp.shop('c','save',1);
select pg_temp.ok(pg_temp.brief(pg_temp.sync('c','{"tunaiJanji":30,"penjejakGerai":20}'))='kakiMakan 5:1*','visits counted; saving afterwards keeps no promise');
select pg_temp.shop('c','save',6); select pg_temp.shop('c','visit',6); select pg_temp.shop('c','vouch',6,'{"recommend":true}');
select pg_temp.ok(pg_temp.brief(pg_temp.sync('c','{"kakiMakan":25,"lidahJujur":2}'))='kakiMakan 25:2*, tunaiJanji 1:1*, lidahJujur 3:1*','saved first and visited later does; recommendations add to reviews');
select pg_temp.shop('c','unvisit',6); select pg_temp.shop('c','unvouch',6);
select pg_temp.ok(pg_temp.brief(pg_temp.sync('c'))='kakiMakan 25:2*, tunaiJanji 1:1*, lidahJujur 3:1*','and a badge is never taken back');
insert into own_data_private.shop_submissions(sender,display_name,primary_category,area,state,latitude,longitude,status,reason,decided_at)
  select own_data_private.shop_sender('d'),'Gerai '||n,(select category from own_data_private.shop_kinds limit 1),'Ujian','Selangor',3.2,101.4+n*0.01,case when n=1 then 'approved' when n=2 then 'pending' else 'rejected' end,case when n=3 then 'wrong' end,case when n<>2 then clock_timestamp() end from generate_series(1,3) n;
select pg_temp.ok(pg_temp.brief(pg_temp.sync('d'))='penjejakGerai 1:1*','only approved shops count');

-- Private until its owner chooses, three at most.
select pg_temp.ok(pg_temp.act('b','of','{"id":"a"}')='{"badges":[]}','others see nothing by default');
select pg_temp.ok(pg_temp.brief(pg_temp.act('a','show','{"badges":["jimatBijak","kameraDulu"]}'))='kameraDulu 15:2*#2, kataOrangSedap 200:3, jimatBijak 31:2#1','chosen, in that order');
select pg_temp.ok(pg_temp.act('b','of','{"id":"a"}')='{"badges":[{"id":"jimatBijak","level":2},{"id":"kameraDulu","level":2}]}','others see those, without counts');
select pg_temp.ok(pg_temp.brief(pg_temp.act('a','show','{"badges":["kataOrangSedap","jimatBijak","kameraDulu"]}'))='kameraDulu 15:2*#3, kataOrangSedap 200:3#1, jimatBijak 31:2#2','another order');
select pg_temp.fails(format('select pg_temp.act(''a'',''show'',%L)',x),'mine_invalid') from unnest(array['{}','{"badges":"jimatBijak"}','{"badges":["kakiMakan"]}','{"badges":["lain"]}','{"badges":[null]}',
  '{"badges":["jimatBijak","jimatBijak"]}','{"badges":["jimatBijak","kameraDulu","kataOrangSedap","kakiMakan"]}']) x;
select pg_temp.ok(jsonb_array_length(pg_temp.act('b','of','{"id":"a"}')->'badges')=3,'a refusal changes nothing');
select pg_temp.act('a','show','{"badges":[]}');
select pg_temp.ok(pg_temp.act('b','of','{"id":"a"}')='{"badges":[]}','and hidden again');

-- Accounts.
select pg_temp.fails($q$select pg_temp.sync('jahat','{"jimatBijak":7}')$q$,'mine_blocked');
select pg_temp.fails(format('select pg_temp.act(%s)',x),'mine_invalid') from unnest(array['null,''sync''',''''',''sync''','''a'',null','''a'',''lain''','''a'',''sync'',''[]''','''a'',''of''','''a'',''of'',''{"id":5}''']) x;
select pg_temp.act('d','show','{"badges":["penjejakGerai"]}');
reset role;
insert into public.users_mirror(firebase_uid,account_status) values('d','suspended');
set local role service_role;
select pg_temp.ok(pg_temp.act('b','of','{"id":"d"}')='{"badges":[]}','a suspended account shows nothing');
select public.own_data_mine_v1('c','forget');
select pg_temp.ok(pg_temp.has('c') is null and pg_temp.has('a') is not null,'deleting an account takes its badges, and only its own');

-- Nobody reaches any of it directly.
reset role;
select pg_temp.ok(not has_table_privilege(r,'own_data_private.badges','select') and not has_function_privilege(r,'public.own_data_badges_v1(text,text,jsonb)','execute')
  and not has_function_privilege(r,'public.own_data_mine_v1(text,text,jsonb)','execute'),'closed to '||r) from unnest(array['anon','authenticated']) r;
rollback;
