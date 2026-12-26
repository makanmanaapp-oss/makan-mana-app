"""Pasar malam, medan selera, gerai dan warung yang dilabel sebagai jenis lain dalam data asal.

Peniaga kecil sering memilih jenis sebarangan di Facebook ("kedai runcit", "taman", "arked"). Di sini nama yang
menentukan: hanya nama yang jelas menyebut tempat makan atau hidangan diterima, dan jenis yang memang bukan tempat
makan (dobi, bank, hotel) tidak pernah diterima.
"""
import re

# Bazar Ramadan dan jualan raya hanya wujud beberapa minggu setahun.
SEASONAL = re.compile(r"ra(m|n)ad\w*|\braya\b|aidil\w*|\bpuasa\b|christmas|chinese new year|\bcny\b|bubur lambuk", re.I)
_night = r"pasar ?malam|night ?market|pasar larut malam|bazaa?r malam|夜市"
_late = r"(?<!damansara )(?:uptown|downtown|up town|down town)(?! (?:damansara|dental|hotel|\d))"
_farm = r"pasar ?tani|farmers?'? ?market"
_dawn = r"pasar ?(?:pagi|petang|minggu|ahad)|morning market|早市"
_hall = (r"medan (?:selera|makan|ikan bakar|satay)|food ?courts?|hawker'?s? (?:cent\w+|square|street)|(?:pusat|kompleks|tapak|medan|gerai) penjaja|"
         r"(?:anjung|dataran|astaka|laman|taman|arena|kompleks) selera|(?:kompleks|deretan|tapak) gerai|food ?truck (?:park|station|square)|美食中心|小贩中心")
_town = r"pasar ?(?:besar|awam|utama)|central market"
MARKET = [(re.compile(p, re.I), c) for p, c in [(_night, "Pasar malam"), (_hall, "Medan selera"), (_farm, "Pasar tani"), (_dawn, "Pasar pagi"), (_late, "Pasar malam"),
                                                 (_town, "Pasar awam")]]
LATE = re.compile(_late, re.I)
# Satu gerai di dalam pasar, atau benda lain yang meminjam namanya, bukan pasar itu sendiri.
IN_MARKET = re.compile(r"\b(nasi|mee|mi|ayam|roti|burger|satay|sate|laksa|kuih|keropok|kopi|coffee|cafe|kafe|restoran|restaurant|warung|kedai|gerai (?!penjaja|makan)|stall|dental|"
                       r"klinik|clinic|hotel|homestay|butik|boutique|salon|gym|studio|sdn|bhd|enterprise|trading|resources|komuniti|bus ?stop|hentian|parking|parkir|"
                       r"jewel\w*|optic\w*|pharmacy|farmasi|bistro|curry|grill|kitchen|boy'?z|econsave|giant|station\w*|apartment|residence|condo\w*|office|tower|tuition|spa|beauty|wellness|bank|hsbc|surau|masjid|sekolah|sales gallery|tudung|bundle|baju|"
                       r"kelab|persatuan|jawatankuasa|ikan segar|mart|supermarket|pasaraya|supplier|catering)\b", re.I)
MARKET_TYPES = {None, "", "night_market", "flea_market", "farmers_market", "grocery_store", "shopping", "party_and_event_planning", "shopping_mall", "shopping_center",
                "park", "arts_and_entertainment", "convenience_store", "fishmonger", "food_and_beverage_store", "professional_service", "lodging", "dance_club",
                "social_or_community_service", "public_plaza", "seafood_market", "real_estate_service", "department_store", "supermarket", "music_venue",
                "historic_site", "government_office", "community_center", "topic_concert_venue", "warehouse_club_store", "produce_store", "butcher_shop", "arcade",
                "sports_and_recreation", "retail", "food_delivery_service", "caterer", "food_service", "attraction", "landmark_and_historical_building"}

# Perkataan yang menamakan tempat makan itu sendiri.
SHOP = re.compile(r"\b(restoran|restaurant|resto|kedai (?:makan(?:an)?|kopi|mamak)|warung|warong|gerai (?:makan\w*|nasi|mee|burger|air|kuih|goreng\w*|tepi jalan)|cafe|café|kafe|kopitiam|"
                  r"bistro|coffee ?(?:house|shop|bar|corner|stall)|food ?(?:stall|truck|corner)|selera|rest(?:o|au)rante|makan corner|steam ?boat|bakery|roti canai)\b"
                  r"|餐厅|餐館|餐馆|茶餐|茶室|美食|小食|小吃|饭店|飯店|酒家|冰室|面家|麵家|面档|麵檔|咖啡店", re.I)
# Hidangan yang dijual siap dimasak.
DISH = re.compile(r"\b(nasi (?!lemak sales)\w+|mee \w+|mi (?:bandung|goreng|kari|rebus|sup)|char k\w+ t\w+|kue?y ?teow|laksa(?!mana)\w*|bakso|sup (?!plier|erior)\w+|soto|satay|sate|tom ?yam|"
                  r"burger|ayam (?:goreng|gepuk|gepok|penyet|geprek|golek|bakar|gunting|kunyit|percik|masak|kicap|berempah|madu|crispy|korea)|chicken rice|fried chicken|western|"
                  r"roti (?:canai|john|tempayan|arab|boom|bakar|titab|kaya)|goreng(?:an)? pisang|pisang goreng|cendol|rojak|colek|lok ?-?lok|takoyaki|"
                  r"keropok lekor|lekor|apam balik|apom|putu \w+|murtabak|martabak|popia|yong ?tau ?f\w+|dim ?sum|bubur|lemang|ikan bakar|ikan celup|celup tepung|sotong \w+|"
                  r"air (?:balang|tebu|kelapa|buah|tembikai)|coconut shake|teh (?:tarik|ais|beng)|mee tarik|ramen|sushi|shawarma|kebab|pizza|pancake|waffle|corndog|"
                  r"akok|kuih \w+|ais krim|abc|pan ?mee|wan ?tan|hokkien mee|curry mee|bak kut teh|dumplings?|porridge|briyani|biryani|beriani|kandar|gearbox|asam pedas)\b"
                  r"|饭|飯|面(?!包|膜|部)|麵|粥|鸡|雞|烧腊|燒臘|肉骨茶|云吞|点心|點心|甜品|糖水", re.I)
# Jenis yang tidak pernah menjadi tempat makan walaupun namanya berbunyi begitu.
NEVER = re.compile(r"laundr|worship|smoke|vape|dry_clean|money|bank|atm|barber|salon|spa|furniture|hotel|lodging|resort|inn|hostel|guest|cottage|school|college|univers|educat|church|mosque|temple|"
                   r"karaoke|dance|casino|gym|fitness|dent|doctor|clinic|hospital|health_care|pharm|medical|manufactur|industr|factory|vending|equipment|wholesale|packag|"
                   r"clothing|boutique|jewel|shoe|cosmetic|beauty|hair|tattoo|pet|veterin|animal|farm$|agricultur|auto|car_|motor|gas_station|print|market(ing|ing_)|advert|"
                   r"software|computer|telecom|mobile_phone|electron|hardware|construct|contract|architect|interior|insur|law|account|travel|tour|taxi|transport|courier|"
                   r"moving|storage|bus_stop|train|parking|apartment|condo|housing|residen|butcher|fishmonger|warehouse|distributor|supplier|media|newspaper|radio|"
                   r"photograph|event_plan|wedding|florist|flower|book|toy|music_store|sport|swim|golf|river|beach|mountain|lake|island|government|police|post_office|bar$|pub$|lounge")
# "Seniman Kitchen" yang dilabel kedai runcit ialah dapur makanan; "Wilion Kitchen Cabinet" yang dilabel perabot bukan.
KITCHEN = re.compile(r"\bkitchen\b(?! ?(?:&|and|bath|ware|home|deco|design|set|solution|service|equip))", re.I)
KITCHEN_TYPES = {None, "", "grocery_store", "convenience_store", "food_delivery_service", "food_and_beverage_store", "health_food_store", "food_service", "caterer"}
STALL_TYPES = {"food_beverage_distributor", "party_and_event_planning"}  # Ramai penjual nasi memilih jenis ini, jadi nama hidangan diterima.
RAW = re.compile(r"^(pantai|masjid|surau|jalan|flat|pangsapuri|apartment|taman)\b|\b(station[ae]r\w*|7 ?-? ?eleven|mynews|jewel|vap(?:e|or)|e-?sports?|internet|segar|fresh (?:chicken|meat|seafood|fish)|proses\w*|borong|supply|supplies|supplier|trading|sdn|bhd|kilang|perusahaan|industri\w*|perap|kurma|dates|buah|fruits?|durian|"
                 r"sayur|vegetables?|mart|mini ?market|market|pasaraya|supermarket|grocer\w*|dobi|laundry|cyber|kabinet|cabinet|furniture|table|vending|studio|butik|boutique|barber\w*|"
                 r"salon|saloon|gunting rambut|spa|supplement|sunnah|kesihatan|karaoke|snooker|hotel|homestay|chalet|resort|guest ?house|motel|inn|bus ?stop|taman industri|makmal|persatuan|"
                 r"distribution|pengedar|kucing|haiwan|pets?|cats?|dogs?|ternak\w*|hiasan|perisa|sos|sauce|pes|rempah|spices?|serunding|kerepek|kek lapis|biskut|cookies|candle|"
                 r"printing|stainless|steel|instruments?|appliances?|percetakan|design|kitchen ?ware|dapur|kraf|kelas|class\w*|training|homestead|property|hartanah|station (?:minyak|petrol)|kedai runcit|"
                 r"instant|paste|ready ?to ?eat|tin|botol|jamu|western union|best western|western digital|gift\w*|shoppe collection|collection|fashion|tudung|baju|tilam|motor\w*|"
                 r"tayar|tyres?|car ?wash|workshop|bengkel|repair|servis|photography|wedding|perkahwinan|canopy|kanopi|khemah|venue|event space)\b", re.I)


PERSON = re.compile(r"(kak|mak|mok|pak|pok|abang|cik|che|tok|haji|hjh?|aunty|uncle)\b", re.I)


def market(name, food=False):
    """Jenis pasar atau medan selera jika nama itu nama sebuah pasar, bukan nama gerai di dalamnya. `food`: sudah dilabel makanan."""
    name = re.sub(r"\([^)]*\)|（[^）]*）", " ", name).strip() or name
    if SEASONAL.search(name) or PERSON.match(name): return None
    for pattern, kind in MARKET:
        found = pattern.search(name)
        if not found: continue
        rest = f"{name[:found.start()]} {name[found.end():]}"
        if IN_MARKET.search(rest) or DISH.search(rest): return None
        # "MK Hotpot Uptown" ialah kedai di Uptown; "Uptown Kota Bharu" ialah pasarnya.
        start = re.fullmatch(r"\W*(?:the|new|tapak|d'?)?\W*", name[:found.start()], re.I)
        if not start and kind != "Medan selera" and (food or LATE.search(found[0])): return None
        return kind
    return None


def mislabelled(name, tax):
    """'pasar' atau 'gerai' jika tempat yang bukan dilabel makanan ini jelas tempat makan, jika tidak ''."""
    if market(name): return "pasar" if tax in MARKET_TYPES else ""
    if any(p.search(name) for p, _ in MARKET[:1]) and not DISH.search(name) and not SHOP.search(name): return ""
    if SEASONAL.search(name) or RAW.search(name) or NEVER.search(tax or "") and tax not in STALL_TYPES: return ""
    return "gerai" if SHOP.search(name) or DISH.search(name) or tax in KITCHEN_TYPES and KITCHEN.search(name) else ""


# "Impian Cafe & Catering" ialah kedai yang turut mengambil tempahan; "Laksa D'Pokok Catering" bukan.
_side = re.compile(r"[&+/]?\s*\b(?:dan|and|n)?\s*(?:cater\w*|katering|home ?made|frozen|delivery|online|resepi|recipe)\b", re.I)
_shop = re.compile(r"\b(restoran|restaurant|kedai makan(?:an)?|warung|warong|cafe|café|kafe|kopitiam|bistro|gerai|kedai kopi)\b", re.I)


def without_side_job(name, food=False):
    """`food`: dilabel tempat makan. "HQ" pada halaman begitu lazimnya bermaksud cawangan utama, bukan pejabat."""
    name = re.sub(r"\W*\bhq\b\W*", " ", name, flags=re.I) if food else name
    return _side.sub(" ", name) if _shop.search(name) else name
