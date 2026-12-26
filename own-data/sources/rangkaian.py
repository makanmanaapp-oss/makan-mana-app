"""Senarai cawangan daripada laman rasmi rangkaian restoran: nama, alamat, waktu, dan koordinat jika laman itu sendiri menyiarkannya.

Tiada data Google: pautan, ID tempat dan peta Google/Waze pada laman mereka tidak dibaca sebagai lokasi.
Hanya halaman yang dibenarkan oleh robots.txt dibaca, perlahan-lahan. Laman yang menolak robot dibiarkan:
ZUS, Gigi, Starbucks, Domino's, Kenny Rogers dan HWC tidak dibaca di sini.
"""
import concurrent.futures, hashlib, html, json, os, re, time, urllib.request

from kawasan import covered

AGENT = "MakanBot/1.0 (opening hours)"
ATP = "https://alltheplaces-data.openaddresses.io/runs/{}/output/{}.geojson"
DAY = 1440
DAYS = ["mo", "tu", "we", "th", "fr", "sa", "su"]
# Rangkaian yang buka kurang enam jam, atau hanya mulai tengah hari: hampir pasti silap taip.
MIN_OPEN, LATE = 360, 720
CACHE = ""  # Folder simpanan halaman, supaya ulangan tidak membebankan laman mereka.

# jenama: (nama dalam data kita, nama yang bukan kedai itu, laman rasmi, spider All The Places, jenis makanan)
BRANDS = {
    "KFC": (r"\bkfc\b", r"kiosk|belakang|depan|tepi|dekat", "kfc.com.my", "kfc_my", "Makanan segera"),
    "McDonald's": (r"mc ?donald", r"mc ?caf|dessert|kiosk", "mcdonalds.com.my", "mcdonalds_my", "Makanan segera"),
    "Burger King": (r"burger king", r"kiosk", "burgerking.com.my", "burger_king_my", "Burger"),
    "Nando's": (r"\bnando", r"kiosk", "nandos.com.my", "nandos_my", "Ayam"),
    "Pizza Hut": (r"pizza hut", r"kiosk", "pizzahut.com.my", "pizza_hut_my", "Pizza"),
    "4Fingers": (r"\b(4|four) ?fingers", r"kiosk", "4fingers.com.my", "four_fingers_my", "Ayam"),
    "Five Guys": (r"five guys", r"kiosk", "fiveguys.my", "five_guys_my", "Burger"),
    "FamilyMart": (r"^family ?mart", r"$^", "familymart.com.my", "familymart_my", "Kedai serbaneka"),
    "Gong Cha": (r"gong ?cha", r"$^", "gong-cha.com", "gong_cha", "Teh susu"),
    "Tealive": (r"\btea ?live", r"plus|kiosk|mart", "tealive.com.my", None, "Teh susu"),
    "Coffee Bean": (r"coffee bean", r"kiosk", "coffeebean.com.my", None, "Kopi"),
    "Kenangan Coffee": (r"kenangan coffee|kopi kenangan", r"$^", "kenanganglobal.com", None, "Kopi"),
    "Secret Recipe": (r"secret recipe", r"beyond veggie|zen by|rooftop|department", "secretrecipe.com.my", None, "Kafe"),
    "Texas Chicken": (r"texas chicken", r"$^", "texaschicken.com", None, "Ayam"),
    "CHAGEE": (r"chagee", r"$^", "chagee.com.my", None, "Teh susu"),
    "Marrybrown": (r"marry ?brown", r"$^", "marrybrown.com", None, "Ayam"),
    "Bask Bear": (r"bask ?bear", r"$^", "baskbear.com", None, "Kopi"),
    "Big Apple": (r"^big apple d", r"$^", "bigappledonuts.com", None, "Donat"),
    "Inside Scoop": (r"inside scoop", r"kitchen", "insidescoop.com.my", None, "Aiskrim"),
    "US Pizza": (r"\bus pizza", r"$^", "uspizza.my", None, "Pizza"),
    "The Baker's Cottage": (r"baker.?s.? cottage", r"$^", "thebakerscottage.com", None, "Bakeri"),
    "Boat Noodle": (r"^boat noodle", r"kitchen", "boatnoodle.com.my", None, "Thai"),
    "Sushi Zanmai": (r"zanmai", r"pasta", "supersushi.com.my", None, "Jepun"),
    "Sushi King": (r"sushi king", r"labo", "sushi-king.com", None, "Jepun"),
    "Auntie Anne's": (r"auntie ?anne", r"$^", "auntieannes.com.my", None, "Bakeri"),
    "Dunkin'": (r"\bdunkin", r"$^", "dunkin.com.my", None, "Donat"),
    "Richiamo Coffee": (r"richiamo", r"$^", "richiamocoffee.com", None, "Kopi"),
}


def get(url, data=None):
    spot = CACHE and os.path.join(CACHE, hashlib.sha1((url + (data or "")).encode()).hexdigest())
    if spot and os.path.exists(spot): return open(spot, encoding="utf-8").read()
    head = {"User-Agent": AGENT} | ({"Content-Type": "application/json; charset=utf-8"} if data else {})
    for attempt in range(3):
        try:
            with urllib.request.urlopen(urllib.request.Request(url, data and data.encode(), head), timeout=60) as r:
                text = r.read().decode("utf-8", "replace")
            break
        except OSError:
            if attempt == 2: raise
            time.sleep(8 * (attempt + 1))
    if spot:
        with open(spot, "w", encoding="utf-8") as f: f.write(text)
    return text


def lines(page):
    """Tulisan yang dilihat pembaca, sebaris bagi setiap elemen."""
    page = re.sub(r"<(script|style|svg|noscript).*?</\1>", " ", page, flags=re.S)
    return [x for x in (re.sub(r"\s+", " ", html.unescape(t).replace("\u200b", "")).strip() for t in re.split(r"<[^>]+>", page)) if x]


# ---------------------------------------------------------------- waktu

def day_list(text):
    """'mo-th,su' -> {0,1,2,3,6}; None jika tidak difahami."""
    out = set()
    for bit in text.split(","):
        ends = bit.split("-")
        if len(ends) > 2 or any(e not in DAYS for e in ends): return None
        a, b = DAYS.index(ends[0]), DAYS.index(ends[-1])
        out |= {(a + i) % 7 for i in range((b - a) % 7 + 1)}
    return out


def tidy(week, late=None):
    """Gabungkan waktu lepas tengah malam ke hari ia bermula, dan buang yang mustahil."""
    week = [None if d is None else sorted(list(s) for s in d) for d in week]
    whole = [d == [[0, DAY]] for d in week]
    for i in range(7):
        n = (i + 1) % 7
        if week[i] and week[n] and not whole[i] and not whole[n] and week[i][-1][1] == DAY and week[n][0][0] == 0 and week[n][0][1] < 720:
            week[i][-1][1] += week[n].pop(0)[1]
    for d in week:
        if d is None: continue
        last = 0
        for a, b in d:
            if not last <= a < DAY or not a < b <= a + DAY: return None
            if DAY + 600 < b < a + DAY: return None  # "17:00-12:30" bermaksud 00:30, bukan tengah hari esok.
            last = b
        if len(d) > 2 or d and (d[0][0] >= (late or LATE) or sum(b - a for a, b in d) < MIN_OPEN): return None
    return week if any(d for d in week) else None


def from_osm(text, late=None):
    """opening_hours yang mudah sahaja: '24/7', 'Mo-Th 10:00-22:00; Fr 10:00-12:30,14:30-22:00'. `late`: buka selepas minit ini dianggap silap."""
    text = (text or "").strip().lower()
    if text == "24/7": return [[[0, DAY]] for _ in range(7)]
    week = [None] * 7
    for rule in filter(None, (r.strip() for r in text.split(";"))):
        # Cuti umum tidak disimpan. Waktu tanpa hari bermaksud setiap hari.
        rule = re.sub(r"^ph,|,ph(?= )", "", re.sub(r",\s+", ",", rule))
        if rule.startswith("ph "): continue
        if re.match(r"\d", rule): rule = "mo-su " + rule
        m = re.fullmatch(r"([a-z,\-]+) (off|closed|[\d:,\-]+)", rule)
        days = m and day_list(m[1])
        if not days: return None
        spans = []
        if m[2] not in ("off", "closed"):
            for s in m[2].split(","):
                t = re.fullmatch(r"(\d\d?):(\d\d)-(\d\d?):(\d\d)", s)
                if not t: return None
                a, b = int(t[1]) * 60 + int(t[2]), int(t[3]) * 60 + int(t[4])
                if b >= DAY - 5: b = DAY  # 23:55 dan 23:59 bermaksud tengah malam.
                spans.append([a, b if b > a else b + DAY])
        for d in days: week[d] = [list(s) for s in spans]
    return tidy(week, late)


CLOCK = r"(\d{1,2})(?:[:.](\d\d))? ?([ap])m"
SPAN = re.compile(CLOCK + r" ?(?:-|to) ?" + CLOCK)
NAMES = [("daily", "mo-su"), ("everyday", "mo-su"), ("mondays?", "mo"), ("tuesdays?", "tu"), ("wednesdays?", "we"), ("thursdays?", "th"),
         ("thurdays?", "th"), ("fridays?", "fr"), ("saturdays?", "sa"), ("sundays?", "su"), ("mon", "mo"), ("tues?", "tu"), ("wed", "we"),
         ("thurs?", "th"), ("thu", "th"), ("fri", "fr"), ("sat", "sa"), ("sun", "su")]


def from_words(text):
    """'Sun - Thur : 10:00am - 10:00pm / Fri & Sat : 10:00am - 10:30pm'."""
    text = re.sub(r"\s+", " ", re.sub(r"[()]", " ", re.sub(r"[–—]", "-", text.lower()))).replace("business hours", "").strip(" :")
    text = re.sub(r"(\d) ?([:.]) (?=\d\d ?[ap]m)", r"\1\2", re.sub(r" (daily|every ?day)$", "", re.sub(r"\s+", " ", text)))
    # "10am - 10pm (Mon - Sun)": hari ditulis di belakang.
    if re.fullmatch(SPAN.pattern + r" [a-z][a-z ,&\-]+", text): text = re.sub(rf"^({SPAN.pattern}) (.+)$", lambda m: f"{m[m.lastindex]} {m[1]}", text)
    if re.fullmatch(r"(daily )?24 ?(hours|hrs)", text): return [[[0, DAY]] for _ in range(7)]
    week = [None] * 7
    for part in re.split(r" ?/ ?", text):
        spans = []

        def take(m):
            a, b = ((int(m[i]) % 12 + 12 * (m[i + 2] == "p")) * 60 + int(m[i + 1] or 0) for i in (1, 4))
            spans.append([a, b if b > a else b + DAY if b < a else a])  # "10am - 10am" ialah silap taip, bukan 24 jam.
            return "|"

        rest = SPAN.sub(take, part)
        label = rest.split("|")[0]
        if not spans or re.sub(r"[|&, ]", "", rest[len(label):]): return None
        for name, short in NAMES: label = re.sub(rf"\b{name}\b", short, label)
        label = re.sub(r" ?- ?", "-", re.sub(r" ?(&|and|,) ?", ",", label)).strip(" :")
        days = day_list(label) if label else set(range(7))
        if not days or any(week[d] is not None for d in days): return None
        for d in days: week[d] = [list(s) for s in spans]
    return tidy(week)


# ---------------------------------------------------------------- sumber

def all_the_places(run):
    for brand, (_, _, site, spider, _) in BRANDS.items():
        if not spider: continue
        # Satu cawangan sebaris; fail yang terputus masih boleh dibaca sehingga putus.
        for line in get(ATP.format(run, spider)).splitlines():
            line = line.strip().rstrip(",")
            if not line.startswith('{"type":"Feature"') and not line.startswith('{"type": "Feature"'): continue
            f = json.loads(line)
            p, g = f["properties"], f.get("geometry")
            if p.get("name") == "McCafé": continue  # Kaunter dalam McDonald's yang sama, tanpa waktu sendiri.
            if p.get("addr:country", "MY") != "MY": continue
            yield {"brand": brand, "site": site, "name": p.get("branch") or p.get("name") or "",
                   "address": p.get("addr:full") or p.get("addr:street_address") or "", "raw": p.get("opening_hours"),
                   "week": from_osm(p.get("opening_hours")), "at": g and (g["coordinates"][1], g["coordinates"][0])}


def tealive():
    for state in ("selangor", "kuala-lumpur", "putrajaya", "negeri-sembilan", "terengganu", "kelantan"):
        page = re.sub(r"<(script|style).*?</\1>", " ", get(f"https://www.tealive.com.my/outlets/{state}/"), flags=re.S)
        lines = [x for x in (html.unescape(t).strip() for t in re.split(r"<[^>]+>", page)) if x]
        for i, x in enumerate(lines):
            if x != "Open in Google Maps" or i < 3: continue  # Butang pada laman mereka; hanya penanda hujung kad.
            m = re.fullmatch(r"Daily (\d\d:\d\d-\d\d:\d\d)", lines[i - 1])
            if m: yield {"brand": "Tealive", "site": "tealive.com.my", "name": lines[i - 3], "address": lines[i - 2],
                         "raw": lines[i - 1], "week": from_osm("Mo-Su " + m[1]), "at": None}


def coffee_bean():
    page = get("https://www.coffeebean.com.my/stores/")
    start = page.index("jsonLocations:") + len("jsonLocations:")
    for x in json.JSONDecoder().raw_decode(page[start:].lstrip())[0]["items"]:
        body = re.sub(r"<[^>]+>", "\n", x["popup_html"])
        lines = [t.strip() for t in html.unescape(html.unescape(body)).split("\n") if t.strip()]
        hours = next((t for t in lines if t.lower().startswith("business hours")), "")
        yield {"brand": "Coffee Bean", "site": "coffeebean.com.my", "name": x["name"], "address": " ".join(t for t in lines if t != hours),
               "raw": hours, "week": from_words(hours) if hours else None, "at": (float(x["lat"]), float(x["lng"]))}


def timed(texts):
    """Baris pertama yang mengandungi waktu."""
    return next((t for t in texts if SPAN.search(re.sub(r"[–—]", "-", t.lower())) or re.search(r"\b24 ?(hours|hrs)", t.lower())), "")


def shop(brand, name, address, hours="", at=None):
    return {"brand": brand, "site": BRANDS[brand][2], "name": name.strip(), "address": re.sub(r"\s+", " ", address).strip(" ,"), "raw": hours,
            "week": from_words(hours) if hours else None, "at": at}


def point(lat, lng):
    """Koordinat yang laman itu sendiri siarkan; ada yang tertukar lat dan lng."""
    try: a, b = float(lat), float(lng)
    except (TypeError, ValueError): return None
    a, b = (b, a) if a > 90 else (a, b)
    return (a, b) if 0.8 <= a <= 7.6 and 99.5 <= b <= 119.4 else None


def kenangan():
    for block in re.findall(r'<script[^>]*ld\+json[^>]*>(.*?)</script>', get("https://kenanganglobal.com/my/outlets"), re.S):
        data = json.loads(block)
        graph = data if isinstance(data, list) else data.get("@graph") or data.get("itemListElement") or [data]
        for x in (g.get("item", g) for g in graph):
            if x.get("@type") != "CafeOrCoffeeShop": continue
            days, geo = [None] * 7, x.get("geo") or {}
            for h in x.get("openingHoursSpecification") or []:
                a, b = (int(h[k][:2]) * 60 + int(h[k][3:5]) for k in ("opens", "closes"))
                for d in h["dayOfWeek"]: days[DAYS.index(d[:2].lower())] = [[a, b if b > a else b + DAY]] if a != b else None
            out = shop("Kenangan Coffee", x["name"], x["address"]["streetAddress"], "", point(geo.get("latitude"), geo.get("longitude")))
            yield out | {"raw": json.dumps(x.get("openingHoursSpecification")), "week": tidy(days)}


def secret_recipe():
    page = get("https://www.secretrecipe.com.my/restaurants-cafes")
    for m in re.finditer(r'<div class="outlet-container[^>]*?lat=\s*([\d.]*)\s+lng=\s*([\d.]*)[^>]*>(.*?)(?=<div class="outlet-container|\Z)', page, re.S):
        x = lines(m[3])
        if len(x) > 1: yield shop("Secret Recipe", "Secret Recipe " + x[0], x[1], timed(x[2:5]), point(m[1], m[2]))


def texas_chicken():
    page, seen = get("https://malaysia.texaschicken.com/locations").replace('\\"', '"').replace("\\u0026", "&"), set()
    for m in re.finditer(r'"uniqueCode":"([^"]+)","name":"([^"]+)".*?"description":"(.*?)","openingDaily":"(.*?)".*?"latitude":"?([^",]*)"?,"longitude":"?([^",]*)', page):
        if m[1] in seen: continue
        seen.add(m[1])
        yield shop("Texas Chicken", m[2], re.sub(r"\\+[rn]", " ", m[3]), re.sub(r"\\+[rn]", " ", m[4]), point(m[5], m[6]))


def chagee():
    page, seen = get("https://chagee.com.my/stores").replace('\\"', '"'), set()
    for m in re.finditer(r'"id":"([0-9a-f-]{36})","name":"([^"]+)","address":"([^"]+)","location":"([^"]*)"', page):
        if m[1] in seen: continue
        seen.add(m[1])
        yield shop("CHAGEE", m[2].replace("CHAGEE MY ", "CHAGEE "), m[3], "", point(*(m[4].split(",") + [None])[:2]))


def marrybrown():
    for card in get("https://marrybrown.com/location/").split('data-elementor-type="loop-item"')[1:]:
        state = re.search(r"\boutlet_states-([a-z-]+)", card[:600])
        x = lines("<" + card)
        x = x[1:] if x and "=" in x[0] else x
        if state and len(x) > 2:
            address = x[1] if state[1].replace("-", " ") in x[1].lower() else f"{x[1]}, {state[1].replace('-', ' ').title()}"
            yield shop("Marrybrown", re.sub(r"^MB ", "Marrybrown ", x[0]), address, timed(x[2:4]))


def bask_bear():
    x = lines(get("https://www.baskbear.com/locations"))
    for i, t in enumerate(x[:-1]):
        if t.startswith("Bask Bear Coffee ") and re.search(r"\d{5}|selangor|kuala lumpur|negeri sembilan|terengganu|kelantan", x[i + 1], re.I): yield shop("Bask Bear", t, x[i + 1])


def big_apple():
    for m in re.finditer(r'<h4>([^<]+)</h4>\s*<div class="stores-add">\s*<p>(.*?)</p>', get("https://www.bigappledonuts.com/stores/malaysia/"), re.S):
        yield shop("Big Apple", "Big Apple Donuts & Coffee " + html.unescape(m[1]), " ".join(lines(m[2])))


def inside_scoop():
    x = lines(get("https://insidescoop.com.my/blogs/locations"))
    for i in (i for i, t in enumerate(x) if t == "Scooping Hours"):
        week = [None] * 7
        for a, b in zip(x[i + 1:i + 15:2], x[i + 2:i + 16:2]):
            one = from_words(b)
            if a.lower()[:2] in DAYS: week[DAYS.index(a.lower()[:2])] = one[0] if one else [] if b.lower() == "closed" else None
        yield shop("Inside Scoop", "Inside Scoop " + x[i - 2], x[i - 1]) | {"raw": " ".join(x[i + 1:i + 15]), "week": tidy(week)}


def us_pizza():
    x = lines(get("https://uspizza.my/store-location/"))
    for i in (i for i, t in enumerate(x) if t.startswith("US PIZZA ")):
        yield shop("US Pizza", x[i], x[i + 1], timed(x[i + 2:i + 6]))


def bakers_cottage():
    page = get("https://www.thebakerscottage.com/en/outlets")
    for m in re.finditer(r'<div class="outlettit">(.*?)<div class="outletdesc">(.*?)</div>(.*?)(?=<div class="outlettit">|\Z)', page, re.S):
        yield shop("The Baker's Cottage", "The Baker's Cottage " + " ".join(lines(m[1])), " ".join(lines(m[2])), timed(lines(m[3])[:4]))


def boat_noodle():
    x = lines(get("https://boatnoodle.com.my/home/"))
    ends = [i for i, t in enumerate(x) if timed([t])]
    for a, b in zip([-1] + ends, ends):
        card = x[a + 1:b]
        if "Contact" in card and len(card) > 3 and a >= 0:
            yield shop("Boat Noodle", "Boat Noodle " + card[0], " ".join(card[1:card.index("Contact")]), x[b])


def sushi_zanmai():
    for page in ("Elmina-lakeside-mall", "QuaysideMall", "tropicanamall", "central-i", "cittamall", "sunway", "1u", "paradigm", "setiacity", "starlingmall",
                 "aeon-bukit-tinggi", "KLEastMall", "mainplace", "dpulze", "ioicitymall"):
        x = lines(get(f"https://www.supersushi.com.my/{page}.php"))
        i, j, h = x.index("Outlets -"), x.index("TEL :"), x.index("BUSINESS HOURS")
        yield shop("Sushi Zanmai", "Sushi Zanmai " + x[i + 1], " ".join(x[i + 3:j]), x[h + 1])


def auntie_annes():
    page = get("https://www.auntieannes.com.my/web/assets/js/menu/outlet.js")
    for m in re.finditer(r"'name': '((?:\\'|[^'])*)',\s*'address': '((?:\\'|[^'])*)'.*?'hour': '([^']*)'", page, re.S):
        yield shop("Auntie Anne's", "Auntie Anne's " + m[1].replace("\\'", "'"), m[2].replace("\\'", "'"), m[3])


def dunkin():
    ask = "{'searchVal':'','latitude':'3.07','longitude':'101.55','allowString':''}"
    for x in json.loads(json.loads(get("https://dunkin.com.my/asmx/WebMethods.asmx/getMapStoresList", ask))["d"]):
        yield shop("Dunkin'", "Dunkin' " + x["storeName"], x["fullAddress"], "", point(x["latitude"], x["longitude"]))


def richiamo():
    pages = [f"https://www.richiamocoffee.com/stores/{'' if n == 1 else f'{n}/'}" for n in range(1, 58)]
    with concurrent.futures.ThreadPoolExecutor(3) as pool: pages = list(pool.map(get, pages))
    cards = {m[1]: (html.unescape(m[2]), html.unescape(m[3]).strip()) for page in pages for m in
             re.finditer(r'uc_post_list_title"><a[^>]*href="([^"]+)"[^>]*>(.*?)</a>.*?uc_post_content">(.*?)</div>', page, re.S)}
    for name, address in cards.values(): yield shop("Richiamo Coffee", name, address)


def sushi_king():
    """Nama cawangan sahaja, kecuali 12 yang terbaru: senarai beralamat mereka terbuka melalui laluan yang dilarang robots.txt."""
    state = {11: "Selangor", 6: "Kelantan", 9: "Terengganu", 12: "Negeri Sembilan", 96: "Negeri Sembilan"}
    x = lines(get("https://sushi-king.com/locate-us/"))
    address = {a: b for a, b, c in zip(x, x[1:], x[2:]) if a.startswith("Sushi King ") and c.startswith("Contact")}
    for n in (1, 2):
        for x in json.loads(get(f"https://sushi-king.com/wp-json/wp/v2/location?per_page=100&page={n}")):
            name = html.unescape(x["title"]["rendered"])
            here = next((state[s] for s in x["state"] if s in state), None)
            if here: yield shop("Sushi King", name, address.get(name, here))


def official():
    """Semua laman rasmi. Satu laman yang gagal dilaporkan dan dilangkau, bukan menghentikan yang lain."""
    readers = [tealive, coffee_bean, kenangan, secret_recipe, texas_chicken, chagee, marrybrown, bask_bear, big_apple, inside_scoop, us_pizza,
               bakers_cottage, boat_noodle, sushi_zanmai, auntie_annes, dunkin, richiamo, sushi_king]

    def read(f):
        try: return list(f())
        except Exception as e: print(f"  {f.__name__}: tidak dapat dibaca ({type(e).__name__}: {e})"); return []

    with concurrent.futures.ThreadPoolExecutor(6) as pool: return [x for part in pool.map(read, readers) for x in part]


def latest_run():
    return max(x["run_id"] for x in json.loads(get("https://data.alltheplaces.xyz/runs/history.json")))


def everything(run, everywhere=False):
    """Cawangan rasmi di sekitar empat negeri kita (atau di seluruh Malaysia), atau yang kedudukannya belum diketahui."""
    found = [*all_the_places(run), *official()]
    return [b for b in found if not b["at"] or everywhere or covered(b["at"])]
