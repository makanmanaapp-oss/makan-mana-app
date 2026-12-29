-- "Kedai saya": the shops a person saved or has been to, the links they kept,
-- and whether they recommend a shop.
--
-- Private to that person, except that recommendations are counted per shop. The
-- Edge Function "kedai-saya" checks the sign-in and is the only caller; nothing
-- here is open to the public.
begin;

create table own_data_private.my_shops (
  -- A hash of the account ID, as for opening hours.
  owner text not null check (owner ~ '^[0-9a-f]{64}$'),
  place_id text not null check (length(place_id) between 1 and 256),
  -- What the shop was called then, still shown if it later leaves the map.
  display_name text not null,
  branch_name text,
  saved_at timestamptz,
  visited_at timestamptz,
  primary key (owner,place_id),
  check (saved_at is not null or visited_at is not null)
);

create table own_data_private.my_links (
  owner text not null check (owner ~ '^[0-9a-f]{64}$'),
  link_id text not null,
  url text not null check (length(url)<=2048 and url ~ '^https?://[!-~]+$'),
  saved_at timestamptz not null default clock_timestamp(),
  -- The shop its owner says the link is about.
  place_id text,
  display_name text,
  branch_name text,
  primary key (owner,link_id),
  check (link_id=encode(sha256(convert_to(url,'UTF8')),'hex')),
  check ((place_id is null)=(display_name is null))
);

create table own_data_private.shop_vouches (
  place_id text not null check (length(place_id) between 1 and 256),
  owner text not null check (owner ~ '^[0-9a-f]{64}$'),
  recommend boolean not null,
  tags text[] not null default '{}' check (tags <@ array['tasty','worth_price','fast','friendly','clean'] and cardinality(tags)<=5
    and (recommend or tags='{}')),
  updated_at timestamptz not null default clock_timestamp(),
  primary key (place_id,owner)
);
create index shop_vouches_owner_idx on own_data_private.shop_vouches(owner);

alter table own_data_private.my_shops enable row level security;
alter table own_data_private.my_links enable row level security;
alter table own_data_private.shop_vouches enable row level security;
revoke all on own_data_private.my_shops,own_data_private.my_links,own_data_private.shop_vouches from public,anon,authenticated;
grant select,insert,update,delete on own_data_private.my_shops,own_data_private.my_links,own_data_private.shop_vouches to service_role;
grant delete on own_data_private.shop_submissions to service_role;

create function own_data_private.my_list(p_owner text) returns jsonb
language sql stable security invoker set search_path = '' as $$
  select jsonb_build_object(
    'shops',coalesce((select jsonb_agg(jsonb_build_object('id',s.place_id,'name',s.display_name,'branch',s.branch_name,
        'saved_at',s.saved_at,'visited_at',s.visited_at) order by s.saved_at desc nulls last,s.place_id)
      from own_data_private.my_shops s where s.owner=p_owner),'[]'::jsonb),
    'links',coalesce((select jsonb_agg(jsonb_build_object('id',l.link_id,'url',l.url,'saved_at',l.saved_at,'place_id',l.place_id,
        'name',l.display_name,'branch',l.branch_name) order by l.saved_at desc,l.link_id)
      from own_data_private.my_links l where l.owner=p_owner),'[]'::jsonb));
$$;

create function own_data_private.vouches_of(p_owner text,p_place_id text) returns jsonb
language sql stable security invoker set search_path = '' as $$
  select jsonb_build_object(
    'mine',(select jsonb_build_object('recommend',v.recommend,'tags',v.tags) from own_data_private.shop_vouches v
      where v.place_id=p_place_id and v.owner=p_owner),
    'stats',jsonb_build_object(
      'up',(select count(*) from own_data_private.shop_vouches v where v.place_id=p_place_id and v.recommend),
      'down',(select count(*) from own_data_private.shop_vouches v where v.place_id=p_place_id and not v.recommend),
      'tags',coalesce((select jsonb_object_agg(x.tag,x.n) from (select t.tag,count(*) as n from own_data_private.shop_vouches v
        cross join lateral unnest(v.tags) t(tag) where v.place_id=p_place_id group by t.tag) x),'{}'::jsonb)));
$$;

-- Everything one person can do with their own records. Answers with the list as
-- it is afterwards ("added" is false when it was already there), or with the
-- recommendations of the shop. "forget" is for deleting an account: it also takes
-- back the opening hours and the unpublished shops that person sent. A shop
-- already on the map stays, but nothing says any more who sent it.
create function public.own_data_mine_v1(p_uid text,p_action text,p_item jsonb default '{}') returns jsonb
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

-- Publishing a reviewed shop brings along the recommendations people gave while
-- it was still an open-data shop. The name makes it run after own_data_retire_source.
create function own_data_private.vouches_on_publish() returns trigger
language plpgsql security invoker set search_path = '' as $$
begin
  if not new.active then return new; end if;
  insert into own_data_private.shop_vouches(place_id,owner,recommend,tags,updated_at)
    select distinct on (v.owner) new.canonical_place_id,v.owner,v.recommend,v.tags,v.updated_at
      from own_data_private.shop_vouches v
      join public.own_data_source_places s on s.source_place_id=v.place_id and s.status='superseded'
      join public.own_data_publications p on p.publication_id=new.publication_id
      where s.registry_id=new.registry_id
        or (own_data_private.import_name_key(s.display_name)=own_data_private.import_name_key(p.display_name)
          and own_data_private.import_metres(p.latitude,p.longitude,s.latitude,s.longitude)<200)
      order by v.owner,v.updated_at desc
    on conflict (place_id,owner) do nothing;
  return new;
end;
$$;
create trigger own_data_retire_source_vouches after insert or update on public.own_data_publication_heads
  for each row execute function own_data_private.vouches_on_publish();

revoke all on function own_data_private.my_list(text),own_data_private.vouches_of(text,text),own_data_private.vouches_on_publish(),public.own_data_mine_v1(text,text,jsonb)
  from public,anon,authenticated;
grant execute on function own_data_private.my_list(text),own_data_private.vouches_of(text,text),own_data_private.vouches_on_publish(),public.own_data_mine_v1(text,text,jsonb) to service_role;

notify pgrst,'reload schema';
commit;
