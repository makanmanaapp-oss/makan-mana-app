#!/usr/bin/env python3
"""Ambil kedai makan daripada data terbuka Overture Maps bagi Selangor, Negeri Sembilan, Terengganu dan Kelantan.

    pip install pyarrow requests numpy scipy
    python3 own-data/sources/ambil_overture.py --keluar own-data/sumber

Menghasilkan sumber-kedai.json (untuk dimuat naik di Control Center) dan
sumber-kedai.csv (untuk dibaca). Tiada data Google. Lesen setiap rekod disimpan.
Telefon dan e-mel sengaja tidak diambil: ramai peniaga kecil memakai nombor peribadi.
"""
import argparse, collections, concurrent.futures, csv, functools, io, json, os, re, sys, unicodedata

import numpy as np
import pyarrow as pa
import pyarrow.compute as pc
import pyarrow.parquet as pq
import requests
from scipy.spatial import cKDTree

from gerai import LATE, market, mislabelled, without_side_job
from kawasan import BOX, OTHER, SAYS, STATE, outside, own_area, towns
from malam import night
from rangkaian import BRANDS

BASE = "https://overturemaps-us-west-2.s3.us-west-2.amazonaws.com/"
COLUMNS = ["id", "names", "taxonomy", "confidence", "addresses", "sources", "operating_status", "bbox"]
LICENSES = {"CDLA-Permissive-2.0", "Apache-2.0", "CC0-1.0"}
NEIGHBOUR = 20_000  # meter
MALAYSIA = [(99.55, 1.20, 104.60, 6.80), (109.50, 0.80, 119.40, 7.50)]  # Semenanjung; Sabah, Sarawak dan Labuan
MIN_CONFIDENCE = 0.3  # Di bawah ini kebanyakannya kedai yang sudah tiada.
EVERYTHING = {"Puncak Alam": 0.2}  # Kawasan yang pemilik mahu semua kedainya, termasuk yang kurang pasti.

# Rangkaian makanan yang kadang-kadang dilabel "kedai runcit" atau tiada jenis dalam data asal.
CHAIN = [(re.compile(rf"(the )?({p})\b(?! mart\b)", re.I), c) for p, c in [
    (r"zus coffee|(kopi )?kenangan( coffee)?|gigi coffee|richiamo( coffee)?|bask bear( coffee)?|luckin coffee|starbucks|coffee bean", "Kopi"),
    (r"tealive|chatime|gong ?cha|chagee|mixue", "Teh susu"), (r"llao ?llao|baskin[ -]?robbins|inside scoop", "Aiskrim"), (r"boost juice", "Jus"),
    (r"kfc|mc ?donald'?s|burger king|marry ?brown|texas chicken|a&w|subway", "Makanan segera"), (r"pizza hut|domino'?s( pizza)?|us pizza", "Pizza"),
    (r"secret recipe|old ?town white coffee|papp?a ?rich", "Kafe"), (r"sushi king|sushi zanmai", "Jepun"),
    (r"dunkin|big apple donuts?|krispy kreme", "Donat"), (r"family ?mart", "Kedai serbaneka")]]

DRINKS_ONLY = {"bar", "pub", "lounge", "wine_bar", "cocktail_bar", "beer_bar", "beer_garden", "sports_bar", "hotel_bar",
               "speakeasy", "whiskey_bar", "gay_bar", "hookah_bar", "winery", "brewery", "distillery", "dive_bar", "sake_bar",
               "champagne_bar", "tiki_bar", "piano_bar", "karaoke_bar", "internet_cafe", "candy_store"}
NOT_A_SHOP = re.compile(r"\b(cater\w*|katering|kenduri|dropship\w*|sto[ck]kis\w*|supplier|pembekal|pemborong|wholesale\w*|distributor|"
                        r"frozen|sejuk ?beku|home ?made|home ?based|home ?baker|online|delivery|runner|agent|ejen|academy|akademi|"
                        r"recipe|resepi|jobs?|jawatan|closed|tutup|moved|pindah|test|rental|sewa|equipment|machine|franchise|packaging|bazaa?r ramad\w*|"
                        r"food ?panda|grab ?food|hq|headquarters?|central kitchen|office|pejabat|warehouse|factory|kilang|oem|biotech|perunding|consultant|liquor)\b", re.I)
BRAND_WORDS = re.compile(r"\b(secret recipe|pizza hut delivery)\b", re.I)  # Nama jenama, bukan tanda "bukan kedai".
LABEL = {
    "restaurant": "Restoran", "malaysian_restaurant": "Masakan Malaysia", "chinese_restaurant": "Cina", "cantonese_restaurant": "Cina",
    "sichuan_restaurant": "Cina", "hong_kong_style_cafe": "Cina", "dim_sum_restaurant": "Dim sum", "taiwanese_restaurant": "Taiwan",
    "cafe": "Kafe", "coffee_shop": "Kopi", "bistro": "Kafe", "tea_room": "Teh", "bubble_tea_shop": "Teh susu", "bakery": "Bakeri",
    "cupcake_shop": "Bakeri", "donut_shop": "Donat", "bagel_shop": "Bakeri", "dessert_shop": "Pencuci mulut", "ice_cream_shop": "Aiskrim",
    "frozen_yogurt_shop": "Aiskrim", "chocolatier": "Pencuci mulut", "smoothie_juice_bar": "Jus", "asian_restaurant": "Masakan Asia",
    "asian_fusion_restaurant": "Masakan Asia", "indian_restaurant": "India", "south_indian_restaurant": "India", "north_indian_restaurant": "India",
    "pakistani_restaurant": "Pakistan", "thai_restaurant": "Thai", "indonesian_restaurant": "Indonesia", "vietnamese_restaurant": "Vietnam",
    "japanese_restaurant": "Jepun", "sushi_restaurant": "Jepun", "ramen_restaurant": "Mi", "korean_restaurant": "Korea",
    "middle_eastern_restaurant": "Arab", "arabian_restaurant": "Arab", "lebanese_restaurant": "Arab", "turkish_restaurant": "Turki",
    "doner_kebab_restaurant": "Kebab", "seafood_restaurant": "Makanan laut", "fast_food_restaurant": "Makanan segera",
    "burger_restaurant": "Burger", "chicken_restaurant": "Ayam", "pizza_restaurant": "Pizza", "barbecue_restaurant": "Bakar-bakar",
    "bar_and_grill_restaurant": "Bakar-bakar", "steakhouse": "Stik", "italian_restaurant": "Itali", "american_restaurant": "Barat",
    "european_restaurant": "Barat", "french_restaurant": "Barat", "german_restaurant": "Barat", "spanish_restaurant": "Barat",
    "mediterranean_restaurant": "Barat", "gastropub": "Barat", "diner": "Barat", "fish_and_chips_restaurant": "Barat",
    "mexican_restaurant": "Mexico", "breakfast_and_brunch_restaurant": "Sarapan", "vegetarian_restaurant": "Vegetarian",
    "vegan_restaurant": "Vegetarian", "health_food_restaurant": "Makanan sihat", "salad_bar": "Makanan sihat", "soup_restaurant": "Sup",
    "food_truck_stand": "Gerai", "food_court": "Medan selera", "cafeteria": "Kantin", "buffet_restaurant": "Bufet",
    "sandwich_shop": "Sandwic", "hot_dog_restaurant": "Makanan segera", "halal_restaurant": "Restoran", "delicatessen": "Restoran",
}
# Nama lebih tepat daripada kategori asal bagi masakan tempatan.
BY_NAME = [(re.compile(p, re.I), c) for p, c in [
    (r"\b(tom ?yam|tomyum|siam)\b", "Thai"), (r"mamak|\bnasi kandar\b|\bmaju\b(?! jaya)", "Mamak"), (r"\bkopitiam\b", "Kopitiam"),
    (r"\b(roti canai|capati|tosai)\b", "Mamak"), (r"\b(penyet|geprek|gepuk|padang|bakso|lamongan)\b", "Indonesia"),
    (r"\b(mandy|mandi|arab|arabic|yemen|kabsah)\b", "Arab"), (r"\b(banana leaf|daun pisang|briyani|biryani)\b", "India"),
    (r"\b(char kue?y teow|kuey teow|mee|laksa|bihun|noodles?|pan ?mee|ban mian)\b", "Mi"),
    (r"\b(warung|warong|nasi lemak|nasi campur|nasi kukus|nasi kerabu|nasi berlauk|nasi ayam|asam pedas|ikan bakar|satay|sate|masakan melayu|"
     r"masakan kampung|lauk|cendol|rojak|beriani)\b", "Masakan Malaysia"), (r"burger(?! king)", "Burger"), (r"\blok[ -]?lok\b|碌碌", "Lok-lok")]]


class Remote(io.RawIOBase):
    """Baca bahagian fail yang perlu sahaja melalui HTTP Range."""

    def __init__(self, url):
        self.http, self.url, self.at = requests.Session(), url, 0
        self.size = int(self.http.head(url, timeout=30).headers["content-length"])

    def readable(self): return True
    def seekable(self): return True
    def tell(self): return self.at

    def seek(self, offset, whence=0):
        self.at = offset + (0, self.at, self.size)[whence]
        return self.at

    def read(self, n=-1):
        n = self.size - self.at if n < 0 else n
        if n == 0: return b""
        for attempt in range(4):
            try:
                r = self.http.get(self.url, headers={"Range": f"bytes={self.at}-{self.at + n - 1}"}, timeout=60)
                r.raise_for_status()
                break
            except requests.RequestException:
                if attempt == 3: raise
        self.at += len(r.content)
        return r.content

    def readinto(self, buffer):
        data = self.read(len(buffer))
        buffer[:len(data)] = data
        return len(data)


def listing(**params):
    r = requests.get(BASE, params={"list-type": 2, **params}, timeout=30)
    r.raise_for_status()
    return r.text


def part(key, boxes=tuple(BOX.values())):
    f = pq.ParquetFile(Remote(BASE + key))
    index = {f.metadata.schema.column(i).path: i for i in range(f.metadata.num_columns)}
    wanted = []
    for g in range(f.metadata.num_row_groups):
        s = {n: f.metadata.row_group(g).column(index["bbox." + n]).statistics for n in ("xmin", "xmax", "ymin", "ymax")}
        if any(s["xmax"].max >= w and s["xmin"].min <= e and s["ymax"].max >= b and s["ymin"].min <= n for w, b, e, n in boxes): wanted.append(g)
    if not wanted: return None
    t = f.read_row_groups(wanted, columns=COLUMNS)
    x, y = (pc.struct_field(t["bbox"], n) for n in ("xmin", "ymin"))
    inside = [pc.and_(pc.and_(pc.greater_equal(x, w), pc.less_equal(x, e)), pc.and_(pc.greater_equal(y, b), pc.less_equal(y, n))) for w, b, e, n in boxes]
    return t.filter(functools.reduce(pc.or_, inside))


def download(release, boxes=tuple(BOX.values())):
    keys = re.findall(r"<Key>([^<]+)", listing(prefix=f"release/{release}/theme=places/type=place/"))
    if not keys: sys.exit(f"Keluaran {release} tidak dijumpai.")
    with concurrent.futures.ThreadPoolExecutor(6) as pool:
        return pa.concat_tables(t for t in pool.map(functools.partial(part, boxes=boxes), keys) if t is not None)


def key(name):
    return re.sub(r"[\W_]+", "", unicodedata.normalize("NFKC", name).lower())


def clean(text):
    text = "".join(c for c in unicodedata.normalize("NFC", text or "") if unicodedata.category(c)[0] not in "CS" or c in "&+|$")
    return re.sub(r"\s+", " ", text).strip(" |-–•·,.")


def build(rows, release):
    """Kembalikan (kedai, kiraan sebab dibuang)."""
    why = collections.Counter()
    xy = np.array([(r["bbox"]["xmin"], r["bbox"]["ymin"]) for r in rows])
    flat = xy * [111.0, 111.2] * 1000  # meter; keempat-empat negeri hampir di Khatulistiwa

    def postcode(r):
        a = (r["addresses"] or [{}])[0]
        m = re.search(r"\b\d{5}\b", f"{a.get('postcode') or ''} {a.get('freeform') or ''}")
        return m and m[0]

    codes = [postcode(r) for r in rows]
    own = [own_area((r["addresses"] or [{}])[0], c) for r, c in zip(rows, codes)]
    known = [i for i, o in enumerate(own) if o]
    label = [own[i] for i in known]
    # Kawasan ditentukan oleh poskod 15 tempat berdekatan, bukan satu alamat yang mungkin silap.
    _, near = cKDTree(flat[known]).query(flat, k=15)
    spots = collections.Counter(map(tuple, np.round(xy, 5)))
    members = collections.defaultdict(list)
    for i, t in zip(known, label): members[t].append(i)
    middle = {t: np.median(flat[members[t]], axis=0) if t in members else np.array([np.inf, np.inf]) for t in STATE}

    away = lambda i, town: np.hypot(*(flat[i] - middle[town]))

    kept = []
    for i, r in enumerate(rows):
        tax = (r["taxonomy"] or {}).get("primary") or ""
        kind = ((r["taxonomy"] or {}).get("hierarchy") or [""])[0]
        chain = next((c for p, c in CHAIN if p.match(clean(r["names"]["primary"]))), None) if kind in ("", "shopping") else None
        found = "" if kind == "food_and_drink" or chain else mislabelled(clean(r["names"]["primary"]), tax)
        if kind != "food_and_drink" and not chain and not found: continue
        if ((r["addresses"] or [{}])[0].get("country") or "MY") != "MY": continue
        around = collections.Counter(label[n] for n in near[i])
        area = around.most_common(1)[0][0]
        if area == OTHER: continue
        why["dalam kawasan"] += 1
        a = (r["addresses"] or [{}])[0]
        name, address = clean(r["names"]["primary"]), clean(a.get("freeform"))
        text = f"{address}, {a.get('locality') or ''}"  # Koma: jangan baca pekan sebagai sambungan nama jalan.
        licenses = sorted({s["license"] for s in r["sources"] if s.get("license")})
        if tax in DRINKS_ONLY: why["bar/bukan tempat makan"] += 1; continue
        if r["confidence"] < EVERYTHING.get(area, MIN_CONFIDENCE): why["keyakinan terlalu rendah"] += 1; continue
        if r["operating_status"] not in (None, "open"): why["ditanda tutup"] += 1; continue
        if not licenses or not set(licenses) <= LICENSES: why["lesen tidak dikenali"] += 1; continue
        if len(key(name)) < 2 or len(name) > 120 or not re.search(r"[^\W\d_]", name): why["nama tidak sah"] += 1; continue
        if NOT_A_SHOP.search(without_side_job(BRAND_WORDS.sub(" ", name), kind == "food_and_drink")): why["katering/pembekal/bukan kedai"] += 1; continue
        inside = codes[i] and own[i] != OTHER
        # Poskod luar, atau poskod pekan kita yang jauh dari pin ini (alamat Kota Bharu, pin di Puchong).
        lost = codes[i] and (not inside or around[own[i]] < 3 and away(i, own[i]) > NEIGHBOUR)
        if lost and not SAYS[area].search(f"{name} {address}"): why["alamat di kawasan lain"] += 1; continue
        inside = inside and not lost
        # Poskod sendiri yang betul lebih kuat daripada nama tempat ("Bandar Sunway" 46150 ialah Petaling Jaya).
        if not inside and not SAYS[area].search(text):
            said = towns(text)
            here = [t for t, _ in around.most_common() if t in said]
            # Pekan jiran diterima (Setia Alam sering ditulis "Shah Alam"); pekan yang jauh bermaksud pinnya salah.
            if outside(text) or said and min(away(i, t) for t in said) > NEIGHBOUR: why["alamat di kawasan lain"] += 1; continue
            if here: area = here[0]
        # Tanpa alamat dan berkongsi titik dengan ramai: pin tengah bandar, bukan lokasi kedai.
        if len(key(address)) < 6 and spots[tuple(np.round(xy[i], 5))] >= 4: why["lokasi umum sahaja"] += 1; continue
        # Poskod sendiri menang di sempadan antara dua kawasan, jika jirannya pun ada yang sama (kiraan ini termasuk dirinya).
        if inside and around[own[i]] >= 3: area = own[i]
        fair = None if chain else market(name, not found)
        other = "Kafe" if re.search(r"\b(cafe|café|kafe|coffee)\b", name, re.I) else "Bakeri" if found and re.search(r"\bbakery\b", name, re.I) \
            else "Restoran" if re.search(r"\b(restoran|restaurant|kedai makan\w*)\b", name, re.I) else "Gerai" if found else "Restoran" if "restaurant" in tax else "Makanan & minuman"
        category = chain or fair or next((c for p, c in BY_NAME if p.search(name)), LABEL.get(tax, other))
        origin = next((s["dataset"] for s in r["sources"] if s["dataset"] != "Overture"), "Overture")
        kept.append({"i": i, "id": r["id"], "name": name, "address": address[:300], "area": area, "state": STATE[area], "postcode": codes[i] if inside else "",
                     "lat": round(float(xy[i][1]), 6), "lng": round(float(xy[i][0]), 6), "category": category,
                     "terms": "" if chain else "pasar gerai night market food stalls" if fair else "gerai stall" if found else tax.replace("_", " "), "confidence": round(float(r["confidence"]), 3), "dataset": origin,
                     "license": " AND ".join(licenses), "night": "" if chain else night(name, address) or ("type" if fair and LATE.search(name) else ""), "found": found, "fair": fair})

    # Rekod berganda: nama sama dalam 200 m, atau satu nama sambungan nama lain atau rangkaian yang sama dalam 60 m.
    kept.sort(key=lambda p: (p["found"] != "", -(len(key(p["address"])) >= 6), -p["confidence"], p["id"]))
    points = flat[[p["i"] for p in kept]]
    names = [key(p["name"]) for p in kept]
    short = [re.sub(r"^(restoran|restaurant|kedaimakan|kedaimakanan|warung|cafe|kafe)|(restoran|restaurant|cafe|kafe|pj|malaysia|"
                    + "|".join(key(t) for t in STATE if len(t) > 5) + r")$", "", n) or n for n in names]
    brand = [next((b for b, (yes, no, *_) in BRANDS.items() if re.search(yes, p["name"], re.I) and not re.search(no, p["name"], re.I)), None) for p in kept]
    tree, gone = cKDTree(points), set()
    for i, found in enumerate(tree.query_ball_point(points, 200)):
        if i in gone: continue
        for j in found:
            if j <= i or j in gone: continue
            same = names[i] == names[j] or short[i] == short[j]
            a, b = sorted((short[i], short[j]), key=len)
            close = (len(a) >= 5 and b.startswith(a)) or (brand[i] and brand[i] == brand[j])
            apart = np.hypot(*(points[i] - points[j]))
            # Satu pasar malam sering ada beberapa halaman dengan nama yang berlainan.
            fair = kept[j]["found"] and kept[j]["fair"] and kept[i]["fair"] == kept[j]["fair"] and (apart <= 100 or kept[j]["fair"] != "Medan selera")
            if same or fair or close and apart <= 60: gone.add(j)
    why["rekod berganda"] = len(gone)
    why["pasar dan gerai yang tersalah label"] = sum(p["found"] != "" for n, p in enumerate(kept) if n not in gone)
    out = [{k: v for k, v in p.items() if k not in ("i", "found", "fair")} for n, p in enumerate(kept) if n not in gone]
    out.sort(key=lambda p: (p["area"], -p["confidence"], p["id"]))
    return {"release": release, "source": "Overture Maps Foundation", "places": out}, why


def main():
    args = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    args.add_argument("--keluaran", default="", help="contoh 2026-12-16.0; kosong = terbaru")
    args.add_argument("--keluar", required=True, help="folder hasil")
    args.add_argument("--simpanan", default="", help="fail parquet untuk ulangan tanpa muat turun")
    args.add_argument("--malaysia", default="", help="simpan semua tempat di seluruh Malaysia ke fail ini (untuk ambil_senarai.py) dan berhenti")
    a = args.parse_args()
    release = a.keluaran or sorted(re.findall(r"<Prefix>release/([^</]+)/", listing(prefix="release/", delimiter="/")))[-1]
    if a.malaysia:
        pq.write_table(download(release, MALAYSIA).replace_schema_metadata({"release": release}), a.malaysia)
        return print(f"Disimpan: {a.malaysia} ({release})")
    # Simpanan daripada keluaran lain tidak boleh dilabel sebagai keluaran ini.
    if a.simpanan and os.path.exists(a.simpanan) and (pq.read_schema(a.simpanan).metadata or {}).get(b"release") == release.encode():
        table = pq.read_table(a.simpanan, columns=COLUMNS)
    else:
        table = download(release).replace_schema_metadata({"release": release})
        if a.simpanan: pq.write_table(table, a.simpanan)
    data, why = build(table.to_pylist(), release)
    os.makedirs(a.keluar, exist_ok=True)
    with open(os.path.join(a.keluar, "sumber-kedai.json"), "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, separators=(",", ":"))
    with open(os.path.join(a.keluar, "sumber-kedai.csv"), "w", encoding="utf-8-sig", newline="") as f:
        w = csv.writer(f)
        w.writerow(["kawasan", "nama_kedai", "jenis_makanan", "alamat", "poskod", "latitude", "longitude", "keyakinan", "sumber", "lesen", "id", "negeri", "bukti_malam"])
        for p in data["places"]:
            # Awalan = + - @ akan dibaca sebagai formula oleh Excel.
            safe = [("'" + v if v[:1] in "=+-@" else v) for v in (p["name"], p["category"], p["address"])]
            w.writerow([p["area"], *safe, p["postcode"], p["lat"], p["lng"], p["confidence"], p["dataset"], p["license"], p["id"], p["state"], p["night"]])
    for reason, n in why.items(): print(f"{n:>7}  {reason}")
    print(f"{len(data['places']):>7}  KEDAI DISIMPAN  ({release})")
    for area, n in collections.Counter(p["area"] for p in data["places"]).most_common(): print(f"{n:>7}    {area}")


if __name__ == "__main__":
    main()
