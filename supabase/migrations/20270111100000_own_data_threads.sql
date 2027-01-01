-- Threads in our own database: people, posts, photos, likes, comments, follows.
--
-- Reached only through the Edge Function "kedai-saya", which proves who is
-- asking. Every rule about who may see or change something is here. Posts are
-- public under their author's name, so unlike the shop lists these tables keep
-- the account ID itself; deleting the account deletes all of it.
begin;

create table own_data_private.social_people (
  uid text primary key check (length(uid) between 1 and 128),
  name text not null default 'Foodie' check (length(name) between 1 and 90),
  username text unique check (username ~ '^[a-z0-9_.]{3,20}$'),
  -- A path in our photo store, or the full address of an older photo.
  photo text check (length(photo) between 1 and 2048),
  preset text check (preset in ('sambalBowl','magicPlate','foodieMascot')),
  bio text not null default '' check (length(bio)<=480),
  favourite_food text not null default '' check (length(favourite_food)<=120),
  favourite_cuisine text not null default '' check (length(favourite_cuisine)<=120),
  food_mood text not null default '' check (length(food_mood)<=120),
  diet text not null default '' check (length(diet)<=120),
  budget text not null default '' check (length(budget)<=120),
  show_diet boolean not null default false,
  show_budget boolean not null default false,
  -- The older records only this person may read have been brought over.
  brought boolean not null default false,
  -- Notices up to here are read, and these newer ones.
  seen_at timestamptz not null default clock_timestamp(),
  seen text[] not null default '{}' check (cardinality(seen)<=60),
  created_at timestamptz not null default clock_timestamp()
);
create index social_people_name_idx on own_data_private.social_people(lower(name) text_pattern_ops);

create table own_data_private.social_posts (
  id text primary key default gen_random_uuid()::text check (length(id) between 1 and 128),
  author text not null references own_data_private.social_people(uid) on delete cascade,
  -- 500 letters as people count them: one in Tamil can take three characters.
  words text not null default '' check (length(words)<=1500),
  photos text[] not null default '{}' check (cardinality(photos)<=6),
  kind text not null check (length(kind) between 1 and 40),
  visibility text not null check (visibility in ('public','unlisted','private')),
  -- "waiting" was reported and stays hidden until an admin has looked.
  status text not null default 'active' check (status in ('active','waiting','hidden')),
  cleared boolean not null default false,
  comments_on boolean not null default true,
  -- The post this one passes on ("repost") or writes about ("quote_repost").
  about text,
  -- What only the app reads: place, meal, mood, shared card, poll.
  details jsonb not null default '{}' check (jsonb_typeof(details)='object' and length(details::text)<=12000),
  likes integer not null default 0,
  comments integer not null default 0,
  reposts integer not null default 0,
  quotes integer not null default 0,
  created_at timestamptz not null default clock_timestamp(),
  edited_at timestamptz
);
create index social_posts_public_idx on own_data_private.social_posts(created_at desc,id) where visibility='public' and status='active';
create index social_posts_top_idx on own_data_private.social_posts(likes desc,created_at desc) where visibility='public' and status='active' and likes>0;
create index social_posts_author_idx on own_data_private.social_posts(author,created_at desc);
create index social_posts_about_idx on own_data_private.social_posts(about) where about is not null;
create index social_posts_waiting_idx on own_data_private.social_posts(created_at) where status='waiting';
-- Passing the same post on twice is one repost.
create unique index social_posts_repost_idx on own_data_private.social_posts(author,about) where kind='repost';

create table own_data_private.social_comments (
  id text primary key default gen_random_uuid()::text check (length(id) between 1 and 128),
  post_id text not null references own_data_private.social_posts(id) on delete cascade,
  author text not null references own_data_private.social_people(uid) on delete cascade,
  parent text,
  words text not null check (length(words) between 1 and 900),
  status text not null default 'active' check (status in ('active','waiting','hidden')),
  cleared boolean not null default false,
  created_at timestamptz not null default clock_timestamp(),
  edited_at timestamptz
);
create index social_comments_post_idx on own_data_private.social_comments(post_id,created_at,id);
create index social_comments_author_idx on own_data_private.social_comments(author,created_at desc);
create index social_comments_parent_idx on own_data_private.social_comments(parent) where parent is not null;
create index social_comments_waiting_idx on own_data_private.social_comments(created_at) where status='waiting';

create table own_data_private.social_likes (
  post_id text not null references own_data_private.social_posts(id) on delete cascade,
  uid text not null check (length(uid) between 1 and 128),
  at timestamptz not null default clock_timestamp(),
  primary key (post_id,uid)
);
create index social_likes_uid_idx on own_data_private.social_likes(uid);

create table own_data_private.social_votes (
  post_id text not null references own_data_private.social_posts(id) on delete cascade,
  uid text not null check (length(uid) between 1 and 128),
  option text not null check (length(option) between 1 and 10),
  primary key (post_id,uid)
);
create index social_votes_uid_idx on own_data_private.social_votes(uid);

create table own_data_private.social_saves (
  uid text not null check (length(uid) between 1 and 128),
  post_id text not null references own_data_private.social_posts(id) on delete cascade,
  at timestamptz not null default clock_timestamp(),
  primary key (uid,post_id)
);
create index social_saves_post_idx on own_data_private.social_saves(post_id);

create table own_data_private.social_follows (
  follower text not null check (length(follower) between 1 and 128),
  followed text not null check (length(followed) between 1 and 128 and followed<>follower),
  at timestamptz not null default clock_timestamp(),
  primary key (follower,followed)
);
create index social_follows_followed_idx on own_data_private.social_follows(followed,at desc);

-- "block" keeps two people apart; "mute" only hides one from the other's feed.
create table own_data_private.social_limits (
  owner text not null check (length(owner) between 1 and 128),
  other text not null check (length(other) between 1 and 128 and other<>owner),
  kind text not null check (kind in ('block','mute')),
  primary key (owner,other,kind)
);
create index social_limits_other_idx on own_data_private.social_limits(other) where kind='block';

create table own_data_private.social_reports (
  kind text not null check (kind in ('post','comment','person')),
  target text not null check (length(target) between 1 and 128),
  reporter text not null check (length(reporter) between 1 and 128),
  reason text check (length(reason)<=500),
  at timestamptz not null default clock_timestamp(),
  primary key (kind,target,reporter)
);
create index social_reports_reporter_idx on own_data_private.social_reports(reporter);

-- Every photo somebody sent, so that nobody can use or keep another's.
create table own_data_private.social_photos (
  path text primary key check (length(path) between 1 and 200),
  uid text not null check (length(uid) between 1 and 128),
  used boolean not null default false,
  at timestamptz not null default clock_timestamp()
);
create index social_photos_uid_idx on own_data_private.social_photos(uid,at desc);

-- What has been brought over from the service used before.
create table own_data_private.social_brought (
  part text primary key check (part in ('public','photos')),
  started_at timestamptz,
  done_at timestamptz
);
insert into own_data_private.social_brought(part,done_at) values('public',null),('photos',clock_timestamp());

do $$ declare t text; begin
  foreach t in array array['social_people','social_posts','social_comments','social_likes','social_votes','social_saves','social_follows',
      'social_limits','social_reports','social_photos','social_brought'] loop
    execute format('alter table own_data_private.%I enable row level security',t);
    execute format('revoke all on own_data_private.%I from public,anon,authenticated',t);
    execute format('grant select,insert,update,delete on own_data_private.%I to service_role',t);
  end loop;
end $$;

-- Anyone may look at a photo whose address they know; only the Edge Function,
-- with its own key, can add or remove one.
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
  values('threads','threads',true,3145728,array['image/jpeg','image/png','image/webp']) on conflict (id) do nothing;

create function own_data_private.social_blocked(p_a text,p_b text) returns boolean
language sql stable security invoker set search_path = '' as $$
  select exists (select 1 from own_data_private.social_limits l
    where l.kind='block' and ((l.owner=p_a and l.other=p_b) or (l.owner=p_b and l.other=p_a)));
$$;

-- An author always sees their own post; everybody else only an active one that
-- is not private, and never across a block.
create function own_data_private.social_open(p own_data_private.social_posts,p_uid text) returns boolean
language sql stable security invoker set search_path = '' as $$
  select p.author=p_uid or (p.status='active' and p.visibility<>'private' and not own_data_private.social_blocked(p.author,p_uid));
$$;

create function own_data_private.social_post(p own_data_private.social_posts,p_uid text) returns jsonb
language sql stable security invoker set search_path = '' as $$
  select p.details||jsonb_build_object(
      'id',p.id,'authorUid',p.author,'displayName',a.name,'username',a.username,'photoUrl',a.photo,'avatarPreset',a.preset,
      'text',p.words,'imageUrls',to_jsonb(p.photos),'imageUrl',p.photos[1],'mediaCount',cardinality(p.photos),'postType',p.kind,
      'visibility',p.visibility,'status',p.status,'commentEnabled',p.comments_on,'createdAt',p.created_at,'editedAt',p.edited_at,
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

create function own_data_private.social_person(a own_data_private.social_people,p_uid text) returns jsonb
language sql stable security invoker set search_path = '' as $$
  select jsonb_build_object('uid',a.uid,'displayName',a.name,'username',a.username,'photoUrl',a.photo,'avatarPreset',a.preset,'bio',a.bio,
    'favouriteFood',a.favourite_food,'favouriteCuisine',a.favourite_cuisine,'foodMood',a.food_mood,
    -- Told to others only if this person chose to show it.
    'dietPreference',case when a.show_diet or a.uid=p_uid then a.diet else '' end,'showDiet',a.show_diet,
    'budgetRange',case when a.show_budget or a.uid=p_uid then a.budget else '' end,'showBudget',a.show_budget,
    'followersCount',(select count(*) from own_data_private.social_follows f where f.followed=a.uid),
    'followingCount',(select count(*) from own_data_private.social_follows f where f.follower=a.uid),
    'postsCount',(select count(*) from own_data_private.social_posts p where p.author=a.uid and p.visibility='public' and p.status='active'),
    'reviewsCount',(select count(*) from own_data_private.shop_reviews r where r.status='shown'
      and r.owner=encode(sha256(convert_to('own-data-mine:'||a.uid,'UTF8')),'hex')));
$$;

create function own_data_private.social_people_of(p_uids text[],p_uid text) returns jsonb
language sql stable security invoker set search_path = '' as $$
  select coalesce(jsonb_agg(own_data_private.social_person(a,p_uid)),'[]') from own_data_private.social_people a where a.uid=any(p_uids);
$$;

-- Posts in the order given, the ones they pass on, and everybody involved.
create function own_data_private.social_posts_of(p_ids text[],p_uid text) returns jsonb
language sql stable security invoker set search_path = '' as $$
  with shown as (
    select p,x.nth from unnest(p_ids) with ordinality x(id,nth) join own_data_private.social_posts p on p.id=x.id where own_data_private.social_open(p,p_uid)
  ), also as (
    select distinct q from shown s join own_data_private.social_posts q on q.id=(s.p).about
      where own_data_private.social_open(q,p_uid) and not q.id=any(p_ids)
  )
  select jsonb_build_object(
    'posts',coalesce((select jsonb_agg(own_data_private.social_post(s.p,p_uid) order by s.nth) from shown s),'[]'),
    'also',coalesce((select jsonb_agg(own_data_private.social_post(a.q,p_uid)) from also a),'[]'),
    'people',own_data_private.social_people_of(array(select (s.p).author from shown s union select (a.q).author from also a),p_uid));
$$;

create function own_data_private.social_comment(c own_data_private.social_comments) returns jsonb
language sql stable security invoker set search_path = '' as $$
  select jsonb_build_object('id',c.id,'postId',c.post_id,'authorUid',c.author,'displayName',a.name,'photoUrl',a.photo,'avatarPreset',a.preset,
      'text',c.words,'status',c.status,'parentCommentId',c.parent,'createdAt',c.created_at,'editedAt',c.edited_at)
    from own_data_private.social_people a where a.uid=c.author;
$$;

create function own_data_private.social_recount(p_post text) returns void
language sql volatile security invoker set search_path = '' as $$
  update own_data_private.social_posts p set
      likes=(select count(*) from own_data_private.social_likes k where k.post_id=p.id),
      comments=(select count(*) from own_data_private.social_comments c where c.post_id=p.id and c.status='active'),
      reposts=(select count(*) from own_data_private.social_posts r where r.about=p.id and r.kind='repost' and r.status='active' and r.visibility<>'private'),
      quotes=(select count(*) from own_data_private.social_posts r where r.about=p.id and r.kind='quote_repost' and r.status='active' and r.visibility<>'private')
    where p.id=p_post;
$$;

-- What happened to this person's posts, comments and followers. Read from the
-- records themselves, so an undone like leaves no notice behind.
create function own_data_private.social_notices(p_uid text,p_limit integer) returns table(id text,kind text,actor text,post_id text,at timestamptz)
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
      where p.author=p_uid and r.status='active' and r.visibility='public' order by r.created_at desc limit p_limit)
  ) x(id,kind,actor,post_id,at)
  where x.actor<>p_uid and not exists (select 1 from own_data_private.social_limits l
    where (l.owner=p_uid and l.other=x.actor) or (l.kind='block' and l.owner=x.actor and l.other=p_uid))
  order by x.at desc limit p_limit;
$$;

-- Everything that only looks. Null means: no such thing, or not for this person.
create function own_data_private.social_read(p_uid text,p_action text,p_item jsonb) returns jsonb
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
      v_ids := array(select p.id from own_data_private.social_posts p where p.author=v_id and p.created_at<=v_before
        and (v_id=p_uid or (p.visibility='public' and p.status='active' and not own_data_private.social_blocked(v_id,p_uid)))
        order by p.created_at desc,p.id limit v_limit);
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

-- What the app needs when it opens. The name and the picture of the Google
-- sign-in are only used for somebody new.
create function own_data_private.social_start(p_uid text,p_item jsonb) returns jsonb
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
    'bring',not me.brought or exists (select 1 from own_data_private.social_brought b where b.done_at is null
      and coalesce(b.started_at<clock_timestamp()-case b.part when 'public' then interval '3 minutes' else interval '1 hour' end,true)));
end;
$$;

-- Everything that changes something, except photos and bringing older records.
create function own_data_private.social_write(p_uid text,p_action text,p_item jsonb) returns jsonb
language plpgsql security invoker set search_path = '' as $$
declare v_id text := p_item->>'id'; v_on boolean := coalesce((p_item->>'on')::boolean,true); v_words text; v_about text; v_photos text[]; v_details jsonb := '{}';
  v_kind text; v_visibility text := coalesce(p_item->>'visibility','public'); v_place text; v_gone text[] := '{}'; v_n integer;
  me own_data_private.social_people%rowtype; p own_data_private.social_posts%rowtype; c own_data_private.social_comments%rowtype;
begin
  select * into me from own_data_private.social_people where uid=p_uid for update;
  v_words := btrim(coalesce(p_item->>'text',''),E' \t\r\n');

  if p_action in ('write','repost') then
    if v_visibility not in ('public','unlisted','private') or length(v_words)>1500 then raise exception 'own_data_mine_invalid'; end if;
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

    insert into own_data_private.social_posts(author,words,photos,kind,visibility,details) values(p_uid,v_words,v_photos,v_kind,v_visibility,v_details) returning * into p;
    update own_data_private.social_photos set used=true where path=any(v_photos);
    return own_data_private.social_posts_of(array[p.id],p_uid);

  elsif p_action='repost' then
    select * into p from own_data_private.social_posts x where x.id=v_id;
    -- Passing on a repost passes on the post behind it.
    if p.kind='repost' then select * into p from own_data_private.social_posts x where x.id=p.about; end if;
    if p.id is null or not own_data_private.social_open(p,p_uid) or p.status<>'active' or p.visibility='private' then raise exception 'own_data_mine_unavailable'; end if;
    v_about := p.id;
    if coalesce((p_item->>'quote')::boolean,false) then
      if v_words='' then raise exception 'own_data_mine_invalid'; end if;
      insert into own_data_private.social_posts(author,words,kind,visibility,about,details)
        values(p_uid,v_words,'quote_repost',v_visibility,v_about,'{"type":"quote_repost","authorType":"user"}') returning * into p;
    else
      insert into own_data_private.social_posts(author,kind,visibility,about,details) values(p_uid,'repost',v_visibility,v_about,'{"type":"repost","authorType":"user"}')
        on conflict (author,about) where kind='repost' do update set visibility=excluded.visibility returning * into p;
    end if;
    perform own_data_private.social_recount(v_about);
    return own_data_private.social_posts_of(array[p.id,v_about],p_uid)||jsonb_build_object('id',p.id);

  elsif p_action in ('edit','remove') then
    select * into p from own_data_private.social_posts x where x.id=v_id and x.author=p_uid for update;
    if not found then raise exception 'own_data_mine_unavailable'; end if;
    if p_action='remove' then
      delete from own_data_private.social_photos where path=any(p.photos) and uid=p_uid;
      delete from own_data_private.social_posts where id=p.id;
      if p.about is not null then perform own_data_private.social_recount(p.about); end if;
      return jsonb_build_object('removed',p.id,'_remove',to_jsonb(p.photos));
    end if;
    if p_item->>'visibility' not in ('public','unlisted','private') or length(v_words)>1500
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
      if (select count(*) from own_data_private.social_comments x where x.author=p_uid and x.created_at>clock_timestamp()-interval '1 hour')>=60 then
        raise exception 'own_data_mine_limit'; end if;
      if p_item->>'parent' is not null and not exists (select 1 from own_data_private.social_comments x where x.id=p_item->>'parent' and x.post_id=p.id) then
        raise exception 'own_data_mine_unavailable'; end if;
      insert into own_data_private.social_comments(post_id,author,parent,words) values(p.id,p_uid,p_item->>'parent',v_words) returning * into c;
    end if;
    perform own_data_private.social_recount(p.id);
    return own_data_private.social_posts_of(array[p.id],p_uid)||case when c.id is null then '{}' else jsonb_build_object('comment',own_data_private.social_comment(c)) end;

  elsif p_action='close' then
    update own_data_private.social_posts set details=jsonb_set(details,'{poll,status}','"closed"') where id=v_id and author=p_uid and details ? 'poll';
    if not found then raise exception 'own_data_mine_unavailable'; end if;
    return own_data_private.social_posts_of(array[v_id],p_uid);

  elsif p_action in ('edit_comment','remove_comment') then
    select * into c from own_data_private.social_comments x where x.id=v_id and x.author=p_uid for update;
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

-- Everything about one person goes when they delete the account.
create function own_data_private.social_forget(p_uid text) returns jsonb
language plpgsql security invoker set search_path = '' as $$
declare v_gone text[]; v_touched text[];
begin
  with gone as (delete from own_data_private.social_photos f where f.uid=p_uid returning f.path) select coalesce(array_agg(path),'{}') into v_gone from gone;
  v_touched := array(select post_id from own_data_private.social_likes where uid=p_uid union select post_id from own_data_private.social_comments where author=p_uid
    union select about from own_data_private.social_posts where author=p_uid and about is not null);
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

create function public.own_data_threads_v1(p_uid text,p_email text,p_action text,p_item jsonb default '{}') returns jsonb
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
        from (select r.kind,r.target,r.n,r.reasons,coalesce(p.id,c.post_id) as post_id,coalesce(p.author,c.author,r.target) as author,coalesce(p.words,c.words,'') as words,
              coalesce(p.photos,'{}') as photos,coalesce(p.status,c.status) as status,coalesce(p.created_at,c.created_at,r.at) as at
            from (select x.kind,x.target,count(*) as n,min(x.at) as at,coalesce(jsonb_agg(distinct x.reason) filter (where x.reason<>''),'[]') as reasons
                from own_data_private.social_reports x group by x.kind,x.target) r
              left join own_data_private.social_posts p on r.kind='post' and p.id=r.target
              left join own_data_private.social_comments c on r.kind='comment' and c.id=r.target
            where r.kind='person' or coalesce(p.status,c.status) in ('active','waiting') order by r.n desc,r.at limit 50) w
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

-- Older records, which the Edge Function read from the service used before with
-- the sign-in of the person who asks. Nothing already here is overwritten.
create function public.own_data_threads_bring_v1(p_uid text,p_part text,p_rows jsonb default '[]') returns jsonb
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
    insert into own_data_private.social_posts(id,author,words,photos,kind,visibility,comments_on,about,details,created_at,edited_at)
      select r->>'id',r->>'authorUid',left(coalesce(r->>'text',''),1500),
          array(select left(u,2048) from jsonb_array_elements_text(case when jsonb_typeof(r->'imageUrls')='array' then r->'imageUrls'
            when coalesce(r->>'imageUrl','')<>'' then jsonb_build_array(r->>'imageUrl') else '[]' end) u where u ~ '^https://' limit 6),
          left(coalesce(nullif(r->>'postType',''),'food_post'),40),case when r->>'visibility' in ('public','unlisted') then r->>'visibility' else 'private' end,
          coalesce(r->>'commentEnabled','true')<>'false',coalesce(r->>'repostOfPostId',r->>'quotedPostId'),
          -- The names of old voters are not known: what they chose stays, and no more is added.
          x.details||case when jsonb_typeof(r->'poll'->'options')='array' then jsonb_build_object('poll',(r->'poll')||'{"status":"closed"}') else '{}' end,
          coalesce((r->>'createdAt')::timestamptz,clock_timestamp()),(r->>'editedAt')::timestamptz
        from jsonb_array_elements(p_rows) r cross join lateral (select coalesce(jsonb_object_agg(d.key,d.value),'{}') as details from jsonb_each(r) d
          where d.value<>'null' and d.key in ('type','authorType','emoji','payload','placeId','placeName','placeAddress','placeVerified','placeProvider','placeSource','isManualPlace',
            'areaLabel','menuName','totalSpend','currency','userRating','reviewRating','moodTags','source','cuisine','restaurantName','canonicalPlaceId')) x
        where length(r->>'id') between 1 and 128 and length(r->>'authorUid') between 1 and 128 and length(x.details::text)<=8000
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

do $$ declare f regprocedure; begin
  for f in select p.oid::regprocedure from pg_proc p join pg_namespace n on n.oid=p.pronamespace
      where (n.nspname='own_data_private' and p.proname like 'social\_%') or (n.nspname='public' and p.proname like 'own\_data\_threads\_%') loop
    execute format('revoke all on function %s from public,anon,authenticated',f);
    execute format('grant execute on function %s to service_role',f);
  end loop;
end $$;

notify pgrst,'reload schema';
commit;
