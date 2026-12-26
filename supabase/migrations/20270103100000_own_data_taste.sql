-- What a shop serves, so that a suggestion can follow a person's own taste.
--
-- Every shop gets tags worked out from its name, category and terms: the kinds
-- of food use the same ids as the taste profile in the app ("thai", "kelantan"),
-- the others describe the food ("spicy", "soupy"), the bill ("cheap") or a
-- reason to be careful ("has_nuts", "nonhalal"). They come from words only. A
-- shop without "has_nuts" is not known to be free of nuts, and "halal" only
-- means that the shop or its source says so; the app must not claim more.
--
-- The app does the ranking. It sends the kinds of food to look for, and nothing
-- about who asks: allergies, halal and what was swiped away stay on the phone.
begin;
set local lock_timeout = '10s';

-- Words are matched whole, between spaces; Chinese characters anywhere.
create function public.own_data_taste_tags_v1(p_name text,p_category text,p_terms text) returns text[]
language sql immutable parallel safe security invoker set search_path = '' as $$
  with t as materialized (
    -- "No pork no lard" is not evidence of pork, nor is an address in Kuala Terengganu a dish.
    select regexp_replace(' '||regexp_replace(lower(p_name||' '||p_terms),'[ -/:-@\[-`{-~‘’“”·–—]+',' ','g')||' ',
        ' (no|non|tiada|tanpa|without) (pork|lard|babi)(?= )| (pork|lard) free(?= )| kuala terengganu(?= )','','g') as s,
      p_name ~ '[一-鿿]' as han
  ), found as (
    select v.tag from t cross join (values
    ('malay','{Masakan Malaysia,Sarapan}','{% melayu %,% masakan kampung %,% lauk kampung %,% ayam kampung %,% nasi campur %,% nasi dagang %,% nasi kerabu %,
      % nasi kukus %,% nasi ambeng %,% nasi berlauk %,% nasi tumpang %,% nasi lemak %,% nasi goreng %,% nasi kak wok %,% kak wok %,% asam pedas %,% ikan bakar %,
      % warung %,% tempoyak %,% patin %,% budu %,% kerabu %,% ulam %,% lontong %,% soto %,% mee rebus %,% mee bandung %,% mee jawa %,% masak lemak %,% gulai %,
      % sup tulang %,% gearbox %,% nasi ganja %,% nasi buluh %,% nasi daging %}'),
    ('mamak','{Mamak}','{% mamak %,% nasi kandar %,% roti canai %,% roti chanai %,% teh tarik %,% pelita %}'),
    ('indian_muslim','{Mamak}','{% nasi kandar %,% mamak %,% indian muslim %,% india muslim %}'),
    ('indian','{India}','{% indian %,% india %,% banana leaf %,% daun pisang %,% tosai %,% thosai %,% dosa %,% idli %,% chapati %,% capati %,% tandoori %,% naan %,
      % chettinad %,% punjabi %,% south indian %,% tamil %,% curry house %,% restoran sri %}'),
    ('malaysian_chinese','{}','{% hainan %,% hainanese %,% hakka %,% teochew %,% hokkien %,% pan mee %,% wan tan %,% wantan %,% wonton %,% char kuey teow %,
      % char koay teow %,% yong tau foo %,% yong tau fu %,% economy rice %,% chicken rice %,% bak kut teh %,% claypot %,% clay pot %,% dai chow %,% tai chow %,%茶室%,%鸡饭%,
      %雞飯%,%杂饭%,%板面%,%肉骨%,%云吞%,%大排档%}'),
    ('chinese','{Cina,Dim sum}','{% chinese %,% china %,% dim sum %,% dimsum %,% cantonese %,% sichuan %,% szechuan %,% hong kong %,% lanzhou %,%餐馆%,%餐館%,%饭店%,%飯店%,%中餐%,
      %火锅%,%火鍋%}'),
    ('hong_kong','{}','{% hong kong %,% hongkong %,% cha chaan teng %,%茶餐%,%港式%}'),
    ('cantonese','{Dim sum}','{% cantonese %,% dim sum %,% dimsum %,%烧腊%,%燒臘%,%粤%}'),
    ('sichuan','{}','{% sichuan %,% szechuan %,% mala %,%麻辣%,%川菜%,%重庆%}'),
    ('hainanese','{}','{% hainan %,% hainanese %,%海南%}'),
    ('taiwanese','{Taiwan}','{% taiwan %,% taiwanese %,%台湾%,%台灣%}'),
    ('nyonya','{}','{% nyonya %,% peranakan %,% baba nyonya %,%娘惹%}'),
    ('kelantan','{}','{% kelantan %,% kelate %,% nasi kerabu %,% nasi berlauk %,% nasi tumpang %,% kak wok %,% laksam %,% akok %,% budu %,% kerabu %}'),
    ('terengganu','{}','{% terengganu %,% ganu %,% nasi dagang %,% keropok lekor %,% keropok losong %,% losong %}'),
    ('penang','{}','{% penang %,% pulau pinang %,% pasembur %,% nasi kandar %,% assam laksa %,% laksa penang %,%槟城%,%檳城%}'),
    ('johor','{}','{% laksa johor %,% mee bandung %,% kacang pool %,% masakan johor %}'),
    ('sabah','{}','{% sabah %,% hinava %,% tuaran %,% bajau %,% kadazan %}'),
    ('sarawak','{}','{% sarawak %,% kolo mee %,% laksa sarawak %,% manok pansoh %,% kek lapis %,%砂拉越%}'),
    ('minang','{}','{% minang %,% minangkabau %,% nasi padang %,% masakan padang %,% masak lemak cili %,% salai %,% negori %,% nogori %}'),
    ('indonesian','{Indonesia}','{% indonesia %,% indonesian %,% bakso %,% ayam penyet %,% penyet %,% gepuk %,% pecel %,% pecal %,% sumedang %,% nasi padang %,
      % jawa timur %,% surabaya %,% bandung resto %,% lalapan %,% martabak %,% batagor %,% geprek %}'),
    ('ayam_gepuk','{}','{% gepuk %,% penyet %,% geprek %}'),
    ('padang','{}','{% nasi padang %,% masakan padang %,% minang %,% pariaman %,% bukittinggi %}'),
    ('thai','{Thai}','{% thai %,% thailand %,% siam %,% tomyam %,% tom yam %,% tomyum %,% tom yum %,% somtam %,% som tam %,% mookata %,% mukata %,% pad thai %,%泰%}'),
    ('vietnamese','{Vietnam}','{% vietnam %,% vietnamese %,% pho %,% banh mi %,%越南%}'),
    ('filipino','{}','{% filipino %,% filipina %,% pinoy %,% lechon %}'),
    ('singaporean','{}','{% singapore %,% singapura %}'),
    ('japanese','{Jepun}','{% japanese %,% japan %,% jepun %,% sushi %,% ramen %,% udon %,% soba %,% izakaya %,% donburi %,% takoyaki %,% teppanyaki %,% tonkatsu %,
      % katsu %,% okonomiyaki %,% yakitori %,% yakiniku %,% sashimi %,% bento %,%寿司%,%壽司%,%拉麺%,%日本%}'),
    ('korean','{Korea}','{% korean %,% korea %,% kimchi %,% bibimbap %,% bulgogi %,% topokki %,% tteokbokki %,% kimbap %,% gimbap %,% samgyeopsal %,% k bbq %,%韩%,%韓%}'),
    ('pakistani','{Pakistan}','{% pakistan %,% pakistani %,% lahore %,% karahi %,% karachi %,% peshawar %}'),
    ('bangladeshi','{}','{% bangladesh %,% bangladeshi %,% bangla %,% dhaka %,% bengali %}'),
    ('sri_lankan','{}','{% sri lanka %,% sri lankan %,% ceylon %,% jaffna %}'),
    ('arab','{Arab}','{% arab %,% arabian %,% arabic %,% mandy %,% mandi %,% nasi arab %,% yemen %,% yemeni %,% kabsa %,% kabsah %,% mandhi %,% hadramaut %,% hadramawt %,
      % madbi %,% zurbian %,% afghani %}'),
    ('middle_eastern','{Arab,Turki,Kebab}','{% arab %,% arabian %,% middle eastern %,% mandy %,% mandi %,% yemen %,% yemeni %,% shawarma %,% syawarma %,% shawerma %,
      % syawerma %,% falafel %,% hummus %,% kebab %,% turkish %,% lebanese %,% persian %,% iranian %,% syrian %,% iraqi %}'),
    ('turkish','{Turki}','{% turkish %,% turki %,% turkiye %,% doner %}'),
    ('lebanese','{}','{% lebanese %,% lebanon %,% lubnan %}'),
    ('persian','{}','{% persian %,% iranian %,% iran %,% parsi %}'),
    ('mediterranean','{}','{% mediterranean %}'),
    ('greek','{}','{% greek %,% gyros %}'),
    ('western','{Barat,Stik,Itali,Burger,Pizza,Sandwic}','{% western %,% barat %,% steak %,% steakhouse %,% chicken chop %,% lamb chop %,% fish and chips %,% spaghetti %,
      % pasta %,% grill house %,% european %,% german %,% british %,% bistro %}'),
    ('italian','{Itali,Pizza}','{% italian %,% itali %,% pizza %,% pizzeria %,% pasta %,% spaghetti %,% trattoria %,% lasagna %,% ristorante %}'),
    ('french','{}','{% french restaurant %,% boulangerie %,% crepe %,% crepes %,% brasserie %}'),
    ('spanish','{}','{% spanish %,% tapas %,% churros %,% paella %}'),
    ('mexican','{Mexico}','{% mexican %,% taco %,% tacos %,% burrito %,% nachos %,% quesadilla %}'),
    ('american','{Burger}','{% american %,% burger %,% burgers %,% hot dog %,% hotdog %,% buffalo wings %,% texas %}'),
    ('african','{}','{% african %,% nigerian %,% moroccan %,% ethiopian %}'),
    ('cafe','{Kafe,Kopi}','{% cafe %,% kafe %,% cafeteria %,% coffee %,% kopi %,% espresso %,% roastery %,% brunch %,%咖啡%}'),
    ('bakery','{Bakeri,Donat}','{% bakery %,% bakeri %,% bakehouse %,% bread %,% donut %,% donuts %,% doughnut %,% cupcake %,% bagel %,% roti bakar %,% kedai roti %,
      % kek %,% cakes %,% cake %,%面包%,%麵包%}'),
    ('pastry','{}','{% pastry %,% pastri %,% patisserie %,% croissant %,% tart %,% egg tart %,% puff %,% karipap %,% curry puff %,% pie %}'),
    ('dessert','{Pencuci mulut,Aiskrim}','{% dessert %,% desserts %,% ice cream %,% aiskrim %,% ais krim %,% gelato %,% yogurt %,% cendol %,% ais kacang %,% bingsu %,
      % waffle %,% waffles %,% pudding %,% puding %,% apam balik %,% kek %,% cake %,% cakes %,% cupcake %,% chocolate %,% chocolatier %,% kuih %,% tang shui %,%糖水%,%甜品%,
      %冰%}'),
    ('street_food','{Gerai,Pasar malam,Lok-lok}','{% gerai %,% stall %,% food truck %,% foodtruck %,% lok lok %,% satay %,% sate %,% keropok %,% goreng pisang %,
      % pisang goreng %,% cekodok %,% otak otak %,% putu %,% apam balik %,% corn dog %,% takoyaki %,% rojak %,% ramly %,% abang burger %}'),
    ('seafood','{Makanan laut}','{% seafood %,% sea food %,% makanan laut %,% ikan bakar %,% shellout %,% shell out %,% ketam %,% crab %,% udang %,% prawn %,% lobster %,
      % oyster %,% kerang %,% kupang %,% sotong %,% fish head %,% kepala ikan %,% patin %,%海鲜%,%海鮮%,%鱼%,%魚%}'),
    ('healthy_food','{Makanan sihat,Vegetarian,Jus}','{% healthy %,% sihat %,% salad %,% salads %,% poke %,% smoothie %,% juice %,% jus %,% organic %,% organik %,
      % vegan %,% acai %,% granola %,% ulam %}'),
    ('fusion','{}','{% fusion %}'),
    ('fast_food','{Makanan segera,Burger,Pizza}','{% fast food %,% mcdonald s %,% mcdonalds %,% kfc %,% burger king %,% marrybrown %,% subway %,% pizza hut %,
      % domino s %,% dominos %,% texas chicken %,% a w %,% carl s jr %,% 4fingers %,% wendy s %,% fried chicken %,% ayam goreng %}'),
    ('vegetarian','{Vegetarian}','{% vegetarian %,% vegetarians %,% vegan %,% sayuran %,% pure veg %,%素食%,%素%,%斋%,%齋%}'),
    ('vegan','{}','{% vegan %,% plant based %}'),
    ('spicy','{Thai,India}','{% pedas %,% sambal %,% spicy %,% berapi %,% cili %,% chili %,% chilli %,% gepuk %,% penyet %,% geprek %,% tomyam %,% tom yam %,% tomyum %,
      % kari %,% curry %,% mala %,% sichuan %,% szechuan %,% nasi kandar %,% asam pedas %,% laksa %,% kimchi %,% samyang %,% buldak %,% sup merah %,%辣%}'),
    ('soupy','{Sup,Mi}','{% sup %,% soup %,% tomyam %,% tom yam %,% tomyum %,% soto %,% bakso %,% ramen %,% noodle %,% noodles %,% laksa %,% steamboat %,% steam boat %,
      % hotpot %,% hot pot %,% bak kut teh %,% bubur %,% porridge %,% pho %,% gearbox %,% mee kari %,% mee rebus %,% mee tarik %,% mee sup %,% claypot %,% pan mee %,%汤%,
      %湯%,%锅%,%鍋%,%粥%}'),
    ('noodles','{Mi}','{% mee %,% mi %,% noodle %,% noodles %,% ramen %,% udon %,% soba %,% laksa %,% kuey teow %,% kway teow %,% koay teow %,% kuetiau %,% bihun %,
      % mihun %,% meehoon %,% pho %,% spaghetti %,% pasta %,% lanzhou %,%面%,%麵%,%粉%}'),
    ('rice','{}','{% nasi %,% rice %,% beriani %,% briyani %,% biryani %,% briani %,% donburi %,% bibimbap %,% bento %,%饭%,%飯%}'),
    ('grilled','{Bakar-bakar,Stik,Kebab}','{% ikan bakar %,% ayam bakar %,% daging bakar %,% kambing bakar %,% bakar bakar %,% tempat bakar %,% grill %,% grilled %,
      % bbq %,% barbecue %,% barbeque %,% satay %,% sate %,% steak %,% steakhouse %,% panggang %,% yakitori %,% yakiniku %,% salai %,% mookata %,% mukata %,%烧烤%,%燒烤%}'),
    ('fried','{}','{% goreng %,% fried %,% crispy %,% rangup %,% gepuk %,% penyet %,% geprek %,% keropok %,% tempura %,% katsu %,% tonkatsu %,% kfc %,% popcorn chicken %}'),
    ('sweet','{Pencuci mulut,Aiskrim,Teh susu,Donat}','{% dessert %,% ice cream %,% aiskrim %,% gelato %,% cendol %,% kek %,% cake %,% cakes %,% cupcake %,% waffle %,
      % chocolate %,% manis %,% boba %,% bubble tea %,% pudding %,% donut %,% donuts %,% churros %,% kuih %,%甜%}'),
    ('sour','{}','{% asam %,% tomyam %,% tom yam %,% tomyum %,% kerabu %,% somtam %,% assam %,% masam %}'),
    ('creamy','{Pizza}','{% masak lemak %,% cheese %,% keju %,% carbonara %,% creamy %,% butter %,% cheezy %,% cheesy %,% alfredo %}'),
    ('light','{Makanan sihat,Vegetarian,Sandwic,Jus}','{% salad %,% healthy %,% sihat %,% sandwich %,% sushi %,% poke %,% smoothie %,% juice %,% jus %,% bubur %,
      % porridge %,% soup %,% ulam %,% wrap %,%粥%}'),
    ('heavy','{Bufet,Burger,Stik,Arab,Pizza}','{% buffet %,% bufet %,% nasi kandar %,% mandy %,% mandi %,% kambing %,% lamb %,% steak %,% burger %,% beriani %,
      % briyani %,% biryani %,% fried chicken %,% nasi lemak %,% pizza %}'),
    ('coffee','{Kopi,Kafe,Kopitiam}','{% coffee %,% kopi %,% espresso %,% roastery %,% kopitiam %,%咖啡%}'),
    ('drinks','{Kopi,Teh,Teh susu,Jus}','{% bubble tea %,% boba %,% tealive %,% chagee %,% chatime %,% gong cha %,% cool blog %,% coolblog %,% juice %,% smoothie %,
      % air balang %,% teh ais %,%奶茶%}'),
    ('snacks','{Pencuci mulut,Aiskrim,Donat,Bakeri}','{% bakery %,% bakeri %,% dessert %,% ice cream %,% donut %,% cupcake %,% cakes %,% keropok %,% goreng pisang %,
      % pisang goreng %,% apam balik %,% waffle %,% kuih %}'),
    ('cheap','{Gerai,Mamak,Medan selera,Pasar malam,Kopitiam,Lok-lok,Kantin,Sarapan}','{% warung %,% gerai %,% stall %,% kantin %,% medan selera %,% food court %,
      % nasi campur %,% nasi bungkus %,% economy rice %,% chap fan %,% roti canai %,% nasi lemak %,% kedai makan %,% food truck %,% nasi berlauk %,% bajet %,% jimat %,
      % murah %}'),
    ('pricey','{Stik,Bufet}','{% steakhouse %,% fine dining %,% buffet %,% bufet %,% omakase %,% wagyu %,% hotel %,% lounge %,% rooftop %,% sky bar %,% resort %}'),
    ('group','{Bufet,Makanan laut,Medan selera,Arab}','{% steamboat %,% hotpot %,% hot pot %,% buffet %,% bufet %,% seafood %,% mookata %,% mukata %,% ikan bakar %,
      % shellout %,% shell out %,% talam %,% dulang %,%火锅%,%火鍋%}'),
    ('has_fish','{Makanan laut,Jepun}','{% ikan %,% fish %,% sushi %,% sashimi %,% seafood %,% sea food %,% patin %,% keropok %,% laksa %,%鱼%,%魚%,%海鲜%,%海鮮%}'),
    ('has_shellfish','{Makanan laut,Thai}','{% seafood %,% sea food %,% shellfish %,% prawn %,% prawns %,% udang %,% ketam %,% crab %,% sotong %,% squid %,% kerang %,
      % kupang %,% oyster %,% tiram %,% lobster %,% tomyam %,% tom yam %,% tomyum %,% shellout %,% shell out %,%虾%,%蝦%,%蟹%,%海鲜%,%海鮮%}'),
    ('has_nuts','{}','{% satay %,% sate %,% rojak %,% kacang %,% peanut %,% nuts %,% gado %,% gado gado %,% pecal %,% pecel %,% pasembur %,% almond %,%花生%,%沙爹%}'),
    ('has_dairy','{Aiskrim,Pizza,Teh susu}','{% dairy %,% cheese %,% keju %,% milk %,% susu %,% ice cream %,% ais krim %,% aiskrim %,% gelato %,% creamery %,% yogurt %,
      % butter %,% creamy %,% milkshake %,% latte %,%奶%,%芝士%}'),
    ('has_egg','{Bakeri,Donat}','{% telur %,% egg %,% eggs %,% mayonnaise %,% kek %,% cake %,% cakes %,% cupcake %,% waffle %,%蛋%}'),
    ('has_gluten','{Bakeri,Mi,Donat,Pizza,Sandwic,Burger}','{% bakery %,% bakeri %,% bread %,% roti %,% noodle %,% noodles %,% mee %,% pasta %,% spaghetti %,% ramen %,
      % udon %,% wheat %,% kek %,% cake %,% cakes %,% burger %,% pizza %,% sandwich %,% waffle %,%面%,%麵%}'),
    ('has_coconut','{}','{% nasi lemak %,% santan %,% coconut %,% masak lemak %,% cendol %,% laksa %,% rendang %,% gulai %,% kelapa %,%椰%}'),
    ('nonhalal','{}','{% non halal %,% nonhalal %,% not halal %,% pork %,% babi %,% bacon %,% ham %,% lard %,% pig %,% hog %,% char siew %,% char siu %,% charsiew %,
      % charsiu %,% siew yoke %,% siu yuk %,% siew yuk %,% sio bak %,% siu bak %,% lap cheong %,% bak kut %,% bah kut %,% bakut %,% bkt %,% beer %,% wine %,% winery %,
      % brewery %,% brewing %,% taproom %,% liquor %,% pub %,%猪%,%豬%,%肉骨%,%叉烧%,%叉燒%,%烧肉%,%燒肉%,%烧腊%,%燒臘%,%腊味%,%臘味%,%啤酒%,%酒吧%,%五花%,%扣肉%}'),
    ('skip','{Kedai serbaneka,Pasar tani,Pasar awam,Kantin}','{% catering %,% katering %,% conversion hall %,% dewan %,% homestay %,% chalet %,% pembekal %,% supplier %,
      % frozen food %,% kilang %,% factory %,% akademi %,% pasar nelayan %,% airport lounge %,% holding lounge %,% plaza premium %,% kantin sekolah %,% kantin hospital %}')
    ) v(tag,cats,words)
    where (p_category=any(v.cats::text[]) or t.s like any(v.words::text[])) and not (v.tag='malay' and t.han)
    union
    select 'chinese' from t where t.han and p_category not in ('Jepun','Korea','Kafe','Kopi','Teh','Teh susu','Pencuci mulut','Bakeri')
    union
    select 'halal' from t where t.s like '% halal %' and t.s not like all('{% non halal %,% not halal %}')
    union
    -- Kinds that are often not halal, for people who want to be careful.
    select 'halal_unsure' from t where (t.han or p_category in ('Cina','Dim sum','Taiwan','Jepun','Korea','Vietnam') 
        or t.s like any('{% bar %,% bistro %,% izakaya %}') and p_category not in ('Mamak','Masakan Malaysia','Indonesia','Arab','Thai','Pakistan','Gerai','Sarapan'))
      and (t.s not like '% halal %' or t.s like any('{% non halal %,% not halal %}'))
  )
  select coalesce(array_agg(f.tag order by f.tag collate "C"),'{}') from found f;
$$;

alter table public.own_data_source_places
  add column taste text[] not null generated always as (public.own_data_taste_tags_v1(display_name,primary_category,search_terms)) stored;

-- Open at that minute (day 0 = Monday)? Null when the day is not known.
create function public.own_data_open_at_v1(p_hours jsonb,p_day integer,p_minute integer) returns boolean
language sql immutable security invoker set search_path = '' as $$
  select case
    when jsonb_typeof(p_hours->((p_day+6)%7))='array' and exists (select 1 from jsonb_array_elements(p_hours->((p_day+6)%7)) s where (s.value->>1)::integer>p_minute+1440) then true
    when jsonb_typeof(p_hours->p_day)='array' then exists (select 1 from jsonb_array_elements(p_hours->p_day) s where (s.value->>0)::integer<=p_minute and (s.value->>1)::integer>p_minute)
  end;
$$;

-- Shops around a point for the app to choose from: a share for every kind asked
-- for in p_want, the closest ones, those that suit p_meal, those known to be
-- open, and some by chance. Shops known to be closed at p_at are left out, and
-- so are markets unless they are known to be open: most run one night a week.
create function public.own_data_taste_v1(p_lat double precision,p_lng double precision,p_radius_m double precision default 3000,
  p_want text[] default '{}',p_meal text default null,p_seed text default null,p_limit integer default 240,p_at timestamptz default null)
returns table(publication_id uuid,canonical_place_id text,display_name text,branch_name text,address text,latitude double precision,
  longitude double precision,primary_category text,price_range text,halal_status text,business_status text,published_at timestamptz,
  review_state text,tags text[],meal text,hours jsonb,distance_m double precision,total bigint)
language plpgsql stable security invoker set search_path = '' as $$
declare v_now timestamp := coalesce(p_at,now()) at time zone 'Asia/Kuala_Lumpur'; v_day integer := extract(isodow from v_now)::integer-1;
  v_minute integer := extract(hour from v_now)::integer*60+extract(minute from v_now)::integer; v_dlat double precision; v_dlng double precision; v_box box;
begin
  if p_lat is null or p_lng is null or p_radius_m is null or not(p_lat between -89 and 89 and p_lng between -180 and 180)
    or not(p_radius_m between 100 and 50000) then raise exception 'own_data_invalid_viewport'; end if;
  if p_limit is null or p_limit not between 1 and 300 or p_meal not in ('breakfast','lunch','night') or length(p_seed)>64 or p_want is null
    or cardinality(p_want)>24 or exists (select 1 from unnest(p_want) w where w is null or w !~ '^[a-z_]{2,30}$')
    then raise exception 'own_data_invalid_filter'; end if;
  v_dlat := p_radius_m/110000; v_dlng := v_dlat/cos(radians(p_lat));
  v_box := box(point(p_lng-v_dlng,p_lat-v_dlat),point(p_lng+v_dlng,p_lat+v_dlat));
  return query
  -- Only what the choice needs; the rest is read for the chosen shops alone.
  with found as (
    select p.canonical_place_id as id,p.latitude,p.longitude,false as weak,p.primary_category as category,
        coalesce(s.taste,public.own_data_taste_tags_v1(p.display_name,coalesce(p.primary_category,''),'')) as tags,
        coalesce(case p_meal when 'breakfast' then s.breakfast when 'lunch' then s.lunch when 'night' then s.night end,'') as meal
      from public.own_data_publications p
      join public.own_data_publication_heads h on h.publication_id=p.publication_id and h.active
      left join public.own_data_source_places s on s.registry_id=h.registry_id
      where point(p.longitude,p.latitude) <@ v_box and p.business_status='active'
    union all
    select s.source_place_id,s.latitude,s.longitude,s.confidence<0.6,s.primary_category,s.taste,
        coalesce(case p_meal when 'breakfast' then s.breakfast when 'lunch' then s.lunch when 'night' then s.night end,'')
      from public.own_data_source_places s where s.status='visible' and point(s.longitude,s.latitude) <@ v_box
  ), near as materialized (
    select f.id,f.weak,f.tags,f.meal,f.category,case when o.place_id is not null then public.own_data_open_at_v1(o.hours,v_day,v_minute) end as open,
        12742000*asin(sqrt(least(1,power(sin(radians(f.latitude-p_lat)/2),2)
          +cos(radians(p_lat))*cos(radians(f.latitude))*power(sin(radians(f.longitude-p_lng)/2),2)))) as metres,
        -- A spin is not always the same closest shops.
        case when p_seed is null then 1 else 0.6+0.8*abs(hashtextextended(p_seed||f.id,0)%65536)/65536.0::double precision end as luck
      from found f left join public.own_data_hours o on o.place_id=f.id
      where not 'skip'=any(f.tags)
  ), usable as materialized (
    select n.* from near n where n.metres<=p_radius_m and n.open is distinct from false
      and (n.open or n.category is distinct from 'Pasar malam' and n.category is distinct from 'Pasar pagi')
  ), wanted as (
    select x.id,min(x.pos) as pos from (
      select u.id,row_number() over (partition by w.tag order by u.weak,u.metres*u.luck,u.id) as pos
        from usable u join (select distinct unnest(p_want) as tag) w on w.tag=any(u.tags)) x group by x.id
  ), ranked as (
    select u.id,u.metres,u.meal,u.tags,u.open,w.pos,row_number() over (order by u.weak,u.metres,u.id) as by_near,
        row_number() over (order by u.weak,u.luck,u.id) as by_luck,row_number() over (partition by u.meal<>'' order by u.weak,u.metres*u.luck,u.id) as by_meal,
        row_number() over (partition by u.open order by u.metres*u.luck,u.id) as by_open,count(*) over () as n
      from usable u left join wanted w on w.id=u.id
  ), chosen as materialized (
    select r.id,r.metres,r.meal,r.tags,r.n,row_number() over (order by least(r.by_near/0.2,r.pos*cardinality(p_want)/0.45,case when r.meal<>'' then r.by_meal/0.1 end,
        case when r.open then r.by_open/0.1 end,r.by_luck/0.15),r.metres,r.id collate "C") as place
      from ranked r order by place limit p_limit
  )
  select d.publication_id,c.id,d.display_name,d.branch_name,d.address,d.latitude,d.longitude,d.primary_category,d.price_range,d.halal_status,
      d.business_status,d.published_at,d.review_state,c.tags,c.meal,o.hours,c.metres,c.n
    from chosen c left join public.own_data_hours o on o.place_id=c.id
    cross join lateral (
      select p.publication_id,p.display_name,p.branch_name,p.address,p.latitude,p.longitude,p.primary_category,p.price_range,p.halal_status,
          p.business_status,p.published_at,'reviewed'::text as review_state
        from public.own_data_publications p join public.own_data_publication_heads h on h.publication_id=p.publication_id and h.active
        where p.canonical_place_id=c.id
      union all
      select s.publication_id,s.display_name,null,s.address,s.latitude,s.longitude,s.primary_category,null,'unknown','active',s.loaded_at,'source'
        from public.own_data_source_places s where s.source_place_id=c.id) d
    order by c.place;
end;
$$;

revoke all on function public.own_data_taste_tags_v1(text,text,text),public.own_data_open_at_v1(jsonb,integer,integer),
  public.own_data_taste_v1(double precision,double precision,double precision,text[],text,text,integer,timestamptz) from public,anon,authenticated;
grant execute on function public.own_data_taste_tags_v1(text,text,text),public.own_data_open_at_v1(jsonb,integer,integer),
  public.own_data_taste_v1(double precision,double precision,double precision,text[],text,text,integer,timestamptz) to anon,authenticated,service_role;

notify pgrst,'reload schema';
commit;
