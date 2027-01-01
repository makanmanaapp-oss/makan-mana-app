-- Groups in our own database: members, invitations, a wall, polls, shared bills
-- and votes joined with a code.
--
-- A post on a group's wall is an ordinary Threads post that only the members
-- can see, so likes, comments, photos and reports work on it as everywhere
-- else. Reached only through the Edge Function "kedai-saya", which proves who
-- is asking. Every rule about who may see or change something is here.
begin;

create table own_data_private.groups (
  id text primary key default gen_random_uuid()::text check (length(id) between 1 and 128),
  name text not null check (length(name) between 2 and 120),
  emoji text not null default '🍜' check (length(emoji) between 1 and 16),
  -- A path in our photo store.
  photo text check (length(photo) between 1 and 200),
  about text not null default '' check (length(about)<=600),
  privacy text not null default 'public' check (privacy in ('public','private')),
  pin_words text check (length(pin_words) between 1 and 600),
  pin_place_id text check (length(pin_place_id) between 1 and 200),
  pin_place text check (length(pin_place) between 1 and 200),
  -- "waiting" was reported and takes nobody new until an admin has looked.
  status text not null default 'active' check (status in ('active','waiting','hidden')),
  cleared boolean not null default false,
  created_at timestamptz not null default clock_timestamp()
);
create index groups_public_idx on own_data_private.groups(created_at desc,id) where privacy='public' and status='active';

create table own_data_private.group_members (
  group_id text not null references own_data_private.groups(id) on delete cascade,
  uid text not null references own_data_private.social_people(uid) on delete cascade,
  role text not null default 'member' check (role in ('owner','admin','member','viewer')),
  invited_by text check (length(invited_by) between 1 and 128),
  joined_at timestamptz not null default clock_timestamp(),
  -- What this person feels like eating, told to the other members.
  mood jsonb not null default '{}' check (jsonb_typeof(mood)='object' and length(mood::text)<=3000),
  mood_at timestamptz,
  primary key (group_id,uid)
);
create unique index group_members_owner_idx on own_data_private.group_members(group_id) where role='owner';
create index group_members_uid_idx on own_data_private.group_members(uid);
create index group_members_invited_idx on own_data_private.group_members(invited_by,joined_at desc) where invited_by is not null;

-- Only those still waiting for an answer.
create table own_data_private.group_invites (
  id text primary key default gen_random_uuid()::text check (length(id) between 1 and 128),
  group_id text not null references own_data_private.groups(id) on delete cascade,
  inviter text not null references own_data_private.social_people(uid) on delete cascade,
  invitee text not null references own_data_private.social_people(uid) on delete cascade check (invitee<>inviter),
  at timestamptz not null default clock_timestamp(),
  unique (group_id,invitee)
);
create index group_invites_invitee_idx on own_data_private.group_invites(invitee,at desc);
create index group_invites_inviter_idx on own_data_private.group_invites(inviter,at desc);

-- The link itself is never kept, only its fingerprint.
create table own_data_private.group_links (
  id text primary key check (id ~ '^[0-9a-f]{64}$'),
  group_id text not null references own_data_private.groups(id) on delete cascade,
  author text not null references own_data_private.social_people(uid) on delete cascade,
  uses integer not null default 0,
  max_uses integer check (max_uses between 1 and 1000),
  expires_at timestamptz not null,
  created_at timestamptz not null default clock_timestamp()
);
create index group_links_group_idx on own_data_private.group_links(group_id);
create index group_links_author_idx on own_data_private.group_links(author);

-- A poll belongs to a group, or is open to whoever has its code.
create table own_data_private.group_polls (
  id text primary key default gen_random_uuid()::text check (length(id) between 1 and 128),
  group_id text references own_data_private.groups(id) on delete cascade,
  code text unique check (code ~ '^[A-HJ-NP-Z2-9]{5}$'),
  author text not null references own_data_private.social_people(uid) on delete cascade,
  question text not null default '' check (length(question)<=360),
  kind text not null check (kind in ('restaurant','cuisine','time','budget','menu','location','health_friendly')),
  options jsonb not null check (jsonb_typeof(options)='array' and jsonb_array_length(options) between 2 and 8 and length(options::text)<=8000),
  open boolean not null default true,
  created_at timestamptz not null default clock_timestamp(),
  check ((group_id is null)<>(code is null))
);
create index group_polls_group_idx on own_data_private.group_polls(group_id,created_at desc) where group_id is not null;
create index group_polls_author_idx on own_data_private.group_polls(author,created_at desc);

create table own_data_private.group_votes (
  poll_id text not null references own_data_private.group_polls(id) on delete cascade,
  uid text not null check (length(uid) between 1 and 128),
  option text not null check (length(option) between 1 and 200),
  primary key (poll_id,uid)
);
create index group_votes_uid_idx on own_data_private.group_votes(uid);

-- Shared bills outlive their group: who still owes what does not change.
create table own_data_private.group_bills (
  id text primary key default gen_random_uuid()::text check (length(id) between 1 and 128),
  group_id text references own_data_private.groups(id) on delete set null,
  host text not null references own_data_private.social_people(uid) on delete cascade,
  -- Everybody with an account who may read it, the host included.
  people text[] not null check (cardinality(people) between 1 and 200),
  place text not null check (length(place) between 1 and 200),
  meal_date text not null check (length(meal_date) between 1 and 20),
  total numeric(10,2) not null check (total>0),
  method text not null check (method in ('equal','by_item','custom','sponsor')),
  payer text not null check (length(payer) between 1 and 200),
  settled boolean not null default false,
  notes text check (length(notes)<=1500),
  participants jsonb not null check (jsonb_typeof(participants)='array' and jsonb_array_length(participants) between 1 and 200 and length(participants::text)<=60000),
  items jsonb not null default '[]' check (jsonb_typeof(items)='array' and length(items::text)<=60000),
  post_id text check (length(post_id) between 1 and 128),
  source text not null default 'manual' check (length(source) between 1 and 40),
  created_at timestamptz not null default clock_timestamp()
);
create index group_bills_people_idx on own_data_private.group_bills using gin(people);
create index group_bills_host_idx on own_data_private.group_bills(host,created_at desc);
create index group_bills_group_idx on own_data_private.group_bills(group_id) where group_id is not null;

-- Who was named with @ in a post or a comment.
create table own_data_private.social_mentions (
  uid text not null references own_data_private.social_people(uid) on delete cascade,
  post_id text not null references own_data_private.social_posts(id) on delete cascade,
  comment_id text references own_data_private.social_comments(id) on delete cascade,
  at timestamptz not null default clock_timestamp()
);
create unique index social_mentions_idx on own_data_private.social_mentions(uid,post_id,coalesce(comment_id,''));
create index social_mentions_uid_idx on own_data_private.social_mentions(uid,at desc);
create index social_mentions_post_idx on own_data_private.social_mentions(post_id);
create index social_mentions_comment_idx on own_data_private.social_mentions(comment_id) where comment_id is not null;

-- Older groups which have been brought over, so that a group deleted here does
-- not come back with the next member who signs in.
create table own_data_private.group_brought (
  id text primary key check (length(id) between 1 and 128),
  started_at timestamptz,
  done_at timestamptz
);

do $$ declare t text; begin
  foreach t in array array['groups','group_members','group_invites','group_links','group_polls','group_votes','group_bills','social_mentions','group_brought'] loop
    execute format('alter table own_data_private.%I enable row level security',t);
    execute format('revoke all on own_data_private.%I from public,anon,authenticated',t);
    execute format('grant select,insert,update,delete on own_data_private.%I to service_role',t);
  end loop;
end $$;

alter table own_data_private.social_people add column groups_brought boolean not null default false;
alter table own_data_private.social_posts add column group_id text references own_data_private.groups(id) on delete cascade;
alter table own_data_private.social_posts drop constraint social_posts_visibility_check;
alter table own_data_private.social_posts add constraint social_posts_visibility_check
  check (visibility in ('public','unlisted','private','group_only') and (visibility='group_only')=(group_id is not null));
create index social_posts_group_idx on own_data_private.social_posts(group_id,created_at desc,id) where group_id is not null;
-- The same post may be passed on once to everybody and once to each group.
drop index own_data_private.social_posts_repost_idx;
create unique index social_posts_repost_idx on own_data_private.social_posts(author,about,coalesce(group_id,'')) where kind='repost';
alter table own_data_private.social_reports drop constraint social_reports_kind_check;
alter table own_data_private.social_reports add constraint social_reports_kind_check check (kind in ('post','comment','person','group'));

create function own_data_private.group_role(p_group text,p_uid text) returns text
language sql stable security invoker set search_path = '' as $$
  select m.role from own_data_private.group_members m join own_data_private.groups g on g.id=m.group_id
    where m.group_id=p_group and m.uid=p_uid and g.status<>'hidden';
$$;

-- Somebody must look after a group: the longest-serving admin, or else member.
-- A group without anybody left goes. Returns the photos that go with it.
create function own_data_private.group_heir(p_group text) returns text[]
language plpgsql volatile security invoker set search_path = '' as $$
declare v_gone text[] := '{}';
begin
  if exists (select 1 from own_data_private.group_members m where m.group_id=p_group and m.role='owner') then return v_gone; end if;
  update own_data_private.group_members m set role='owner' where m.group_id=p_group and m.uid=(select x.uid from own_data_private.group_members x
    where x.group_id=p_group order by case x.role when 'admin' then 1 when 'member' then 2 else 3 end,x.joined_at,x.uid limit 1);
  if found then return v_gone; end if;
  return own_data_private.group_remove(p_group);
end;
$$;

-- The wall goes with the group; its photos are returned to be removed.
create function own_data_private.group_remove(p_group text) returns text[]
language plpgsql volatile security invoker set search_path = '' as $$
declare v_gone text[]; v_about text[];
begin
  v_about := array(select distinct p.about from own_data_private.social_posts p where p.group_id=p_group and p.about is not null);
  with gone as (delete from own_data_private.social_photos f where f.path in (select unnest(p.photos) from own_data_private.social_posts p where p.group_id=p_group
      union select g.photo from own_data_private.groups g where g.id=p_group) returning f.path)
    select coalesce(array_agg(path),'{}') into v_gone from gone;
  delete from own_data_private.social_reports r where (r.kind='group' and r.target=p_group)
    or (r.kind='post' and r.target in (select p.id from own_data_private.social_posts p where p.group_id=p_group));
  delete from own_data_private.groups g where g.id=p_group;
  perform own_data_private.social_recount(x) from unnest(v_about) x;
  return v_gone;
end;
$$;

create function own_data_private.social_mention(p_author text,p_words text,p_post text,p_comment text) returns void
language sql volatile security invoker set search_path = '' as $$
  insert into own_data_private.social_mentions(uid,post_id,comment_id)
    select a.uid,p_post,p_comment from own_data_private.social_people a where a.uid<>p_author and a.username in (
        -- A full stop after a name ends the sentence, unless it is in the name.
        select unnest(array[lower(m[1]),rtrim(lower(m[1]),'.')]) from regexp_matches(p_words,'(?:^|[^A-Za-z0-9_.@])@([A-Za-z0-9_.]{3,20})(?![A-Za-z0-9_])','g') m)
      limit 10
    on conflict do nothing;
$$;

-- ------------------------------------------------------------- Threads, again
-- The functions of Threads as they were, with the posts of groups, mentions and
-- what happens in a group added.

-- An author always sees their own post; everybody else only an active one that
-- is not private, on a wall only as a member, and never across a block.
create or replace function own_data_private.social_open(p own_data_private.social_posts,p_uid text) returns boolean
language sql stable security invoker set search_path = '' as $$
  select p.author=p_uid or (p.status='active' and p.visibility<>'private' and not own_data_private.social_blocked(p.author,p_uid)
    and (p.group_id is null or own_data_private.group_role(p.group_id,p_uid) is not null));
$$;

create or replace function own_data_private.social_post(p own_data_private.social_posts,p_uid text) returns jsonb
language sql stable security invoker set search_path = '' as $$
  select p.details||jsonb_build_object(
      'id',p.id,'authorUid',p.author,'displayName',a.name,'username',a.username,'photoUrl',a.photo,'avatarPreset',a.preset,
      'text',p.words,'imageUrls',to_jsonb(p.photos),'imageUrl',p.photos[1],'mediaCount',cardinality(p.photos),'postType',p.kind,
      'visibility',p.visibility,'groupId',p.group_id,'status',p.status,'commentEnabled',p.comments_on,'createdAt',p.created_at,'editedAt',p.edited_at,
      'likeCount',p.likes,'commentCount',p.comments,'repostCount',p.reposts,'quoteCount',p.quotes,
      'likedBy',case when exists (select 1 from own_data_private.social_likes k where k.post_id=p.id and k.uid=p_uid)
        then jsonb_build_array(p_uid) else '[]' end,
      'repostOfPostId',case when p.kind='repost' then p.about end,'quotedPostId',case when p.kind='quote_repost' then p.about end)
    ||case when p.details ? 'poll' then jsonb_build_object(
      'myVote',(select v.option from own_data_private.social_votes v where v.post_id=p.id and v.uid=p_uid),
      'poll',(p.details->'poll')||(select jsonb_build_object('options',jsonb_agg(o.option||jsonb_build_object('votes',o.n) order by o.nth),'totalVotes',sum(o.n))
        from (select x.option,x.nth,coalesce((x.option->>'votes')::integer,0)
              +(select count(*) from own_data_private.social_votes v where v.post_id=p.id and v.option=x.option->>'key') as n
            from jsonb_array_elements(p.details->'poll'->'options') with ordinality x(option,nth)) o)) else '{}' end
  from own_data_private.social_people a where a.uid=p.author;
$$;

-- What happened to this person's posts, comments, followers, groups and bills.
-- Read from the records themselves, so an undone like leaves no notice behind.
create or replace function own_data_private.social_notices(p_uid text,p_limit integer) returns table(id text,kind text,actor text,post_id text,at timestamptz)
language sql stable security invoker set search_path = '' as $$
  select x.* from (
    (select 'like:'||k.post_id||':'||k.uid,'like',k.uid,k.post_id,k.at from own_data_private.social_likes k
      join own_data_private.social_posts p on p.id=k.post_id where p.author=p_uid order by k.at desc limit p_limit)
    union all
    (select 'follow:'||f.follower,'follow',f.follower,null,f.at from own_data_private.social_follows f where f.followed=p_uid order by f.at desc limit p_limit)
    union all
    (select 'comment:'||c.id,case when r.author=p_uid then 'reply' else 'comment' end,c.author,c.post_id,c.created_at
      from own_data_private.social_posts p join own_data_private.social_comments c on c.post_id=p.id
      left join own_data_private.social_comments r on r.id=c.parent
      where p.author=p_uid and c.status='active' order by c.created_at desc limit p_limit)
    union all
    (select 'comment:'||c.id,'reply',c.author,c.post_id,c.created_at
      from own_data_private.social_comments r join own_data_private.social_comments c on c.parent=r.id
      join own_data_private.social_posts p on p.id=c.post_id
      where r.author=p_uid and p.author<>p_uid and c.status='active' and own_data_private.social_open(p,p_uid) order by c.created_at desc limit p_limit)
    union all
    (select r.kind||':'||r.id,case r.kind when 'repost' then 'repost' else 'quote' end,r.author,case r.kind when 'repost' then r.about else r.id end,r.created_at
      from own_data_private.social_posts r join own_data_private.social_posts p on p.id=r.about
      where p.author=p_uid and r.status='active' and r.visibility in ('public','group_only') and own_data_private.social_open(r,p_uid) order by r.created_at desc limit p_limit)
    union all
    -- A comment already told as a comment or an answer is not told twice.
    (select 'mention:'||coalesce(m.comment_id,m.post_id),'mention',coalesce(c.author,p.author),m.post_id,m.at
      from own_data_private.social_mentions m join own_data_private.social_posts p on p.id=m.post_id
      left join own_data_private.social_comments c on c.id=m.comment_id left join own_data_private.social_comments r on r.id=c.parent
      where m.uid=p_uid and own_data_private.social_open(p,p_uid) and coalesce(c.status,'active')='active'
        and (c.id is null or (p.author<>p_uid and r.author is distinct from p_uid)) order by m.at desc limit p_limit)
    union all
    -- For these three, what it is about is the group or the bill.
    (select 'group_invite:'||i.id,'group_invite',i.inviter,i.group_id,i.at from own_data_private.group_invites i
      join own_data_private.groups g on g.id=i.group_id where i.invitee=p_uid and g.status='active' order by i.at desc limit p_limit)
    union all
    (select 'group_accepted:'||m.group_id||':'||m.uid,'group_accepted',m.uid,m.group_id,m.joined_at from own_data_private.group_members m
      where m.invited_by=p_uid and own_data_private.group_role(m.group_id,p_uid) is not null order by m.joined_at desc limit p_limit)
    union all
    (select 'bill:'||b.id,'bill',b.host,b.id,b.created_at from own_data_private.group_bills b
      where b.people @> array[p_uid] and b.host<>p_uid order by b.created_at desc limit p_limit)
  ) x(id,kind,actor,post_id,at)
  where x.actor<>p_uid and not exists (select 1 from own_data_private.social_limits l
    where (l.owner=p_uid and l.other=x.actor) or (l.kind='block' and l.owner=x.actor and l.other=p_uid))
  order by x.at desc limit p_limit;
$$;

create or replace function own_data_private.social_read(p_uid text,p_action text,p_item jsonb) returns jsonb
language plpgsql stable security invoker set search_path = '' as $$
declare v_id text := p_item->>'id'; v_limit integer := least(greatest(coalesce((p_item->>'limit')::integer,50),1),60);
  v_before timestamptz := coalesce((p_item->>'before')::timestamptz,'infinity'); v_ids text[]; v_term text; v_post own_data_private.social_posts%rowtype;
begin
  if p_action='feed' then
    v_term := p_item->>'kind';
    if v_term='public' then
      v_ids := array(select p.id from own_data_private.social_posts p where p.visibility='public' and p.status='active' and p.created_at<=v_before
        and not own_data_private.social_blocked(p.author,p_uid) order by p.created_at desc,p.id limit v_limit);
    elsif v_term='following' then
      v_ids := array(select p.id from own_data_private.social_follows f join own_data_private.social_posts p on p.author=f.followed
        where f.follower=p_uid and p.visibility='public' and p.status='active' and p.created_at<=v_before
          and not own_data_private.social_blocked(p.author,p_uid) order by p.created_at desc,p.id limit v_limit);
    elsif v_term='top' then
      v_ids := array(select p.id from own_data_private.social_posts p where p.visibility='public' and p.status='active' and p.likes>0
        and not own_data_private.social_blocked(p.author,p_uid) order by p.likes desc,p.created_at desc limit v_limit);
    elsif v_term='person' then
      v_ids := array(select p.id from own_data_private.social_posts p where p.author=v_id and p.group_id is null and p.created_at<=v_before
        and (v_id=p_uid or (p.visibility='public' and p.status='active' and not own_data_private.social_blocked(v_id,p_uid)))
        order by p.created_at desc,p.id limit v_limit);
    elsif v_term='wall' then
      if own_data_private.group_role(v_id,p_uid) is null then return null; end if;
      v_ids := array(select p.id from own_data_private.social_posts p where p.group_id=v_id and p.created_at<=v_before
        and own_data_private.social_open(p,p_uid) order by p.created_at desc,p.id limit v_limit);
    elsif v_term='saved' then
      v_ids := array(select s.post_id from own_data_private.social_saves s where s.uid=p_uid and s.at<=v_before order by s.at desc,s.post_id limit v_limit);
      return own_data_private.social_posts_of(v_ids,p_uid)||jsonb_build_object('saved',to_jsonb(v_ids));
    else raise exception 'own_data_mine_invalid'; end if;
    return own_data_private.social_posts_of(v_ids,p_uid)||jsonb_build_object('full',cardinality(v_ids)=v_limit)
      ||case when v_term='person' then jsonb_build_object('person',(select own_data_private.social_person(a,p_uid) from own_data_private.social_people a where a.uid=v_id)) else '{}' end;

  elsif p_action='post' then
    if jsonb_typeof(p_item->'ids') is distinct from 'array' or jsonb_array_length(p_item->'ids')>100 then raise exception 'own_data_mine_invalid'; end if;
    return own_data_private.social_posts_of(array(select jsonb_array_elements_text(p_item->'ids')),p_uid);

  elsif p_action='comments' then
    select * into v_post from own_data_private.social_posts p where p.id=v_id;
    if v_post.id is null or not own_data_private.social_open(v_post,p_uid) then return null; end if;
    -- The post as well, so that its counts agree with what is listed under it.
    return (select jsonb_build_object('posts',jsonb_build_array(own_data_private.social_post(v_post,p_uid)),'comments',coalesce(jsonb_agg(own_data_private.social_comment(x.c) order by (x.c).created_at,(x.c).id),'[]'),
        'people',own_data_private.social_people_of(coalesce(array_agg(distinct (x.c).author),'{}'),p_uid))
      from (select c from own_data_private.social_comments c where c.post_id=v_id and (c.status='active' or c.author=p_uid)
          and c.created_at>coalesce((p_item->>'after')::timestamptz,'-infinity') and not own_data_private.social_blocked(c.author,p_uid)
        order by c.created_at,c.id limit 100) x);

  elsif p_action='replies' then
    return (select jsonb_build_object('comments',coalesce(jsonb_agg(own_data_private.social_comment(x.c) order by (x.c).created_at desc),'[]'))
      ||own_data_private.social_posts_of(coalesce(array_agg(distinct (x.c).post_id),'{}'),p_uid)
      from (select c from own_data_private.social_comments c join own_data_private.social_posts p on p.id=c.post_id
        where c.author=v_id and own_data_private.social_open(p,p_uid)
          and (v_id=p_uid or (c.status='active' and p.visibility='public' and p.status='active' and not own_data_private.social_blocked(v_id,p_uid)))
        order by c.created_at desc limit 60) x);

  elsif p_action='people' then
    if jsonb_typeof(p_item->'ids') is distinct from 'array' or jsonb_array_length(p_item->'ids')>100 then raise exception 'own_data_mine_invalid'; end if;
    return jsonb_build_object('people',own_data_private.social_people_of(array(select jsonb_array_elements_text(p_item->'ids')),p_uid));

  elsif p_action='follows' then
    if p_item->>'way'='followers' then
      v_ids := array(select f.follower from own_data_private.social_follows f where f.followed=v_id order by f.at desc limit 200);
    else v_ids := array(select f.followed from own_data_private.social_follows f where f.follower=v_id order by f.at desc limit 200); end if;
    return jsonb_build_object('ids',to_jsonb(v_ids),'people',own_data_private.social_people_of(v_ids,p_uid));

  elsif p_action='find' then
    v_term := replace(replace(replace(lower(btrim(coalesce(p_item->>'term',''))),'\','\\'),'%','\%'),'_','\_')||'%';
    if length(v_term) not between 2 and 90 then raise exception 'own_data_mine_invalid'; end if;
    v_ids := array(select a.uid from own_data_private.social_people a where (a.username like v_term or lower(a.name) like v_term)
      and not own_data_private.social_blocked(a.uid,p_uid) order by a.username like v_term desc nulls last,a.name limit 30);
    return jsonb_build_object('ids',to_jsonb(v_ids),'people',own_data_private.social_people_of(v_ids,p_uid));

  elsif p_action='named' then
    return jsonb_build_object('uid',(select a.uid from own_data_private.social_people a where a.username=lower(p_item->>'username')));

  elsif p_action='tally' then
    -- For the badges: what this person posted, and how many posts of others they commented on.
    return jsonb_build_object('posts',coalesce((select jsonb_agg(jsonb_build_object('type',p.details->'type','placeId',p.details->'placeId','placeName',p.details->'placeName',
          'createdAt',p.created_at,'photos',cardinality(p.photos),'likes',(select count(*) from own_data_private.social_likes k where k.post_id=p.id and k.uid<>p_uid)))
        from (select * from own_data_private.social_posts x where x.author=p_uid and x.status='active' order by x.created_at desc limit 300) p),'[]'),
      'commented',(select count(distinct c.post_id) from own_data_private.social_comments c join own_data_private.social_posts p on p.id=c.post_id
        where c.author=p_uid and c.status='active' and p.author<>p_uid));

  elsif p_action='notices' then
    return (select jsonb_build_object('notices',coalesce(jsonb_agg(jsonb_build_object('id',n.id,'kind',n.kind,'actor',n.actor,'post_id',n.post_id,'at',n.at,
          'seen',n.at<=me.seen_at or n.id=any(me.seen)) order by n.at desc),'[]'),'people',own_data_private.social_people_of(coalesce(array_agg(distinct n.actor),'{}'),p_uid))
      from own_data_private.social_notices(p_uid,40) n cross join (select seen_at,seen from own_data_private.social_people where uid=p_uid) me);
  end if;
  raise exception 'own_data_mine_invalid';
end;
$$;

create or replace function own_data_private.social_start(p_uid text,p_item jsonb) returns jsonb
language plpgsql security invoker set search_path = '' as $$
declare me own_data_private.social_people%rowtype;
begin
  insert into own_data_private.social_people as a (uid,name,photo) values(p_uid,
      coalesce(nullif(left(btrim(regexp_replace(coalesce(p_item->>'name',''),'\s+',' ','g')),90),''),'Foodie'),
      (regexp_match(left(p_item->>'photo',2048),'^https://lh3\.googleusercontent\.com/[!-~]+$'))[1])
    on conflict (uid) do update set name=excluded.name,photo=coalesce(a.photo,excluded.photo) where a.name='Foodie' and excluded.name<>'Foodie';
  select * into me from own_data_private.social_people where uid=p_uid;
  return jsonb_build_object('people',own_data_private.social_people_of(array[p_uid],p_uid),
    'following',coalesce((select jsonb_agg(f.followed) from own_data_private.social_follows f where f.follower=p_uid),'[]'),
    'blocked',coalesce((select jsonb_agg(l.other) from own_data_private.social_limits l where l.owner=p_uid and l.kind='block'),'[]'),
    'muted',coalesce((select jsonb_agg(l.other) from own_data_private.social_limits l where l.owner=p_uid and l.kind='mute'),'[]'),
    'saved',coalesce((select jsonb_agg(s.post_id) from own_data_private.social_saves s where s.uid=p_uid),'[]'),
    -- Older records are still to be brought over.
    'bring',not me.brought or not me.groups_brought or exists (select 1 from own_data_private.social_brought b where b.done_at is null
      and coalesce(b.started_at<clock_timestamp()-case b.part when 'public' then interval '3 minutes' else interval '1 hour' end,true)));
end;
$$;

create or replace function own_data_private.social_write(p_uid text,p_action text,p_item jsonb) returns jsonb
language plpgsql security invoker set search_path = '' as $$
declare v_id text := p_item->>'id'; v_on boolean := coalesce((p_item->>'on')::boolean,true); v_words text; v_about text; v_photos text[]; v_details jsonb := '{}';
  v_kind text; v_visibility text := coalesce(p_item->>'visibility','public'); v_place text; v_gone text[] := '{}'; v_n integer; v_group text := p_item->>'group'; v_role text;
  me own_data_private.social_people%rowtype; p own_data_private.social_posts%rowtype; c own_data_private.social_comments%rowtype;
begin
  select * into me from own_data_private.social_people where uid=p_uid for update;
  v_words := btrim(coalesce(p_item->>'text',''),E' \t\r\n');

  if p_action in ('write','repost') then
    if v_group is not null then
      v_role := own_data_private.group_role(v_group,p_uid);
      if v_role is null then raise exception 'own_data_mine_unavailable'; end if;
      if v_role='viewer' then raise exception 'own_data_mine_blocked'; end if;
      v_visibility := 'group_only';
    end if;
    if (v_group is null and v_visibility not in ('public','unlisted','private')) or length(v_words)>1500 then raise exception 'own_data_mine_invalid'; end if;
    if (select count(*) from own_data_private.social_posts x where x.author=p_uid and x.created_at>clock_timestamp()-interval '24 hours')>=50 then
      raise exception 'own_data_mine_limit'; end if;
  end if;

  if p_action='write' then
    v_kind := coalesce(p_item->>'postType','food_post');
    if v_kind not in ('food_post','meal_review','suggestion_result','budget_insight','group_poll','group_result','meal_wallet_share','status','checkin','poll') then
      v_kind := 'food_post'; end if;
    v_photos := array(select jsonb_array_elements_text(coalesce(p_item->'photos','[]')));
    if cardinality(v_photos)>6 or (select count(*) from own_data_private.social_photos f where f.path=any(v_photos) and f.uid=p_uid and not f.used)<>cardinality(v_photos) then
      raise exception 'own_data_mine_invalid'; end if;
    v_details := jsonb_build_object('authorType','user','emoji','😋','type',case v_kind when 'meal_review' then 'review' when 'checkin' then 'checkin' else 'status' end);

    if v_kind='poll' then
      v_details := v_details||jsonb_build_object('emoji','🗳️','poll',jsonb_build_object('question',btrim(p_item->'poll'->>'question'),'type','general','status','open',
        'options',(select jsonb_agg(jsonb_build_object('key','o'||x.n-1,'label',x.label) order by x.n) from (
          select y.label,row_number() over (order by y.first) as n from (
            select min(left(btrim(t.label),180)) as label,min(t.nth) as first from jsonb_array_elements_text(p_item->'poll'->'options') with ordinality t(label,nth)
              where btrim(t.label)<>'' group by lower(left(btrim(t.label),180))) y) x where x.n<=8)));
      if length(coalesce(v_details->'poll'->>'question','')) not between 2 and 360 or coalesce(jsonb_array_length(v_details->'poll'->'options'),0)<2 then
        raise exception 'own_data_mine_invalid'; end if;
    elsif v_kind='checkin' then
      -- A shop of ours is named by the map, never by the phone.
      select jsonb_build_object('placeId',d.canonical_place_id,'placeAddress',d.address,'placeVerified',true,'isManualPlace',false,
          'placeProvider','makanmana','placeSource','makanmana_shared',
          'placeName',d.display_name||case when d.branch_name is null or position(d.branch_name in d.display_name)>0 then '' else ' ('||d.branch_name||')' end)
        into v_details from public.own_data_detail_v2(p_item->'place'->>'id') d;
      if v_details is null then
        v_place := nullif(left(btrim(coalesce(p_item->'place'->>'name','')),200),'');
        v_details := jsonb_build_object('placeId',null,'placeName',v_place,'placeVerified',false,'isManualPlace',true,'placeProvider','manual','placeSource','manual');
      end if;
      v_details := v_details||jsonb_strip_nulls(jsonb_build_object('authorType','user','emoji','😋','type','checkin','currency','MYR','source','composer_checkin',
        'areaLabel',nullif(left(btrim(coalesce(p_item->>'areaLabel','')),180),''),'menuName',nullif(left(btrim(coalesce(p_item->>'menuName','')),240),''),
        'totalSpend',case when jsonb_typeof(p_item->'totalSpend')='number' and (p_item->>'totalSpend')::numeric between 0 and 100000 then round((p_item->>'totalSpend')::numeric,2) end,
        'userRating',case when p_item->>'userRating' ~ '^[1-5]$' then (p_item->>'userRating')::integer end,
        'moodTags',(select jsonb_agg(t.tag) from (select btrim(x) as tag from jsonb_array_elements_text(
          case when jsonb_typeof(p_item->'moodTags')='array' then p_item->'moodTags' else '[]' end) x where length(btrim(x)) between 1 and 72 limit 6) t)));
      if v_words='' and v_details->>'placeName' is null then raise exception 'own_data_mine_invalid'; end if;
    elsif v_kind in ('food_post','status') then
      if v_words='' and cardinality(v_photos)=0 then raise exception 'own_data_mine_invalid'; end if;
    else
      v_details := v_details||jsonb_strip_nulls(jsonb_build_object('payload',case when jsonb_typeof(p_item->'payload')='object' then p_item->'payload' end,
        'placeId',left(p_item->'place'->>'id',200),'placeName',nullif(left(btrim(coalesce(p_item->'place'->>'name','')),200),'')));
    end if;
    if length(v_details::text)>12000 then raise exception 'own_data_mine_invalid'; end if;

    insert into own_data_private.social_posts(author,words,photos,kind,visibility,group_id,details) values(p_uid,v_words,v_photos,v_kind,v_visibility,v_group,v_details) returning * into p;
    perform own_data_private.social_mention(p_uid,v_words,p.id,null);
    update own_data_private.social_photos set used=true where path=any(v_photos);
    return own_data_private.social_posts_of(array[p.id],p_uid);

  elsif p_action='repost' then
    select * into p from own_data_private.social_posts x where x.id=v_id;
    -- Passing on a repost passes on the post behind it.
    if p.kind='repost' then select * into p from own_data_private.social_posts x where x.id=p.about; end if;
    if p.id is null or not own_data_private.social_open(p,p_uid) or p.status<>'active' or p.visibility='private'
      -- What is said in a group stays in that group.
      or (p.group_id is not null and p.group_id is distinct from v_group) then raise exception 'own_data_mine_unavailable'; end if;
    v_about := p.id;
    if coalesce((p_item->>'quote')::boolean,false) then
      if v_words='' then raise exception 'own_data_mine_invalid'; end if;
      insert into own_data_private.social_posts(author,words,kind,visibility,group_id,about,details)
        values(p_uid,v_words,'quote_repost',v_visibility,v_group,v_about,'{"type":"quote_repost","authorType":"user"}') returning * into p;
      perform own_data_private.social_mention(p_uid,v_words,p.id,null);
    else
      insert into own_data_private.social_posts(author,kind,visibility,group_id,about,details) values(p_uid,'repost',v_visibility,v_group,v_about,'{"type":"repost","authorType":"user"}')
        on conflict (author,about,coalesce(group_id,'')) where kind='repost' do update set visibility=excluded.visibility returning * into p;
    end if;
    perform own_data_private.social_recount(v_about);
    return own_data_private.social_posts_of(array[p.id,v_about],p_uid)||jsonb_build_object('id',p.id);

  elsif p_action in ('edit','remove') then
    -- Who looks after a group may also take a post off its wall.
    select * into p from own_data_private.social_posts x where x.id=v_id
      and (x.author=p_uid or (p_action='remove' and own_data_private.group_role(x.group_id,p_uid) in ('owner','admin'))) for update;
    if not found then raise exception 'own_data_mine_unavailable'; end if;
    if p_action='remove' then
      delete from own_data_private.social_photos where path=any(p.photos) and uid=p.author;
      delete from own_data_private.social_posts where id=p.id;
      if p.about is not null then perform own_data_private.social_recount(p.about); end if;
      return jsonb_build_object('removed',p.id,'_remove',to_jsonb(p.photos));
    end if;
    if p_item->>'visibility' not in ('public','unlisted','private') or (p.group_id is not null and p_item->>'visibility' is not null) or length(v_words)>1500
      or (p_item ? 'text' and v_words='' and cardinality(p.photos)=0 and p.kind in ('food_post','status','quote_repost')) then raise exception 'own_data_mine_invalid'; end if;
    update own_data_private.social_posts set words=case when p_item ? 'text' then v_words else words end,visibility=coalesce(p_item->>'visibility',visibility),
        comments_on=coalesce((p_item->>'comments')::boolean,comments_on),edited_at=case when p_item ? 'text' then clock_timestamp() else edited_at end,
        -- New words have not been looked at by an admin.
        cleared=cleared and (not p_item ? 'text' or words=v_words)
      where id=p.id;
    if p.about is not null then perform own_data_private.social_recount(p.about); end if;
    return own_data_private.social_posts_of(array[p.id],p_uid);

  elsif p_action in ('like','save','vote','comment') then
    select * into p from own_data_private.social_posts x where x.id=v_id for update;
    if p.id is null or not own_data_private.social_open(p,p_uid) then raise exception 'own_data_mine_unavailable'; end if;
    if p_action='like' then
      if v_on then insert into own_data_private.social_likes(post_id,uid) values(p.id,p_uid) on conflict do nothing;
      else delete from own_data_private.social_likes where post_id=p.id and uid=p_uid; end if;
    elsif p_action='save' then
      if v_on then
        if (select count(*) from own_data_private.social_saves where uid=p_uid)>=500 then raise exception 'own_data_mine_limit'; end if;
        insert into own_data_private.social_saves(uid,post_id) values(p_uid,p.id) on conflict do nothing;
      else delete from own_data_private.social_saves where uid=p_uid and post_id=p.id; end if;
    elsif p_action='vote' then
      if p.details->'poll'->>'status' is distinct from 'open' or not exists (select 1 from jsonb_array_elements(p.details->'poll'->'options') o where o->>'key'=p_item->>'option') then
        raise exception 'own_data_mine_invalid'; end if;
      insert into own_data_private.social_votes(post_id,uid,option) values(p.id,p_uid,p_item->>'option') on conflict (post_id,uid) do update set option=excluded.option;
    else
      if length(v_words) not between 1 and 900 or not p.comments_on then raise exception 'own_data_mine_invalid'; end if;
      if p.group_id is not null and coalesce(own_data_private.group_role(p.group_id,p_uid),'viewer')='viewer' then raise exception 'own_data_mine_blocked'; end if;
      if (select count(*) from own_data_private.social_comments x where x.author=p_uid and x.created_at>clock_timestamp()-interval '1 hour')>=60 then
        raise exception 'own_data_mine_limit'; end if;
      if p_item->>'parent' is not null and not exists (select 1 from own_data_private.social_comments x where x.id=p_item->>'parent' and x.post_id=p.id) then
        raise exception 'own_data_mine_unavailable'; end if;
      insert into own_data_private.social_comments(post_id,author,parent,words) values(p.id,p_uid,p_item->>'parent',v_words) returning * into c;
      perform own_data_private.social_mention(p_uid,v_words,p.id,c.id);
    end if;
    perform own_data_private.social_recount(p.id);
    return own_data_private.social_posts_of(array[p.id],p_uid)||case when c.id is null then '{}' else jsonb_build_object('comment',own_data_private.social_comment(c)) end;

  elsif p_action='close' then
    update own_data_private.social_posts set details=jsonb_set(details,'{poll,status}','"closed"') where id=v_id and author=p_uid and details ? 'poll';
    if not found then raise exception 'own_data_mine_unavailable'; end if;
    return own_data_private.social_posts_of(array[v_id],p_uid);

  elsif p_action in ('edit_comment','remove_comment') then
    -- A comment can also be taken away by whose post it is under, and by who looks after the group.
    select * into c from own_data_private.social_comments x where x.id=v_id and (x.author=p_uid or (p_action='remove_comment' and exists (select 1 from own_data_private.social_posts y
      where y.id=x.post_id and (y.author=p_uid or own_data_private.group_role(y.group_id,p_uid) in ('owner','admin'))))) for update;
    if not found then raise exception 'own_data_mine_unavailable'; end if;
    if p_action='remove_comment' then
      delete from own_data_private.social_comments where id=c.id;
      perform own_data_private.social_recount(c.post_id);
      return own_data_private.social_posts_of(array[c.post_id],p_uid)||jsonb_build_object('removed_comment',c.id,'of',c.post_id);
    end if;
    if length(v_words) not between 1 and 900 then raise exception 'own_data_mine_invalid'; end if;
    update own_data_private.social_comments set words=v_words,edited_at=clock_timestamp(),cleared=cleared and words=v_words where id=c.id returning * into c;
    return jsonb_build_object('comment',own_data_private.social_comment(c));

  elsif p_action in ('follow','mute','block') then
    if v_id is null or v_id=p_uid or not exists (select 1 from own_data_private.social_people x where x.uid=v_id) then raise exception 'own_data_mine_unavailable'; end if;
    if p_action='follow' then
      if v_on then
        if own_data_private.social_blocked(p_uid,v_id) then raise exception 'own_data_mine_unavailable'; end if;
        if (select count(*) from own_data_private.social_follows f where f.follower=p_uid and f.at>clock_timestamp()-interval '24 hours')>=200 then raise exception 'own_data_mine_limit'; end if;
        insert into own_data_private.social_follows(follower,followed) values(p_uid,v_id) on conflict do nothing;
      else delete from own_data_private.social_follows where follower=p_uid and followed=v_id; end if;
    elsif v_on then
      insert into own_data_private.social_limits(owner,other,kind) values(p_uid,v_id,p_action) on conflict do nothing;
      if p_action='block' then delete from own_data_private.social_follows where (follower=p_uid and followed=v_id) or (follower=v_id and followed=p_uid); end if;
    else delete from own_data_private.social_limits where owner=p_uid and other=v_id and kind=p_action; end if;
    return own_data_private.social_start(p_uid,'{}')||jsonb_build_object('people',own_data_private.social_people_of(array[p_uid,v_id],p_uid));

  elsif p_action='report' then
    v_kind := p_item->>'kind';
    if v_kind='post' then select x.author into v_about from own_data_private.social_posts x where x.id=v_id and own_data_private.social_open(x,p_uid) for update;
    elsif v_kind='comment' then select x.author into v_about from own_data_private.social_comments x where x.id=v_id for update;
    elsif v_kind='person' then select x.uid into v_about from own_data_private.social_people x where x.uid=v_id;
    elsif v_kind='group' then select m.uid into v_about from own_data_private.groups x join own_data_private.group_members m on m.group_id=x.id and m.role='owner'
      where x.id=v_id and x.status<>'hidden' and (x.privacy='public' or own_data_private.group_role(x.id,p_uid) is not null);
    else raise exception 'own_data_mine_invalid'; end if;
    if v_about is null then raise exception 'own_data_mine_unavailable'; end if;
    if v_about=p_uid then raise exception 'own_data_mine_invalid'; end if;
    insert into own_data_private.social_reports(kind,target,reporter,reason) values(v_kind,v_id,p_uid,left(p_item->>'reason',500)) on conflict do nothing;
    select count(*) into v_n from own_data_private.social_reports r where r.kind=v_kind and r.target=v_id;
    -- Three people are enough to take it away until an admin has looked.
    if v_n>=3 and v_kind='post' then
      update own_data_private.social_posts set status='waiting' where id=v_id and status='active' and not cleared;
    elsif v_n>=3 and v_kind='comment' then
      update own_data_private.social_comments set status='waiting' where id=v_id and status='active' and not cleared returning post_id into v_place;
      if v_place is not null then perform own_data_private.social_recount(v_place); end if;
    elsif v_n>=3 and v_kind='group' then update own_data_private.groups set status='waiting' where id=v_id and status='active' and not cleared;
    end if;
    return jsonb_build_object('reported',true);

  elsif p_action='profile' then
    if p_item ? 'name' then
      v_words := left(btrim(regexp_replace(coalesce(p_item->>'name',''),'\s+',' ','g')),90);
      if v_words='' then raise exception 'own_data_mine_invalid'; end if;
      me.name := v_words;
    end if;
    if p_item ? 'username' then
      me.username := nullif(lower(btrim(coalesce(p_item->>'username',''))),'');
      if me.username !~ '^[a-z0-9_.]{3,20}$' then raise exception 'own_data_mine_invalid'; end if;
      if exists (select 1 from own_data_private.social_people x where x.username=me.username and x.uid<>p_uid) then raise exception 'own_data_mine_taken'; end if;
    end if;
    if p_item ? 'photo' and p_item->>'photo' is distinct from me.photo then
      if p_item->>'photo' is not null then
        -- Ours, or the one that came with the Google sign-in.
        update own_data_private.social_photos set used=true where path=p_item->>'photo' and uid=p_uid and not used;
        if not found and p_item->>'photo' !~ '^https://lh3\.googleusercontent\.com/[!-~]+$' then raise exception 'own_data_mine_invalid'; end if;
      end if;
      delete from own_data_private.social_photos where path=me.photo and uid=p_uid;
      if found then v_gone := array[me.photo]; end if;
      me.photo := p_item->>'photo';
    end if;
    if p_item ? 'preset' then me.preset := nullif(p_item->>'preset',''); end if;
    update own_data_private.social_people set name=me.name,username=me.username,photo=me.photo,preset=me.preset,
        bio=left(btrim(coalesce(p_item->>'bio',bio)),480),favourite_food=left(btrim(coalesce(p_item->>'favouriteFood',favourite_food)),120),
        favourite_cuisine=left(btrim(coalesce(p_item->>'favouriteCuisine',favourite_cuisine)),120),food_mood=left(btrim(coalesce(p_item->>'foodMood',food_mood)),120),
        diet=left(btrim(coalesce(p_item->>'dietPreference',diet)),120),budget=left(btrim(coalesce(p_item->>'budgetRange',budget)),120),
        show_diet=coalesce((p_item->>'showDiet')::boolean,show_diet),show_budget=coalesce((p_item->>'showBudget')::boolean,show_budget)
      where uid=p_uid;
    return jsonb_build_object('people',own_data_private.social_people_of(array[p_uid],p_uid),'_remove',to_jsonb(v_gone));

  elsif p_action='photo' then
    -- The Edge Function asks for a place before it stores the picture there.
    v_kind := case p_item->>'type' when 'image/jpeg' then 'jpg' when 'image/png' then 'png' when 'image/webp' then 'webp' end;
    if v_kind is null then raise exception 'own_data_mine_invalid'; end if;
    if (select count(*) from own_data_private.social_photos f where f.uid=p_uid and f.at>clock_timestamp()-interval '24 hours')>=60 then raise exception 'own_data_mine_limit'; end if;
    -- Pictures of a post that was never sent.
    with gone as (delete from own_data_private.social_photos f where f.uid=p_uid and not f.used and f.at<clock_timestamp()-interval '1 day' returning f.path)
      select coalesce(array_agg(path),'{}') into v_gone from gone;
    insert into own_data_private.social_photos(path,uid) values(left(encode(sha256(convert_to('own-data-threads:'||p_uid,'UTF8')),'hex'),16)||'/'||gen_random_uuid()||'.'||v_kind,p_uid)
      returning path into v_place;
    return jsonb_build_object('path',v_place,'_remove',to_jsonb(v_gone));

  elsif p_action='seen' then
    update own_data_private.social_people set seen_at=case when v_id is null then clock_timestamp() else seen_at end,
        seen=case when v_id is null then '{}' when v_id=any(seen) then seen else (array_prepend(v_id,seen))[1:60] end where uid=p_uid;
    return jsonb_build_object('seen',true);
  end if;
  raise exception 'own_data_mine_invalid';
end;
$$;

-- Takes one person's name out of a bill that somebody else keeps.
create function own_data_private.group_bill_forget(p_bill text,p_uid text) returns void
language plpgsql volatile security invoker set search_path = '' as $$
declare v_old text; v_new text;
begin
  select x.one->>'name','Foodie '||x.nth into v_old,v_new from own_data_private.group_bills b cross join lateral jsonb_array_elements(b.participants) with ordinality x(one,nth)
    where b.id=p_bill and x.one->>'uid'=p_uid limit 1;
  update own_data_private.group_bills b set people=array_remove(b.people,p_uid),payer=case when b.payer=v_old then v_new else b.payer end,
      participants=(select jsonb_agg(case when x.one->>'uid'=p_uid then x.one||jsonb_build_object('uid',null,'name',v_new) else x.one end order by x.nth) from jsonb_array_elements(b.participants) with ordinality x(one,nth)),
      items=(select coalesce(jsonb_agg(x.one||jsonb_build_object('assignedTo',coalesce((select jsonb_agg(case when n=v_old then v_new else n end) from jsonb_array_elements_text(x.one->'assignedTo') n),'[]')) order by x.nth),'[]')
        from jsonb_array_elements(b.items) with ordinality x(one,nth))
    where b.id=p_bill;
end;
$$;

-- Everything about one person goes when they delete the account.
create or replace function own_data_private.social_forget(p_uid text) returns jsonb
language plpgsql security invoker set search_path = '' as $$
declare v_gone text[]; v_touched text[]; v_mine text[]; v_group text; v_more text[];
begin
  with gone as (delete from own_data_private.social_photos f where f.uid=p_uid returning f.path) select coalesce(array_agg(path),'{}') into v_gone from gone;
  v_touched := array(select post_id from own_data_private.social_likes where uid=p_uid union select post_id from own_data_private.social_comments where author=p_uid
    union select about from own_data_private.social_posts where author=p_uid and about is not null);
  -- The groups go on with somebody else; one without anybody left goes too.
  update own_data_private.groups g set photo=null where g.photo=any(v_gone);
  v_mine := array(select m.group_id from own_data_private.group_members m where m.uid=p_uid);
  delete from own_data_private.group_members where uid=p_uid;
  foreach v_group in array v_mine loop
    v_more := own_data_private.group_heir(v_group);
    v_gone := v_gone||v_more;
  end loop;
  update own_data_private.group_members set invited_by=null where invited_by=p_uid;
  delete from own_data_private.group_votes where uid=p_uid;
  -- Bills of this person go; in the bills of others the sum stays and the name does not.
  delete from own_data_private.group_bills where host=p_uid;
  perform own_data_private.group_bill_forget(b.id,p_uid) from own_data_private.group_bills b where b.people @> array[p_uid];
  delete from own_data_private.social_likes where uid=p_uid;
  delete from own_data_private.social_votes where uid=p_uid;
  delete from own_data_private.social_saves where uid=p_uid;
  delete from own_data_private.social_follows where follower=p_uid or followed=p_uid;
  delete from own_data_private.social_limits where owner=p_uid or other=p_uid;
  delete from own_data_private.social_reports where reporter=p_uid or (kind='person' and target=p_uid);
  delete from own_data_private.social_people where uid=p_uid;
  delete from own_data_private.coupon_uses where owner=encode(sha256(convert_to('own-data-mine:'||p_uid,'UTF8')),'hex');
  perform own_data_private.social_recount(t) from unnest(v_touched) t;
  return jsonb_build_object('forgotten',true,'_remove',to_jsonb(v_gone));
end;
$$;

create or replace function public.own_data_threads_v1(p_uid text,p_email text,p_action text,p_item jsonb default '{}') returns jsonb
language plpgsql security invoker set search_path = '' as $$
declare v_admin uuid; v_answer jsonb; v_show boolean; v_posts text[];
begin
  if p_uid is null or length(p_uid) not between 1 and 128 or p_action is null or jsonb_typeof(p_item) is distinct from 'object'
    or length(p_item->>'id')>128 then raise exception 'own_data_mine_invalid'; end if;

  if p_action in ('waiting','decide') then
    v_admin := own_data_private.shop_admin(p_email);
    if v_admin is null then raise exception 'own_data_mine_not_admin'; end if;
    if p_action='decide' then
      if jsonb_typeof(p_item->'show') is distinct from 'boolean' then raise exception 'own_data_mine_invalid'; end if;
      v_show := (p_item->>'show')::boolean;
      if p_item->>'kind'='post' then
        update own_data_private.social_posts set status=case when v_show then 'active' else 'hidden' end,cleared=true where id=p_item->>'id' returning array[id] into v_posts;
      elsif p_item->>'kind'='comment' then
        update own_data_private.social_comments set status=case when v_show then 'active' else 'hidden' end,cleared=true where id=p_item->>'id' returning array[post_id] into v_posts;
      elsif p_item->>'kind'='group' then
        update own_data_private.groups set status=case when v_show then 'active' else 'hidden' end,cleared=true where id=p_item->>'id' returning '{}'::text[] into v_posts;
      elsif p_item->>'kind'='person' and exists (select 1 from own_data_private.social_people where uid=p_item->>'id') then
        v_posts := '{}';
        -- Everything this person wrote goes; what they write next is not stopped.
        if not v_show then
          update own_data_private.social_posts set status='hidden',cleared=true where author=p_item->>'id';
          with gone as (update own_data_private.social_comments set status='hidden',cleared=true where author=p_item->>'id' returning post_id)
            select coalesce(array_agg(distinct post_id),'{}') into v_posts from gone;
        end if;
      end if;
      if v_posts is null then raise exception 'own_data_mine_unavailable'; end if;
      delete from own_data_private.social_reports where kind=p_item->>'kind' and target=p_item->>'id';
      perform own_data_private.social_recount(x) from unnest(v_posts) x;
      perform own_data_private.source_audit(v_admin,case when v_show then 'thread_shown' else 'thread_hidden' end,p_item->>'id',jsonb_build_object('kind',p_item->>'kind'));
    end if;
    -- One report is enough for an admin to look; three hide it until then.
    return jsonb_build_object('waiting',coalesce((select jsonb_agg(jsonb_build_object('kind',w.kind,'id',w.target,'post_id',w.post_id,'author',a.name,'uid',a.uid,'text',w.words,
          'photos',to_jsonb(w.photos),'at',w.at,'hidden',w.status='waiting','reports',w.n,'reasons',w.reasons) order by w.n desc,w.at)
        from (select r.kind,r.target,r.n,r.reasons,coalesce(p.id,c.post_id) as post_id,coalesce(p.author,c.author,(select m.uid from own_data_private.group_members m where m.group_id=g.id and m.role='owner'),r.target) as author,
              coalesce(p.words,c.words,concat_ws(E'\n',g.name,nullif(g.about,''),g.pin_words),'') as words,coalesce(p.photos,array_remove(array[g.photo],null),'{}') as photos,
              coalesce(p.status,c.status,g.status) as status,coalesce(p.created_at,c.created_at,g.created_at,r.at) as at
            from (select x.kind,x.target,count(*) as n,min(x.at) as at,coalesce(jsonb_agg(distinct x.reason) filter (where x.reason<>''),'[]') as reasons
                from own_data_private.social_reports x group by x.kind,x.target) r
              left join own_data_private.social_posts p on r.kind='post' and p.id=r.target
              left join own_data_private.social_comments c on r.kind='comment' and c.id=r.target
              left join own_data_private.groups g on r.kind='group' and g.id=r.target
            where r.kind='person' or coalesce(p.status,c.status,g.status) in ('active','waiting') order by r.n desc,r.at limit 50) w
        join own_data_private.social_people a on a.uid=w.author),'[]'));
  end if;

  if p_action='start' then return own_data_private.social_start(p_uid,p_item); end if;
  if p_action='forget' then return own_data_private.social_forget(p_uid); end if;
  if p_action in ('feed','post','comments','replies','people','follows','find','named','tally','notices') then
    begin
      v_answer := own_data_private.social_read(p_uid,p_action,p_item);
    exception when invalid_text_representation or invalid_datetime_format or datetime_field_overflow or numeric_value_out_of_range then raise exception 'own_data_mine_invalid'; end;
    if v_answer is null then raise exception 'own_data_mine_unavailable'; end if;
    return v_answer;
  end if;

  if exists (select 1 from public.users_mirror u where u.firebase_uid=p_uid and lower(u.account_status) in ('suspended','deleted')) then
    raise exception 'own_data_mine_blocked'; end if;
  insert into own_data_private.social_people(uid) values(p_uid) on conflict (uid) do nothing;
  begin
    return own_data_private.social_write(p_uid,p_action,p_item);
  exception when invalid_text_representation or check_violation or not_null_violation then raise exception 'own_data_mine_invalid';
    when unique_violation then raise exception 'own_data_mine_taken'; end;
end;
$$;

create or replace function public.own_data_threads_bring_v1(p_uid text,p_part text,p_rows jsonb default '[]') returns jsonb
language plpgsql security invoker set search_path = '' as $$
declare v_public boolean; v_photos boolean; v_row jsonb;
begin
  if p_uid is null or length(p_uid) not between 1 and 128 or jsonb_typeof(p_rows) is distinct from 'array' or jsonb_array_length(p_rows)>500 then raise exception 'own_data_mine_invalid'; end if;

  if p_part='begin' then
    -- One person at a time brings what everybody may read.
    update own_data_private.social_brought set started_at=clock_timestamp() where part='public' and done_at is null
      and coalesce(started_at<clock_timestamp()-interval '3 minutes',true);
    v_public := found;
    update own_data_private.social_brought set started_at=clock_timestamp() where part='photos' and done_at is null
      and coalesce(started_at<clock_timestamp()-interval '1 hour',true);
    v_photos := found;
    return jsonb_build_object('public',v_public,'photos',v_photos,
      'mine',not coalesce((select a.brought from own_data_private.social_people a where a.uid=p_uid),false));

  elsif p_part='people' then
    insert into own_data_private.social_people as a (uid,name,photo,preset,bio,favourite_food,favourite_cuisine,food_mood,diet,budget,show_diet,show_budget)
      select r->>'uid',coalesce(nullif(left(btrim(r->>'displayName'),90),''),'Foodie'),nullif(left(r->>'photoUrl',2048),''),
          case when r->>'avatarPreset' in ('sambalBowl','magicPlate','foodieMascot') then r->>'avatarPreset' end,left(coalesce(r->>'bio',''),480),
          left(coalesce(r->>'favouriteFood',''),120),left(coalesce(r->>'favouriteCuisine',''),120),left(coalesce(r->>'foodMood',''),120),
          left(coalesce(r->>'dietPreference',''),120),left(coalesce(r->>'budgetRange',''),120),coalesce(r->>'showDiet'='true',false),coalesce(r->>'showBudget'='true',false)
        from jsonb_array_elements(p_rows) r where length(r->>'uid') between 1 and 128
      on conflict (uid) do update set name=case when a.name='Foodie' then excluded.name else a.name end,photo=coalesce(a.photo,excluded.photo),
        preset=coalesce(a.preset,excluded.preset),bio=case when a.bio='' then excluded.bio else a.bio end,
        favourite_food=case when a.favourite_food='' then excluded.favourite_food else a.favourite_food end,
        favourite_cuisine=case when a.favourite_cuisine='' then excluded.favourite_cuisine else a.favourite_cuisine end,
        food_mood=case when a.food_mood='' then excluded.food_mood else a.food_mood end,
        diet=case when a.diet='' then excluded.diet else a.diet end,budget=case when a.budget='' then excluded.budget else a.budget end,
        show_diet=a.show_diet or excluded.show_diet,show_budget=a.show_budget or excluded.show_budget
        where not a.brought;
    update own_data_private.social_people a set username=x.username from (select distinct on (lower(r->>'username')) r->>'uid' as uid,lower(r->>'username') as username
        from jsonb_array_elements(p_rows) r where lower(r->>'username') ~ '^[a-z0-9_.]{3,20}$' order by lower(r->>'username'),r->>'uid') x
      where a.uid=x.uid and a.username is null and not exists (select 1 from own_data_private.social_people o where o.username=x.username);

  elsif p_part='follows' then
    insert into own_data_private.social_follows(follower,followed,at)
      select r->>'followerUid',r->>'followingUid',coalesce((r->>'createdAt')::timestamptz,clock_timestamp()) from jsonb_array_elements(p_rows) r
        where length(r->>'followerUid') between 1 and 128 and length(r->>'followingUid') between 1 and 128 and r->>'followerUid'<>r->>'followingUid'
          and not own_data_private.social_blocked(r->>'followerUid',r->>'followingUid')
      on conflict do nothing;

  elsif p_part='posts' then
    insert into own_data_private.social_people(uid,name,photo) select distinct on (r->>'authorUid') r->>'authorUid',coalesce(nullif(left(btrim(r->>'displayName'),90),''),'Foodie'),nullif(left(r->>'photoUrl',2048),'')
        from jsonb_array_elements(p_rows) r where length(r->>'authorUid') between 1 and 128 order by r->>'authorUid',r->>'createdAt' desc on conflict (uid) do nothing;
    insert into own_data_private.social_posts(id,author,words,photos,kind,visibility,group_id,comments_on,about,details,created_at,edited_at)
      select r->>'id',r->>'authorUid',left(coalesce(r->>'text',''),1500),
          array(select left(u,2048) from jsonb_array_elements_text(case when jsonb_typeof(r->'imageUrls')='array' then r->'imageUrls'
            when coalesce(r->>'imageUrl','')<>'' then jsonb_build_array(r->>'imageUrl') else '[]' end) u where u ~ '^https://' limit 6),
          left(coalesce(nullif(r->>'postType',''),'food_post'),40),case when w.id is not null then 'group_only' when r->>'visibility' in ('public','unlisted') then r->>'visibility' else 'private' end,w.id,
          coalesce(r->>'commentEnabled','true')<>'false',coalesce(r->>'repostOfPostId',r->>'quotedPostId'),
          -- The names of old voters are not known: what they chose stays, and no more is added.
          x.details||case when jsonb_typeof(r->'poll'->'options')='array' then jsonb_build_object('poll',(r->'poll')||'{"status":"closed"}') else '{}' end,
          coalesce((r->>'createdAt')::timestamptz,clock_timestamp()),(r->>'editedAt')::timestamptz
        from jsonb_array_elements(p_rows) r cross join lateral (select coalesce(jsonb_object_agg(d.key,d.value),'{}') as details from jsonb_each(r) d
          where d.value<>'null' and d.key in ('type','authorType','emoji','payload','placeId','placeName','placeAddress','placeVerified','placeProvider','placeSource','isManualPlace',
            'areaLabel','menuName','totalSpend','currency','userRating','reviewRating','moodTags','source','cuisine','restaurantName','canonicalPlaceId')) x
          left join own_data_private.groups w on w.id=r->>'groupId'
        where (coalesce(r->>'groupId','')='' or w.id is not null) and length(r->>'id') between 1 and 128 and length(r->>'authorUid') between 1 and 128 and length(x.details::text)<=8000
      on conflict do nothing;
    insert into own_data_private.social_likes(post_id,uid) select r->>'id',u from jsonb_array_elements(p_rows) r
        cross join lateral jsonb_array_elements_text(case when jsonb_typeof(r->'likedBy')='array' then r->'likedBy' else '[]' end) u
        where length(u) between 1 and 128 and exists (select 1 from own_data_private.social_posts p where p.id=r->>'id') on conflict do nothing;
    perform own_data_private.social_recount(r->>'id') from jsonb_array_elements(p_rows) r;
    perform own_data_private.social_recount(coalesce(r->>'repostOfPostId',r->>'quotedPostId')) from jsonb_array_elements(p_rows) r where coalesce(r->>'repostOfPostId',r->>'quotedPostId') is not null;
    update own_data_private.social_brought set done_at=null where part='photos' and p_rows::text like '%https://firebasestorage.%';

  elsif p_part='comments' then
    insert into own_data_private.social_people(uid,name,photo) select distinct on (r->>'authorUid') r->>'authorUid',coalesce(nullif(left(btrim(r->>'displayName'),90),''),'Foodie'),nullif(left(r->>'photoUrl',2048),'')
        from jsonb_array_elements(p_rows) r where length(r->>'authorUid') between 1 and 128 order by r->>'authorUid',r->>'createdAt' desc on conflict (uid) do nothing;
    insert into own_data_private.social_comments(id,post_id,author,parent,words,created_at,edited_at)
      select r->>'id',r->>'postId',r->>'authorUid',r->>'parentCommentId',left(btrim(r->>'text'),900),coalesce((r->>'createdAt')::timestamptz,clock_timestamp()),(r->>'editedAt')::timestamptz
        from jsonb_array_elements(p_rows) r where length(r->>'id') between 1 and 128 and length(r->>'authorUid') between 1 and 128 and btrim(coalesce(r->>'text',''))<>''
          and exists (select 1 from own_data_private.social_posts p where p.id=r->>'postId')
      on conflict do nothing;
    perform own_data_private.social_recount(x.id) from (select distinct r->>'postId' as id from jsonb_array_elements(p_rows) r) x;

  elsif p_part='limits' then
    insert into own_data_private.social_limits(owner,other,kind) select p_uid,r->>'other',r->>'kind' from jsonb_array_elements(p_rows) r
        where length(r->>'other') between 1 and 128 and r->>'other'<>p_uid and r->>'kind' in ('block','mute') on conflict do nothing;
    delete from own_data_private.social_follows f using own_data_private.social_limits l where l.owner=p_uid and l.kind='block'
      and ((f.follower=p_uid and f.followed=l.other) or (f.follower=l.other and f.followed=p_uid));

  elsif p_part='saves' then
    insert into own_data_private.social_saves(uid,post_id,at) select p_uid,r->>'id',coalesce((r->>'createdAt')::timestamptz,clock_timestamp()) from jsonb_array_elements(p_rows) r
        where exists (select 1 from own_data_private.social_posts p where p.id=r->>'id') on conflict do nothing;

  elsif p_part='done_public' then update own_data_private.social_brought set done_at=clock_timestamp() where part='public';
  elsif p_part='done_mine' then update own_data_private.social_people set brought=true where uid=p_uid;

  elsif p_part='old_photos' then
    return jsonb_build_object('photos',coalesce((select jsonb_agg(x.u order by x.u) from (select u from (
        select unnest(p.photos) as u from own_data_private.social_posts p union select a.photo from own_data_private.social_people a) y
      where u like 'https://firebasestorage.googleapis.com/%' order by random() limit 6) x),'[]'));
  elsif p_part='moved_photos' then
    -- One by one: a post can have several of them.
    for v_row in select r from jsonb_array_elements(p_rows) r loop
      insert into own_data_private.social_photos(path,uid,used)
        select v_row->>'to',x.uid,true from (select p.author as uid from own_data_private.social_posts p where v_row->>'from'=any(p.photos)
          union all select a.uid from own_data_private.social_people a where a.photo=v_row->>'from' limit 1) x;
      update own_data_private.social_posts set photos=array_replace(photos,v_row->>'from',v_row->>'to') where v_row->>'from'=any(photos);
      update own_data_private.social_people set photo=v_row->>'to' where photo=v_row->>'from';
    end loop;
    update own_data_private.social_brought set started_at=null,done_at=case when exists (select 1 from own_data_private.social_posts p where p.photos::text like '%https://firebasestorage.%')
        or exists (select 1 from own_data_private.social_people a where a.photo like 'https://firebasestorage.%') then null else clock_timestamp() end where part='photos';
  else raise exception 'own_data_mine_invalid'; end if;
  return jsonb_build_object('ok',true);
end;
$$;

-- ------------------------------------------------------------------- groups

create function own_data_private.group_row(g own_data_private.groups,p_uid text) returns jsonb
language sql stable security invoker set search_path = '' as $$
  select jsonb_build_object('id',g.id,'name',g.name,'emoji',g.emoji,'imageUrl',g.photo,'imagePath',g.photo,'description',g.about,'privacy',g.privacy,
    'pinnedAnnouncement',g.pin_words,'pinnedPlaceId',g.pin_place_id,'pinnedPlaceName',g.pin_place,'status',g.status,'createdAt',g.created_at,
    'memberCount',(select count(*) from own_data_private.group_members m where m.group_id=g.id),
    'ownerUid',(select m.uid from own_data_private.group_members m where m.group_id=g.id and m.role='owner'),
    'role',own_data_private.group_role(g.id,p_uid));
$$;

create function own_data_private.group_poll(q own_data_private.group_polls,p_uid text) returns jsonb
language sql stable security invoker set search_path = '' as $$
  select jsonb_build_object('id',q.id,'groupId',q.group_id,'code',q.code,'createdBy',q.author,'question',q.question,'type',q.kind,
      'status',case when q.open then 'open' else 'closed' end,'createdAt',q.created_at,'totalVotes',sum(o.n),
      'options',jsonb_agg(o.option||jsonb_build_object('votes',o.n) order by o.nth),
      'myVote',(select v.option from own_data_private.group_votes v where v.poll_id=q.id and v.uid=p_uid))
    from (select x.option,x.nth,(select count(*) from own_data_private.group_votes v where v.poll_id=q.id and v.option=x.option->>'key') as n
      from jsonb_array_elements(q.options) with ordinality x(option,nth)) o;
$$;

create function own_data_private.group_bill(b own_data_private.group_bills) returns jsonb
language sql stable security invoker set search_path = '' as $$
  select jsonb_build_object('id',b.id,'groupId',b.group_id,'hostId',b.host,'participantUids',to_jsonb(b.people),'placeNameSnapshot',b.place,'mealDate',b.meal_date,
    'currency','MYR','totalAmount',b.total,'splitMethod',b.method,'payerName',b.payer,'status',case when b.settled then 'settled' else 'active' end,'notes',b.notes,
    'participants',b.participants,'items',b.items,'linkedPostId',b.post_id,'source',b.source,'createdAt',b.created_at);
$$;

-- A group as its members see it. Somebody else sees only a public one, and only
-- what it says about itself.
create function own_data_private.group_open(p_group text,p_uid text) returns jsonb
language sql stable security invoker set search_path = '' as $$
  select jsonb_build_object('group',own_data_private.group_row(g,p_uid))||case when own_data_private.group_role(g.id,p_uid) is null then '{}' else
      (select jsonb_build_object('members',jsonb_agg(jsonb_build_object('uid',m.uid,'role',m.role,'joinedAt',m.joined_at,'displayName',a.name,'username',a.username,
            'photoUrl',a.photo,'avatarPreset',a.preset) order by case m.role when 'owner' then 1 when 'admin' then 2 when 'member' then 3 else 4 end,lower(a.name),m.uid),
          'status',coalesce(jsonb_agg(m.mood||jsonb_build_object('uid',m.uid,'displayName',a.name,'updatedAt',m.mood_at) order by m.mood_at desc) filter (where m.mood<>'{}'),'[]'),
          'people',own_data_private.social_people_of(array_agg(m.uid),p_uid))
        from (select * from own_data_private.group_members x where x.group_id=g.id order by x.joined_at limit 200) m
          join own_data_private.social_people a on a.uid=m.uid)
      ||jsonb_build_object('polls',coalesce((select jsonb_agg(own_data_private.group_poll(x.q,p_uid) order by (x.q).created_at desc) from
          (select q from own_data_private.group_polls q where q.group_id=g.id order by q.created_at desc limit 50) x),'[]')) end
    from own_data_private.groups g where g.id=p_group and g.status<>'hidden' and (g.privacy='public' or own_data_private.group_role(g.id,p_uid) is not null);
$$;

-- My groups, the liveliest first, and the invitations waiting for me.
create function own_data_private.group_mine(p_uid text) returns jsonb
language sql stable security invoker set search_path = '' as $$
  select jsonb_build_object(
    'groups',coalesce((select jsonb_agg(own_data_private.group_row(x.g,p_uid)||jsonb_build_object('openPolls',x.polls,'openBills',x.bills,'latest',case when x.p is null then null else
          jsonb_build_object('type',(x.p).details->'type','placeName',(x.p).details->'placeName','payload',(x.p).details->'payload','text',left((x.p).words,200),'createdAt',(x.p).created_at,
            'displayName',(select a.name from own_data_private.social_people a where a.uid=(x.p).author)) end) order by coalesce((x.p).created_at,x.joined_at) desc,(x.g).id)
      from (select g,m.joined_at,
          (select count(*) from own_data_private.group_polls q where q.group_id=g.id and q.open) as polls,
          (select count(*) from own_data_private.group_bills b where b.group_id=g.id and not b.settled and b.people @> array[p_uid]) as bills,
          (select p from own_data_private.social_posts p where p.group_id=g.id and own_data_private.social_open(p,p_uid) order by p.created_at desc limit 1) as p
        from own_data_private.group_members m join own_data_private.groups g on g.id=m.group_id where m.uid=p_uid and g.status<>'hidden') x),'[]'),
    'invites',coalesce((select jsonb_agg(jsonb_build_object('id',i.id,'groupId',g.id,'groupName',g.name,'groupEmoji',g.emoji,'imageUrl',g.photo,'inviterUid',i.inviter,
          'inviterName',a.name,'status','pending','createdAt',i.at) order by i.at desc)
      from own_data_private.group_invites i join own_data_private.groups g on g.id=i.group_id join own_data_private.social_people a on a.uid=i.inviter
      where i.invitee=p_uid and g.status='active' and not own_data_private.social_blocked(i.inviter,p_uid)),'[]'));
$$;

create function own_data_private.group_bills_of(p_uid text) returns jsonb
language sql stable security invoker set search_path = '' as $$
  select jsonb_build_object('bills',coalesce(jsonb_agg(own_data_private.group_bill(x.b) order by (x.b).created_at desc),'[]'))
    from (select b from own_data_private.group_bills b where b.people @> array[p_uid] order by b.created_at desc limit 100) x;
$$;

-- Everything that only looks. Null means: no such thing, or not for this person.
create function own_data_private.group_read(p_uid text,p_action text,p_item jsonb) returns jsonb
language plpgsql stable security invoker set search_path = '' as $$
declare v_id text := p_item->>'id'; v_term text := replace(replace(replace(lower(btrim(coalesce(p_item->>'term',''))),'\','\\'),'%','\%'),'_','\_');
  v_ids text[]; k own_data_private.group_links%rowtype;
begin
  if length(v_term)>120 then raise exception 'own_data_mine_invalid'; end if;
  if p_action='mine' then return own_data_private.group_mine(p_uid);
  elsif p_action='open' then return own_data_private.group_open(v_id,p_uid);

  elsif p_action='find' then
    return (select jsonb_build_object('groups',coalesce(jsonb_agg(own_data_private.group_row(x.g,p_uid) order by x.nth),'[]')) from (
      select g,row_number() over (order by lower(g.name) like v_term||'%' desc,g.created_at desc,g.id) as nth from own_data_private.groups g
        where g.privacy='public' and g.status='active' and (v_term='' or lower(g.name) like '%'||v_term||'%')
          and not exists (select 1 from own_data_private.group_members m where m.group_id=g.id and m.role='owner' and own_data_private.social_blocked(m.uid,p_uid))
        order by nth limit 60) x);

  elsif p_action='people' then
    -- Whom to invite: the people I follow, or whoever the name fits.
    if own_data_private.group_role(v_id,p_uid) is null then return null; end if;
    if v_term='' then v_ids := array(select f.followed from own_data_private.social_follows f where f.follower=p_uid order by f.at desc limit 60);
    else v_ids := array(select a.uid from own_data_private.social_people a where a.username like v_term||'%' or lower(a.name) like v_term||'%'
      order by a.username like v_term||'%' desc nulls last,a.name limit 60); end if;
    return (select jsonb_build_object('people',coalesce(jsonb_agg(jsonb_build_object('uid',a.uid,'displayName',a.name,'username',a.username,'photoUrl',a.photo,'avatarPreset',a.preset,
          'isFollowing',exists (select 1 from own_data_private.social_follows f where f.follower=p_uid and f.followed=a.uid),
          'state',case when exists (select 1 from own_data_private.group_members m where m.group_id=v_id and m.uid=a.uid) then 'member'
            when exists (select 1 from own_data_private.group_invites i where i.group_id=v_id and i.invitee=a.uid) then 'invited' else 'invite' end) order by x.nth),'[]'))
      from unnest(v_ids) with ordinality x(id,nth) join own_data_private.social_people a on a.uid=x.id where a.uid<>p_uid and not own_data_private.social_blocked(a.uid,p_uid));

  elsif p_action='links' then
    if coalesce(own_data_private.group_role(v_id,p_uid),'') not in ('owner','admin') then return null; end if;
    return (select jsonb_build_object('links',coalesce(jsonb_agg(jsonb_build_object('linkId',l.id,'createdAt',l.created_at,'expiresAt',l.expires_at,'usageCount',l.uses,'maxUses',l.max_uses,
        'status',case when l.expires_at<clock_timestamp() then 'expired' else 'active' end) order by l.created_at desc),'[]')) from own_data_private.group_links l where l.group_id=v_id);

  elsif p_action='peek' then
    -- Whoever holds the link may see what it leads to.
    select l.* into k from own_data_private.group_links l join own_data_private.groups g on g.id=l.group_id and g.status='active'
      where l.id=encode(sha256(convert_to(coalesce(p_item->>'token',''),'UTF8')),'hex');
    if k.id is null or k.uses>=k.max_uses then return null; end if;
    if k.expires_at<clock_timestamp() then return jsonb_build_object('expired',true); end if;
    return (select own_data_private.group_row(g,p_uid)||jsonb_build_object('groupId',g.id,'alreadyMember',own_data_private.group_role(g.id,p_uid) is not null)
      from own_data_private.groups g where g.id=k.group_id);

  elsif p_action='bills' then return own_data_private.group_bills_of(p_uid);
  elsif p_action='bill' then
    return (select jsonb_build_object('bill',own_data_private.group_bill(b)) from own_data_private.group_bills b where b.id=v_id and b.people @> array[p_uid]);
  elsif p_action='session' then
    return (select jsonb_build_object('poll',own_data_private.group_poll(q,p_uid)) from own_data_private.group_polls q
      where q.code is not null and (q.id=v_id or q.code=upper(p_item->>'code')) limit 1);
  end if;
  raise exception 'own_data_mine_invalid';
end;
$$;

create function own_data_private.group_write(p_uid text,p_action text,p_item jsonb) returns jsonb
language plpgsql security invoker set search_path = '' as $$
declare v_id text := p_item->>'id'; v_who text := p_item->>'uid'; v_role text; v_their text; v_words text; v_token text; v_gone text[] := '{}'; v_people text[]; v_options jsonb; v_n integer;
  g own_data_private.groups%rowtype; i own_data_private.group_invites%rowtype; k own_data_private.group_links%rowtype; q own_data_private.group_polls%rowtype; b own_data_private.group_bills%rowtype;
begin
  -- What needs no group first.
  if p_action='create' then
    if (select count(*) from own_data_private.group_members m where m.uid=p_uid and m.role='owner')>=20
      or (select count(*) from own_data_private.group_members m where m.uid=p_uid)>=100 then raise exception 'own_data_mine_limit'; end if;
    insert into own_data_private.groups(name,emoji,about,privacy) values(regexp_replace(btrim(coalesce(p_item->>'name','')),'\s+',' ','g'),
        coalesce(nullif(left(btrim(p_item->>'emoji'),16),''),'🍜'),btrim(coalesce(p_item->>'description','')),coalesce(p_item->>'privacy','public')) returning * into g;
    insert into own_data_private.group_members(group_id,uid,role) values(g.id,p_uid,'owner');
    return own_data_private.group_open(g.id,p_uid)||own_data_private.group_mine(p_uid);

  elsif p_action='answer' then
    -- Answering twice is the same as answering once.
    delete from own_data_private.group_invites x where x.id=v_id and x.invitee=p_uid returning * into i;
    if i.id is null then raise exception 'own_data_mine_unavailable'; end if;
    if not coalesce((p_item->>'accept')::boolean,false) then return own_data_private.group_mine(p_uid); end if;
    perform own_data_private.group_join(i.group_id,p_uid,i.inviter);
    return own_data_private.group_open(i.group_id,p_uid)||own_data_private.group_mine(p_uid);

  elsif p_action='uninvite' then
    delete from own_data_private.group_invites x where x.id=v_id and (x.inviter=p_uid or own_data_private.group_role(x.group_id,p_uid) in ('owner','admin')) returning * into i;
    if i.id is null then raise exception 'own_data_mine_unavailable'; end if;
    return jsonb_build_object('uninvited',i.id);

  elsif p_action='enter' then
    select * into k from own_data_private.group_links l where l.id=encode(sha256(convert_to(coalesce(p_item->>'token',''),'UTF8')),'hex') for update;
    if k.id is null then raise exception 'own_data_mine_unavailable'; end if;
    if k.expires_at<clock_timestamp() then return jsonb_build_object('expired',true); end if;
    if own_data_private.group_role(k.group_id,p_uid) is null then
      if k.uses>=k.max_uses then raise exception 'own_data_mine_unavailable'; end if;
      perform own_data_private.group_join(k.group_id,p_uid,k.author);
      update own_data_private.group_links set uses=uses+1 where id=k.id;
    end if;
    return own_data_private.group_open(k.group_id,p_uid)||own_data_private.group_mine(p_uid)||jsonb_build_object('groupId',k.group_id);

  elsif p_action='unlink' then
    delete from own_data_private.group_links l where l.id=v_id and own_data_private.group_role(l.group_id,p_uid) in ('owner','admin') returning * into k;
    if k.id is null then raise exception 'own_data_mine_unavailable'; end if;
    return jsonb_build_object('unlinked',k.id);

  elsif p_action in ('vote','close') then
    select * into q from own_data_private.group_polls x where x.id=v_id for update;
    v_role := own_data_private.group_role(q.group_id,p_uid);
    if q.id is null or (q.group_id is not null and v_role is null) then raise exception 'own_data_mine_unavailable'; end if;
    if p_action='vote' then
      if not q.open or not exists (select 1 from jsonb_array_elements(q.options) o where o->>'key'=p_item->>'option') then raise exception 'own_data_mine_invalid'; end if;
      insert into own_data_private.group_votes(poll_id,uid,option) values(q.id,p_uid,p_item->>'option') on conflict (poll_id,uid) do update set option=excluded.option;
    else
      if q.author<>p_uid and coalesce(v_role,'') not in ('owner','admin') then raise exception 'own_data_mine_blocked'; end if;
      update own_data_private.group_polls x set open=false where x.id=q.id returning * into q;
    end if;
    return jsonb_build_object('poll',own_data_private.group_poll(q,p_uid));

  elsif p_action='session' then
    if (select count(*) from own_data_private.group_polls x where x.author=p_uid and x.created_at>clock_timestamp()-interval '24 hours')>=30 then raise exception 'own_data_mine_limit'; end if;
    delete from own_data_private.group_polls x where x.code is not null and x.created_at<clock_timestamp()-interval '30 days';
    select jsonb_agg(jsonb_build_object('key',o->>'placeId','placeId',o->>'placeId','label',left(o->>'name',200),'name',left(o->>'name',200),'emoji',left(o->>'emoji',16),'cuisine',left(o->>'cuisine',120)))
      into v_options from jsonb_array_elements(p_item->'options') o;
    if (select count(distinct o->>'key') from jsonb_array_elements(v_options) o where length(o->>'key') between 1 and 200 and btrim(o->>'name')<>'') is distinct from jsonb_array_length(v_options) then
      raise exception 'own_data_mine_invalid'; end if;
    for n in 1..5 loop
      v_token := (select string_agg(substr('ABCDEFGHJKLMNPQRSTUVWXYZ23456789',1+(get_byte(x.bytes,y)&31),1),'') from (select substr(uuid_send(gen_random_uuid()),9) as bytes) x,generate_series(1,5) y);
      exit when not exists (select 1 from own_data_private.group_polls x where x.code=v_token);
    end loop;
    insert into own_data_private.group_polls(code,author,kind,options) values(v_token,p_uid,'restaurant',v_options) returning * into q;
    return jsonb_build_object('poll',own_data_private.group_poll(q,p_uid));

  elsif p_action in ('pay','attach') then
    select * into b from own_data_private.group_bills x where x.id=v_id and x.people @> array[p_uid] for update;
    if b.id is null then raise exception 'own_data_mine_unavailable'; end if;
    if p_action='attach' then
      if not exists (select 1 from own_data_private.social_posts p where p.id=p_item->>'post' and p.group_id=b.group_id and own_data_private.social_open(p,p_uid)) then raise exception 'own_data_mine_unavailable'; end if;
      update own_data_private.group_bills x set post_id=p_item->>'post' where x.id=b.id returning * into b;
    else
      if p_item->>'status' not in ('unpaid','paid','pending_confirmation','waived') or not exists (select 1 from jsonb_array_elements(b.participants) x where x->>'name'=p_item->>'name') then
        raise exception 'own_data_mine_invalid'; end if;
      select jsonb_agg(case when x.one->>'name'=p_item->>'name' then x.one||jsonb_build_object('paymentStatus',p_item->>'status') else x.one end order by x.nth) into v_options
        from jsonb_array_elements(b.participants) with ordinality x(one,nth);
      update own_data_private.group_bills x set participants=v_options,
          settled=not exists (select 1 from jsonb_array_elements(v_options) y where y->>'paymentStatus' not in ('paid','waived')) where x.id=b.id returning * into b;
    end if;
    return jsonb_build_object('bill',own_data_private.group_bill(b));

  elsif p_action='bill' then
    if (select count(*) from own_data_private.group_bills x where x.host=p_uid and x.created_at>clock_timestamp()-interval '24 hours')>=50 then raise exception 'own_data_mine_limit'; end if;
    if p_item->>'group' is not null and coalesce(own_data_private.group_role(p_item->>'group',p_uid),'viewer')='viewer' then raise exception 'own_data_mine_unavailable'; end if;
    if jsonb_typeof(p_item->'participants') is distinct from 'array' then raise exception 'own_data_mine_invalid'; end if;
    select jsonb_agg(jsonb_build_object('name',left(btrim(x.one->>'name'),200),'amountOwed',round((x.one->>'amountOwed')::numeric,2),
          'paymentStatus',case when x.one->>'paymentStatus'='paid' then 'paid' else 'unpaid' end,
          -- Only somebody who shares the group, or whom the host follows, is put in a bill by account.
          'uid',(select a.uid from own_data_private.social_people a where a.uid=x.one->>'uid' and not own_data_private.social_blocked(a.uid,p_uid) and (a.uid=p_uid
            or own_data_private.group_role(p_item->>'group',a.uid) is not null or exists (select 1 from own_data_private.social_follows f where f.follower=p_uid and f.followed=a.uid)))) order by x.nth),
        count(distinct btrim(x.one->>'name')) into v_options,v_n from jsonb_array_elements(p_item->'participants') with ordinality x(one,nth);
    -- People in a bill are told apart by name.
    if v_n is distinct from jsonb_array_length(v_options) or exists (select 1 from jsonb_array_elements(v_options) x where coalesce(x->>'name','')='' or (x->>'amountOwed')::numeric<0) then
      raise exception 'own_data_mine_invalid'; end if;
    v_people := array(select p_uid union select x->>'uid' from jsonb_array_elements(v_options) x where x->>'uid' is not null);
    insert into own_data_private.group_bills(group_id,host,people,place,meal_date,total,method,payer,notes,participants,items,post_id,source,settled)
      values(p_item->>'group',p_uid,v_people,left(btrim(p_item->>'place'),200),to_char(clock_timestamp() at time zone 'Asia/Kuala_Lumpur','YYYYMMDD'),round((p_item->>'total')::numeric,2),
        p_item->>'method',left(btrim(p_item->>'payer'),200),nullif(left(btrim(p_item->>'notes'),1500),''),v_options,
        coalesce((select jsonb_agg(jsonb_build_object('itemName',left(o->>'itemName',200),'price',round((o->>'price')::numeric,2),'quantity',(o->>'quantity')::integer,'assignedTo',coalesce(o->'assignedTo','[]')))
          from jsonb_array_elements(coalesce(p_item->'items','[]')) o),'[]'),
        (select p.id from own_data_private.social_posts p where p.id=p_item->>'post' and p.group_id=p_item->>'group'),coalesce(nullif(left(p_item->>'source',40),''),'manual'),
        not exists (select 1 from jsonb_array_elements(v_options) x where x->>'paymentStatus'<>'paid')) returning * into b;
    return jsonb_build_object('bill',own_data_private.group_bill(b));
  end if;

  -- Everything below concerns one group.
  select * into g from own_data_private.groups x where x.id=v_id and x.status<>'hidden' for update;
  v_role := own_data_private.group_role(v_id,p_uid);
  if g.id is null or (v_role is null and (p_action<>'join' or g.privacy<>'public')) then raise exception 'own_data_mine_unavailable'; end if;
  if p_action in ('edit','invite','link','role','kick') and v_role not in ('owner','admin') or p_action in ('remove','role') and v_role<>'owner'
    or p_action='poll' and v_role='viewer' then raise exception 'own_data_mine_blocked'; end if;

  if p_action='join' then
    if v_role is null then perform own_data_private.group_join(g.id,p_uid,null); end if;
    return own_data_private.group_open(g.id,p_uid)||own_data_private.group_mine(p_uid);

  elsif p_action='leave' then
    -- An owner deletes the group or hands it over first.
    if v_role='owner' then raise exception 'own_data_mine_invalid'; end if;
    delete from own_data_private.group_members m where m.group_id=g.id and m.uid=p_uid;
    return own_data_private.group_mine(p_uid);

  elsif p_action='remove' then
    v_gone := own_data_private.group_remove(g.id);
    return own_data_private.group_mine(p_uid)||jsonb_build_object('_remove',to_jsonb(v_gone));

  elsif p_action in ('role','kick') then
    v_their := own_data_private.group_role(g.id,v_who);
    if v_their is null then raise exception 'own_data_mine_unavailable'; end if;
    if v_who=p_uid or v_their='owner' then raise exception 'own_data_mine_invalid'; end if;
    if p_action='kick' then delete from own_data_private.group_members m where m.group_id=g.id and m.uid=v_who;
    elsif p_item->>'role'='owner' then
      -- The one who hands the group over stays as an admin.
      update own_data_private.group_members m set role='admin' where m.group_id=g.id and m.uid=p_uid;
      update own_data_private.group_members m set role='owner' where m.group_id=g.id and m.uid=v_who;
    else update own_data_private.group_members m set role=p_item->>'role' where m.group_id=g.id and m.uid=v_who; end if;

  elsif p_action='invite' then
    if (select count(*) from own_data_private.group_invites x where x.inviter=p_uid and x.at>clock_timestamp()-interval '24 hours')>=100 then raise exception 'own_data_mine_limit'; end if;
    if v_who=p_uid or not exists (select 1 from own_data_private.social_people a where a.uid=v_who) or own_data_private.social_blocked(v_who,p_uid) then raise exception 'own_data_mine_unavailable'; end if;
    if own_data_private.group_role(g.id,v_who) is not null then return jsonb_build_object('state','member'); end if;
    insert into own_data_private.group_invites(group_id,inviter,invitee) values(g.id,p_uid,v_who) on conflict (group_id,invitee) do nothing;
    return jsonb_build_object('state','invited');

  elsif p_action='link' then
    delete from own_data_private.group_links l where l.group_id=g.id and l.expires_at<clock_timestamp()-interval '7 days';
    if (select count(*) from own_data_private.group_links l where l.group_id=g.id)>=20 then raise exception 'own_data_mine_limit'; end if;
    v_token := replace(gen_random_uuid()::text||gen_random_uuid()::text,'-','');
    insert into own_data_private.group_links(id,group_id,author,max_uses,expires_at) values(encode(sha256(convert_to(v_token,'UTF8')),'hex'),g.id,p_uid,(p_item->>'max')::integer,
      clock_timestamp()+make_interval(days => least(greatest(coalesce((p_item->>'days')::integer,7),1),30))) returning * into k;
    return jsonb_build_object('token',v_token,'linkId',k.id,'groupId',g.id,'expiresAt',k.expires_at,'maxUses',k.max_uses);

  elsif p_action='edit' then
    if p_item ? 'photo' and p_item->>'photo' is distinct from g.photo then
      if p_item->>'photo' is not null then
        update own_data_private.social_photos set used=true where path=p_item->>'photo' and uid=p_uid and not used;
        if not found then raise exception 'own_data_mine_invalid'; end if;
      end if;
      delete from own_data_private.social_photos where path=g.photo;
      if found then v_gone := array[g.photo]; end if;
      g.photo := p_item->>'photo';
    end if;
    update own_data_private.groups x set photo=g.photo,name=case when p_item->>'name' is null then name else regexp_replace(btrim(p_item->>'name'),'\s+',' ','g') end,
        about=coalesce(btrim(p_item->>'description'),about),privacy=coalesce(p_item->>'privacy',privacy),emoji=coalesce(nullif(left(btrim(p_item->>'emoji'),16),''),emoji),
        pin_words=case when p_item ? 'announcement' then nullif(btrim(p_item->>'announcement'),'') else pin_words end,
        pin_place_id=case when p_item ? 'placeId' then nullif(p_item->>'placeId','') else pin_place_id end,pin_place=case when p_item ? 'placeName' then nullif(left(btrim(p_item->>'placeName'),200),'') else pin_place end,
        -- New words or a new picture have not been looked at by an admin.
        cleared=cleared and not (p_item ?| array['name','description','photo','announcement'])
      where x.id=g.id;
    return own_data_private.group_open(g.id,p_uid)||jsonb_build_object('_remove',to_jsonb(v_gone));

  elsif p_action='poll' then
    if (select count(*) from own_data_private.group_polls x where x.author=p_uid and x.created_at>clock_timestamp()-interval '24 hours')>=30 then raise exception 'own_data_mine_limit'; end if;
    select jsonb_agg(jsonb_build_object('key','o'||x.n-1,'label',x.label) order by x.n) into v_options from (select y.label,row_number() over (order by y.first) as n from (
      select min(left(btrim(t.label),180)) as label,min(t.nth) as first from jsonb_array_elements_text(p_item->'options') with ordinality t(label,nth)
        where btrim(t.label)<>'' group by lower(left(btrim(t.label),180))) y) x where x.n<=8;
    v_words := btrim(coalesce(p_item->>'question',''));
    if length(v_words) not between 2 and 360 or v_options is null then raise exception 'own_data_mine_invalid'; end if;
    insert into own_data_private.group_polls(group_id,author,question,kind,options) values(g.id,p_uid,v_words,coalesce(p_item->>'type','restaurant'),v_options) returning * into q;
    return own_data_private.group_open(g.id,p_uid)||jsonb_build_object('poll',own_data_private.group_poll(q,p_uid));

  elsif p_action='status' then
    if jsonb_typeof(p_item->'status') is distinct from 'object' then raise exception 'own_data_mine_invalid'; end if;
    update own_data_private.group_members m set mood_at=clock_timestamp(),mood=(select coalesce(jsonb_object_agg(x.key,left(btrim(x.value),180)),'{}') from jsonb_each_text(p_item->'status') x
        where x.key in ('mood','budget','allergyWarning','dietPreference','hungerLevel','cuisine','locationArea','fitnessGoal') and btrim(coalesce(x.value,''))<>'')
      where m.group_id=g.id and m.uid=p_uid;
  else raise exception 'own_data_mine_invalid'; end if;
  return own_data_private.group_open(g.id,p_uid);
end;
$$;

-- Everybody who joins goes through here, whichever way they came.
create function own_data_private.group_join(p_group text,p_uid text,p_inviter text) returns void
language plpgsql security invoker set search_path = '' as $$
begin
  if not exists (select 1 from own_data_private.groups g where g.id=p_group and g.status='active')
    or exists (select 1 from own_data_private.group_members m where m.group_id=p_group and m.role='owner' and own_data_private.social_blocked(m.uid,p_uid)) then
    raise exception 'own_data_mine_unavailable'; end if;
  if (select count(*) from own_data_private.group_members m where m.group_id=p_group)>=200 or (select count(*) from own_data_private.group_members m where m.uid=p_uid)>=100 then
    raise exception 'own_data_mine_limit'; end if;
  insert into own_data_private.group_members(group_id,uid,invited_by) values(p_group,p_uid,nullif(p_inviter,p_uid)) on conflict do nothing;
  delete from own_data_private.group_invites i where i.group_id=p_group and i.invitee=p_uid;
end;
$$;

create function public.own_data_groups_v1(p_uid text,p_action text,p_item jsonb default '{}') returns jsonb
language plpgsql security invoker set search_path = '' as $$
declare v_answer jsonb;
begin
  if p_uid is null or length(p_uid) not between 1 and 128 or p_action is null or jsonb_typeof(p_item) is distinct from 'object'
    or length(p_item->>'id')>128 or length(p_item->>'token')>200 then raise exception 'own_data_mine_invalid'; end if;
  if p_action in ('mine','open','find','people','links','peek','bills') or (p_action in ('bill','session') and not p_item ?| array['participants','options']) then
    v_answer := own_data_private.group_read(p_uid,p_action,p_item);
    if v_answer is null then raise exception 'own_data_mine_unavailable'; end if;
    return v_answer;
  end if;
  if exists (select 1 from public.users_mirror u where u.firebase_uid=p_uid and lower(u.account_status) in ('suspended','deleted')) then
    raise exception 'own_data_mine_blocked'; end if;
  insert into own_data_private.social_people(uid) values(p_uid) on conflict (uid) do nothing;
  begin
    return own_data_private.group_write(p_uid,p_action,p_item);
  exception when invalid_text_representation or invalid_parameter_value or numeric_value_out_of_range or check_violation or not_null_violation then raise exception 'own_data_mine_invalid'; end;
end;
$$;

-- Older groups, which the Edge Function read from the service used before with
-- the sign-in of a member. Nothing already here is overwritten.
create function public.own_data_groups_bring_v1(p_uid text,p_part text,p_rows jsonb default '[]') returns jsonb
language plpgsql security invoker set search_path = '' as $$
declare v_ids text[];
begin
  if p_uid is null or length(p_uid) not between 1 and 128 or jsonb_typeof(p_rows) is distinct from 'array' or jsonb_array_length(p_rows)>500 then raise exception 'own_data_mine_invalid'; end if;

  if p_part='begin' then
    -- Which of these groups are still to be brought, one member at a time.
    with taken as (insert into own_data_private.group_brought as x (id,started_at) select distinct r->>'id',clock_timestamp() from jsonb_array_elements(p_rows) r where length(r->>'id') between 1 and 128
      on conflict (id) do update set started_at=excluded.started_at where x.done_at is null and coalesce(x.started_at<clock_timestamp()-interval '3 minutes',true) returning x.id)
      select coalesce(array_agg(id),'{}') into v_ids from taken;
    return jsonb_build_object('groups',to_jsonb(v_ids),'waiting',exists (select 1 from own_data_private.group_brought x join jsonb_array_elements(p_rows) r on r->>'id'=x.id
        where x.done_at is null and not x.id=any(v_ids)),'mine',not exists (select 1 from own_data_private.social_people a where a.uid=p_uid and a.groups_brought));

  elsif p_part='groups' then
    insert into own_data_private.groups(id,name,emoji,about,privacy,pin_words,pin_place_id,pin_place,created_at)
      select r->>'id',case when length(btrim(r->>'name'))>=2 then left(btrim(r->>'name'),120) else 'Grup' end,coalesce(nullif(left(r->>'emoji',16),''),'🍜'),left(coalesce(r->>'description',''),600),
          case when r->>'privacy'='private' then 'private' else 'public' end,nullif(left(btrim(r->>'pinnedAnnouncement'),600),''),nullif(left(r->>'pinnedPlaceId',200),''),
          nullif(left(btrim(r->>'pinnedPlaceName'),200),''),coalesce((r->>'createdAt')::timestamptz,clock_timestamp())
        from jsonb_array_elements(p_rows) r where exists (select 1 from own_data_private.group_brought x where x.id=r->>'id' and x.done_at is null) on conflict do nothing;

  elsif p_part='members' then
    insert into own_data_private.social_people(uid,name,photo) select distinct on (r->>'uid') r->>'uid',coalesce(nullif(left(btrim(r->>'displayName'),90),''),'Foodie'),nullif(left(r->>'photoUrl',2048),'')
        from jsonb_array_elements(p_rows) r where length(r->>'uid') between 1 and 128 order by r->>'uid' on conflict (uid) do nothing;
    insert into own_data_private.group_members(group_id,uid,role,joined_at)
      select r->>'groupId',r->>'uid',case when r->>'uid'=r->>'ownerUid' then 'owner' when r->>'role' in ('owner','admin') then 'admin' when r->>'role'='viewer' then 'viewer' else 'member' end,
          coalesce((r->>'joinedAt')::timestamptz,clock_timestamp())
        from jsonb_array_elements(p_rows) r where length(r->>'uid') between 1 and 128 and exists (select 1 from own_data_private.groups g where g.id=r->>'groupId') on conflict do nothing;

  elsif p_part='status' then
    update own_data_private.group_members m set mood_at=coalesce((r->>'updatedAt')::timestamptz,clock_timestamp()),mood=(select coalesce(jsonb_object_agg(x.key,left(btrim(x.value),180)),'{}') from jsonb_each_text(r) x
        where x.key in ('mood','budget','allergyWarning','dietPreference','hungerLevel','cuisine','locationArea','fitnessGoal') and btrim(coalesce(x.value,''))<>'')
      from jsonb_array_elements(p_rows) r where m.group_id=r->>'groupId' and m.uid=r->>'uid' and m.mood_at is null;

  elsif p_part='polls' then
    insert into own_data_private.group_polls(id,group_id,author,question,kind,options,open,created_at)
      select r->>'id',r->>'groupId',r->>'createdBy',left(coalesce(r->>'question',''),360),
          case when r->>'type' in ('restaurant','cuisine','time','budget','menu','location','health_friendly') then r->>'type' else 'restaurant' end,
          (select jsonb_agg(jsonb_build_object('key',o->>'key','label',left(coalesce(o->>'label',''),180)) order by nth) from jsonb_array_elements(r->'options') with ordinality x(o,nth) where nth<=8),
          coalesce(r->>'status'='open',false),coalesce((r->>'createdAt')::timestamptz,clock_timestamp())
        from jsonb_array_elements(p_rows) r where jsonb_typeof(r->'options')='array' and jsonb_array_length(r->'options')>=2
          and exists (select 1 from own_data_private.groups g where g.id=r->>'groupId') and exists (select 1 from own_data_private.social_people a where a.uid=r->>'createdBy')
      on conflict do nothing;

  elsif p_part='votes' then
    insert into own_data_private.group_votes(poll_id,uid,option) select r->>'pollId',r->>'uid',r->>'optionKey' from jsonb_array_elements(p_rows) r
        where length(r->>'uid') between 1 and 128 and length(r->>'optionKey') between 1 and 200 and exists (select 1 from own_data_private.group_polls q where q.id=r->>'pollId') on conflict do nothing;

  elsif p_part='invites' then
    insert into own_data_private.group_invites(id,group_id,inviter,invitee,at) select r->>'id',r->>'groupId',r->>'inviterUid',p_uid,coalesce((r->>'createdAt')::timestamptz,clock_timestamp())
        from jsonb_array_elements(p_rows) r where length(r->>'id') between 1 and 128 and r->>'inviterUid'<>p_uid and own_data_private.group_role(r->>'groupId',p_uid) is null
          and exists (select 1 from own_data_private.groups g where g.id=r->>'groupId') and exists (select 1 from own_data_private.social_people a where a.uid=r->>'inviterUid') on conflict do nothing;

  elsif p_part='bills' then
    insert into own_data_private.social_people(uid) select distinct r->>'hostId' from jsonb_array_elements(p_rows) r where length(r->>'hostId') between 1 and 128 on conflict (uid) do nothing;
    insert into own_data_private.group_bills(id,group_id,host,people,place,meal_date,total,method,payer,settled,notes,participants,items,post_id,source,created_at)
      select r->>'id',(select g.id from own_data_private.groups g where g.id=r->>'groupId'),r->>'hostId',array(select distinct jsonb_array_elements_text(r->'participantUids')),
          coalesce(nullif(left(btrim(r->>'placeNameSnapshot'),200),''),'Bil'),left(coalesce(r->>'mealDate','-'),20),(r->>'totalAmount')::numeric,
          case when r->>'splitMethod' in ('equal','by_item','custom','sponsor') then r->>'splitMethod' else 'equal' end,coalesce(nullif(left(r->>'payerName',200),''),'-'),coalesce(r->>'status'='settled',false),
          nullif(left(r->>'notes',1500),''),r->'participants',case when jsonb_typeof(r->'items')='array' then r->'items' else '[]' end,nullif(left(r->>'linkedPostId',128),''),
          coalesce(nullif(left(r->>'source',40),''),'manual'),coalesce((r->>'createdAt')::timestamptz,clock_timestamp())
        from jsonb_array_elements(p_rows) r where length(r->>'id') between 1 and 128 and length(r->>'hostId') between 1 and 128 and jsonb_typeof(r->'participantUids')='array'
          and r->'participantUids' ? p_uid and jsonb_typeof(r->'participants')='array' and jsonb_array_length(r->'participants')>0 and (r->>'totalAmount')::numeric>0
      on conflict do nothing;

  elsif p_part='done' then
    perform own_data_private.group_heir(r->>'id') from jsonb_array_elements(p_rows) r;
    update own_data_private.group_brought x set done_at=clock_timestamp() where x.done_at is null and x.id in (select r->>'id' from jsonb_array_elements(p_rows) r);

  elsif p_part='done_mine' then
    insert into own_data_private.social_people(uid,groups_brought) values(p_uid,true) on conflict (uid) do update set groups_brought=true;
  else raise exception 'own_data_mine_invalid'; end if;
  return jsonb_build_object('ok',true);
end;
$$;

do $$ declare f regprocedure; begin
  for f in select p.oid::regprocedure from pg_proc p join pg_namespace n on n.oid=p.pronamespace
      where (n.nspname='own_data_private' and (p.proname like 'social\_%' or p.proname like 'group\_%')) or (n.nspname='public' and (p.proname like 'own\_data\_threads\_%' or p.proname like 'own\_data\_groups\_%')) loop
    execute format('revoke all on function %s from public,anon,authenticated',f);
    execute format('grant execute on function %s to service_role',f);
  end loop;
end $$;

notify pgrst,'reload schema';
commit;
