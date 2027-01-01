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
-- A count as it is now, not as it was when the statement began.
create function pg_temp.n(rest text) returns bigint language plpgsql as $$ declare x bigint; begin execute 'select count(*) from own_data_private.'||rest into x; return x; end $$;
create function pg_temp.g(u text,action text,item jsonb default '{}') returns jsonb language sql as $$ select public.own_data_groups_v1(u,action,item) $$;
create function pg_temp.t(u text,action text,item jsonb default '{}',email text default '') returns jsonb language sql as $$ select public.own_data_threads_v1(u,email,action,item) $$;
create function pg_temp.named(words text) returns text language sql as $$ select id from own_data_private.groups where name=words $$;
create function pg_temp.about(words text) returns text language sql as $$ select id from own_data_private.social_posts where social_posts.words=$1 $$;
create function pg_temp.wall(u text,grp text) returns text language sql as $$
  select coalesce(string_agg(p->>'text',',' order by p->>'text'),'') from jsonb_array_elements(pg_temp.t(u,'feed',jsonb_build_object('kind','wall','id',pg_temp.named(grp)))->'posts') p $$;
create function pg_temp.notices(u text) returns text language sql as $$
  select coalesce(string_agg((n->>'kind')||':'||(n->>'actor'),',' order by n->>'kind',n->>'actor'),'') from jsonb_array_elements(pg_temp.t(u,'notices')->'notices') n $$;
create function pg_temp.mine(u text) returns text language sql as $$
  select coalesce(string_agg((x->>'name')||'/'||(x->>'role'),',' order by x->>'name'),'') from jsonb_array_elements(pg_temp.g(u,'mine')->'groups') x $$;
select pg_temp.t(x,'profile',jsonb_build_object('name',initcap(x),'username',x||'_1')) from unnest(array['ali','siti','ravi','mei','luar']) x;

-- Starting a group.
select pg_temp.ok(pg_temp.g('ali','create','{"name":"  Geng   Makan ","privacy":"public","description":"Jumaat"}') @>
  '{"group":{"name":"Geng Makan","emoji":"🍜","privacy":"public","description":"Jumaat","memberCount":1,"ownerUid":"ali","role":"owner"},"members":[{"uid":"ali","role":"owner","displayName":"Ali"}],"polls":[],"status":[],"invites":[]}','made, with its maker as owner');
select pg_temp.g('ali','create','{"name":"Rahsia","privacy":"private","emoji":"🔒"}');
select pg_temp.fails($q$select pg_temp.g('ali','create','{"name":"x"}')$q$,'mine_invalid');
select pg_temp.fails($q$select pg_temp.g('ali','create','{"name":"Betul","privacy":"semua"}')$q$,'mine_invalid');
select pg_temp.fails($q$select pg_temp.g('jahat','create','{"name":"Betul"}')$q$,'mine_blocked');
select pg_temp.ok(pg_temp.mine('ali')='Geng Makan/owner,Rahsia/owner' and pg_temp.mine('siti')='','my groups are mine');

-- Who may look.
select pg_temp.ok(pg_temp.g('siti','open',jsonb_build_object('id',pg_temp.named('Geng Makan'))) ? 'group' and not pg_temp.g('siti','open',jsonb_build_object('id',pg_temp.named('Geng Makan'))) ? 'members','a public group tells others only about itself');
select pg_temp.fails(format('select pg_temp.g(''siti'',''open'',''{"id":"%s"}'')',pg_temp.named('Rahsia')),'mine_unavailable');
select pg_temp.ok(jsonb_array_length(pg_temp.g('siti','find')->'groups')=1 and pg_temp.g('siti','find','{"term":"makan"}')->'groups'->0->>'name'='Geng Makan' and pg_temp.g('ali','find','{"term":"rahsia"}')->'groups'='[]','a private group is not found');
select pg_temp.ok(pg_temp.g('siti','find','{"term":"%"}')->'groups'='[]','a sign is only a sign');
select pg_temp.fails(format('select pg_temp.t(''siti'',''feed'',''{"kind":"wall","id":"%s"}'')',pg_temp.named('Geng Makan')),'mine_unavailable');

-- Joining, and being asked to.
select pg_temp.ok(pg_temp.g('siti','join',jsonb_build_object('id',pg_temp.named('Geng Makan'))) @> '{"group":{"memberCount":2,"role":"member"}}','joined');
select pg_temp.ok(pg_temp.g('siti','join',jsonb_build_object('id',pg_temp.named('Geng Makan'))) @> '{"group":{"memberCount":2}}','twice is once');
select pg_temp.fails(format('select pg_temp.g(''siti'',''join'',''{"id":"%s"}'')',pg_temp.named('Rahsia')),'mine_unavailable');
select pg_temp.fails(format('select pg_temp.g(''siti'',''invite'',''{"id":"%s","uid":"ravi"}'')',pg_temp.named('Geng Makan')),'mine_blocked');
select pg_temp.ok(pg_temp.g('ali','invite',jsonb_build_object('id',pg_temp.named('Rahsia'),'uid','ravi'))='{"state":"invited"}' and pg_temp.g('ali','invite',jsonb_build_object('id',pg_temp.named('Rahsia'),'uid','ravi'))='{"state":"invited"}'
  and pg_temp.n('group_invites')=1,'one invitation at a time');
select pg_temp.ok(pg_temp.g('ravi','mine')->'invites'->0 @> '{"groupName":"Rahsia","groupEmoji":"🔒","inviterUid":"ali","inviterName":"Ali"}' and pg_temp.notices('ravi')='group_invite:ali','the invited one hears of it');
select pg_temp.fails(format('select pg_temp.g(''mei'',''answer'',''{"id":"%s","accept":true}'')',(select id from own_data_private.group_invites)),'mine_unavailable');
select pg_temp.ok(pg_temp.g('ravi','answer',jsonb_build_object('id',(select id from own_data_private.group_invites),'accept',true)) @> '{"group":{"name":"Rahsia","role":"member"},"invites":[]}' and pg_temp.notices('ali')='group_accepted:ravi' and pg_temp.notices('ravi')='','and the inviter hears of a yes');
select pg_temp.g('ali','invite',jsonb_build_object('id',pg_temp.named('Rahsia'),'uid','mei'));
select pg_temp.ok(pg_temp.g('mei','answer',jsonb_build_object('id',(select id from own_data_private.group_invites),'accept',false))->'groups'='[]' and pg_temp.n('group_invites')=0,'a no is a no');
select pg_temp.g('ali','invite',jsonb_build_object('id',pg_temp.named('Rahsia'),'uid','mei'));
select pg_temp.ok(pg_temp.g('ali','uninvite',jsonb_build_object('id',(select id from own_data_private.group_invites))) ? 'uninvited' and pg_temp.g('mei','mine')->'invites'='[]','taken back');

-- Whom to invite.
select pg_temp.t('ali','follow','{"id":"siti"}'),pg_temp.t('ali','follow','{"id":"mei"}');
select pg_temp.ok((select string_agg((x->>'uid')||'/'||(x->>'state'),',' order by x->>'uid') from jsonb_array_elements(pg_temp.g('ali','people',jsonb_build_object('id',pg_temp.named('Geng Makan')))->'people') x)='mei/invite,siti/member','first the people I follow');
select pg_temp.ok(pg_temp.g('ali','people',jsonb_build_object('id',pg_temp.named('Geng Makan'),'term','RAV'))->'people'->0 @> '{"uid":"ravi","state":"invite","isFollowing":false,"username":"ravi_1"}','then anybody by name');
select pg_temp.fails(format('select pg_temp.g(''luar'',''people'',''{"id":"%s"}'')',pg_temp.named('Geng Makan')),'mine_unavailable');

-- Links.
create temp table pautan as select pg_temp.g('ali','link',jsonb_build_object('id',pg_temp.named('Rahsia'),'max',1)) as x;
select pg_temp.ok((select length(x->>'token')=64 and x->>'linkId'<>x->>'token' from pautan) and not exists (select 1 from own_data_private.group_links l,pautan where l.id=x->>'token'),'the link itself is not kept');
select pg_temp.ok(pg_temp.g('ali','links',jsonb_build_object('id',pg_temp.named('Rahsia')))->'links'->0 @> '{"usageCount":0,"maxUses":1,"status":"active"}','listed without it');
select pg_temp.fails(format('select pg_temp.g(''ravi'',''links'',''{"id":"%s"}'')',pg_temp.named('Rahsia')),'mine_unavailable');
select pg_temp.ok(pg_temp.g('mei','peek',(select x from pautan)) @> '{"name":"Rahsia","privacy":"private","memberCount":2,"alreadyMember":false}','whoever holds it sees where it leads');
select pg_temp.ok(pg_temp.g('ravi','enter',(select x from pautan)) @> '{"group":{"memberCount":2}}' and pg_temp.g('mei','enter',(select x from pautan)) @> '{"group":{"memberCount":3,"role":"member"}}','and comes in; a member uses nothing up');
select pg_temp.fails(format('select pg_temp.g(''luar'',''enter'',''{"token":"%s"}'')',(select x->>'token' from pautan)),'mine_unavailable');
select pg_temp.fails(format('select pg_temp.g(''luar'',''peek'',''{"token":"%s"}'')',(select x->>'token' from pautan)),'mine_unavailable');
select pg_temp.fails($q$select pg_temp.g('luar','enter','{"token":"entah"}')$q$,'mine_unavailable');
update pautan set x=pg_temp.g('ali','link',jsonb_build_object('id',pg_temp.named('Rahsia')));
update own_data_private.group_links set expires_at=clock_timestamp()-interval '1 minute' where max_uses is null;
select pg_temp.ok(pg_temp.g('luar','peek',(select x from pautan))='{"expired":true}' and pg_temp.g('luar','enter',(select x from pautan))='{"expired":true}' and pg_temp.mine('luar')='','too late');
select pg_temp.fails(format('select pg_temp.g(''ravi'',''unlink'',''{"id":"%s"}'')',(select x->>'linkId' from pautan)),'mine_unavailable');
select pg_temp.ok(pg_temp.g('ali','unlink',jsonb_build_object('id',(select x->>'linkId' from pautan))) ? 'unlinked','gone');
select pg_temp.fails(format('select pg_temp.g(''luar'',''peek'',''{"token":"%s"}'')',(select x->>'token' from pautan)),'mine_unavailable');

-- Looking after it.
select pg_temp.ok(pg_temp.g('ali','role',jsonb_build_object('id',pg_temp.named('Rahsia'),'uid','ravi','role','admin'))->'members' @> '[{"uid":"ravi","role":"admin"}]','an admin');
select pg_temp.fails(format('select pg_temp.g(''ravi'',''role'',''{"id":"%s","uid":"mei","role":"admin"}'')',pg_temp.named('Rahsia')),'mine_blocked');
select pg_temp.fails(format('select pg_temp.g(''ravi'',''kick'',''{"id":"%s","uid":"ali"}'')',pg_temp.named('Rahsia')),'mine_invalid');
select pg_temp.fails(format('select pg_temp.g(''ali'',''role'',''{"id":"%s","uid":"mei","role":"raja"}'')',pg_temp.named('Rahsia')),'mine_invalid');
select pg_temp.ok(pg_temp.g('ravi','edit',jsonb_build_object('id',pg_temp.named('Rahsia'),'announcement',' Jam 8 ','placeId','src-1','placeName','Kedai 1')) @> '{"group":{"pinnedAnnouncement":"Jam 8","pinnedPlaceName":"Kedai 1","name":"Rahsia","emoji":"🔒"}}','an admin pins something');
select pg_temp.ok(pg_temp.g('ravi','edit',jsonb_build_object('id',pg_temp.named('Rahsia'),'announcement','')) @> '{"group":{"pinnedAnnouncement":null,"pinnedPlaceName":"Kedai 1"}}','and takes it off');
select pg_temp.fails(format('select pg_temp.g(''mei'',''edit'',''{"id":"%s","name":"Lain"}'')',pg_temp.named('Rahsia')),'mine_blocked');
select pg_temp.fails(format('select pg_temp.g(''luar'',''edit'',''{"id":"%s","name":"Lain"}'')',pg_temp.named('Geng Makan')),'mine_unavailable');
select pg_temp.ok((select pg_temp.g('ali','edit',jsonb_build_object('id',pg_temp.named('Rahsia'),'photo',x->>'path'))->'group'->>'imageUrl'=x->>'path' from (select pg_temp.t('ali','photo','{"type":"image/jpeg"}') as x offset 0) y),'a picture');
select pg_temp.fails(format('select pg_temp.g(''ravi'',''edit'',''{"id":"%s","photo":"%s"}'')',pg_temp.named('Geng Makan'),'a/b.jpg'),'mine_unavailable');
select pg_temp.fails(format('select pg_temp.g(''ali'',''edit'',''{"id":"%s","photo":"%s"}'')',pg_temp.named('Geng Makan'),'a/b.jpg'),'mine_invalid');
select pg_temp.ok((select pg_temp.g('ali','edit',jsonb_build_object('id',pg_temp.named('Rahsia'),'photo',null)) @> jsonb_build_object('_remove',jsonb_build_array(p),'group',jsonb_build_object('imageUrl',null))
  from (select photo as p from own_data_private.groups where name='Rahsia' offset 0) x) and pg_temp.n('social_photos')=0,'taken away with its file');

-- The wall.
select pg_temp.t('siti','write',jsonb_build_object('text','untuk geng','group',pg_temp.named('Geng Makan'),'visibility','public')),pg_temp.t('ali','write',jsonb_build_object('text','dalam rahsia','group',pg_temp.named('Rahsia')));
select pg_temp.ok((select visibility='group_only' from own_data_private.social_posts where words='untuk geng') and pg_temp.wall('ali','Geng Makan')='untuk geng' and pg_temp.wall('mei','Rahsia')='dalam rahsia','written for the members');
select pg_temp.ok(pg_temp.t('luar','feed','{"kind":"public"}')->'posts'='[]' and pg_temp.t('luar','feed','{"kind":"person","id":"siti"}')->'posts'='[]' and pg_temp.t('siti','feed','{"kind":"person","id":"siti"}')->'posts'='[]'
  and pg_temp.t('ali','feed','{"kind":"following"}')->'posts'='[]','and never in a feed or on a profile');
select pg_temp.ok(pg_temp.t('luar','post',jsonb_build_object('ids',jsonb_build_array(pg_temp.about('untuk geng'))))->'posts'='[]' and pg_temp.t('ali','post',jsonb_build_object('ids',jsonb_build_array(pg_temp.about('untuk geng'))))->'posts'->0 @> jsonb_build_object('groupId',pg_temp.named('Geng Makan'),'visibility','group_only'),'nor by its ID');
select pg_temp.fails(format('select pg_temp.t(''luar'',''like'',''{"id":"%s"}'')',pg_temp.about('untuk geng')),'mine_unavailable');
select pg_temp.fails(format('select pg_temp.t(''luar'',''comments'',''{"id":"%s"}'')',pg_temp.about('untuk geng')),'mine_unavailable');
select pg_temp.fails(format('select pg_temp.t(''luar'',''write'',''{"text":"x","group":"%s"}'')',pg_temp.named('Geng Makan')),'mine_unavailable');
select pg_temp.fails('select pg_temp.t(''luar'',''write'',''{"text":"x","visibility":"group_only"}'')','mine_invalid');
select pg_temp.fails(format('select pg_temp.t(''siti'',''edit'',''{"id":"%s","visibility":"public"}'')',pg_temp.about('untuk geng')),'mine_invalid');
select pg_temp.ok(pg_temp.t('siti','edit',jsonb_build_object('id',pg_temp.about('untuk geng'),'text','untuk geng'))->'posts'->0->>'visibility'='group_only','its words can change, not who reads them');
select pg_temp.fails(format('select pg_temp.t(''ali'',''repost'',''{"id":"%s"}'')',pg_temp.about('untuk geng')),'mine_unavailable');
select pg_temp.fails(format('select pg_temp.t(''ali'',''repost'',''{"id":"%s","group":"%s"}'')',pg_temp.about('untuk geng'),pg_temp.named('Rahsia')),'mine_unavailable');
select pg_temp.ok(pg_temp.t('ali','repost',jsonb_build_object('id',pg_temp.about('untuk geng'),'group',pg_temp.named('Geng Makan')))->'posts'->0->>'visibility'='group_only' and pg_temp.notices('siti') like '%repost:ali%','passed on inside the same group only');
select pg_temp.t('siti','write','{"text":"awam"}');
select pg_temp.t('ali','repost',jsonb_build_object('id',pg_temp.about('awam')) ),pg_temp.t('ali','repost',jsonb_build_object('id',pg_temp.about('awam'),'group',pg_temp.named('Rahsia'))),pg_temp.t('ali','repost',jsonb_build_object('id',pg_temp.about('awam'),'group',pg_temp.named('Rahsia')));
select pg_temp.ok((select count(*) from own_data_private.social_posts where about=pg_temp.about('awam'))=2,'a public post goes once to everybody and once to a group');
select pg_temp.t('ali','remove',jsonb_build_object('id',id)) from own_data_private.social_posts where kind='repost';
select pg_temp.t('ali','write',jsonb_build_object('postType','poll','poll','{"question":"Mana?","options":["A","B"]}'::jsonb,'group',pg_temp.named('Geng Makan')));
select pg_temp.ok((select pg_temp.t('siti','vote',jsonb_build_object('id',id,'option','o1'))->'posts'->0 @> '{"myVote":"o1","poll":{"totalVotes":1}}' from own_data_private.social_posts where kind='poll'),'a poll on the wall');

-- Viewers only look.
select pg_temp.g('ali','role',jsonb_build_object('id',pg_temp.named('Geng Makan'),'uid','siti','role','viewer'));
select pg_temp.fails(format('select pg_temp.t(''siti'',''write'',''{"text":"x","group":"%s"}'')',pg_temp.named('Geng Makan')),'mine_blocked');
select pg_temp.fails(format('select pg_temp.t(''siti'',''comment'',''{"id":"%s","text":"x"}'')',pg_temp.about('untuk geng')),'mine_blocked');
select pg_temp.fails(format('select pg_temp.g(''siti'',''poll'',''{"id":"%s","question":"Apa?","options":["a","b"]}'')',pg_temp.named('Geng Makan')),'mine_blocked');
select pg_temp.ok(pg_temp.t('siti','like',jsonb_build_object('id',pg_temp.about('untuk geng')))->'posts'->0->>'likeCount'='1','but may like');
select pg_temp.g('ali','role',jsonb_build_object('id',pg_temp.named('Geng Makan'),'uid','siti','role','member'));

-- Keeping the wall tidy.
select pg_temp.g('ravi','join',jsonb_build_object('id',pg_temp.named('Geng Makan')));
select pg_temp.t('ravi','comment',jsonb_build_object('id',pg_temp.about('untuk geng'),'text','kotor'));
select pg_temp.fails(format('select pg_temp.t(''ravi'',''remove'',''{"id":"%s"}'')',pg_temp.about('untuk geng')),'mine_unavailable');
select pg_temp.ok(pg_temp.t('siti','remove_comment',jsonb_build_object('id',(select id from own_data_private.social_comments where words='kotor')))->'posts'->0->>'commentCount'='0','an author clears comments under their own post');
select pg_temp.t('ravi','write',jsonb_build_object('text','iklan','group',pg_temp.named('Geng Makan')));
select pg_temp.fails(format('select pg_temp.t(''ali'',''edit'',''{"id":"%s","text":"x"}'')',pg_temp.about('iklan')),'mine_unavailable');
select pg_temp.ok(pg_temp.t('ali','remove',jsonb_build_object('id',pg_temp.about('iklan'))) ? 'removed','the owner takes a post off the wall, but does not rewrite it');

-- Named with @.
select pg_temp.t('ali','write','{"text":"Jom @siti_1, @RAVI_1. dan @tiada serta a@mei_1 @ali_1"}');
select pg_temp.ok((select string_agg(uid,',' order by uid) from own_data_private.social_mentions)='ravi,siti' and pg_temp.notices('ravi') like '%mention:ali%','whoever is named hears of it');
select pg_temp.t('ali','write',jsonb_build_object('text','Hai @mei_1','group',pg_temp.named('Geng Makan')));
select pg_temp.ok(pg_temp.notices('mei') not like '%mention%','unless they cannot read it');
select pg_temp.t('siti','comment',jsonb_build_object('id',pg_temp.about('untuk geng'),'text','@ali_1 tengok'));
select pg_temp.ok(pg_temp.notices('ali') like '%mention:siti%','in a comment too');
select pg_temp.t('ravi','comment',jsonb_build_object('id',pg_temp.about('untuk geng'),'text','@siti_1 ok'));
select pg_temp.ok((select count(*) from jsonb_array_elements(pg_temp.t('siti','notices')->'notices') n where n->>'actor'='ravi')=1,'one comment is one notice');

-- Polls and moods.
select pg_temp.ok(pg_temp.g('siti','poll',jsonb_build_object('id',pg_temp.named('Geng Makan'),'question',' Nak makan apa? ','type','menu','options','["Nasi","nasi "," ","Mee"]'::jsonb))->'poll' @>
  '{"question":"Nak makan apa?","type":"menu","status":"open","createdBy":"siti","totalVotes":0,"options":[{"key":"o0","label":"Nasi","votes":0},{"key":"o1","label":"Mee"}]}','asked, without doubles');
create temp table undi as select id from own_data_private.group_polls;
select pg_temp.g('siti','vote',jsonb_build_object('id',id,'option','o0')),pg_temp.g('ali','vote',jsonb_build_object('id',id,'option','o0')) from undi;
select pg_temp.ok((select pg_temp.g('ali','vote',jsonb_build_object('id',id,'option','o1'))->'poll' @> '{"myVote":"o1","totalVotes":2,"options":[{"key":"o0","votes":1},{"key":"o1","votes":1}]}' from undi),'a vote can change');
select pg_temp.fails(format('select pg_temp.g(''luar'',''vote'',''{"id":"%s","option":"o0"}'')',(select id from undi)),'mine_unavailable');
select pg_temp.fails(format('select pg_temp.g(''ali'',''vote'',''{"id":"%s","option":"o9"}'')',(select id from undi)),'mine_invalid');
select pg_temp.fails(format('select pg_temp.g(''ravi'',''close'',''{"id":"%s"}'')',(select id from undi)),'mine_blocked');
select pg_temp.ok((select pg_temp.g('ali','close',jsonb_build_object('id',id))->'poll'->>'status'='closed' from undi),'closed by the owner');
select pg_temp.fails(format('select pg_temp.g(''siti'',''vote'',''{"id":"%s","option":"o1"}'')',(select id from undi)),'mine_invalid');
select pg_temp.fails(format('select pg_temp.g(''siti'',''poll'',''{"id":"%s","question":"Apa?","options":["a","A "]}'')',pg_temp.named('Geng Makan')),'mine_invalid');
select pg_temp.ok((pg_temp.g('siti','status',jsonb_build_object('id',pg_temp.named('Geng Makan'),'status','{"mood":" pedas ","budget":"","rahsia":"x"}'::jsonb))->'status'->0)-'updatedAt'='{"uid":"siti","displayName":"Siti","mood":"pedas"}','what somebody feels like');
select pg_temp.ok(pg_temp.g('siti','status',jsonb_build_object('id',pg_temp.named('Geng Makan'),'status','{}'::jsonb))->'status'='[]','and no longer');

-- A vote joined with a code.
create temp table sesi as select pg_temp.g('ali','session','{"options":[{"placeId":"p1","name":"Kedai A","emoji":"🍜","cuisine":"Mamak"},{"placeId":"p2","name":"Kedai B"}]}')->'poll' as p;
select pg_temp.ok((select p->>'code' ~ '^[A-HJ-NP-Z2-9]{5}$' and p->'options'->0 @> '{"key":"p1","name":"Kedai A","cuisine":"Mamak","votes":0}' from sesi),'a code to share');
select pg_temp.ok((select pg_temp.g('luar','session',jsonb_build_object('code',lower(p->>'code')))->'poll'->>'id'=p->>'id' from sesi),'anybody with the code');
select pg_temp.ok((select pg_temp.g('luar','vote',jsonb_build_object('id',p->>'id','option','p2'))->'poll' @> '{"totalVotes":1,"myVote":"p2"}' from sesi),'votes');
select pg_temp.fails($q$select pg_temp.g('luar','session','{"code":"AAAAA"}')$q$,'mine_unavailable');
select pg_temp.fails($q$select pg_temp.g('ali','session','{"options":[{"placeId":"p1","name":"A"},{"placeId":"p1","name":"B"}]}')$q$,'mine_invalid');
select pg_temp.fails($q$select pg_temp.g('ali','session','{"options":[{"placeId":"p1","name":"A"}]}')$q$,'mine_invalid');

-- Bills.
create temp table bil as select pg_temp.g('ali','bill',jsonb_build_object('group',pg_temp.named('Geng Makan'),'place','Mamak','total',30.005,'method','equal','payer','Ali','post',pg_temp.about('untuk geng'),
  'participants','[{"name":"Ali","uid":"ali","amountOwed":0,"paymentStatus":"paid"},{"name":"Siti","uid":"siti","amountOwed":15},{"name":"Kawan","uid":"luar","amountOwed":15}]'::jsonb,'items','[{"itemName":"Roti","price":1.5,"quantity":2,"assignedTo":["Siti"]}]'::jsonb))->'bill' as b;
select pg_temp.ok((select b @> '{"hostId":"ali","totalAmount":30.01,"splitMethod":"equal","payerName":"Ali","status":"active","participantUids":["ali","siti"],"participants":[{"name":"Siti","uid":"siti","amountOwed":15,"paymentStatus":"unpaid"},{"name":"Kawan","uid":null}]}'
  and b->>'linkedPostId'=pg_temp.about('untuk geng') from bil),'a stranger is only a name in it');
select pg_temp.ok(jsonb_array_length(pg_temp.g('siti','bills')->'bills')=1 and pg_temp.g('ravi','bills')->'bills'='[]' and pg_temp.notices('siti') like '%bill:ali%','only for who is in it');
select pg_temp.fails(format('select pg_temp.g(''ravi'',''bill'',''{"id":"%s"}'')',(select b->>'id' from bil)),'mine_unavailable');
select pg_temp.fails(format('select pg_temp.g(''ravi'',''pay'',''{"id":"%s","name":"Siti","status":"paid"}'')',(select b->>'id' from bil)),'mine_unavailable');
select pg_temp.ok((select pg_temp.g('siti','pay',jsonb_build_object('id',b->>'id','name','Siti','status','paid'))->'bill' @> '{"status":"active","participants":[{"name":"Siti","paymentStatus":"paid"}]}' from bil),'paid');
select pg_temp.ok(pg_temp.g('siti','mine')->'groups'->0 @> '{"openBills":1,"openPolls":0,"latest":{"displayName":"Ali"}}','the list tells what is going on');
select pg_temp.ok((select pg_temp.g('ali','pay',jsonb_build_object('id',b->>'id','name','Kawan','status','waived'))->'bill'->>'status'='settled' from bil),'all settled');
select pg_temp.fails($q$select pg_temp.g('ali','bill','{"place":"x","total":0,"method":"equal","payer":"A","participants":[{"name":"A","amountOwed":0}]}')$q$,'mine_invalid');
select pg_temp.fails($q$select pg_temp.g('ali','bill','{"place":"x","total":5,"method":"equal","payer":"A","participants":[{"name":"A","amountOwed":0},{"name":"A ","amountOwed":5}]}')$q$,'mine_invalid');
select pg_temp.fails(format('select pg_temp.g(''luar'',''bill'',''{"group":"%s","place":"x","total":5,"method":"equal","payer":"A","participants":[{"name":"A","amountOwed":0}]}'')',pg_temp.named('Geng Makan')),'mine_unavailable');
select pg_temp.ok(pg_temp.g('luar','bill','{"place":"Warung","total":"12","method":"sponsor","payer":"Luar","participants":[{"name":"Luar","uid":"luar","amountOwed":0,"paymentStatus":"paid"},{"name":"Ali","uid":"ali","amountOwed":0,"paymentStatus":"paid"}]}')->'bill' @> '{"status":"settled","groupId":null,"participantUids":["luar"]}','a bill without a group');
select pg_temp.ok((select pg_temp.g('siti','attach',jsonb_build_object('id',b->>'id','post',(select id from own_data_private.social_posts where kind='poll')))->'bill'->>'linkedPostId'=(select id from own_data_private.social_posts where kind='poll') from bil),'tied to another post of the group');
select pg_temp.fails(format('select pg_temp.g(''siti'',''attach'',''{"id":"%s","post":"%s"}'')',(select b->>'id' from bil),pg_temp.about('awam')),'mine_unavailable');

-- Blocking.
select pg_temp.t('ali','block','{"id":"luar"}');
select pg_temp.fails(format('select pg_temp.g(''luar'',''join'',''{"id":"%s"}'')',pg_temp.named('Geng Makan')),'mine_unavailable');
select pg_temp.ok(pg_temp.g('luar','find')->'groups'='[]' and pg_temp.g('ali','people',jsonb_build_object('id',pg_temp.named('Rahsia'),'term','luar'))->'people'='[]','nobody meets whom they blocked');
select pg_temp.fails(format('select pg_temp.g(''ali'',''invite'',''{"id":"%s","uid":"luar"}'')',pg_temp.named('Rahsia')),'mine_unavailable');
select pg_temp.t('siti','block','{"id":"ravi"}');
select pg_temp.t('ravi','write',jsonb_build_object('text','dari ravi','group',pg_temp.named('Geng Makan')));
select pg_temp.ok(pg_temp.wall('siti','Geng Makan') not like '%dari ravi%' and pg_temp.wall('ali','Geng Makan') like '%dari ravi%','inside a group too');

-- Reported.
select pg_temp.fails(format('select pg_temp.t(''luar'',''report'',''{"kind":"group","id":"%s"}'')',pg_temp.named('Rahsia')),'mine_unavailable');
select pg_temp.fails(format('select pg_temp.t(''ali'',''report'',''{"kind":"group","id":"%s"}'')',pg_temp.named('Geng Makan')),'mine_invalid');
select pg_temp.t(x,'report',jsonb_build_object('kind','group','id',pg_temp.named('Geng Makan'),'reason','Nama buruk')) from unnest(array['siti','ravi','mei']) x;
select pg_temp.ok(pg_temp.g('mei','find')->'groups'='[]' and pg_temp.mine('siti')='Geng Makan/member','three reports stop it from growing');
select pg_temp.fails(format('select pg_temp.g(''mei'',''join'',''{"id":"%s"}'')',pg_temp.named('Geng Makan')),'mine_unavailable');
select pg_temp.ok(pg_temp.t('x','waiting','{}','admin@example.test')->'waiting'->0 @> E'{"kind":"group","uid":"ali","text":"Geng Makan\\nJumaat","reports":3,"hidden":true,"reasons":["Nama buruk"]}','an admin sees it');
select pg_temp.ok(pg_temp.t('x','decide',jsonb_build_object('kind','group','id',pg_temp.named('Geng Makan'),'show',true),'admin@example.test')->'waiting'='[]' and jsonb_array_length(pg_temp.g('mei','find')->'groups')=1,'and lets it go on');
select pg_temp.t('siti','report',jsonb_build_object('kind','group','id',pg_temp.named('Geng Makan')));
select pg_temp.t('x','decide',jsonb_build_object('kind','group','id',pg_temp.named('Geng Makan'),'show',false),'admin@example.test');
select pg_temp.ok(pg_temp.mine('siti')='' and pg_temp.t('siti','post',jsonb_build_object('ids',jsonb_build_array(pg_temp.about('dari ravi'))))->'posts'='[]','or not');
select pg_temp.fails(format('select pg_temp.g(''siti'',''open'',''{"id":"%s"}'')',pg_temp.named('Geng Makan')),'mine_unavailable');
select pg_temp.t('x','decide',jsonb_build_object('kind','group','id',pg_temp.named('Geng Makan'),'show',true),'admin@example.test');

-- Going away.
select pg_temp.fails(format('select pg_temp.g(''ali'',''leave'',''{"id":"%s"}'')',pg_temp.named('Geng Makan')),'mine_invalid');
select pg_temp.ok(pg_temp.g('mei','leave',jsonb_build_object('id',pg_temp.named('Rahsia')))->'groups'='[]','left');
select pg_temp.ok(pg_temp.g('ali','kick',jsonb_build_object('id',pg_temp.named('Geng Makan'),'uid','ravi'))->'group'->>'memberCount'='2' and pg_temp.mine('ravi')='Rahsia/admin','sent away');
select pg_temp.ok(pg_temp.g('ali','role',jsonb_build_object('id',pg_temp.named('Rahsia'),'uid','ravi','role','owner'))->'members' @> '[{"uid":"ravi","role":"owner"},{"uid":"ali","role":"admin"}]','handed over');
select pg_temp.fails(format('select pg_temp.g(''ali'',''remove'',''{"id":"%s"}'')',pg_temp.named('Rahsia')),'mine_blocked');
create temp table gambar as select pg_temp.t('ali','photo','{"type":"image/jpeg"}')->>'path' as p;
select pg_temp.t('ali','write',jsonb_build_object('text','bergambar','photos',jsonb_build_array(p),'group',pg_temp.named('Rahsia'))) from gambar;
select pg_temp.ok(pg_temp.g('ravi','remove',jsonb_build_object('id',pg_temp.named('Rahsia')))->'_remove'=(select jsonb_build_array(p) from gambar) and pg_temp.about('bergambar') is null and pg_temp.about('dalam rahsia') is null and pg_temp.mine('ali')='Geng Makan/owner','a group goes with its wall');

-- Deleting an account.
select pg_temp.t('ali','forget');
select pg_temp.ok(pg_temp.mine('siti')='Geng Makan/owner' and pg_temp.about('untuk geng') is not null,'the group goes on with somebody else');
select pg_temp.ok(pg_temp.g('siti','bills')->'bills'='[]' and not exists (select 1 from own_data_private.group_polls where author='ali'),'without what the one who left made');
select pg_temp.g('siti','bill','{"place":"Lagi","total":20,"method":"equal","payer":"Ravi","participants":[{"name":"Siti","uid":"siti","amountOwed":10},{"name":"Ravi","uid":"ravi","amountOwed":0,"paymentStatus":"paid"}],"items":[{"itemName":"Nasi","price":10,"quantity":1,"assignedTo":["Ravi"]}]}');
update own_data_private.group_bills set people='{siti,ravi}',participants=jsonb_set(participants,'{1,uid}','"ravi"') where place='Lagi';
select pg_temp.t('ravi','forget');
select pg_temp.ok(pg_temp.g('siti','bills')->'bills'->0 @> '{"payerName":"Foodie 2","participantUids":["siti"],"participants":[{"name":"Siti"},{"name":"Foodie 2","uid":null,"amountOwed":0}],"items":[{"assignedTo":["Foodie 2"]}]}','in a bill somebody keeps, the name goes');
select pg_temp.t('siti','forget');
select pg_temp.ok(pg_temp.named('Geng Makan') is null and not exists (select 1 from own_data_private.social_posts where group_id is not null),'the last one turns off the light');

-- Older groups.
create function pg_temp.b(u text,part text,rows jsonb default '[]') returns jsonb language sql as $$ select public.own_data_groups_bring_v1(u,part,rows) $$;
select pg_temp.ok(pg_temp.t('mei','start')->'bring'='true' and pg_temp.b('mei','begin','[{"id":"lama"},{"id":"buang"}]')->'groups' @> '["lama","buang"]' and pg_temp.b('luar','begin','[{"id":"lama"}]')='{"groups":[],"waiting":true,"mine":true}','one member at a time');
select pg_temp.b('mei','groups','[{"id":"lama","name":"Grup lama","emoji":"🍛","privacy":"private","description":"Dulu","createdAt":"2026-08-01T00:00:00Z"},{"id":"tak diminta","name":"Lain"}]');
select pg_temp.b('mei','members','[{"groupId":"lama","uid":"mei","role":"member","joinedAt":"2026-08-02T00:00:00Z"},{"groupId":"lama","uid":"tua","role":"owner","ownerUid":"tua","displayName":"Orang Tua"},{"groupId":"lama","uid":"dua","role":"owner","ownerUid":"tua"},{"groupId":"tiada","uid":"x"}]');
select pg_temp.b('mei','polls','[{"id":"u1","groupId":"lama","createdBy":"tua","question":"Apa?","type":"menu","status":"open","options":[{"key":"o0","label":"A","votes":9},{"key":"o1","label":"B"}]},{"id":"u2","groupId":"lama","createdBy":"tiada","options":[]}]');
select pg_temp.b('mei','votes','[{"pollId":"u1","uid":"tua","optionKey":"o1"},{"pollId":"u9","uid":"tua","optionKey":"o1"}]'),pg_temp.b('mei','status','[{"groupId":"lama","uid":"tua","mood":"lapar","updatedAt":"2026-08-03T00:00:00Z"}]');
select public.own_data_threads_bring_v1('mei','posts','[{"id":"d1","groupId":"lama","authorUid":"tua","text":"Di dinding","visibility":"group_only","postType":"status","createdAt":"2026-08-03T00:00:00Z"},{"id":"d2","groupId":"tiada","authorUid":"tua","text":"Hilang","visibility":"group_only"}]');
select pg_temp.ok(pg_temp.g('mei','open','{"id":"lama"}') @> '{"group":{"name":"Grup lama","ownerUid":"tua","memberCount":3,"privacy":"private"},"members":[{"uid":"dua","role":"admin"},{"uid":"tua","displayName":"Orang Tua"}],"status":[{"mood":"lapar"}],"polls":[{"id":"u1","totalVotes":1,"options":[{"key":"o1","votes":1}]}]}'
  and pg_temp.wall('mei','Grup lama')='Di dinding' and pg_temp.about('Hilang') is null and not exists (select 1 from own_data_private.groups where id='tak diminta'),'as it was');
select pg_temp.b('mei','bills','[{"id":"bl1","groupId":"lama","hostId":"tua","participantUids":["tua","mei"],"placeNameSnapshot":"Mamak","mealDate":"20260803","totalAmount":12.5,"splitMethod":"equal","payerName":"Tua","status":"active","participants":[{"name":"Mei","uid":"mei","amountOwed":6.25,"paymentStatus":"unpaid"}],"createdAt":"2026-08-03T00:00:00Z"},
  {"id":"bl2","hostId":"tua","participantUids":["tua"],"totalAmount":3,"participants":[{"name":"x"}]}]');
select pg_temp.ok(pg_temp.g('mei','bills')->'bills'->0 @> '{"id":"bl1","groupId":"lama","status":"active","totalAmount":12.5}' and not exists (select 1 from own_data_private.group_bills where id='bl2'),'with my bills');
select pg_temp.b('mei','done','[{"id":"lama"},{"id":"buang"}]'),pg_temp.b('mei','done_mine'),public.own_data_threads_bring_v1('mei','done_mine'),public.own_data_threads_bring_v1('mei','done_public');
select pg_temp.ok(pg_temp.t('mei','start')->'bring'='false' and pg_temp.b('luar','begin','[{"id":"lama"},{"id":"buang"}]')='{"groups":[],"waiting":false,"mine":true}' and pg_temp.b('mei','begin')->'mine'='false','once');
select pg_temp.g('tua','remove','{"id":"lama"}');
select pg_temp.ok(pg_temp.b('dua','begin','[{"id":"lama"}]')->'groups'='[]' and pg_temp.g('mei','bills')->'bills'->0 @> '{"id":"bl1","groupId":null}','a deleted group stays deleted, its bill does not');
reset role;
select pg_temp.ok(not has_function_privilege('anon','public.own_data_groups_v1(text,text,jsonb)','execute') and not has_function_privilege('authenticated','public.own_data_groups_bring_v1(text,text,jsonb)','execute')
  and not has_table_privilege('anon','own_data_private.groups','select') and not has_function_privilege('authenticated','own_data_private.group_write(text,text,jsonb)','execute'),'only the Edge Function gets in');
rollback;
