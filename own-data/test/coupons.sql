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
insert into auth.users(id,email) values('00000000-0000-4000-8000-000000000001','admin@example.test') on conflict do nothing;
insert into public.admin_profiles(id,email,role,status) values('00000000-0000-4000-8000-000000000001','admin@example.test','admin','active')
  on conflict(id) do update set email=excluded.email,role=excluded.role,status=excluded.status;
insert into public.users_mirror(firebase_uid,account_status) values('jahat','suspended');
set local role service_role;
create function pg_temp.c(u text,action text,item jsonb default '{}') returns jsonb language sql as $$
  select public.own_data_coupons_v1(u,case u when 'x' then 'admin@example.test' else 'b@example.test' end,action,item) $$;
create function pg_temp.use(u text,code text) returns text language sql as $$
  select coalesce(r->>'problem',r->>'plan') from (select pg_temp.c(u,'redeem',jsonb_build_object('code',code)) r) x $$;

select pg_temp.fails($q$select pg_temp.c('a','set','{"code":"PERCUMA"}')$q$,'mine_not_admin');
select pg_temp.fails($q$select pg_temp.c('a','all')$q$,'mine_not_admin');
select pg_temp.ok(pg_temp.c('x','set','{"code":" makan 30 ","days":30,"max":2,"note":"Ujian"}')->'coupons'->0 @> '{"code":"MAKAN30","plan":"pro","days":30,"max":2,"uses":0,"active":true,"running":0}','an admin makes one');
select pg_temp.fails($q$select pg_temp.c('x','set','{"code":"A"}')$q$,'mine_invalid');
select pg_temp.fails($q$select pg_temp.c('x','set','{"code":"ABC","days":400}')$q$,'mine_invalid');
select pg_temp.fails($q$select pg_temp.c('x','set','{"code":"ABC","plan":"raja"}')$q$,'mine_invalid');
select pg_temp.fails($q$select pg_temp.c('x','set','{"code":"ABC","until":"esok"}')$q$,'mine_invalid');
select pg_temp.ok(pg_temp.c('a','mine')->'plan'='null','nothing yet');
select pg_temp.ok(pg_temp.use('a','makan30')='pro','used in any letters');
select pg_temp.ok((pg_temp.c('a','mine')->>'expires_at')::timestamptz between now()+interval '29 days 23 hours' and now()+interval '30 days 1 hour','for thirty days');
select pg_temp.ok(pg_temp.use('a','MAKAN30')='used' and pg_temp.use('a','TIADA')='unknown','once each');
select pg_temp.c('x','set','{"code":"LAIN","plan":"plus","days":7}');
select pg_temp.ok(pg_temp.use('a','LAIN')='running','one at a time');
select pg_temp.ok(pg_temp.use('b','MAKAN30')='pro','somebody else');
select pg_temp.ok(pg_temp.use('c','MAKAN30')='full','then it is full');
select pg_temp.c('x','set','{"code":"LAIN","plan":"plus","days":7,"until":"2026-01-01T00:00:00Z"}');
select pg_temp.ok(pg_temp.use('c','LAIN')='ended','ended');
select pg_temp.c('x','set','{"code":"LAIN","plan":"plus","days":7,"active":false}');
select pg_temp.ok(pg_temp.use('c','LAIN')='unknown','switched off');
select pg_temp.fails($q$select pg_temp.use('jahat','MAKAN30')$q$,'mine_blocked');
update own_data_private.coupon_uses set expires_at=clock_timestamp()-interval '1 second';
select pg_temp.ok(pg_temp.c('a','mine')->'plan'='null' and pg_temp.c('a','mine')->>'expires_at' is not null,'over by itself');
select pg_temp.c('x','set','{"code":"LAIN","plan":"plus","days":7}');
select pg_temp.ok(pg_temp.use('a','LAIN')='plus' and pg_temp.use('a','MAKAN30')='used','a new one afterwards, not the old one');
select pg_temp.use('d','SALAH'||n) from generate_series(1,10) n;
select pg_temp.fails($q$select pg_temp.use('d','LAIN')$q$,'mine_limit');
update own_data_private.coupon_tries set at=at-interval '1 hour';
select pg_temp.ok(pg_temp.use('d','LAIN')='plus','ten wrong codes close it for an hour');
select public.own_data_threads_v1('d','','forget');
select pg_temp.ok(pg_temp.c('d','mine')->'expires_at'='null' and (select uses from own_data_private.coupons where code='LAIN')=2,'a deleted account leaves only a number');
reset role;
select pg_temp.ok(not has_function_privilege('anon','public.own_data_coupons_v1(text,text,text,jsonb)','execute') and not has_table_privilege('authenticated','own_data_private.coupons','select'),'only the Edge Function gets in');
rollback;
