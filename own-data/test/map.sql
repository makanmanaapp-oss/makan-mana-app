-- Run like place_import_and_search.sql: disposable local database only.
-- Compares own_data_map_v1 with a plain count over the tables, for random areas and every filter.
begin;
create function pg_temp.ok(c boolean,what text) returns void language plpgsql as $$
begin if c is not true then raise exception 'FAILED: %',what; end if; raise notice 'ok: %',what; end $$;
create function pg_temp.fails(q text,expected text) returns void language plpgsql as $$
begin
  begin execute q; exception when others then
    if sqlerrm not like '%'||expected||'%' then raise exception 'FAILED: % gave %',q,sqlerrm; end if;
    raise notice 'ok: refused (%)',expected; return; end;
  raise exception 'FAILED: allowed %',q; end $$;
insert into auth.users(id,email) values('00000000-0000-4000-8000-000000000001','admin@example.test');
insert into public.admin_profiles(id,email,role,status) values ('00000000-0000-4000-8000-000000000001','admin@example.test','admin','active')
  on conflict(id) do update set role=excluded.role,status=excluded.status;

-- 3,000 shops: most around one town, some across the country, some on one shared point, a tenth not visible.
select setseed(0.42);
insert into public.own_data_source_places(source_place_id,display_name,address,area,latitude,longitude,primary_category,search_terms,confidence,dataset,license,release,status,state,night)
select 'src-00000000-0000-4000-8000-'||lpad(i::text,12,'0'),
  (array['Warung Sarapan Pagi','Restoran Nasi Kandar','Kopitiam 24 Jam','ZUS Coffee','Burger Tepi Jalan'])[1+i%5]||' '||i,'Jalan '||i%40,'Bandar Ujian',
  case when i%50=0 then 3.1 when i%7=0 then 1.5+random()*5 else 3.1+(random()-.5)*.08 end,
  case when i%50=0 then 101.6 when i%7=0 then 100.5+random()*3 else 101.6+(random()-.5)*.08 end,
  (array['Mamak','Kafe','Restoran nasi ayam','Kedai kopi','Burger'])[1+i%5],case when i%5=3 then 'kopi coffee' else '' end,.9,'meta','CDLA-Permissive-2.0','2026-12-01.0',
  case when i%10=0 and i%50<>0 then (array['hidden','rejected'])[1+(i/10)%2] else 'visible' end,'Selangor',case when i%5=2 then 'name' else '' end
from generate_series(1,3000) i;
insert into public.own_data_hours(place_id,hours,origin)
select 'src-00000000-0000-4000-8000-'||lpad(i::text,12,'0'),jsonb_build_array(h,h,h,h,h,h,'[]'::jsonb),'community'
from generate_series(1,3000,9) i cross join lateral (select (array['[[0,1440]]','[[720,1320]]','[]'])[1+i%3]::jsonb as h) h;
-- Two shops that somebody at MakanMana checked: one with every fact, one temporarily closed.
create temp table checked(id uuid);
do $$ declare v uuid; n integer; begin
  foreach n in array array[1,2] loop
    v := public.own_data_source_promote_v1('00000000-0000-4000-8000-000000000001','src-00000000-0000-4000-8000-'||lpad(n::text,12,'0'));
    update public.place_registry_master set registry_status='published',canonical_place_id='CCM-'||n,published_at=now(),
      halal_status=case n when 1 then 'verified_halal' else halal_status end,price_range=case n when 1 then 'budget' else price_range end,
      latitude=3.1,longitude=101.6+n*.001,business_status=case n when 2 then 'temporarily_closed' else business_status end where id=v;
    perform public.own_data_publish_v1(v,public.own_data_review_v1(v)->>'source_sha256','Lawatan','00000000-0000-4000-8000-000000000001',gen_random_uuid());
    insert into checked values (v);
  end loop; end $$;
grant select on checked to anon;

-- The rules written out again, without an index or a limit.
create function pg_temp.plain(s double precision,n double precision,w double precision,e double precision,term text,price text,halal boolean,meal text,d integer)
returns table(id text,lat double precision,lng double precision) language sql stable as $$
  with open as (select h.place_id,public.own_data_meal_open_v1(meal,h.hours,d) as yes from public.own_data_hours h where meal is not null)
  select x.id,x.lat,x.lng from (
    select s.source_place_id as id,s.latitude as lat,s.longitude as lng,concat_ws(' ',s.display_name,s.primary_category,s.search_terms,s.address,s.area) as words,
        null::text as price_range,'unknown' as halal_status,'active' as business_status,
        case meal when 'breakfast' then s.breakfast when 'lunch' then s.lunch when 'night' then s.night end<>'' as guess
      from public.own_data_source_places s where s.status='visible'
    union all
    select p.canonical_place_id,p.latitude,p.longitude,concat_ws(' ',p.display_name,p.branch_name,p.primary_category,p.address),p.price_range,p.halal_status,p.business_status,
        (select case meal when 'breakfast' then s.breakfast when 'lunch' then s.lunch when 'night' then s.night end<>'' from public.own_data_source_places s where s.registry_id=h.registry_id)
      from public.own_data_publication_heads h join public.own_data_publications p using (publication_id) where h.active
  ) x left join open o on o.place_id=x.id
  where not (x.lat<s or x.lat>n or x.lng<w or x.lng>e) and (price is null or x.price_range=price) and (not halal or x.halal_status='verified_halal')
    and (meal is null or (coalesce(o.yes,x.guess,false) and x.business_status='active'))
    and (select coalesce(bool_and(position(v in lower(x.words))>0),true) from unnest(string_to_array(nullif(btrim(lower(term)),''),' ')) v where v<>'')
$$;
create function pg_temp.km(a double precision,b double precision,c double precision,d double precision) returns double precision language sql immutable as $$
  select 12742*asin(least(1,sqrt(power(sind((c-a)/2),2)+cosd(a)*cosd(c)*power(sind((d-b)/2),2)))) $$;

set local role anon;
do $$
declare i integer; c record; m jsonb; want integer; got integer; whole integer := 0; many integer := 0; pages text[]; w text[]; k double precision; last double precision; r jsonb;
begin
  for i in 1..400 loop
    select s,s+size as n,w0 as w,w0+size as e,la,lo,
        (array['','','kopi','ZUS  coffee','nasi KANDAR','%','jalan 7'])[1+i%7] as term,(array[null,null,null,null,'budget'])[1+i%5] as price,i%11=0 as halal,
        (array[null,null,'breakfast','lunch','night'])[1+(i/3)%5] as meal,i%7 as d into c
      from (select 3.1-size*random() as s,101.6-size*random() as w0,size,3.05+random()*.1 as la,101.55+random()*.1 as lo
        from (select (array[.002,.01,.03,.2,9.0])[1+i%5]*(.5+random()/2) as size) z) y;
    m := public.own_data_map_v1(c.s,c.n,c.w,c.e,c.la,c.lo,7,0,true,c.term,c.price,c.halal,c.meal,c.d);
    select count(*) into want from pg_temp.plain(c.s,c.n,c.w,c.e,c.term,c.price,c.halal,c.meal,c.d);
    if (m->>'total')::integer<>want then raise exception 'FAILED: total % is not % for %',m->>'total',want,c; end if;
    select coalesce(sum((x->>'n')::integer),0) into got from jsonb_array_elements(m->'marks') x;
    if got<>want then raise exception 'FAILED: marks add up to % of % for %',got,want,c; end if;
    if want>400 then whole := whole+1; if jsonb_array_length(m->'marks')>1681 then raise exception 'FAILED: too many cells'; end if;
      if exists (select 1 from jsonb_array_elements(m->'marks') x where ((x->>'n')::integer=1)<>(x ? 'id') or x ? 'name') then raise exception 'FAILED: cell shape'; end if;
    else
      if (select coalesce(string_agg(x->>'id',',' order by x->>'id' collate "C"),'') from jsonb_array_elements(m->'marks') x)
        <>(select coalesce(string_agg(p.id,',' order by p.id collate "C"),'') from pg_temp.plain(c.s,c.n,c.w,c.e,c.term,c.price,c.halal,c.meal,c.d) p) then
        raise exception 'FAILED: other shops marked for %',c; end if;
    end if;
    -- Every page, nearest first, no shop twice.
    if want between 1 and 120 then many := many+1; pages := '{}'; last := -1;
      for got in 0..(want-1)/7 loop
        r := public.own_data_map_v1(c.s,c.n,c.w,c.e,c.la,c.lo,7,got*7,false,c.term,c.price,c.halal,c.meal,c.d);
        if jsonb_array_length(r->'marks')<>0 then raise exception 'FAILED: marks were not asked for'; end if;
        for m in select * from jsonb_array_elements(r->'places') loop
          k := pg_temp.km(c.la,c.lo,(m->>'latitude')::double precision,(m->>'longitude')::double precision);
          if k<last*(1-1e-3) then raise exception 'FAILED: % km after % km for %',k,last,c; end if;
          last := k; pages := pages||(m->>'canonical_place_id');
        end loop;
      end loop;
      select array_agg(p.id order by p.id collate "C") into w from pg_temp.plain(c.s,c.n,c.w,c.e,c.term,c.price,c.halal,c.meal,c.d) p;
      if (select array_agg(x order by x collate "C") from unnest(pages) x) is distinct from w then raise exception 'FAILED: pages miss or repeat a shop for %',c; end if;
    end if;
  end loop;
  perform pg_temp.ok(whole>20 and many>20,format('400 random areas agree with a plain count (%s with cells, %s paged to the end)',whole,many));
end $$;
-- The same shops as the search in installed apps.
select pg_temp.ok((select (public.own_data_map_v1(3.09,3.095,101.59,101.6,p_limit=>0,p_term=>'kafe')->>'total')::integer
  =(select count(*) from public.own_data_area_v2(3.09,3.095,101.59,101.6,'',100,'kafe'))),'agrees with own_data_area_v2');
select pg_temp.ok((select m->'places'->0->>'canonical_place_id'='CCM-1' and m->'places'->0->>'halal_status'='verified_halal' and m->'places'->0->>'review_state'='reviewed' and (m->>'total')::integer=1
  and (m->>'reviewed')::boolean and m->'marks'->0->>'name' like 'Restoran Nasi Kandar%' from public.own_data_map_v1(3,3.2,101.5,101.7,p_verified_halal=>true) m),'a checked shop brings its facts');
select pg_temp.ok((select bool_and((public.own_data_map_v1(3,3.2,101.5,101.7,p_verified_halal=>true,p_term=>w)->>'total')::integer=n) from (values ('kafe',1),('kandar KAFE',1),('kafe jepun',0)) v(w,n)),
  'every word may be in another field of a checked shop');
select pg_temp.ok((select count(*)=60 from jsonb_array_elements(public.own_data_map_v1(3.0999999,3.1000001,101.5999999,101.6000001)->'marks')),'shops on one point are all there');
select pg_temp.ok((select (m->>'total')::integer=0 and m->'marks'='[]' and m->'places'='[]' from public.own_data_map_v1(-10,-9,20,21) m),'an empty area');
select pg_temp.fails('select public.own_data_map_v1(3,3,101,102)','own_data_invalid_viewport');
select pg_temp.fails('select public.own_data_map_v1(3,''nan'',101,102)','own_data_invalid_viewport');
select pg_temp.fails('select public.own_data_map_v1(3,4,101,102,3.1)','own_data_invalid_viewport');
select pg_temp.fails('select public.own_data_map_v1(3,4,101,102,95,101)','own_data_invalid_viewport');
select pg_temp.fails('select public.own_data_map_v1(3,4,101,102,p_limit=>101)','own_data_invalid_viewport');
select pg_temp.fails('select public.own_data_map_v1(3,4,101,102,p_offset=>1001)','own_data_invalid_viewport');
select pg_temp.fails($q$select public.own_data_map_v1(3,4,101,102,p_meal=>'dinner')$q$,'own_data_invalid_filter');
select pg_temp.fails($q$select public.own_data_map_v1(3,4,101,102,p_meal=>'lunch',p_day=>7)$q$,'own_data_invalid_filter');
select pg_temp.fails($q$select public.own_data_map_v1(3,4,101,102,p_price_range=>'cheap')$q$,'own_data_invalid_filter');
select pg_temp.fails($q$select public.own_data_map_v1(3,4,101,102,p_term=>repeat('a',81))$q$,'own_data_invalid_filter');
reset role;
-- A shop that is taken back disappears at once, with its open-data copy.
update public.place_registry_master set registry_status='draft' where id in (select id from checked);
set local role anon;
select pg_temp.ok((select (m->>'total')::integer=0 and not (m->>'reviewed')::boolean from public.own_data_map_v1(3,3.2,101.5,101.7,p_verified_halal=>true) m),'a withdrawn shop is gone');
reset role;
rollback;
