#!/usr/bin/env python3
"""Letakkan senarai cawangan satu rangkaian (fail CSV sendiri) pada peta, di mana-mana negeri di Semenanjung.

    python3 own-data/sources/ambil_senarai.py --senarai zus.csv --jenama "ZUS Coffee" --corak "^\\W*zus\\b|\\bzus coffee\\b" \\
        --kedai own-data/sumber/sumber-kedai.json --tempat semenanjung.parquet --jenis Kopi --keluar own-data/sumber

CSV: nama, alamat, negeri, sumber (contoh official:zuscoffee.com). Lajur lat dan lng, jika ada, dipakai untuk mengukur
ketepatan sahaja dan TIDAK disimpan, kerana koordinat dalam senarai begini lazimnya disalin daripada Google Maps.
Lokasi datang daripada data terbuka: rekod cawangan itu sendiri, bangunan yang sama, atau nombor berdekatan di jalan yang
sama. Cawangan yang tidak pasti disenaraikan, bukan diteka.
"""
import argparse, collections, csv, json, os, re, uuid
import numpy as np, pyarrow.compute as pc, pyarrow.parquet as pq
from scipy.spatial import cKDTree
from ambil_cawangan import OFFICIAL, buildings, code, fold, number, streets
from ambil_overture import LICENSES, clean
from kawasan import AREA, STATE

NEAR_POSTCODE = 12_000  # meter: jalan bernama sama di bandar lain tidak dikira.
SAME = 300
MALL = {"shopping_mall", "shopping_center", "department_store", "hypermarket"}
GENERIC = re.compile(r"((the|aeon|big|mall|shopping|centre|center|plaza|giant|tesco|lotus'?s?|mydin|hypermarket|central|square|city|petronas|petron|shell|caltex|station|stesen|avenue|walk)\W*)+")
VAGUE = re.compile(r"^(zus|coffee|the|at|no|lot|unit|ground|floor|kedai|jalan|jln|taman|tmn|bandar|baru|pusat|perniagaan|business|park|centre|center|mall|plaza|kampung|kg|"
                   r"persiaran|lorong|lebuh|seksyen|section|sek|kuala|kota|bukit|sungai|petronas|petron|shell|caltex|bhp|station|stesen|square|city|residence)$")


def flat(at): return np.asarray(at) * [111_200, 110_900]


class Places:
    def __init__(self, path, brand):
        t = pq.read_table(path)
        get = lambda c, n: pc.struct_field(t[c], n)
        first = pc.list_element(pc.if_else(pc.equal(pc.list_value_length(t["addresses"]), 0), None, t["addresses"]), 0)
        self.name = [fold(n) for n in get("names", "primary").to_pylist()]
        self.free = [x or "" for x in pc.struct_field(first, "freeform").to_pylist()]
        self.at = np.column_stack([get("bbox", "ymin").to_numpy(), get("bbox", "xmin").to_numpy()]).astype(float)
        self.m, self.sure = flat(self.at), t["confidence"].to_numpy() >= 0.5
        self.code = [p if re.fullmatch(r"\d{5}", p or "") else code(f) for p, f in zip(pc.struct_field(first, "postcode").to_pylist(), self.free)]
        kind = get("taxonomy", "primary").to_pylist()
        self.brand = [i for i, n in enumerate(self.name) if brand.search(n)]
        mine = set(self.brand)
        by = collections.defaultdict(list)
        for i, c in enumerate(self.code):
            if c: by[c].append(i)
        self.centre = {c: np.median(self.m[v], axis=0) for c, v in by.items() if len(v) >= 5}
        self.road = collections.defaultdict(list)
        for i, f in enumerate(self.free):
            if self.sure[i] and f and i not in mine:
                for s in streets(f): self.road[s].append(i)
        self.text = [f"{n} | {fold(f)}" for n, f in zip(self.name, self.free)]
        self.whole = "\n".join(self.text)
        self.starts = np.cumsum([0] + [len(x) + 1 for x in self.text])
        self.said = {}
        generic = re.compile(r"^(the |aeon|aeon big|giant|lotus'?s?|tesco|mydin|econsave|jaya grocer|village grocer|nsk|mall|plaza|shopping (mall|centre)|.{0,5})$")
        self.malls = sorted({self.name[i] for i, k in enumerate(kind) if k in MALL and not generic.match(self.name[i])}, key=len, reverse=True)
        origin = t.select(["id", "sources", "operating_status"]).take(self.brand).to_pylist()
        self.record = dict(zip(self.brand, origin))

    def says(self, phrase):
        """Tempat yang nama atau alamatnya mengandungi frasa ini."""
        if phrase not in self.said:
            hits, at, end = [], self.whole.find(phrase), len(phrase)
            while at >= 0:  # str.find jauh lebih laju daripada regex bagi teks sebesar ini.
                if not self.whole[at - 1:at].isalnum() and not self.whole[at + end:at + end + 1].isalnum(): hits.append(at)
                at = self.whole.find(phrase, at + 1)
            self.said[phrase] = set((np.searchsorted(self.starts, hits, "right") - 1).tolist()) if hits else set()
        return self.said[phrase]

    def middle(self, found, centre, spread):
        """Titik tengah jika sekurang-kurangnya tiga tempat bersetuju dalam `spread` meter."""
        found = [i for i in found if np.hypot(*(self.m[i] - centre)) <= NEAR_POSTCODE and i not in self.record]
        if len(found) < 3: return None
        mid = np.median(self.at[found], axis=0)
        far = np.hypot(*(flat(self.at[found]) - flat(mid)).T)
        return tuple(mid) if np.quantile(far, 0.7) <= spread else None

    def locate(self, label, address, centre):
        text, no = fold(f"{label} {address}"), number(address)
        for b in [m for m in self.malls if m in text and re.search(rf"\b{re.escape(m)}\b", text)][:3] + buildings(label, address):
            if GENERIC.fullmatch(b): continue
            at = self.middle(self.says(b), centre, 200)
            if at: return at, "bangunan"
        for s in sorted(streets(address), key=lambda s: ("/" not in s, -len(s))):
            on = self.road.get(s, [])
            if no is not None:
                at = self.middle([i for i in on if (n := number(self.free[i])) is not None and abs(n - no) <= 8], centre, 90)
                if at: return at, "nombor berdekatan"
            at = self.middle(on, centre, 130)
            if at: return at, "jalan pendek"
        # Nama kompleks, hospital, kondominium atau pusat niaga kecil: diterima hanya jika semua yang menyebutnya duduk rapat.
        for p in dict.fromkeys(phrases(label) + phrases(address)):
            at = self.middle(self.says(p), centre, 150)
            if at: return at, "nama tempat"
        return None, ""


def phrases(text):
    """Bahagian alamat yang cukup khusus untuk dicari: 'plaza damas', 'netizen residensi'."""
    parts = [re.sub(r"^(the|at|@|no\.?|lot|unit)\s+|\b\d{5}\b.*$|[()\"]", "", p.strip(" .-")).strip(" .-") for p in re.split(r"[,;()@|]| - ", fold(text))]
    return [p for p in parts if len(p) >= 8 and " " in p and any(not VAGUE.match(w) and not w.isdigit() for w in p.split())
            and not re.match(r"(lot|unit|level|ground|first|tingkat|block|blok|bandar|mukim|daerah|wilayah|kuala|pekan|pulau|negeri|jalan|jln|persiaran|lorong|lebuh\w*|kg|kampung)\b", p)]


def alike(z, places, i):
    """Berapa kuat rekod data terbuka ini menyebut cawangan yang sama."""
    text, score = places.text[i], 0
    if streets(z["alamat"]) & streets(places.free[i]):
        score += 2 + (number(z["alamat"]) is not None and number(z["alamat"]) == number(places.free[i]))
    if any(b in text for b in buildings(z["nama"], z["alamat"])): score += 3
    label = fold(z["cawangan"].split(",")[0]).strip(" .-")
    want = [w for w in re.findall(r"[a-z0-9]+", label) if w not in z["pekan"] and not VAGUE.match(w)]
    if want and len(label) >= 6 and i in places.says(label): score += 3
    elif len(want) >= 2 and all(re.search(rf"\b{w}\b", text) for w in want): score += 2
    return score


def place(rows, places):
    """Isi z['at'], z['cara'] dan z['rekod'] bagi setiap cawangan yang lokasinya pasti."""
    m = places.m[places.brand]
    offers, weak = [], collections.defaultdict(set)
    for n, z in enumerate(rows):
        centre = places.centre.get(z["poskod"])
        z["at"], z["cara"], z["rekod"], z["pusat"] = None, "", None, centre
        if centre is None: continue
        z["teka"], z["cara_teka"] = places.locate(z["cawangan"], z["alamat"], centre)
        around = np.hypot(*(m - centre).T)
        for j in np.flatnonzero(around <= NEAR_POSTCODE):
            i = places.brand[j]
            d = np.hypot(*(m[j] - flat(z["teka"]))) if z["teka"] else None
            score = alike(z, places, i)
            # Alamat sama tetapi jauh daripada bangunannya ialah cawangan lain.
            if d is not None and d > 1500: continue
            if score == 2 and d is None: weak[n].add(i)
            if score >= 3 or d is not None and d <= SAME: offers.append((-score, d if d is not None else 9e9, n, i))
    taken, done = set(), set()
    for score, _, n, i in sorted(offers):
        if n in done or i in taken: continue
        done.add(n); taken.add(i)
        rows[n] |= {"at": tuple(places.at[i]), "cara": "rekod terbuka", "rekod": i}
    # Jalan yang sama tanpa nombor yang sama: diterima hanya jika tiada pilihan lain di kedua-dua pihak.
    weak = {n: w - taken for n, w in weak.items() if n not in done and not rows[n]["teka"]}
    for n, w in weak.items():
        if len(w) != 1 or any(w & v for m, v in weak.items() if m != n): continue
        i = next(iter(w))
        taken.add(i)
        rows[n] |= {"at": tuple(places.at[i]), "cara": "rekod di jalan sama", "rekod": i}
    # Pekan kecil: satu cawangan sahaja dalam senarai dan satu rekod sahaja dalam poskod itu.
    left = collections.defaultdict(list)
    for n, z in enumerate(rows):
        if not buildings(z["cawangan"], z["alamat"]): left[z["poskod"]].append(n)
    for c, group in left.items():
        free = [i for i in places.brand if places.code[i] == c and c in places.centre and np.hypot(*(places.m[i] - places.centre[c])) <= NEAR_POSTCODE]
        if len(group) == 1 and len(free) == 1 and free[0] not in taken and rows[group[0]]["at"] is None:
            rows[group[0]] |= {"at": tuple(places.at[free[0]]), "cara": "satu-satunya di poskod", "rekod": free[0]}
            taken.add(free[0])
    for z in rows:
        if z["at"] is None and z.get("teka"): z["at"], z["cara"] = z["teka"], z["cara_teka"]
    return rows


def town(address, state):
    m = re.search(r"\b\d{5},? +([^,]+)", address)
    t = clean(re.sub(rf"\([^)]*\)|\b(w\.?p\.?|wilayah persekutuan)\b.*|(?<=\w) {re.escape(state)}$", "", m[1].strip(), flags=re.I)) if m else ""
    t = {"malacca": "Melaka", "penang": "Pulau Pinang"}.get(t.lower(), t.title() if t.isupper() else t)
    return t if 3 <= len(t) <= 40 and not re.search(r"\d", t) else state


def main():
    args = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    for name, text in {"senarai": "CSV: nama, alamat, negeri, sumber", "jenama": "nama rangkaian", "corak": "ungkapan nama kedai rangkaian itu", "kedai": "sumber-kedai.json",
                       "tempat": "simpanan parquet Overture", "jenis": "jenis makanan", "keluar": "folder hasil"}.items():
        args.add_argument(f"--{name}", required=True, help=text)
    args.add_argument("--keluaran", required=True, help="tarikh senarai, contoh 2026-12-26.0")
    a = args.parse_args()
    brand, slug = re.compile(a.corak, re.I), re.sub(r"\W+", "-", a.jenama.lower())
    rows = list(csv.DictReader(open(a.senarai, encoding="utf-8-sig")))
    shops = json.load(open(a.kedai, encoding="utf-8"))["places"]
    for z in rows:
        z["poskod"], z["pekan"] = code(z["alamat"]), fold(town(z["alamat"], z["negeri"])).split()
        z["cawangan"] = re.sub(rf"^{re.escape(a.jenama)}\s*[-–]*\s*", "", z["nama"], flags=re.I)
    places = Places(a.tempat, brand)
    place(rows, places)

    ours, nearby = {s["id"]: s for s in shops if brand.search(fold(s["name"]))}, cKDTree(flat([(s["lat"], s["lng"]) for s in shops]))
    ids, spots = list(ours), flat([(s["lat"], s["lng"]) for s in ours.values()]) if ours else None
    fresh, confirmed, lost, used, error = [], [], [], set(), collections.defaultdict(list)
    direct = {places.record[z["rekod"]]["id"] for z in rows if z["rekod"] is not None}  # Rekod yang sudah menjadi milik satu cawangan.
    for z in rows:
        if not z["at"]: lost.append(z); continue
        if z.get("lat"): error[z["cara"]].append((float(np.hypot(*(flat(z["at"]) - flat([float(z["lat"]), float(z["lng"])])))), z["nama"]))
        called = f"{a.jenama} {clean(z['cawangan'])}"[:120]
        base = {"name": called, "address": clean(z["alamat"])[:300], "postcode": z["poskod"], "category": a.jenis, "terms": a.jenama.lower(), "night": ""}
        record = places.record.get(z["rekod"])
        mine = record["id"] if record and record["id"] in ours else None
        if not mine and z["negeri"] in STATE.values() and ids:
            d = np.hypot(*(spots - flat(z["at"])).T)
            said = phrases(z["cawangan"]) + phrases(z["alamat"])
            text = lambda j: fold(f"{ours[ids[j]]['name']} {ours[ids[j]]['address']}")
            close = [ids[j] for j in np.argsort(d)[:3] if ids[j] not in used | direct and (d[j] <= 100 or d[j] <= 500 and any(p in text(j) for p in said))]
            mine = close[0] if close else None
        if z["negeri"] in STATE.values():
            votes = collections.Counter(shops[n]["area"] for n in nearby.query(flat(z["at"]), k=15)[1])
            own = AREA.get(z["poskod"])
            area = own if own and votes[own] >= 3 else votes.most_common(1)[0][0]
        else: area = town(z["alamat"], z["negeri"])
        base |= {"area": area, "state": STATE.get(area, z["negeri"])}
        if mine:
            used.add(mine)
            confirmed.append(ours[mine] | base | {"confidence": max(0.9, ours[mine]["confidence"])})
            continue
        base |= {"lat": round(float(z["at"][0]), 6), "lng": round(float(z["at"][1]), 6), "confidence": OFFICIAL}
        licenses = sorted({s["license"] for s in (record or {"sources": []})["sources"] if s.get("license")})
        if licenses and set(licenses) <= LICENSES:
            fresh.append({"id": record["id"]} | base | {"dataset": next((s["dataset"] for s in record["sources"] if s["dataset"] != "Overture"), "Overture"), "license": " AND ".join(licenses)})
        else:
            fresh.append({"id": str(uuid.uuid5(uuid.NAMESPACE_URL, f"{z['sumber']}/{fold(z['nama'])}|{fold(z['alamat'])}"))} | base | {"dataset": z["sumber"] if z["sumber"].startswith("official:") else f"list:{slug}",
                                                                                              "license": "Official-Site" if z["sumber"].startswith("official:") else "Owner-List"})
    assert len({x["id"] for x in fresh + confirmed}) == len(fresh + confirmed)
    with open(os.path.join(a.keluar, f"senarai-{slug}.json"), "w", encoding="utf-8") as f:
        json.dump({"release": a.keluaran, "source": f"Senarai {a.jenama}", "confirmed": confirmed, "places": fresh}, f, ensure_ascii=False, separators=(",", ":"))
    with open(os.path.join(a.keluar, f"senarai-{slug}.csv"), "w", encoding="utf-8-sig", newline="") as f:
        w = csv.writer(f)
        w.writerow(["status", "nama", "negeri", "kawasan", "alamat", "poskod", "latitude", "longitude", "sumber", "id"])
        safe = lambda v: "'" + v if str(v)[:1] in tuple("=+-@") else v
        for status, group in (("sudah ada", confirmed), ("baharu", fresh)):
            for x in group: w.writerow([status, safe(x["name"]), x["state"], x["area"], safe(x["address"]), x["postcode"], x["lat"], x["lng"], x["dataset"], x["id"]])
        for z in lost: w.writerow(["lokasi tidak pasti", safe(z["nama"]), z["negeri"], "", safe(z["alamat"]), z["poskod"], "", "", z["sumber"], ""])
    print(f"{len(rows)} cawangan: {len(confirmed)} sudah ada, {len(fresh)} baharu, {len(lost)} lokasi tidak pasti")
    print("cara:", dict(collections.Counter(z["cara"] or "tidak pasti" for z in rows)))
    for how, e in error.items():
        d = sorted(e)
        print(f"  '{how}': {len(d)} ujian, separuh dalam {d[len(d) // 2][0]:.0f} m, 90% dalam {d[int(len(d) * .9)][0]:.0f} m, lebih 1 km: {sum(x > 1000 for x, _ in d)}")
    return rows, error


if __name__ == "__main__":
    main()
