-- Reviews of shops on our own map.
--
-- One per person and shop, five new ones a day. Who was there is proven here:
-- the check-in and the review must both happen within 500 metres of the shop, at
-- least five minutes apart. Where the phone was is compared, never kept. A review
-- from the meal history is taken at the phone's word, and one for a delivery
-- waits for an admin. Three reports hide a review until an admin has looked.
-- Reached through the Edge Function "kedai-saya", which checks the sign-in.
begin;

create table own_data_private.shop_checkins (
  -- The same hash of the account ID as own_data_private.my_shops.
  owner text not null check (owner ~ '^[0-9a-f]{64}$'),
  place_id text not null check (length(place_id) between 1 and 256),
  arrived_at timestamptz not null default clock_timestamp(),
  primary key (owner,place_id)
);

create table own_data_private.shop_reviews (
  id uuid primary key default gen_random_uuid(),
  place_id text not null check (length(place_id) between 1 and 256),
  owner text not null check (owner ~ '^[0-9a-f]{64}$'),
  -- The name its writer goes by in the app, shown with the review.
  author text not null check (length(author) between 1 and 60),
  rating smallint not null check (rating between 1 and 5),
  -- 500 letters as people count them: one in Tamil can take three characters.
  words text check (length(words) between 1 and 1500),
  proof text not null check (proof in ('checkin','meal','delivery')),
  status text not null check (status in ('shown','waiting','hidden')),
  -- An admin has seen these words: reports no longer hide them.
  cleared boolean not null default false,
  created_at timestamptz not null default clock_timestamp(),
  updated_at timestamptz not null default clock_timestamp(),
  unique (owner,place_id)
);
create index shop_reviews_place_idx on own_data_private.shop_reviews(place_id,updated_at desc) where status='shown';
create index shop_reviews_waiting_idx on own_data_private.shop_reviews(updated_at) where status='waiting';

create table own_data_private.shop_review_reports (
  review_id uuid not null references own_data_private.shop_reviews(id) on delete cascade,
  reporter text not null check (reporter ~ '^[0-9a-f]{64}$'),
  primary key (review_id,reporter)
);
create index shop_review_reports_reporter_idx on own_data_private.shop_review_reports(reporter);

alter table own_data_private.shop_checkins enable row level security;
alter table own_data_private.shop_reviews enable row level security;
alter table own_data_private.shop_review_reports enable row level security;
revoke all on own_data_private.shop_checkins,own_data_private.shop_reviews,own_data_private.shop_review_reports from public,anon,authenticated;
grant select,insert,update,delete on own_data_private.shop_checkins,own_data_private.shop_reviews,own_data_private.shop_review_reports to service_role;

-- What one person sees at a shop. "ready_in" counts the seconds until they may
-- write, so that a wrong clock on the phone does not matter.
create function own_data_private.reviews_of(p_owner text,p_place_id text) returns jsonb
language sql stable security invoker set search_path = '' as $$
  select jsonb_build_object(
    'mine',(select jsonb_build_object('rating',r.rating,'words',r.words,'proof',r.proof,'status',r.status,'at',r.updated_at)
      from own_data_private.shop_reviews r where r.owner=p_owner and r.place_id=p_place_id),
    'ready_in',(select greatest(0,ceil(extract(epoch from c.arrived_at+interval '5 minutes'-clock_timestamp())))::integer
      from own_data_private.shop_checkins c where c.owner=p_owner and c.place_id=p_place_id and c.arrived_at>clock_timestamp()-interval '12 hours'),
    'count',(select count(*) from own_data_private.shop_reviews r where r.place_id=p_place_id and r.status='shown'),
    'average',(select round(avg(r.rating),1) from own_data_private.shop_reviews r where r.place_id=p_place_id and r.status='shown'),
    'reviews',coalesce((select jsonb_agg(jsonb_build_object('id',x.id,'author',x.author,'rating',x.rating,'words',x.words,'proof',x.proof,
        'at',x.updated_at,'mine',x.owner=p_owner) order by x.updated_at desc,x.id)
      from (select * from own_data_private.shop_reviews r where r.place_id=p_place_id and r.status='shown' order by r.updated_at desc,r.id limit 30) x),'[]'::jsonb));
$$;

-- "arrive" checks in, "write" sends or changes a review, "remove" takes it back,
-- "report" complains about somebody else's. "waiting" and "decide" are for admins.
create function public.own_data_reviews_v1(p_uid text,p_email text,p_action text,p_item jsonb default '{}') returns jsonb
language plpgsql security invoker set search_path = '' as $$
declare v_owner text; v_id text := p_item->>'id'; v_place text; v_lat double precision; v_lng double precision; v_admin uuid;
  v_words text; v_author text; v_proof text := p_item->>'proof'; r own_data_private.shop_reviews%rowtype;
begin
  if p_uid is null or length(p_uid) not between 1 and 128 or p_action is null or jsonb_typeof(p_item) is distinct from 'object'
    or p_action not in ('of','arrive','write','remove','report','waiting','decide')
    or (p_action<>'waiting' and (jsonb_typeof(p_item->'id') is distinct from 'string' or length(v_id) not between 1 and 256))
    or (p_action in ('report','decide') and v_id !~ '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$') then
    raise exception 'own_data_mine_invalid'; end if;
  v_owner := encode(sha256(convert_to('own-data-mine:'||p_uid,'UTF8')),'hex');

  if p_action in ('waiting','decide') then
    v_admin := own_data_private.shop_admin(p_email);
    if v_admin is null then raise exception 'own_data_mine_not_admin'; end if;
    if p_action='decide' then
      if jsonb_typeof(p_item->'show') is distinct from 'boolean' then raise exception 'own_data_mine_invalid'; end if;
      update own_data_private.shop_reviews set status=case when (p_item->>'show')::boolean then 'shown' else 'hidden' end,cleared=true
        where id=v_id::uuid returning * into r;
      if not found then raise exception 'own_data_mine_unavailable'; end if;
      perform own_data_private.source_audit(v_admin,case r.status when 'shown' then 'review_shown' else 'review_hidden' end,r.place_id,jsonb_build_object('review',r.id));
    end if;
    return jsonb_build_object('reviews',coalesce((select jsonb_agg(jsonb_build_object('id',x.id,'place',
          (select d.display_name from public.own_data_detail_v2(x.place_id) d),'author',x.author,'rating',x.rating,'words',x.words,'proof',x.proof,'at',x.updated_at,
          'reports',(select count(*) from own_data_private.shop_review_reports p where p.review_id=x.id)) order by x.updated_at,x.id)
        from (select * from own_data_private.shop_reviews w where w.status='waiting' order by w.updated_at,w.id limit 50) x),'[]'::jsonb));
  end if;

  if p_action='report' then
    select s.place_id into v_place from own_data_private.shop_reviews s where s.id=v_id::uuid and s.status='shown';
  else
    -- The old ID of an open-data shop leads to the reviewed shop it became.
    select coalesce((select h.canonical_place_id from public.own_data_source_places s
        join public.own_data_publication_heads h on h.registry_id=s.registry_id and h.active
        where s.source_place_id=v_id and s.status='superseded' limit 1),d.canonical_place_id),d.latitude,d.longitude
      into v_place,v_lat,v_lng from public.own_data_detail_v2(v_id) d;
    -- A shop that left the map can still lose the review its writer regrets.
    if v_place is null and p_action='remove' then v_place := v_id; end if;
  end if;
  if v_place is null then raise exception 'own_data_mine_unavailable'; end if;
  if p_action='of' then return own_data_private.reviews_of(v_owner,v_place); end if;
  if exists (select 1 from public.users_mirror u where u.firebase_uid=p_uid and lower(u.account_status) in ('suspended','deleted')) then
    raise exception 'own_data_mine_blocked'; end if;
  perform pg_advisory_xact_lock(hashtextextended(v_owner,0));

  if p_action='remove' then
    delete from own_data_private.shop_reviews where owner=v_owner and place_id=v_place and status<>'hidden';
    -- One an admin has hidden loses its words but keeps its place, so that it
    -- does not simply come back as a new one.
    update own_data_private.shop_reviews set words=null where owner=v_owner and place_id=v_place;
    return own_data_private.reviews_of(v_owner,v_place);
  elsif p_action='report' then
    -- One report at a time per review, so that the third is always noticed.
    select * into r from own_data_private.shop_reviews where id=v_id::uuid for update;
    if r.owner=v_owner then raise exception 'own_data_mine_invalid'; end if;
    insert into own_data_private.shop_review_reports(review_id,reporter) values(r.id,v_owner) on conflict do nothing;
    update own_data_private.shop_reviews set status='waiting' where id=r.id and status='shown' and not cleared
      and (select count(*) from own_data_private.shop_review_reports where review_id=r.id)>=3;
    return own_data_private.reviews_of(v_owner,v_place);
  end if;

  if p_action='write' then
    v_words := nullif(btrim(coalesce(p_item->>'words',''),E' \t\r\n'),'');
    v_author := coalesce(nullif(btrim(regexp_replace(coalesce(p_item->>'author',''),'\s+',' ','g')),''),'Foodie');
    if v_proof is null or v_proof not in ('checkin','meal','delivery') or jsonb_typeof(p_item->'rating') is distinct from 'number'
      or p_item->>'rating' !~ '^[1-5]$' or coalesce(jsonb_typeof(p_item->'words'),'null') not in ('string','null') or length(v_words)>1500
      or coalesce(jsonb_typeof(p_item->'author'),'null') not in ('string','null') then raise exception 'own_data_mine_invalid'; end if;
    select * into r from own_data_private.shop_reviews where owner=v_owner and place_id=v_place;
    -- Changing the words of a review needs no second visit.
    if found then
      update own_data_private.shop_reviews set rating=(p_item->>'rating')::smallint,words=v_words,author=left(v_author,60),
          status=case when status<>'shown' or proof='delivery' then 'waiting' else 'shown' end,
          cleared=cleared and words is not distinct from v_words,updated_at=clock_timestamp()
        where id=r.id;
      return own_data_private.reviews_of(v_owner,v_place);
    end if;
    if (select count(*) from own_data_private.shop_reviews where owner=v_owner and created_at>clock_timestamp()-interval '24 hours')>=5 then
      raise exception 'own_data_mine_limit'; end if;
  end if;

  if p_action='arrive' or v_proof='checkin' then
    if jsonb_typeof(p_item->'lat') is distinct from 'number' or jsonb_typeof(p_item->'lng') is distinct from 'number'
      or (p_item->>'lat')::numeric not between -90 and 90 or (p_item->>'lng')::numeric not between -180 and 180 then raise exception 'own_data_mine_invalid'; end if;
    if (own_data_private.import_metres(v_lat,v_lng,(p_item->>'lat')::double precision,(p_item->>'lng')::double precision)<=500) is not true then
      raise exception 'own_data_mine_far'; end if;
  end if;
  if p_action='arrive' then
    -- A check-in is only of use for twelve hours; pressing twice starts no new wait.
    delete from own_data_private.shop_checkins where owner=v_owner and arrived_at<=clock_timestamp()-interval '12 hours';
    insert into own_data_private.shop_checkins(owner,place_id) values(v_owner,v_place) on conflict do nothing;
    return own_data_private.reviews_of(v_owner,v_place);
  end if;
  if v_proof='checkin' and not exists (select 1 from own_data_private.shop_checkins c where c.owner=v_owner and c.place_id=v_place
      and c.arrived_at between clock_timestamp()-interval '12 hours' and clock_timestamp()-interval '5 minutes') then
    raise exception 'own_data_mine_early'; end if;
  insert into own_data_private.shop_reviews(place_id,owner,author,rating,words,proof,status)
    values(v_place,v_owner,left(v_author,60),(p_item->>'rating')::smallint,v_words,v_proof,case v_proof when 'delivery' then 'waiting' else 'shown' end);
  delete from own_data_private.shop_checkins where owner=v_owner and place_id=v_place;
  return own_data_private.reviews_of(v_owner,v_place);
end;
$$;

-- Publishing a reviewed shop takes over the reviews of its open-data copy, as
-- vouches_on_publish does. They move: a copy would count twice for a badge. The
-- latest one stays when somebody reviewed both.
create function own_data_private.reviews_on_publish() returns trigger
language plpgsql security invoker set search_path = '' as $$
begin
  if not new.active then return new; end if;
  with ours as (
    select r.id,row_number() over (partition by r.owner order by r.updated_at desc,r.id) as nth
      from own_data_private.shop_reviews r
      left join public.own_data_source_places s on s.source_place_id=r.place_id and s.status='superseded'
      join public.own_data_publications p on p.publication_id=new.publication_id
      where r.place_id=new.canonical_place_id or s.registry_id=new.registry_id
        or (own_data_private.import_name_key(s.display_name)=own_data_private.import_name_key(p.display_name)
          and own_data_private.import_metres(p.latitude,p.longitude,s.latitude,s.longitude)<200))
  delete from own_data_private.shop_reviews r using ours where ours.id=r.id and ours.nth>1;
  update own_data_private.shop_reviews r set place_id=new.canonical_place_id
    from public.own_data_source_places s,public.own_data_publications p
    where s.source_place_id=r.place_id and s.status='superseded' and p.publication_id=new.publication_id
      and (s.registry_id=new.registry_id
        or (own_data_private.import_name_key(s.display_name)=own_data_private.import_name_key(p.display_name)
          and own_data_private.import_metres(p.latitude,p.longitude,s.latitude,s.longitude)<200));
  return new;
end;
$$;
create trigger own_data_retire_source_vouches_reviews after insert or update on public.own_data_publication_heads
  for each row execute function own_data_private.reviews_on_publish();

-- As before, and the reviews written here count too. The special badge counts
-- nothing else, so no phone can claim it.
create or replace function public.own_data_badges_v1(p_uid text,p_action text,p_item jsonb default '{}') returns jsonb
language plpgsql security invoker set search_path = '' as $$
declare v_owner text; v_counts jsonb := coalesce(p_item->'counts','{}'); v_show text[]; v_id text := p_item->>'id';
begin
  if p_uid is null or length(p_uid) not between 1 and 128 or p_action is null or jsonb_typeof(p_item) is distinct from 'object'
    or p_action not in ('sync','seen','show','of') then raise exception 'own_data_mine_invalid'; end if;
  if p_action='of' then
    if jsonb_typeof(p_item->'id') is distinct from 'string' or length(v_id) not between 1 and 128 then raise exception 'own_data_mine_invalid'; end if;
    return jsonb_build_object('badges',coalesce((select jsonb_agg(jsonb_build_object('id',b.badge,'level',cardinality(b.reached)) order by b.shown)
      from own_data_private.badges b where b.owner=encode(sha256(convert_to('own-data-mine:'||v_id,'UTF8')),'hex') and b.shown is not null
        and not exists (select 1 from public.users_mirror u where u.firebase_uid=v_id and lower(u.account_status) in ('suspended','deleted'))),'[]'::jsonb));
  end if;
  if exists (select 1 from public.users_mirror u where u.firebase_uid=p_uid and lower(u.account_status) in ('suspended','deleted')) then
    raise exception 'own_data_mine_blocked'; end if;
  v_owner := encode(sha256(convert_to('own-data-mine:'||p_uid,'UTF8')),'hex');
  perform pg_advisory_xact_lock(hashtextextended(v_owner,0));

  if p_action='sync' then
    if jsonb_typeof(v_counts)<>'object' or exists (select 1 from jsonb_each(v_counts) c left join own_data_private.badge_goals g on g.badge=c.key
        where g.badge is null or c.value::text !~ '^[0-9]{1,6}$') then raise exception 'own_data_mine_invalid'; end if;
    insert into own_data_private.badges as b (owner,badge,done,reached)
      select v_owner,x.badge,x.done,array(select clock_timestamp() from unnest(x.goals) goal where goal<=x.done)
        from (select g.badge,g.goals,least(999999,case g.badge
            when 'kakiMakan' then greatest(n.told,(select count(*) from own_data_private.my_shops s where s.owner=v_owner and s.visited_at is not null))
            when 'tunaiJanji' then (select count(*) from own_data_private.my_shops s where s.owner=v_owner and s.visited_at>s.saved_at)
            when 'penjejakGerai' then (select count(*) from own_data_private.shop_submissions s where s.sender=own_data_private.shop_sender(p_uid) and s.status='approved')
            when 'lidahJujur' then n.told+(select count(*) from own_data_private.shop_vouches s where s.owner=v_owner)
              +(select count(*) from own_data_private.shop_reviews s where s.owner=v_owner and s.status='shown')
            when 'sifuSeribu' then (select count(*) from own_data_private.shop_reviews s where s.owner=v_owner and s.status='shown')
            else n.told end)::integer as done
          from own_data_private.badge_goals g cross join lateral (select coalesce((v_counts->>g.badge)::bigint,0) as told) n) x
        where x.done>0
      on conflict (owner,badge) do update set done=excluded.done,reached=b.reached||excluded.reached[cardinality(b.reached)+1:]
        where excluded.done>b.done;
  elsif p_action='seen' then
    update own_data_private.badges set seen=cardinality(reached) where owner=v_owner and seen<cardinality(reached);
  else
    if jsonb_typeof(p_item->'badges') is distinct from 'array' then raise exception 'own_data_mine_invalid'; end if;
    v_show := array(select x from jsonb_array_elements_text(p_item->'badges') with ordinality t(x,n) order by n);
    if cardinality(v_show)>3 or (select count(*) from own_data_private.badges where owner=v_owner and badge=any(v_show) and cardinality(reached)>0)<>cardinality(v_show) then
      raise exception 'own_data_mine_invalid'; end if;
    update own_data_private.badges set shown=null where owner=v_owner and shown is not null;
    update own_data_private.badges set shown=array_position(v_show,badge) where owner=v_owner and badge=any(v_show);
  end if;
  return own_data_private.badges_of(v_owner);
end;
$$;

-- As before, and deleting an account now also takes back its reviews.
create or replace function public.own_data_mine_v1(p_uid text,p_action text,p_item jsonb default '{}') returns jsonb
language plpgsql security invoker set search_path = '' as $$
declare v_owner text; v_id text := p_item->>'id'; v_place text; v_name text; v_branch text; v_tags text[]; v_added boolean := true;
begin
  if p_uid is null or length(p_uid) not between 1 and 128 or p_action is null or jsonb_typeof(p_item) is distinct from 'object'
    or p_action not in ('list','save','unsave','visit','unvisit','link','unlink','match','unmatch','vouches','vouch','unvouch','forget')
    or (p_action not in ('list','link','forget') and (jsonb_typeof(p_item->'id') is distinct from 'string' or length(v_id) not between 1 and 256)) then
    raise exception 'own_data_mine_invalid'; end if;
  v_owner := encode(sha256(convert_to('own-data-mine:'||p_uid,'UTF8')),'hex');
  if p_action='list' then return own_data_private.my_list(v_owner); end if;
  if p_action='vouches' then return own_data_private.vouches_of(v_owner,v_id); end if;
  perform pg_advisory_xact_lock(hashtextextended(v_owner,0));

  if p_action='forget' then
    delete from own_data_private.my_shops where owner=v_owner;
    delete from own_data_private.my_links where owner=v_owner;
    delete from own_data_private.shop_vouches where owner=v_owner;
    delete from own_data_private.badges where owner=v_owner;
    delete from own_data_private.shop_checkins where owner=v_owner;
    delete from own_data_private.shop_reviews where owner=v_owner;
    delete from own_data_private.shop_review_reports where reporter=v_owner;
    v_owner := own_data_private.shop_sender(p_uid);
    delete from own_data_private.shop_submissions where sender=v_owner and status<>'approved';
    update own_data_private.shop_submissions set sender=encode(sha256(convert_to(gen_random_uuid()::text,'UTF8')),'hex') where sender=v_owner;
    v_owner := encode(sha256(convert_to('own-data-hours:'||p_uid,'UTF8')),'hex');
    perform pg_advisory_xact_lock(hashtextextended(v_owner,0));
    for v_place in select v.place_id from own_data_private.hours_votes v where v.voter=v_owner order by v.place_id loop
      perform pg_advisory_xact_lock(hashtextextended('own-data-hours-place:'||v_place,0));
      delete from own_data_private.hours_votes where voter=v_owner and place_id=v_place;
      perform own_data_private.hours_recount(v_place);
    end loop;
    return own_data_private.my_list(v_owner);
  end if;
  if exists (select 1 from public.users_mirror u where u.firebase_uid=p_uid and lower(u.account_status) in ('suspended','deleted')) then
    raise exception 'own_data_mine_blocked'; end if;

  -- The name always comes from the map, never from the phone.
  if p_action in ('save','visit','match','vouch') then
    v_place := case when p_action='match' then p_item->>'place_id' else v_id end;
    select d.display_name,d.branch_name into v_name,v_branch from public.own_data_detail_v2(v_place) d;
    if v_name is null and p_action='visit' then
      select s.display_name,s.branch_name into v_name,v_branch from own_data_private.my_shops s where s.owner=v_owner and s.place_id=v_place;
    end if;
    if v_name is null then raise exception 'own_data_mine_unavailable'; end if;
  end if;

  if p_action in ('save','visit') then
    if (select count(*) from own_data_private.my_shops where owner=v_owner)>=500
      and not exists (select 1 from own_data_private.my_shops where owner=v_owner and place_id=v_place) then raise exception 'own_data_mine_limit'; end if;
    insert into own_data_private.my_shops as s (owner,place_id,display_name,branch_name,saved_at,visited_at)
      values(v_owner,v_place,v_name,v_branch,case when p_action='save' then clock_timestamp() end,case when p_action='visit' then clock_timestamp() end)
      on conflict (owner,place_id) do update set saved_at=coalesce(s.saved_at,excluded.saved_at),visited_at=coalesce(s.visited_at,excluded.visited_at)
        where (p_action='save' and s.saved_at is null) or (p_action='visit' and s.visited_at is null);
    v_added := found;
  elsif p_action in ('unsave','unvisit') then
    delete from own_data_private.my_shops where owner=v_owner and place_id=v_id
      and (case when p_action='unsave' then visited_at else saved_at end) is null;
    update own_data_private.my_shops set saved_at=case when p_action='unsave' then null else saved_at end,
        visited_at=case when p_action='unvisit' then null else visited_at end
      where owner=v_owner and place_id=v_id;
  elsif p_action='link' then
    if jsonb_typeof(p_item->'url') is distinct from 'string' or length(p_item->>'url')>2048 or p_item->>'url' !~ '^https?://[!-~]+$' then
      raise exception 'own_data_mine_invalid'; end if;
    if (select count(*) from own_data_private.my_links where owner=v_owner)>=200
      and not exists (select 1 from own_data_private.my_links where owner=v_owner and url=p_item->>'url') then raise exception 'own_data_mine_limit'; end if;
    insert into own_data_private.my_links(owner,link_id,url)
      values(v_owner,encode(sha256(convert_to(p_item->>'url','UTF8')),'hex'),p_item->>'url') on conflict do nothing;
    v_added := found;
  elsif p_action='unlink' then
    delete from own_data_private.my_links where owner=v_owner and link_id=v_id;
  elsif p_action in ('match','unmatch') then
    update own_data_private.my_links set place_id=v_place,display_name=v_name,branch_name=v_branch where owner=v_owner and link_id=v_id;
    if not found then raise exception 'own_data_mine_unavailable'; end if;
  elsif p_action='vouch' then
    if jsonb_typeof(p_item->'recommend') is distinct from 'boolean' or jsonb_typeof(coalesce(p_item->'tags','[]'))<>'array' then
      raise exception 'own_data_mine_invalid'; end if;
    select coalesce(array_agg(distinct t order by t),'{}') into v_tags from jsonb_array_elements_text(coalesce(p_item->'tags','[]')) t;
    if not v_tags <@ array['tasty','worth_price','fast','friendly','clean'] or (v_tags<>'{}' and not (p_item->>'recommend')::boolean) then
      raise exception 'own_data_mine_invalid'; end if;
    insert into own_data_private.shop_vouches(place_id,owner,recommend,tags) values(v_place,v_owner,(p_item->>'recommend')::boolean,v_tags)
      on conflict (place_id,owner) do update set recommend=excluded.recommend,tags=excluded.tags,updated_at=clock_timestamp();
    return own_data_private.vouches_of(v_owner,v_place);
  elsif p_action='unvouch' then
    delete from own_data_private.shop_vouches where owner=v_owner and place_id=v_id;
    return own_data_private.vouches_of(v_owner,v_id);
  end if;
  return own_data_private.my_list(v_owner)||jsonb_build_object('added',v_added);
end;
$$;

revoke all on function own_data_private.reviews_of(text,text),own_data_private.reviews_on_publish(),public.own_data_reviews_v1(text,text,text,jsonb)
  from public,anon,authenticated;
grant execute on function own_data_private.reviews_of(text,text),own_data_private.reviews_on_publish(),public.own_data_reviews_v1(text,text,text,jsonb) to service_role;

notify pgrst,'reload schema';
commit;
