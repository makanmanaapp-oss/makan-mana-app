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
select public.own_data_source_load_v1('00000000-0000-4000-8000-000000000001','2026-12-16.0',(select jsonb_agg(jsonb_build_object(
  'id','00000000-0000-4000-8000-'||lpad(n::text,12,'0'),'name','Kedai '||n,'area','Ujian','state','Selangor','lat',3.2+n*0.003,'lng',101.45,
  'category','Kafe','confidence',0.9,'dataset','meta','license','CDLA-Permissive-2.0')) from generate_series(1,3) n));
select public.own_data_source_show_v1('00000000-0000-4000-8000-000000000001','Ujian',true);

create function pg_temp.t(u text,action text,item jsonb default '{}',email text default '') returns jsonb language sql as $$ select public.own_data_threads_v1(u,email,action,item) $$;
create function pg_temp.say(u text,words text,more jsonb default '{}') returns text language sql as $$
  select pg_temp.t(u,'write',jsonb_build_object('text',words)||more)->'posts'->0->>'id' $$;
create function pg_temp.feed(u text,kind text default 'public',more jsonb default '{}') returns text language sql as $$
  select coalesce(string_agg(p->>'text',',' order by n),'') from jsonb_array_elements(pg_temp.t(u,'feed',jsonb_build_object('kind',kind)||more)->'posts') with ordinality x(p,n) $$;
create function pg_temp.post(u text,id text) returns jsonb language sql as $$ select pg_temp.t(u,'post',jsonb_build_object('ids',jsonb_build_array(id)))->'posts'->0 $$;
create function pg_temp.about(words text) returns text language sql as $$ select id from own_data_private.social_posts p where p.words=$1 $$;
create function pg_temp.back(id text,how interval) returns void language sql as $$ update own_data_private.social_posts p set created_at=clock_timestamp()-how where p.id=$1 $$;

-- Starting, and posting.
select pg_temp.ok(pg_temp.t('a','start','{"name":"  Aina   Ismail "}')->'people'->0 @> '{"uid":"a","displayName":"Aina Ismail","followersCount":0}','a new person brings their name');
select pg_temp.ok(pg_temp.t('a','start','{"name":"Lain"}')->'people'->0->>'displayName'='Aina Ismail','which is only used once');
select pg_temp.ok(pg_temp.t('b','start')->'people'->0->>'displayName'='Foodie' and pg_temp.t('b','start')->'bring'='true','a name is not needed');
select pg_temp.t('c','start','{"name":"Cik"}');
select pg_temp.back(pg_temp.say('a',' satu '),'3 hours'),pg_temp.back(pg_temp.say('b','dua'),'2 hours'),pg_temp.back(pg_temp.say('a','rahsia','{"visibility":"private"}'),'1 hour');
select pg_temp.ok(pg_temp.feed('c')='dua,satu' and pg_temp.feed('a')='dua,satu','the newest public post comes first, private ones never');
select pg_temp.ok(pg_temp.feed('a','person','{"id":"a"}')='rahsia,satu' and pg_temp.feed('b','person','{"id":"a"}')='satu','only the author reads a private post');
select pg_temp.fails(format('select pg_temp.t(''b'',''like'',''{"id":"%s"}'')',pg_temp.about('rahsia')),'mine_unavailable');
select pg_temp.ok(pg_temp.t('b','post',jsonb_build_object('ids',jsonb_build_array(pg_temp.about('rahsia'))))->'posts'='[]','nor by its ID');
select pg_temp.ok(pg_temp.post('b',pg_temp.about('satu')) @> '{"authorUid":"a","displayName":"Aina Ismail","text":"satu","postType":"food_post","likeCount":0,"commentEnabled":true,"likedBy":[],"emoji":"😋"}','a post carries its author');
select pg_temp.ok(pg_temp.feed('c','public',jsonb_build_object('limit',1))='dua' and pg_temp.t('c','feed','{"kind":"public","limit":1}')->'full'='true','a page at a time');
select pg_temp.ok(pg_temp.feed('c','public',jsonb_build_object('before',(pg_temp.post('c',pg_temp.about('satu'))->>'createdAt')))='satu','and the next page starts where it ended');
select pg_temp.fails($q$select pg_temp.say('a','  ')$q$,'mine_invalid');
select pg_temp.fails($q$select pg_temp.say('a',repeat('x',1501))$q$,'mine_invalid');
select pg_temp.fails($q$select pg_temp.say('a','x','{"visibility":"semua"}')$q$,'mine_invalid');
select pg_temp.fails($q$select pg_temp.say('jahat','x')$q$,'mine_blocked');
select pg_temp.fails($q$select pg_temp.t('a','entah')$q$,'mine_invalid');
select pg_temp.fails($q$select pg_temp.t('a','feed','{"kind":"public","before":"semalam"}')$q$,'mine_invalid');
select pg_temp.fails($q$select pg_temp.t('a','feed','{"kind":"public","limit":"banyak"}')$q$,'mine_invalid');
select pg_temp.ok(pg_temp.post('a',pg_temp.say('a','x','{"postType":"restaurant_post"}'))->>'postType'='food_post','nobody posts as a restaurant');
select pg_temp.t('a','remove',jsonb_build_object('id',pg_temp.about('x')));

select pg_temp.ok(pg_temp.t('b','feed','{"kind":"person","id":"c"}') @> '{"posts":[],"person":{"uid":"c","displayName":"Cik","postsCount":0}}','somebody without posts is still somebody');
select pg_temp.ok(pg_temp.post('a',pg_temp.say('a','','{"postType":"suggestion_result","payload":{"kind":"place","title":"Kedai 1"},"place":{"id":"src-1","name":"Kedai 1"},"visibility":"private"}')) @> '{"payload":{"title":"Kedai 1"},"placeId":"src-1","placeName":"Kedai 1","text":""}','a shared card needs no words');
select pg_temp.t('a','remove',jsonb_build_object('id',(select id from own_data_private.social_posts where kind='suggestion_result')));

-- Likes, saves, comments.
select pg_temp.ok(pg_temp.t('b','like',jsonb_build_object('id',pg_temp.about('satu'),'on',true))->'posts'->0 @> '{"likeCount":1,"likedBy":["b"]}','liked');
select pg_temp.ok(pg_temp.t('b','like',jsonb_build_object('id',pg_temp.about('satu'),'on',true))->'posts'->0->>'likeCount'='1','twice is once');
select pg_temp.ok(pg_temp.post('c',pg_temp.about('satu')) @> '{"likeCount":1,"likedBy":[]}','others see the number, not who');
select pg_temp.ok(pg_temp.feed('c','top')='satu','the liked post is at the top');
select pg_temp.ok(pg_temp.t('b','like',jsonb_build_object('id',pg_temp.about('satu'),'on',false))->'posts'->0 @> '{"likeCount":0,"likedBy":[]}' and pg_temp.feed('c','top')='','and taken back');
select pg_temp.t('b','like',jsonb_build_object('id',pg_temp.about('satu')));
select pg_temp.t('c','save',jsonb_build_object('id',pg_temp.about('satu')));
select pg_temp.ok(pg_temp.feed('c','saved')='satu' and pg_temp.t('c','start')->'saved'=jsonb_build_array(pg_temp.about('satu')) and pg_temp.feed('b','saved')='','saved for one person');
select pg_temp.ok(pg_temp.t('b','comment',jsonb_build_object('id',pg_temp.about('satu'),'text',' Sedap ')) @> '{"comment":{"text":"Sedap","authorUid":"b","displayName":"Foodie"},"posts":[{"commentCount":1}]}','commented');
select pg_temp.ok(pg_temp.t('a','comment',jsonb_build_object('id',pg_temp.about('satu'),'text','Terima kasih','parent',(select id from own_data_private.social_comments)))->'comment'->>'parentCommentId'
  =(select id from own_data_private.social_comments where words='Sedap'),'answered');
select pg_temp.ok((select string_agg(c->>'text',',' order by n) from jsonb_array_elements(pg_temp.t('c','comments',jsonb_build_object('id',pg_temp.about('satu')))->'comments') with ordinality x(c,n))='Sedap,Terima kasih','in order');
select pg_temp.ok((pg_temp.t('c','comments',jsonb_build_object('id',pg_temp.about('satu')))->'posts'->0->>'commentCount')::integer=2,'with the post, whose count agrees');
select pg_temp.ok(jsonb_array_length(pg_temp.t('c','comments',jsonb_build_object('id',pg_temp.about('satu'),'after',(select created_at from own_data_private.social_comments where words='Sedap')))->'comments')=1,'the later ones');
select pg_temp.fails(format('select pg_temp.t(''b'',''comments'',''{"id":"%s"}'')',pg_temp.about('rahsia')),'mine_unavailable');
select pg_temp.fails(format('select pg_temp.t(''b'',''comment'',''{"id":"%s","text":"x","parent":"lain"}'')',pg_temp.about('satu')),'mine_unavailable');
select pg_temp.fails(format('select pg_temp.t(''c'',''edit_comment'',''{"id":"%s","text":"x"}'')',(select id from own_data_private.social_comments where words='Sedap')),'mine_unavailable');
select pg_temp.ok(pg_temp.t('b','edit_comment',jsonb_build_object('id',(select id from own_data_private.social_comments where words='Sedap'),'text','Sedap sangat'))->'comment'->>'text'='Sedap sangat','changed my comment');
select pg_temp.ok(jsonb_array_length(pg_temp.t('c','replies','{"id":"b"}')->'comments')=1 and pg_temp.t('c','replies','{"id":"b"}')->'posts'->0->>'text'='satu','someone''s comments, with the posts');
select pg_temp.t('a','edit',jsonb_build_object('id',pg_temp.about('satu'),'comments',false));
select pg_temp.fails(format('select pg_temp.t(''b'',''comment'',''{"id":"%s","text":"lagi"}'')',pg_temp.about('satu')),'mine_invalid');
select pg_temp.ok(pg_temp.post('a',pg_temp.about('satu')) @> '{"commentEnabled":false,"editedAt":null,"text":"satu"}','comments closed without touching the words');
select pg_temp.fails(format('select pg_temp.t(''b'',''edit'',''{"id":"%s","text":"rampas"}'')',pg_temp.about('satu')),'mine_unavailable');
select pg_temp.fails(format('select pg_temp.t(''b'',''remove'',''{"id":"%s"}'')',pg_temp.about('satu')),'mine_unavailable');
select pg_temp.fails(format('select pg_temp.t(''a'',''edit'',''{"id":"%s","text":" "}'')',pg_temp.about('satu')),'mine_invalid');

-- Notices come from the records.
select pg_temp.t('b','follow','{"id":"a"}');
select pg_temp.ok((select string_agg(n->>'kind',',' order by n->>'kind') from jsonb_array_elements(pg_temp.t('a','notices')->'notices') n)='comment,follow,like','the author hears of a like, a comment and a follower');
select pg_temp.ok((select string_agg(n->>'kind',',') from jsonb_array_elements(pg_temp.t('b','notices')->'notices') n)='reply','and the other of the answer');
select pg_temp.ok((select bool_or((n->>'seen')::boolean) from jsonb_array_elements(pg_temp.t('a','notices')->'notices') n)=false,'not seen yet');
select pg_temp.t('a','seen',jsonb_build_object('id','follow:b')),pg_temp.t('a','seen',jsonb_build_object('id','follow:b'));
select pg_temp.ok((select string_agg(n->>'kind',',') from jsonb_array_elements(pg_temp.t('a','notices')->'notices') n where (n->>'seen')::boolean)='follow','one of them');
select pg_temp.t('a','seen');
select pg_temp.ok((select bool_and((n->>'seen')::boolean) from jsonb_array_elements(pg_temp.t('a','notices')->'notices') n),'seen');

-- Following, muting, blocking.
select pg_temp.ok(pg_temp.t('b','start')->'following'='["a"]' and pg_temp.feed('b','following')='satu' and pg_temp.feed('c','following')='','the feed of those one follows');
select pg_temp.ok(pg_temp.t('c','follows','{"id":"a","way":"followers"}')->'ids'='["b"]' and pg_temp.t('c','follows','{"id":"b","way":"following"}')->'ids'='["a"]','followers and following');
select pg_temp.ok((select x->>'followersCount' from jsonb_array_elements(pg_temp.t('c','people','{"ids":["a"]}')->'people') x)='1','counted');
select pg_temp.fails($q$select pg_temp.t('a','follow','{"id":"a"}')$q$,'mine_unavailable');
select pg_temp.fails($q$select pg_temp.t('a','follow','{"id":"tiada"}')$q$,'mine_unavailable');
select pg_temp.ok(pg_temp.t('b','mute','{"id":"a"}')->'muted'='["a"]' and pg_temp.feed('b','following')='satu' and pg_temp.t('b','mute','{"id":"a","on":false}')->'muted'='[]','muting is left to the app');
select pg_temp.ok(pg_temp.t('a','block','{"id":"b"}')->'blocked'='["b"]','blocked');
select pg_temp.ok(pg_temp.feed('b')='dua' and pg_temp.feed('a')='satu' and pg_temp.feed('c')='dua,satu' and pg_temp.feed('b','person','{"id":"a"}')='','neither sees the other');
select pg_temp.ok(pg_temp.t('b','start')->'following'='[]' and pg_temp.t('b','start')->'blocked'='[]','the follow is gone, and nobody tells them');
select pg_temp.fails($q$select pg_temp.t('b','follow','{"id":"a"}')$q$,'mine_unavailable');
select pg_temp.fails(format('select pg_temp.t(''b'',''like'',''{"id":"%s"}'')',pg_temp.about('satu')),'mine_unavailable');
select pg_temp.ok(jsonb_array_length(pg_temp.t('a','notices')->'notices')=0 and pg_temp.t('b','find','{"term":"aina"}')->'ids'='[]','no notices, not found');
select pg_temp.ok(jsonb_array_length(pg_temp.t('a','comments',jsonb_build_object('id',pg_temp.about('satu')))->'comments')=1,'their comments hidden');
select pg_temp.t('a','block','{"id":"b","on":false}');

-- Passing on.
select pg_temp.ok(pg_temp.t('b','repost',jsonb_build_object('id',pg_temp.about('satu')))->'posts'->0 @> jsonb_build_object('postType','repost','repostOfPostId',pg_temp.about('satu')),'reposted');
select pg_temp.t('b','repost',jsonb_build_object('id',pg_temp.about('satu')));
select pg_temp.ok(pg_temp.post('c',pg_temp.about('satu')) @> '{"repostCount":1,"quoteCount":0}','once');
select pg_temp.ok(pg_temp.t('c','repost',jsonb_build_object('id',(select id from own_data_private.social_posts where kind='repost')))->'posts'->0->>'repostOfPostId'=pg_temp.about('satu'),'a repost of a repost points to the post');
select pg_temp.ok(pg_temp.t('c','repost',jsonb_build_object('id',pg_temp.about('satu'),'quote',true,'text','Setuju'))->'posts'->0 @> jsonb_build_object('postType','quote_repost','text','Setuju','quotedPostId',pg_temp.about('satu')),'quoted');
select pg_temp.fails(format('select pg_temp.t(''c'',''repost'',''{"id":"%s","quote":true}'')',pg_temp.about('satu')),'mine_invalid');
select pg_temp.fails(format('select pg_temp.t(''c'',''repost'',''{"id":"%s"}'')',pg_temp.about('rahsia')),'mine_unavailable');
select pg_temp.fails(format('select pg_temp.t(''a'',''repost'',''{"id":"%s"}'')',pg_temp.about('rahsia')),'mine_unavailable');
select pg_temp.ok(pg_temp.t('b','feed','{"kind":"person","id":"c"}')->'also'->0->>'text'='satu','the post behind it comes along');
select pg_temp.ok((select count(*) from jsonb_array_elements(pg_temp.t('a','notices')->'notices') n where n->>'kind' in ('repost','quote'))=3,'the author hears of it');

-- Polls.
select pg_temp.ok(pg_temp.t('a','write','{"postType":"poll","poll":{"question":" Makan apa? ","options":["Nasi"," Mi ","nasi","","Roti"],"extra":1}}')->'posts'->0->'poll'
  @> '{"question":"Makan apa?","status":"open","totalVotes":0,"options":[{"key":"o0","label":"Nasi","votes":0},{"key":"o1","label":"Mi"},{"key":"o2","label":"Roti"}]}','a poll without doubles');
select pg_temp.fails($q$select pg_temp.t('a','write','{"postType":"poll","poll":{"question":"Apa?","options":["Satu"," satu "]}}')$q$,'mine_invalid');
select pg_temp.fails($q$select pg_temp.t('a','write','{"postType":"poll"}')$q$,'mine_invalid');
create function pg_temp.poll() returns text language sql as $$ select id from own_data_private.social_posts where kind='poll' $$;
select pg_temp.t('b','vote',jsonb_build_object('id',pg_temp.poll(),'option','o0')),pg_temp.t('c','vote',jsonb_build_object('id',pg_temp.poll(),'option','o1'));
select pg_temp.ok(pg_temp.t('b','vote',jsonb_build_object('id',pg_temp.poll(),'option','o1'))->'posts'->0 @> '{"myVote":"o1","poll":{"totalVotes":2,"options":[{"votes":0},{"votes":2},{"votes":0}]}}','a vote moves');
select pg_temp.ok(pg_temp.post('a',pg_temp.poll())->'myVote'='null','and is one''s own');
select pg_temp.fails(format('select pg_temp.t(''b'',''vote'',''{"id":"%s","option":"o9"}'')',pg_temp.poll()),'mine_invalid');
select pg_temp.fails(format('select pg_temp.t(''b'',''close'',''{"id":"%s"}'')',pg_temp.poll()),'mine_unavailable');
select pg_temp.t('a','close',jsonb_build_object('id',pg_temp.poll()));
select pg_temp.fails(format('select pg_temp.t(''b'',''vote'',''{"id":"%s","option":"o0"}'')',pg_temp.poll()),'mine_invalid');

-- Checking in: the map names the shop.
select pg_temp.ok(pg_temp.t('a','write','{"postType":"checkin","text":"Di sini","place":{"id":"src-00000000-0000-4000-8000-000000000001","name":"Nama palsu"},"userRating":4,"totalSpend":12.345,"moodTags":["Pedas"," ",5],"menuName":"Mi"}')->'posts'->0
  @> '{"placeName":"Kedai 1","placeVerified":true,"placeId":"src-00000000-0000-4000-8000-000000000001","userRating":4,"totalSpend":12.35,"moodTags":["Pedas","5"],"menuName":"Mi","type":"checkin","isManualPlace":false}','a shop of ours');
select pg_temp.ok(pg_temp.t('a','write','{"postType":"checkin","place":{"id":"tiada","name":" Gerai Mak "},"userRating":9,"totalSpend":-1}')->'posts'->0
  @> '{"placeName":"Gerai Mak","placeVerified":false,"isManualPlace":true}' and pg_temp.post('a',(select id from own_data_private.social_posts where details->>'placeName'='Gerai Mak'))->'userRating' is null,'a place we do not have is not verified');
select pg_temp.fails($q$select pg_temp.t('a','write','{"postType":"checkin"}')$q$,'mine_invalid');
select pg_temp.fails($q$select pg_temp.t('a','write',jsonb_build_object('postType','meal_review','payload',jsonb_build_object('x',repeat('x',12000))))$q$,'mine_invalid');

-- Photos belong to who sent them, once.
create function pg_temp.photo(u text) returns text language sql as $$ select pg_temp.t(u,'photo','{"type":"image/jpeg"}')->>'path' $$;
create temp table foto as select pg_temp.photo('a') as satu,pg_temp.photo('a') as dua,pg_temp.photo('b') as orang,pg_temp.photo('a') as muka;
select pg_temp.ok((select satu ~ '^[0-9a-f]{16}/[0-9a-f-]{36}\.jpg$' and satu<>dua and left(satu,16)=left(dua,16) and left(satu,16)<>left(orang,16) from foto),'each photo has its own place');
select pg_temp.fails($q$select pg_temp.t('a','photo','{"type":"image/gif"}')$q$,'mine_invalid');
select pg_temp.fails(format('select pg_temp.say(''a'',''x'',''{"photos":["%s"]}'')',(select orang from foto)),'mine_invalid');
select pg_temp.fails($q$select pg_temp.say('a','x','{"photos":["https://lain.test/x.jpg"]}')$q$,'mine_invalid');
select pg_temp.ok(pg_temp.post('b',pg_temp.say('a','',(select jsonb_build_object('photos',jsonb_build_array(satu,dua)) from foto))) @> (select jsonb_build_object('imageUrls',jsonb_build_array(satu,dua),'imageUrl',satu,'mediaCount',2) from foto),'a post of two photos');
select pg_temp.fails(format('select pg_temp.say(''a'',''x'',''{"photos":["%s"]}'')',(select satu from foto)),'mine_invalid');
select pg_temp.ok(pg_temp.t('a','remove',jsonb_build_object('id',(select id from own_data_private.social_posts where cardinality(photos)=2)))->'_remove'=(select jsonb_build_array(satu,dua) from foto),'removing the post removes them');
update own_data_private.social_photos set at=clock_timestamp()-interval '25 hours' where path=(select muka from foto);
select pg_temp.ok(pg_temp.t('a','photo','{"type":"image/webp"}')->'_remove'=(select jsonb_build_array(muka) from foto),'one that was never used goes the next day');

-- The profile.
select pg_temp.ok(pg_temp.t('a','profile','{"name":" Aina  I ","username":"Aina.I","bio":"Suka pedas","dietPreference":"Vegetarian","budgetRange":"RM10"}')->'people'->0 @> '{"displayName":"Aina I","username":"aina.i","bio":"Suka pedas","dietPreference":"Vegetarian"}','changed');
select pg_temp.ok(pg_temp.t('b','people','{"ids":["a"]}')->'people'->0 @> '{"bio":"Suka pedas","dietPreference":"","budgetRange":"","showDiet":false}','others do not read what is not shown');
select pg_temp.t('a','profile','{"showDiet":true}');
select pg_temp.ok(pg_temp.t('b','people','{"ids":["a"]}')->'people'->0 @> '{"dietPreference":"Vegetarian","budgetRange":"","username":"aina.i"}','until it is');
select pg_temp.fails($q$select pg_temp.t('b','profile','{"username":"AINA.I"}')$q$,'mine_taken');
select pg_temp.fails($q$select pg_temp.t('b','profile','{"username":"ya"}')$q$,'mine_invalid');
select pg_temp.fails($q$select pg_temp.t('b','profile','{"name":"  "}')$q$,'mine_invalid');
select pg_temp.fails(format('select pg_temp.t(''b'',''profile'',''{"photo":"%s"}'')',pg_temp.photo('a')),'mine_invalid');
select pg_temp.fails($q$select pg_temp.t('b','profile','{"photo":"https://lain.test/x.jpg"}')$q$,'mine_invalid');
select pg_temp.ok(pg_temp.t('b','profile',jsonb_build_object('photo',(select orang from foto)))->'people'->0->>'photoUrl'=(select orang from foto),'a photo of one''s own');
select pg_temp.ok(pg_temp.t('b','profile','{"photo":null}') @> (select jsonb_build_object('_remove',jsonb_build_array(orang)) from foto) and pg_temp.t('b','people','{"ids":["b"]}')->'people'->0->'photoUrl'='null','and gone again');
select pg_temp.ok(pg_temp.t('b','find','{"term":"Ain"}')->'ids'='["a"]' and pg_temp.t('b','find','{"term":"%%"}')->'ids'='[]' and pg_temp.t('b','named','{"username":"Aina.I"}')->>'uid'='a','found by name and username');

-- Three reports take it away until an admin has looked.
insert into own_data_private.social_people(uid,name) select 'r'||n,'R'||n from generate_series(1,3) n;
select pg_temp.t('r'||n,'report',jsonb_build_object('kind','post','id',pg_temp.about('dua'),'reason','Spam')) from generate_series(1,2) n;
select pg_temp.t('r1','report',jsonb_build_object('kind','post','id',pg_temp.about('dua')));
select pg_temp.ok(pg_temp.feed('c') like '%dua%','twice by one person counts once');
select pg_temp.t('r3','report',jsonb_build_object('kind','post','id',pg_temp.about('dua'),'reason','Kasar'));
select pg_temp.ok(pg_temp.feed('c') not like '%dua%' and pg_temp.feed('b','person','{"id":"b"}') like '%dua%','hidden from others');
select pg_temp.fails(format('select pg_temp.t(''b'',''report'',''{"kind":"post","id":"%s"}'')',pg_temp.about('dua')),'mine_invalid');
select pg_temp.fails($q$select pg_temp.t('b','waiting')$q$,'mine_not_admin');
select pg_temp.ok(pg_temp.t('x','waiting','{}','admin@example.test')->'waiting'->0 @> '{"kind":"post","text":"dua","reports":3,"reasons":["Kasar","Spam"],"author":"Foodie"}','an admin reads why');
select pg_temp.ok(pg_temp.t('x','decide',jsonb_build_object('kind','post','id',pg_temp.about('dua'),'show',true),'admin@example.test')->'waiting'='[]' and pg_temp.feed('c') like '%dua%','and brings it back');
insert into own_data_private.social_people(uid) values('r4'),('r5');
select pg_temp.t('r4','report',jsonb_build_object('kind','post','id',pg_temp.about('dua')));
select pg_temp.ok(pg_temp.feed('c') like '%dua%','where it stays');
select pg_temp.t('b','edit',jsonb_build_object('id',pg_temp.about('dua'),'text','dua baru')),pg_temp.t('r5','report',jsonb_build_object('kind','post','id',pg_temp.about('dua baru')));
select pg_temp.ok(pg_temp.feed('c') like '%dua baru%','the count starts again after a decision');
select pg_temp.t('r1','report',jsonb_build_object('kind','post','id',pg_temp.about('dua baru')));
select pg_temp.ok(pg_temp.feed('c') not like '%dua baru%','and hides it again once the words have changed');
select pg_temp.t('x','decide',jsonb_build_object('kind','post','id',pg_temp.about('dua baru'),'show',false),'admin@example.test');
select pg_temp.ok(pg_temp.feed('c') not like '%dua baru%' and pg_temp.post('b',pg_temp.about('dua baru'))->>'status'='hidden','hidden for good');

-- Limits.
insert into own_data_private.social_posts(author,words,kind,visibility) select 'r1','p'||n,'status','private' from generate_series(1,50) n;
select pg_temp.fails($q$select pg_temp.say('r1','lagi')$q$,'mine_limit');
insert into own_data_private.social_photos(path,uid) select 'x/'||n,'r1' from generate_series(1,60) n;
select pg_temp.fails($q$select pg_temp.photo('r1')$q$,'mine_limit');

-- Bringing older records.
create function pg_temp.bring(u text,part text,rows jsonb default '[]') returns jsonb language sql as $$ select public.own_data_threads_bring_v1(u,part,rows) $$;
select pg_temp.ok(pg_temp.bring('a','begin') @> '{"public":true,"photos":false,"mine":true}' and pg_temp.bring('b','begin') @> '{"public":false,"mine":true}','one person at a time');
select pg_temp.bring('a','people','[{"uid":"lama","displayName":"Orang Lama","username":"lama_1","bio":"Dulu","photoUrl":"https://firebasestorage.googleapis.com/v0/b/x/o/muka.jpg"},{"uid":"a","displayName":"Nama lama","username":"aina.i","favouriteFood":"Laksa"},{"uid":"lama2","username":"LAMA_1"},{"uid":""}]');
select pg_temp.ok((select name='Aina I' and favourite_food='Laksa' and bio='Suka pedas' from own_data_private.social_people where uid='a') and (select username='lama_1' and bio='Dulu' from own_data_private.social_people where uid='lama'),'what is here already stays');
select pg_temp.bring('a','posts','[{"id":"fs1","authorUid":"lama","text":"Dari dulu","visibility":"public","postType":"food_post","createdAt":"2026-08-01T01:02:03.123456Z","likedBy":["a","b"],"likeCount":9,
    "imageUrls":["https://firebasestorage.googleapis.com/v0/b/x/o/1.jpg","https://firebasestorage.googleapis.com/v0/b/x/o/2.jpg","javascript:x"],"placeName":"Kedai lama","email":"rahsia@example.test"},
  {"id":"fs2","authorUid":"lama","text":"Undi","visibility":"followers_only","postType":"poll","createdAt":"2026-08-02T00:00:00Z","poll":{"question":"?","status":"open","options":[{"key":"o0","label":"A","votes":3},{"key":"o1","label":"B","votes":1}]}},
  {"id":"fs3","authorUid":"baru","displayName":"Baru","visibility":"public","postType":"repost","repostOfPostId":"fs1","createdAt":"2026-08-03T00:00:00Z"}]');
select pg_temp.ok(pg_temp.post('a','fs1') @> '{"displayName":"Orang Lama","likeCount":2,"likedBy":["a"],"placeName":"Kedai lama","mediaCount":2,"repostCount":1}' and not pg_temp.post('a','fs1') ? 'email','an older post, without what we do not use');
select pg_temp.ok((pg_temp.post('a','fs1')->>'createdAt')::timestamptz='2026-08-01T01:02:03.123456Z','with its own date');
select pg_temp.ok(pg_temp.post('a','fs2') is null and pg_temp.post('lama','fs2')->'poll' @> '{"status":"closed","totalVotes":4}','one for followers stays private, and its poll is over');
select pg_temp.bring('a','comments','[{"id":"k1","postId":"fs1","authorUid":"b","text":"Lama","createdAt":"2026-08-01T02:00:00Z"},{"id":"k2","postId":"tiada","authorUid":"b","text":"x"},{"id":"k3","postId":"fs1","authorUid":"b","text":" "}]');
select pg_temp.bring('a','follows','[{"followerUid":"b","followingUid":"lama","createdAt":"2026-08-01T00:00:00Z"},{"followerUid":"b","followingUid":"b"}]');
select pg_temp.bring('a','posts','[{"id":"fs1","authorUid":"lama","text":"Lain","visibility":"public"}]');
select pg_temp.ok(pg_temp.post('a','fs1') @> '{"commentCount":1,"text":"Dari dulu"}' and pg_temp.t('b','start')->'following'='["lama"]','bringing twice changes nothing');
select pg_temp.bring('b','limits','[{"other":"lama","kind":"block"},{"other":"b","kind":"block"}]'),pg_temp.bring('b','saves','[{"id":"fs3"},{"id":"tiada"}]');
select pg_temp.ok(pg_temp.t('b','start') @> '{"blocked":["lama"],"following":[],"saved":["fs3"]}','only one''s own lists');
select pg_temp.bring('a','done_public'),pg_temp.bring('a','done_mine'),public.own_data_groups_bring_v1('a','done_mine');
select pg_temp.ok(pg_temp.bring('c','begin') @> '{"public":false,"photos":true,"mine":true}' and pg_temp.t('a','start')->'bring'='false' and pg_temp.t('b','start')->'bring'='true','finished');
select pg_temp.ok(pg_temp.bring('c','old_photos')->'photos'='["https://firebasestorage.googleapis.com/v0/b/x/o/1.jpg","https://firebasestorage.googleapis.com/v0/b/x/o/2.jpg","https://firebasestorage.googleapis.com/v0/b/x/o/muka.jpg"]','old photos still to move');
select pg_temp.bring('c','moved_photos','[{"from":"https://firebasestorage.googleapis.com/v0/b/x/o/1.jpg","to":"lama/1.jpg"},{"from":"https://firebasestorage.googleapis.com/v0/b/x/o/2.jpg","to":"lama/2.jpg"}]');
select pg_temp.ok(pg_temp.post('a','fs1')->'imageUrls'='["lama/1.jpg","lama/2.jpg"]' and pg_temp.bring('c','begin')->'photos'='true','moved two');
select pg_temp.bring('c','moved_photos','[{"from":"https://firebasestorage.googleapis.com/v0/b/x/o/muka.jpg","to":"lama/3.jpg"}]');
select pg_temp.ok(pg_temp.bring('c','begin')->'photos'='false' and (select count(*) from own_data_private.social_photos where uid='lama' and used)=3,'and the last');

-- One report already reaches an admin, and so does one about a person.
select pg_temp.t('g1','report','{"kind":"comment","id":"k1","reason":"Kasar"}'),pg_temp.t('a','report','{"kind":"person","id":"lama"}');
select pg_temp.ok(pg_temp.t('x','waiting','{}','admin@example.test')->'waiting' @> '[{"kind":"comment","id":"k1","post_id":"fs1","hidden":false,"reports":1,"text":"Lama"},{"kind":"person","id":"lama","uid":"lama","author":"Orang Lama","reasons":[]}]','still shown, but told');
select pg_temp.t('x','decide','{"kind":"person","id":"lama","show":true}','admin@example.test');
select pg_temp.ok(pg_temp.post('a','fs1') is not null and not pg_temp.t('x','waiting','{}','admin@example.test')->'waiting' @> '[{"kind":"person"}]','nothing wrong with this person');
select pg_temp.t('x','decide','{"kind":"comment","id":"k1","show":true}','admin@example.test'),pg_temp.t('g1','report','{"kind":"comment","id":"k1"}');
select pg_temp.ok(pg_temp.t('x','waiting','{}','admin@example.test')->'waiting' @> '[{"kind":"comment","id":"k1","reports":1}]','a new report is told again');
select pg_temp.t('x','decide','{"kind":"comment","id":"k1","show":true}','admin@example.test');
savepoint s;
select pg_temp.t('a','report','{"kind":"person","id":"lama"}'),pg_temp.t('x','decide','{"kind":"person","id":"lama","show":false}','admin@example.test');
select pg_temp.ok(pg_temp.post('a','fs1') is null,'everything of this person is hidden');
rollback to s;
select pg_temp.fails($q$select pg_temp.t('x','decide','{"kind":"person","id":"tiada","show":true}','admin@example.test')$q$,'mine_unavailable');

-- Somebody new keeps the name and picture of the Google sign-in, nothing else.
select pg_temp.t('g1','start'),pg_temp.t('g1','start','{"name":"Gita","photo":"https://lh3.googleusercontent.com/a/x=s96-c"}'),pg_temp.t('g1','start','{"name":"Lain","photo":"https://lh3.googleusercontent.com/a/y"}');
select pg_temp.ok(pg_temp.t('g1','start')->'people'->0 @> '{"displayName":"Gita","photoUrl":"https://lh3.googleusercontent.com/a/x=s96-c"}','the first one');
select pg_temp.t('g2','start','{"name":"Hana","photo":"https://jahat.example.test/a.png"}');
select pg_temp.ok(pg_temp.t('g2','start')->'people'->0 @> '{"displayName":"Hana","photoUrl":null}','no picture from elsewhere');

-- What the badges count.
select pg_temp.t('g1','like','{"id":"fs1"}'),pg_temp.t('g1','comment','{"id":"fs1","text":"Satu"}'),pg_temp.t('g1','comment','{"id":"fs1","text":"Dua"}');
select pg_temp.ok(pg_temp.t('g1','tally') @> '{"posts":[],"commented":1}','one post of somebody else');
select pg_temp.ok((select x->'likes'='3' and x->'photos'='2' and x->>'placeName'='Kedai lama' from jsonb_array_elements(pg_temp.t('lama','tally')->'posts') x where x->'photos'='2'),'likes of others and photos');

-- Deleting the account.
select pg_temp.ok(pg_temp.t('lama','forget')->'_remove' @> '["lama/1.jpg","lama/2.jpg","lama/3.jpg"]','the photos go');
select pg_temp.ok(not exists (select 1 from own_data_private.social_posts where author='lama') and not exists (select 1 from own_data_private.social_people where uid='lama'),'with everything else');
select pg_temp.t('b','forget');
select pg_temp.ok(not exists (select 1 from own_data_private.social_likes where uid='b') and not exists (select 1 from own_data_private.social_comments where author='b')
  and pg_temp.post('a',pg_temp.about('satu')) @> '{"likeCount":0,"commentCount":1,"repostCount":1}','and the counts are right');
reset role;
select pg_temp.ok(not has_function_privilege('anon','public.own_data_threads_v1(text,text,text,jsonb)','execute') and not has_function_privilege('authenticated','public.own_data_threads_bring_v1(text,text,jsonb)','execute')
  and not has_table_privilege('anon','own_data_private.social_posts','select') and not has_function_privilege('anon','own_data_private.social_forget(text)','execute'),'only the Edge Function gets in');
select pg_temp.ok((select public and file_size_limit=3145728 from storage.buckets where id='threads'),'the photo store is there');
rollback;
