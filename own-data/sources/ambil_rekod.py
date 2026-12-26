#!/usr/bin/env python3
"""Masukkan senarai kedai yang sudah merujuk rekod data terbuka (ID Overture), di mana-mana negeri di Malaysia.

    python3 own-data/sources/ambil_rekod.py --senarai mamak-tomyam.csv --nama mamak-tomyam --tempat malaysia.parquet \\
        --kedai own-data/sumber/sumber-kedai.json own-data/sumber/cawangan-rasmi.json own-data/sumber/senarai-zus-coffee.json \\
        --keluaran 2026-12-26.0 --keluar own-data/sumber

CSV: rekod (satu atau lebih ID, yang utama dahulu), negeri, jenis (kosong = ikut nama), tanda (kata carian tambahan),
semak (pilihan; `beza` = sudah disemak, bukan kedai yang sama dengan jirannya).
Nama, alamat, lokasi, keyakinan dan lesen diambil daripada rekod asal, bukan daripada senarai itu. Peraturan membuang
rekod sama seperti ambil_overture.py. Kedai dalam senarai yang sudah ada tetapi tersorok kerana keyakinan 0.3 hingga 0.6
dipapar juga (`shown`), dengan keyakinan asalnya, jadi ia masih di bawah kedai yang lebih pasti.

Dengan `--osm rekod.json` (jawapan API OpenStreetMap), `rekod` boleh juga `node/123` atau `way/123`. Kedai itu berlesen
ODbL-1.0 dan menyimpan nombor rekodnya, dan waktunya ditulis ke `waktu-<nama>.json`. OpenStreetMap tidak memberi
keyakinan; 0.6 dipakai, iaitu paling rendah yang masih dianggap pasti. Kedai sedia ada dengan nama yang sama mendapat waktu
itu juga. `--waktu` menyenaraikan fail waktu yang sudah dimuat: waktu laman rasmi kekal, dan waktu OpenStreetMap yang lama
disalin ke fail baharu, kerana own_data_hours_load_v1 membuang waktu sesuatu sumber yang tiada lagi dalam fail.
"""
import argparse, collections, csv, itertools, json, os, re, uuid
import numpy as np, pyarrow as pa, pyarrow.compute as pc, pyarrow.parquet as pq
from scipy.spatial import cKDTree
from ambil_overture import BRAND_WORDS, BY_NAME, EVERYTHING, LABEL, LICENSES, MIN_CONFIDENCE, NOT_A_SHOP, clean, key
from ambil_senarai import ALIAS, CITY, UNCLEAR, Places, flat
from gabung import brand, merge, thresholds
from gerai import without_side_job
from kawasan import AREA, STATE
from malam import night
from rangkaian import from_osm

PREFIX = re.compile(r"^(restoran|restaurant|kedaimakan|kedaimakanan|warung|cafe|kafe)|(restoran|restaurant|cafe|kafe|malaysia)$")
# Perkataan yang tidak membezakan satu kedai mamak atau tomyam daripada yang lain.
GENERIC = set("""restoran restorant restaurant rest kedai makan makanan minuman warung gerai cafe café kafe bistro corner kitchen station food house curry nasi kandar mamak mammak
tomyam tom yam tomyum yum thai seafood western steamboat steambot ikan bakar masakan melayu islam muslim india penang pulau pinang utara selatan original asli signature
authentic maju enterprise sdn bhd the and dan of cawangan branch dengan kedah kelantan perlis johor melaka selangor perak pahang terengganu sabah sarawak
ayam lemak kukus campur berlauk lauk kerabu dagang beriani briyani biryani padang penyet gepuk geprek goreng daging dalcha ganja ambeng buluh daun pisang tumpang
kampung kampong kari kepala asam pedas patin tempoyak arab mandy mandi roti canai tosai idli bakar lempeng lontong pulut cakoi youtiao mee laksa soto bubur sup satay
sarapan pagi breakfast brunch lunch tengah hari panas sedap special istimewa warong medan selera kantin canteen kopitiam kopi coffee tea teh ais
chicken rice hainan hainanese roast roasted duck bbq grill fried hut fish head bak kut wantan noodle noodles hong kong chinese malay
bawah pokok tepi depan belakang jalan lorong taman kg pasar stadium mall plaza wisma court stall house town road street new old baru lama best""".split())
SAME_BRANCH = 150   # Dua cawangan KFC tidak pernah sedekat ini; "KFC" dan "KFC Drive-Thru Jitra" ialah kedai yang sama.
SHARED = 4          # Perkataan dalam nama empat kedai atau lebih sekitar 1 km ialah nama tempat, bukan nama kedai.
TOWN = 20           # Nama pekan yang ditulis oleh kurang daripada 20 tempat lazimnya salah eja atau nama taman.
FAR_TOWN = 15_000   # meter
# Facebook meletakkan banyak kedai Kuala Rompin (Pahang) di Rompin, Negeri Sembilan.
MISPLACED = {"26800": "Negeri Sembilan", "26810": "Negeri Sembilan", "26820": "Negeri Sembilan"}


OSM_LICENSE, OSM_CONFIDENCE = "ODbL-1.0", 0.6
OSM_WORDS = re.compile(r"\b(recipes?|home ?made|factory|test)\b", re.I)  # Restoran yang dilihat orang di jalan, bukan peniaga dari rumah di Facebook.
# Tag masakan dan amenity OpenStreetMap dalam istilah Overture. Tag umum (chicken, noodle, rice) tidak menentukan jenis masakan.
OSM_KIND = {"cafe": "cafe", "fast_food": "fast_food_restaurant", "food_court": "food_court", "ice_cream": "ice_cream_shop"}
OSM_CUISINE = {c: f"{c}_restaurant" for c in ("malaysian", "chinese", "indian", "thai", "indonesian", "japanese", "korean", "vietnamese", "seafood", "burger", "pizza",
                                              "italian", "american", "mexican", "turkish", "arab", "vegetarian")} | {
    "arab": "arabian_restaurant", "malay": "malaysian_restaurant", "sushi": "sushi_restaurant", "ramen": "ramen_restaurant", "western": "american_restaurant",
    "coffee_shop": "coffee_shop", "bubble_tea": "bubble_tea_shop", "donut": "donut_shop", "ice_cream": "ice_cream_shop", "dessert": "dessert_shop"}
LATEST = 22 * 60  # Gerai dan kedai tomyam biasa mula buka pada waktu malam, tidak seperti cawangan rangkaian.


def osm_kind(tags):
    first = re.split(r"[;,]", tags.get("cuisine", ""))[0].strip().lower()
    return OSM_CUISINE.get(first) or OSM_KIND.get(tags.get("amenity"), "bakery" if tags.get("shop") == "bakery" else "restaurant")


def osm_records(elements):
    """Rekod OpenStreetMap dalam bentuk rekod Overture, mengikut 'node/123'."""
    nodes, out = {e["id"]: (e["lat"], e["lon"]) for e in elements if e["type"] == "node"}, {}
    for e in elements:
        tags, name = e.get("tags") or {}, f"{e['type']}/{e['id']}"
        title = tags.get("name") or tags.get("name:ms") or tags.get("name:en")
        if not title: continue
        spots = [nodes[n] for n in dict.fromkeys(e.get("nodes", [])) if n in nodes]
        at = (e["lat"], e["lon"]) if "lat" in e else (e["center"]["lat"], e["center"]["lon"]) if "center" in e else np.mean(spots, axis=0) if spots else None
        if at is None: continue
        address = ", ".join(tags[k] for k in ("addr:housenumber", "addr:street") if tags.get(k)) if tags.get("addr:street") else tags.get("addr:full", "")
        out[name] = {"id": str(uuid.uuid5(uuid.NAMESPACE_URL, f"https://www.openstreetmap.org/{name}")), "names": {"primary": title}, "confidence": OSM_CONFIDENCE,
                     "addresses": [{"freeform": address, "postcode": tags.get("addr:postcode"), "locality": tags.get("addr:city")}],
                     "taxonomy": {"primary": osm_kind(tags)}, "sources": [{"dataset": f"openstreetmap:{name}", "license": OSM_LICENSE}],
                     # Kedai yang tutup kehilangan tag amenity; hentian bas pula menyalin nama kedai di sebelahnya.
                     "operating_status": "open" if tags.get("amenity") or tags.get("shop") else "closed",
                     "bbox": {"ymin": at[0], "xmin": at[1]}, "osm": True, "week": from_osm(tags.get("opening_hours"), LATEST)}
    return out


class Groups:
    """Tempat lain yang menulis poskod atau pekan yang sama."""
    def __init__(self, m, groups, least): self.trees = {k: cKDTree(m[v]) for k, v in groups.items() if len(v) >= least}

    def away(self, k, at):
        """Jarak ke tempat kelima terdekat dalam kumpulan itu; satu dua tempat berjiran mungkin silap yang sama."""
        return float(self.trees[k].query(flat(at), k=5)[0][-1]) if k in self.trees else 0

    def reach(self, k):
        """Sejauh mana kumpulan itu wajar merebak: kecil di bandar, besar di luar bandar."""
        m = self.trees[k].data if k in self.trees else np.zeros((1, 2))
        return min(max(3 * float(np.median(np.hypot(*(m - np.median(m, axis=0)).T))), 4_000), 20_000)


class Shops:
    """Kedai yang dipapar, untuk mencari kedai yang sama di bawah rekod lain."""
    def __init__(self, shops):
        self.rows, self.keys, self.new = list(shops), [self.marks(p) for p in shops], collections.defaultdict(list)
        self.turn = itertools.count()
        self.streets = [set(re.findall(r"[^\W\d_]{3,}", f"{p['address']} {p['area']}".lower())) for p in shops]
        self.tree = cKDTree(flat([(p["lat"], p["lng"]) for p in self.rows]))

    @staticmethod
    def cell(at): return tuple(int(v // 200) for v in flat(at))

    def added(self, at):
        """Kedai yang baru ditambah di petak 200 m ini dan lapan petak di sekelilingnya, mengikut giliran ia ditambah."""
        x, y = self.cell(at)
        return [(p, k) for _, p, k in sorted((e for i in (-1, 0, 1) for j in (-1, 0, 1) for e in self.new.get((x + i, y + j), ())), key=lambda e: e[0])]

    @staticmethod
    def short(name): return PREFIX.sub("", key(name)) or key(name)

    @classmethod
    def marks(cls, p):
        """(nama ringkas, perkataan tersusun, perkataan yang membezakan kedai itu daripada kedai lain di pekannya)."""
        words = re.findall(r"[^\W_]+", re.sub(r"\btom ?y[au]m\b", "tom yam", re.sub(r"['’`]", "", p["name"].lower())))
        town = set(re.findall(r"[^\W_]+", p["area"].lower()))
        return cls.short(p["name"]), sorted(w for w in words if not PREFIX.fullmatch(w)), {w for w in words if len(w) > 2 and w not in GENERIC and w not in town}

    def local(self, at):
        """Nama tempat: perkataan dalam banyak nama berlainan ('town' di Up Town) atau banyak alamat di sekeliling ('klebang')."""
        near = self.tree.query_ball_point(flat(at), 1000)
        names = {self.keys[i][0]: self.keys[i][2] for i in near}
        return {w for words in (names.values(), [self.streets[i] for i in near]) for w, n in collections.Counter(w for one in words for w in one).items() if n >= SHARED}

    def same(self, p, at):
        """Nama sama (susunan perkataan apa pun) dalam 200 m, rangkaian sama dalam 150 m, atau nama yang hampir sama dalam 60 hingga 120 m."""
        chain = brand(p["name"])
        mine, local, near = self.marks(p), None, [(self.rows[i], self.keys[i]) for i in self.tree.query_ball_point(flat(at), 200)] + self.added(at)
        for q, k in near:
            d = np.hypot(*(flat(at) - flat((q["lat"], q["lng"]))))
            if d > 200: continue
            if mine[0] == k[0] or mine[1] == k[1]: return q
            other = brand(q["name"])
            if chain and d <= SAME_BRANCH and other == chain: return q
            a, b = sorted((mine[0], k[0]), key=len)
            if d <= 60 and len(a) >= 5 and b.startswith(a): return q
            if not mine[2] & k[2] or chain != other: continue
            local = self.local(at) if local is None else local
            few, many = sorted((mine[2] - local, k[2] - local), key=len)
            # "Nasi Kandar Subaidah" dan "Restoran Subaidah": hanya nama pemiliknya yang penting.
            if few and few <= many and d <= (120 if few == many else 60 if max(map(len, few)) > 3 else 20): return q
        return None

    @classmethod
    def exact(cls, p, q):
        """Nama yang sama, bukan hanya mirip: cukup pasti untuk berkongsi waktu operasi."""
        a, b = cls.marks(p), cls.marks(q)
        return a[0] == b[0] or a[1] == b[1] or brand(p["name"]) is not None and brand(p["name"]) == brand(q["name"])

    def add(self, p): self.new[self.cell((p["lat"], p["lng"]))].append((next(self.turn), p, self.marks(p)))


def main():
    args = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    for name, text in {"senarai": "CSV: rekod, negeri, jenis, tanda", "nama": "nama pendek senarai untuk fail hasil", "tempat": "simpanan parquet seluruh Malaysia",
                       "keluaran": "tarikh senarai, contoh 2026-12-26.0", "keluar": "folder hasil"}.items():
        args.add_argument(f"--{name}", required=True, help=text)
    args.add_argument("--kedai", required=True, nargs="+", help="sumber-kedai.json dahulu, kemudian hasil skrip lain")
    args.add_argument("--osm", default="", help="rekod OpenStreetMap (JSON), jika senarai merujuk node/ atau way/")
    args.add_argument("--waktu", default=[], nargs="+", help="fail waktu yang sudah dimuat")
    a = args.parse_args()
    rows = list(csv.DictReader(open(a.senarai, encoding="utf-8-sig")))
    first, *more = [json.load(open(f, encoding="utf-8")) for f in a.kedai]
    shops, _ = merge(first["places"], more)
    least, have = thresholds(shops), {p["id"]: p for p in shops}
    seen = Shops([p for p in shops if p["confidence"] >= least[p["area"]] - 1e-9])
    # Kawasan hanya diundi oleh kedai dalam negeri yang kawasannya kita kenal; di sempadan, jirannya mungkin di negeri lain.
    voters = [p for p in shops if p["area"] in STATE]
    every = cKDTree(flat([(p["lat"], p["lng"]) for p in voters]))

    places, table = Places(a.tempat, re.compile("$^")), pq.read_table(a.tempat)
    wanted = {i for r in rows for i in r["rekod"].split()}
    record = {r["id"]: r for r in table.filter(pc.is_in(table["id"], pa.array(sorted(wanted), pa.string()))).to_pylist()}
    if a.osm: record |= osm_records(json.load(open(a.osm, encoding="utf-8"))["elements"])
    spots = collections.Counter(map(tuple, np.round(places.at, 5)))
    by_town, by_code = collections.defaultdict(list), collections.defaultdict(list)
    for i in places.known: by_town[ALIAS.get(places.town[i].lower(), places.town[i]).lower()].append(i)
    for i, c in enumerate(places.code):
        if c: by_code[c].append(i)
    towns, codes = Groups(places.m, by_town, TOWN), Groups(places.m, by_code, 10)
    coded = [i for i, c in enumerate(places.code) if c]
    coded_tree = cKDTree(places.m[coded])

    def judge(r):
        """(sebab dibuang, kedai)."""
        x = record.get(r["rekod"].split()[0])
        if not x: return "rekod tiada dalam keluaran ini", None
        where = (x["addresses"] or [{}])[0]
        name, address, at = clean(x["names"]["primary"]), clean(where.get("freeform")), (x["bbox"]["ymin"], x["bbox"]["xmin"])
        found = re.search(r"\b\d{5}\b", f"{where.get('postcode') or ''} {where.get('freeform') or ''}")
        code, town = found[0] if found else "", clean(where.get("locality") or "")
        town = ALIAS.get(town.lower(), town.title() if town.isupper() or town.islower() else town)
        licenses = sorted({s["license"] for s in x["sources"] if s.get("license")})
        out = {"id": x["id"], "name": name, "address": address[:300], "lat": round(float(at[0]), 6), "lng": round(float(at[1]), 6), "confidence": round(float(x["confidence"]), 3)}
        if r["negeri"] in STATE.values():
            votes = collections.Counter(voters[n]["area"] for n in every.query(flat(at), k=min(15, len(voters)))[1])
            area = AREA[code] if votes[AREA.get(code)] >= 3 else votes.most_common(1)[0][0]
        elif r["negeri"] in CITY: area = r["negeri"]
        else: area = town if town.lower() in towns.trees and not UNCLEAR.search(town) else places.around(at)
        if x["confidence"] < EVERYTHING.get(area, MIN_CONFIDENCE): return "keyakinan terlalu rendah", out
        if x["operating_status"] not in (None, "open"): return "bukan kedai yang dibuka" if x.get("osm") else "ditanda tutup", out
        if not licenses or not set(licenses) <= ({OSM_LICENSE} if x.get("osm") else LICENSES): return "lesen tidak dikenali", out
        if len(key(name)) < 2 or len(name) > 120 or not re.search(r"[^\W\d_]", name): return "nama tidak sah", out
        if NOT_A_SHOP.search(without_side_job((OSM_WORDS if x.get("osm") else BRAND_WORDS).sub(" ", name), True)): return "katering/pembekal/bukan kedai", out
        # Pin di satu negeri dengan alamat di negeri lain: salah satunya silap, dan kita tidak tahu yang mana.
        around = collections.Counter(places.code[coded[i]] for i in coded_tree.query(flat(at), k=15)[1]).most_common(1)[0][0]
        if codes.away(code, at) > codes.reach(code) or towns.away(town.lower(), at) > FAR_TOWN or r["negeri"] in (MISPLACED.get(code), MISPLACED.get(around)):
            return "pin bercanggah dengan alamat", out
        if len(key(address)) < 6 and spots[tuple(np.round(at, 5))] >= 4: return "lokasi umum sahaja", out
        kind = (x["taxonomy"] or {}).get("primary") or ""
        return "", out | {"postcode": code, "area": area, "state": STATE[area] if r["negeri"] in STATE.values() else r["negeri"], "terms": kind.replace("_", " "),
                          "category": r["jenis"] or next((c for p, c in BY_NAME if p.search(name)), LABEL.get(kind, "Restoran")), "night": night(f"{name} {r['tanda']}", address),
                          "dataset": next((s["dataset"] for s in x["sources"] if s["dataset"] != "Overture"), "Overture"), "license": " AND ".join(licenses)}

    def tagged(p, r):
        extra = [w for w in r["tanda"].split() if w not in p["terms"].lower().split()]
        return p | {"terms": " ".join([p["terms"], *extra]).strip()}

    confirmed, fresh, shown, status, why, lent = {}, [], set(), [], collections.Counter(), {}
    # Rekod yang sudah ada dahulu, kemudian yang paling pasti: salinannya yang lain tidak ditambah.
    rows.sort(key=lambda r: (not any(i in have for i in r["rekod"].split()), -max([record[i]["confidence"] for i in r["rekod"].split() if i in record], default=0), r["rekod"]))
    for r in rows:
        mine = max((have[i] for i in r["rekod"].split() if i in have), key=lambda p: p["confidence"], default=None)
        if mine:
            hidden = mine["confidence"] < least[mine["area"]] - 1e-9
            twin = hidden and r.get("semak") != "beza" and seen.same(mine, (mine["lat"], mine["lng"]))
            reason, p = ("sudah ada di bawah rekod lain", twin) if twin else ("tersorok, kini dipapar" if hidden else "sudah ada", mine)
            if not twin:
                p = confirmed[p["id"]] = tagged(p | ({"category": r["jenis"], "night": p["night"] or night(f"{p['name']} {r['tanda']}", p["address"])} if r["jenis"] else {}), r)
                if hidden: seen.add(p); shown.add(p["id"])
        else:
            reason, p = judge(r)
            twin = not reason and r.get("semak") != "beza" and seen.same(p, (p["lat"], p["lng"]))
            if twin:
                week = record[r["rekod"].split()[0]].get("week")
                if week and seen.exact(p, twin): lent.setdefault("src-" + twin["id"], week)
                reason, p = "sudah ada di bawah rekod lain", twin
            if not reason: reason, p = "baharu", tagged(p, r); fresh.append(p); seen.add(p); shown.add(p["id"])
        why[reason] += 1
        status.append((reason, r, p or {}))
    result = {"release": a.keluaran, "source": f"Senarai {a.nama}", "confirmed": list(confirmed.values()), "duplicates": [], "shown": sorted(shown), "places": fresh}
    assert len({p["id"] for p in fresh} | set(confirmed)) == len(fresh) + len(confirmed)
    with open(os.path.join(a.keluar, f"senarai-{a.nama}.json"), "w", encoding="utf-8") as f: json.dump(result, f, ensure_ascii=False, separators=(",", ":"))
    with open(os.path.join(a.keluar, f"senarai-{a.nama}.csv"), "w", encoding="utf-8-sig", newline="") as f:
        w = csv.writer(f)
        w.writerow(["status", "nama", "negeri", "kawasan", "jenis", "alamat", "latitude", "longitude", "keyakinan", "id", "rekod", "nama_rekod"])
        safe = lambda v: "'" + v if str(v)[:1] in tuple("=+-@") else v
        for reason, r, p in sorted(status, key=lambda s: s[0]):
            w.writerow([reason, safe(p.get("name", "")), p.get("state", r["negeri"]), p.get("area", ""), p.get("category", ""), safe(p.get("address", "")), p.get("lat", ""), p.get("lng", ""), p.get("confidence", ""), p.get("id", r["rekod"]), r["rekod"].split()[0],
                        safe(clean(((record.get(r["rekod"].split()[0]) or {}).get("names") or {}).get("primary")))])
    if a.osm:
        weeks = {x["id"]: x["week"] for x in record.values() if x.get("week")}
        known = {h["id"]: h for f in a.waktu for h in json.load(open(f, encoding="utf-8"))["places"]}
        found = lent | {"src-" + p["id"]: weeks[p["id"]] for p in fresh if p["id"] in weeks}
        hours = {i: {"id": i, "hours": week, "source": "openstreetmap.org"} for i, week in found.items() if i not in known} | {i: h for i, h in known.items() if h["source"] == "openstreetmap.org"}
        hours = [hours[i] for i in sorted(hours)]
        with open(os.path.join(a.keluar, f"waktu-{a.nama}.json"), "w", encoding="utf-8") as f: json.dump({"release": a.keluaran, "places": hours}, f, separators=(",", ":"))
        print(f"{len(hours)} waktu operasi, termasuk {sum(h['source'] == 'openstreetmap.org' for h in known.values())} yang lama")
    print(f"{len(rows)} lokasi:")
    for reason, n in why.most_common(): print(f"{n:>7}  {reason}")
    for state, n in collections.Counter(p["state"] for p in fresh).most_common(): print(f"{n:>7}  baharu di {state}")


if __name__ == "__main__":
    main()
