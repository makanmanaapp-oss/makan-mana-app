#!/usr/bin/env python3
"""Letakkan senarai cawangan satu rangkaian (fail CSV sendiri) pada peta, di mana-mana negeri di Malaysia.

    python3 own-data/sources/ambil_senarai.py --senarai zus.csv --jenama "ZUS Coffee" --corak "^\\W*zus\\b|\\bzus coffee\\b" \\
        --kedai own-data/sumber/sumber-kedai.json --tempat malaysia.parquet --jenis Kopi --keluar own-data/sumber

CSV: nama, alamat, negeri, sumber (contoh official:zuscoffee.com). Lajur lat dan lng, jika ada, dipakai untuk mengukur
ketepatan sahaja dan TIDAK disimpan, kerana koordinat dalam senarai begini lazimnya disalin daripada Google Maps.
Lokasi datang daripada data terbuka: rekod cawangan itu sendiri, bangunan yang sama, atau nombor berdekatan di jalan yang
sama. Cawangan yang tidak pasti disenaraikan, bukan diteka.

Lajur `titik` = rasmi bermaksud rangkaian itu sendiri yang menyiarkan lat dan lng tersebut (disemak dengan laman mereka,
bukan disalin daripada Google Maps). Hanya titik itu disimpan, selepas disemak dengan alamatnya. `titik` = salah bermaksud pin
rangkaian itu sendiri diketahui salah: ia dan rekod yang menyalinnya tidak dipakai. Senarai begini dianggap
lengkap: rekod lain di tempat yang sama ialah cawangan yang sama, dan dicantumkan. Lajur `rekod_dipilih` (pilihan) ialah id
rekod data terbuka yang dipilih dengan tangan bagi cawangan yang alamatnya tidak cukup.
"""
import argparse, collections, csv, json, os, re, uuid
import numpy as np, pyarrow as pa, pyarrow.compute as pc, pyarrow.parquet as pq
from scipy.spatial import cKDTree
from ambil_cawangan import OFFICIAL, buildings, code, fold, number, same_shop, streets
from ambil_overture import LICENSES, clean
from ambil_waktu import squash
from kawasan import AREA, STATE
from rangkaian import BRANDS

NEAR_POSTCODE = 12_000  # meter: jalan bernama sama di bandar lain tidak dikira.
SAME = 300
WRONG_PIN = 1_500        # Pin rasmi sejauh ini daripada alamatnya sendiri tidak dipercayai...
WRONG_TOWN = 25_000      # ...begitu juga yang sejauh ini daripada poskodnya.
MALL = {"shopping_mall", "shopping_center", "department_store", "hypermarket"}
GENERIC = re.compile(r"((the|aeon|big|mall|shopping|centre|center|plaza|giant|tesco|lotus'?s?|mydin|hypermarket|central|square|city|petronas|petron|shell|caltex|station|stesen|avenue|walk)\W*)+")
VAGUE = re.compile(r"^(zus|coffee|the|at|no|lot|unit|ground|floor|kedai|jalan|jln|taman|tmn|bandar|baru|pusat|perniagaan|business|park|centre|center|mall|plaza|kampung|kg|"
                   r"persiaran|lorong|lebuh|seksyen|section|sek|kuala|kota|bukit|sungai|petronas|petron|shell|caltex|bhp|station|stesen|square|city|residence)$")


# Bukan nama pekan: jalan, mukim, daerah, taman, atau nama negeri itu sendiri.
UNCLEAR = re.compile(r"\b(jalan|jln|mukim|daerah|taman|tmn|lorong|lebuh|lebuh ?raya|kampung|persiaran|lot|km|malaysia|darul|district|bandar diraja)\b|\d|"
                     r"^(johor|kedah|kelantan|melaka|malacca|negeri sembilan|pahang|perak|perlis|pulau pinang|penang|sabah|sarawak|selangor|terengganu|w\.?p\.?.*|wilayah.*)$", re.I)
ALIAS = {"malacca": "Melaka", "malacca town": "Melaka", "penang": "Pulau Pinang", "georgetown": "George Town", "kulai jaya": "Kulai", "bandar alor setar": "Alor Setar",
         "bandar sungai petani": "Sungai Petani", "air keroh": "Ayer Keroh", "perai": "Prai", "genting highland": "Genting Highlands", "air hitam": "Ayer Itam",
         "alor star": "Alor Setar", "kota setar": "Alor Setar", "bandar melaka": "Melaka", "bentung": "Bentong", "bidur": "Bidor", "kulaijaya": "Kulai", "mentekab": "Mentakab", "pontian kechil": "Pontian"}
CITY = {"Kuala Lumpur", "Putrajaya", "Labuan"}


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
        origin = t.select(["id", "sources", "operating_status"]).take(pa.array(self.brand, pa.int64())).to_pylist()
        self.record = dict(zip(self.brand, origin))
        self.town = [clean(x or "") for x in pc.struct_field(first, "locality").to_pylist()]
        self.known = [i for i, x in enumerate(self.town) if 3 <= len(x) <= 30 and not UNCLEAR.search(x) and x.isascii()]
        self.tree = cKDTree(self.m[np.array(self.known, dtype=int)])

    def around(self, at):
        """Nama pekan yang paling banyak dipakai oleh 40 tempat terdekat."""
        names = collections.Counter(self.town[self.known[i]].title() for i in self.tree.query(flat(at), k=40)[1] if i < len(self.known))
        best = names.most_common(1)[0][0]
        return ALIAS.get(best.lower(), best)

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
        # Nombor lot yang sama di jalan yang sama: stesen minyak atau kedai lain di tapak itu.
        mine = {n for n in lots(address) if len(n) >= 4}
        same = [i for s in streets(address) for i in self.road.get(s, []) if mine and mine & lots(self.free[i]) and np.hypot(*(self.m[i] - centre)) <= NEAR_POSTCODE]
        if same and np.hypot(*(self.m[same] - self.m[same[0]]).T).max() <= 150: return tuple(np.median(self.at[same], axis=0)), "lot sama"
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


LOT = re.compile(r"\b(?:lot|ptd?|p\.t\.?)\b[ .]*(?:nos?\b[ .]*)?(\d{3,6})(?!\d)((?:\s*(?:,|&|dan|and)\s*\d{3,6}\b(?! +[a-z]))*)")


def lots(address):
    """'Lot Nos. 5730, 5731 & 5732, Jalan Jelawat' -> {'5730', '5731', '5732'}."""
    return {n for m in LOT.finditer(fold(address)) for n in [m[1], *re.findall(r"\d+", m[2])]}


def alike(z, places, i):
    """Berapa kuat rekod data terbuka ini menyebut cawangan yang sama."""
    text, score = places.text[i], 0
    if streets(z["alamat"]) & streets(places.free[i]):
        score += 2 + (number(z["alamat"]) is not None and number(z["alamat"]) == number(places.free[i]))
    if any(b in text for b in buildings(z["nama"], z["alamat"])): score += 3
    first = re.match(r"(\d{4,6})\b(?! *,? *[a-z]+$)", fold(places.free[i]))  # '5730 Jalan Jelawat' ditulis tanpa perkataan lot.
    if lots(z["alamat"]) & (lots(places.free[i]) | ({first[1]} if first else set())): score += 3
    label = re.sub(r"[ -]+(dt|sf|drive.?thru)$", "", fold(z["cawangan"].split(",")[0]).strip(" .-"))
    want = [w for w in re.findall(r"[a-z0-9]+", label) if w not in z["pekan"] and not VAGUE.match(w)]
    if want and len(label) >= 6 and i in places.says(label): score += 3
    elif len(want) >= 2 and all(re.search(rf"\b{w}\b", text) for w in want): score += 2
    return score


def pinned(z, places, brand_at):
    """Pakai pin yang disiarkan rangkaian itu sendiri, melainkan ia bercanggah dengan alamat cawangan itu."""
    if z.get("titik") != "rasmi": return False
    at = (float(z["lat"]), float(z["lng"]))
    away = lambda to: float(np.hypot(*(flat(at) - to)))
    seen = len(brand_at) and np.hypot(*(brand_at - flat(at)).T).min() <= SAME  # Orang lain pun mencatat cawangan ini di situ.
    z["canggah"] = [round(away(flat(z["teka"]))) if z.get("teka") else None, round(away(z["pusat"])) if z["pusat"] is not None else None]
    if not seen and ((z["canggah"][0] or 0) > WRONG_PIN or (z["canggah"][1] or 0) > WRONG_TOWN): return False
    z["at"], z["cara"] = at, "titik rasmi"
    return True


def copied(z, at):
    """Rekod di atas pin rasmi yang diketahui salah hanyalah salinan pin itu."""
    return z.get("titik") == "salah" and np.hypot(*(flat([float(z["lat"]), float(z["lng"])]) - at)) <= SAME


def same_branch(rows, ours, label, brand):
    """{nombor cawangan: [id rekod kita yang merujuk cawangan itu, terbaik dahulu]}."""
    found, common = collections.defaultdict(list), {w for w, n in collections.Counter(w for o in ours.values() for w in set(re.findall(r"[a-z0-9]+", fold(o["name"])))).items() if n > 0.03 * len(ours) + 2}
    own_words = lambda text: {w for w in re.findall(r"[a-z0-9]+", fold(text)) if len(w) >= 4 and not w.isdigit() and not VAGUE.match(w) and not brand.search(w) and w not in common | {"drive", "thru", "restoran", "malaysia"}}
    for o in ours.values():
        near = sorted((float(np.hypot(*(flat(z["at"]) - flat((o["lat"], o["lng"]))))), n) for n, z in enumerate(rows) if z["at"])
        said = own_words(f"{o['name']} {o['address']}")
        bare = not o["address"] and not own_words(o["name"])  # Hanya nama rangkaian, tanpa alamat: cawangan yang paling dekat.
        d, n = next(((d, n) for d, n in near if d <= 1000 and (bare or said & own_words(rows[n]["cawangan"]) or same_shop(o, label(rows[n]), rows[n]["alamat"], rows[n]["at"]))), (0, None))
        if n is None:  # Pin tersalah tempat: menyalin pin rasmi yang salah, atau nama cawangannya serupa tepat.
            d, n = 9e9, next((n for n, z in enumerate(rows) if z["at"] and (copied(z, flat((o["lat"], o["lng"]))) or len(own_words(z["cawangan"])) and squash(o["name"]) == squash(label(z)))), None)
        if n is not None: found[n].append((d == 9e9, -o["confidence"], d, o["id"]))
    # Yang pertama mengekalkan idnya. Rekod di atas pin yang salah tidak pernah menjadi yang pertama.
    return {n: [None if v[0][0] else v[0][-1], *(i for *_, i in (v if v[0][0] else v[1:]))] for n, v in ((n, sorted(v)) for n, v in found.items())}


def place(rows, places):
    """Isi z['at'], z['cara'] dan z['rekod'] bagi setiap cawangan yang lokasinya pasti."""
    m = places.m[np.array(places.brand, dtype=int)]
    offers, weak, chosen, moved = [], collections.defaultdict(set), [], {}
    for n, z in enumerate(rows):
        centre = places.centre.get(z["poskod"])
        if z.get("rekod_dipilih"):  # Dipilih dengan tangan selepas dilihat.
            chosen.append((n, next(i for i in places.brand if places.record[i]["id"] == z["rekod_dipilih"])))
            z["at"], z["cara"], z["rekod"], z["pusat"] = tuple(places.at[chosen[-1][1]]), "dipilih", chosen[-1][1], centre
            continue
        z["at"], z["cara"], z["rekod"], z["pusat"] = None, "", None, centre
        if centre is None: pinned(z, places, m); continue
        z["teka"], z["cara_teka"] = places.locate(z["cawangan"], z["alamat"], centre)
        if pinned(z, places, m): continue
        around = np.hypot(*(m - centre).T)
        for j in np.flatnonzero(around <= NEAR_POSTCODE):
            i = places.brand[j]
            if copied(z, m[j]): continue
            d = np.hypot(*(m[j] - flat(z["teka"]))) if z["teka"] else None
            score = alike(z, places, i)
            # Alamat sama tetapi jauh daripada bangunannya ialah cawangan lain.
            if d is not None and d > 1500:
                # Lot yang sama pula bermakna cawangan yang sama dengan pin yang salah.
                if z["cara_teka"] == "lot sama" and lots(z["alamat"]) & lots(places.free[i]): moved[n] = i; continue
                # Nombor PT berulang di mukim lain, jadi rekod yang menyebut nama cawangan ini lebih dipercayai.
                if z["cara_teka"] != "lot sama" or score < 3: continue
            if score == 2 and d is None: weak[n].add(i)
            if score >= 3 or d is not None and d <= SAME: offers.append((-score, d if d is not None else 9e9, n, i))
    # Rekod di sebelah pin rasmi milik cawangan itu, bukan cawangan lain yang tiada pin.
    pins = [flat(z["at"]) for z in rows if z["cara"] == "titik rasmi"]
    taken, done = {i for i, p in zip(places.brand, m) if pins and np.hypot(*(np.array(pins) - p).T).min() <= SAME} | {i for _, i in chosen}, {n for n, _ in chosen}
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
    for n, i in moved.items():
        if rows[n]["cara"] == "lot sama" and i not in taken: rows[n]["rekod"] = i
    return rows


def town(address, state):
    m = re.search(r"\b\d{5},? +([^,]+)", address)
    t = clean(re.sub(rf"\([^)]*\)|\b(w\.?p\.?|wilayah persekutuan)\b.*|(?<=\w) {re.escape(state)}$", "", m[1].strip(), flags=re.I)) if m else ""
    t = ALIAS.get(t.lower(), t.title() if t.isupper() else t)
    return t if 3 <= len(t) <= 40 and not re.search(r"\d", t) else state


def main():
    args = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    for name, text in {"senarai": "CSV: nama, alamat, negeri, sumber", "jenama": "nama rangkaian", "corak": "ungkapan nama kedai rangkaian itu",
                       "tempat": "simpanan parquet Overture", "jenis": "jenis makanan", "keluar": "folder hasil"}.items():
        args.add_argument(f"--{name}", required=True, help=text)
    args.add_argument("--kedai", required=True, nargs="+", help="sumber-kedai.json, dan cawangan-rasmi.json jika rangkaian itu ada di situ")
    args.add_argument("--bukan", default="$^", help="ungkapan nama yang bukan cawangan rangkaian itu, contoh kiosk")
    args.add_argument("--keluaran", required=True, help="tarikh senarai, contoh 2026-12-26.0")
    a = args.parse_args()
    brand, slug = re.compile(a.corak, re.I), re.sub(r"\W+", "-", a.jenama.lower())
    rows = list(csv.DictReader(open(a.senarai, encoding="utf-8-sig")))
    never, shops = re.compile(a.bukan, re.I), {}
    for path in a.kedai:
        data = json.load(open(path, encoding="utf-8"))
        shops |= {p["id"]: p for p in data["places"] + data.get("confirmed", [])}
    shops = list(shops.values())
    for z in rows:
        z["poskod"], z["pekan"] = code(z["alamat"]), fold(town(z["alamat"], z["negeri"])).split()
        z["cawangan"] = re.sub(rf"^{re.escape(a.jenama)}\s*[-–]*\s*", "", z["nama"], flags=re.I)
    places = Places(a.tempat, brand)
    place(rows, places)

    ours, nearby = {s["id"]: s for s in shops if brand.search(fold(s["name"])) and not never.search(fold(s["name"]))}, cKDTree(flat([(s["lat"], s["lng"]) for s in shops]))
    ids, spots = list(ours), flat([(s["lat"], s["lng"]) for s in ours.values()]) if ours else None
    fresh, confirmed, lost, used, error = [], [], [], set(), collections.defaultdict(list)
    direct = {places.record[z["rekod"]]["id"] for z in rows if z["rekod"] is not None}  # Rekod yang sudah menjadi milik satu cawangan.
    label = lambda z: f"{a.jenama} {clean(z['cawangan'])}"[:120]
    whole = any(z.get("titik") for z in rows)
    groups = same_branch(rows, ours, label, brand) if whole else {}
    twice = sorted(i for v in groups.values() for i in v[1:])
    for n, z in enumerate(rows):
        if not z["at"]: lost.append(z); continue
        if z.get("lat") and not z.get("titik"): error[z["cara"]].append((float(np.hypot(*(flat(z["at"]) - flat([float(z["lat"]), float(z["lng"])])))), z["nama"]))
        base = {"name": label(z), "address": clean(z["alamat"])[:300], "postcode": z["poskod"], "category": a.jenis, "terms": a.jenama.lower(), "night": ""}
        record = places.record.get(z["rekod"])
        mine = record["id"] if record and record["id"] in ours else None
        if whole: mine = groups.get(n, [None])[0]
        elif not mine and z["negeri"] in STATE.values() and ids:
            d = np.hypot(*(spots - flat(z["at"])).T)
            said = phrases(z["cawangan"]) + phrases(z["alamat"])
            text = lambda j: fold(f"{ours[ids[j]]['name']} {ours[ids[j]]['address']}")
            close = [ids[j] for j in np.argsort(d)[:3] if ids[j] not in used | direct and (d[j] <= 100 or d[j] <= 500 and any(p in text(j) for p in said))]
            mine = close[0] if close else None
        if z["negeri"] in STATE.values():
            votes = collections.Counter(shops[n]["area"] for n in nearby.query(flat(z["at"]), k=15)[1])
            own = AREA.get(z["poskod"])
            area = own if own and votes[own] >= 3 else votes.most_common(1)[0][0]
        else:
            area = z["negeri"] if whole and z["negeri"] in CITY else town(z["alamat"], z["negeri"])
            if whole and UNCLEAR.search(area): area = places.around(z["at"])
        base |= {"area": area, "state": STATE.get(area, z["negeri"])}
        if z["cara"] in ("titik rasmi", "lot sama"): base |= {"lat": round(z["at"][0], 6), "lng": round(z["at"][1], 6)}
        if mine:
            used.add(mine)
            confirmed.append(ours[mine] | base | {"confidence": max(0.9, ours[mine]["confidence"])})
            continue
        base |= {"lat": round(float(z["at"][0]), 6), "lng": round(float(z["at"][1]), 6), "confidence": OFFICIAL}
        licenses = sorted({s["license"] for s in (record or {"sources": []})["sources"] if s.get("license")})
        if licenses and set(licenses) <= LICENSES and record["id"] not in ours:
            fresh.append({"id": record["id"]} | base | {"dataset": next((s["dataset"] for s in record["sources"] if s["dataset"] != "Overture"), "Overture"), "license": " AND ".join(licenses)})
        else:
            fresh.append({"id": str(uuid.uuid5(uuid.NAMESPACE_URL, f"{z['sumber']}/{fold(z['nama'])}|{fold(z['alamat'])}"))} | base | {"dataset": z["sumber"] if z["sumber"].startswith("official:") else f"list:{slug}",
                                                                                              "license": "Owner-List" if not z["sumber"].startswith("official:") else "CC0-1.0" if BRANDS.get(a.jenama, [None] * 4)[3] else "Official-Site"})
    assert len({x["id"] for x in fresh + confirmed}) == len(fresh + confirmed)
    with open(os.path.join(a.keluar, f"senarai-{slug}.json"), "w", encoding="utf-8") as f:
        json.dump({"release": a.keluaran, "source": f"Senarai {a.jenama}", "confirmed": confirmed, "duplicates": twice, "places": fresh}, f, ensure_ascii=False, separators=(",", ":"))
    with open(os.path.join(a.keluar, f"senarai-{slug}.csv"), "w", encoding="utf-8-sig", newline="") as f:
        w = csv.writer(f)
        w.writerow(["status", "nama", "negeri", "kawasan", "alamat", "poskod", "latitude", "longitude", "sumber", "id"])
        safe = lambda v: "'" + v if str(v)[:1] in tuple("=+-@") else v
        for status, group in (("sudah ada", confirmed), ("baharu", fresh)):
            for x in group: w.writerow([status, safe(x["name"]), x["state"], x["area"], safe(x["address"]), x["postcode"], x["lat"], x["lng"], x["dataset"], x["id"]])
        for z in lost: w.writerow(["lokasi tidak pasti", safe(z["nama"]), z["negeri"], "", safe(z["alamat"]), z["poskod"], "", "", z["sumber"], ""])
    print(f"{len(rows)} cawangan: {len(confirmed)} sudah ada, {len(fresh)} baharu, {len(lost)} lokasi tidak pasti; {len(twice)} rekod berganda dicantum")
    print("cara:", dict(collections.Counter(z["cara"] or "tidak pasti" for z in rows)))
    for how, e in error.items():
        d = sorted(e)
        print(f"  '{how}': {len(d)} ujian, separuh dalam {d[len(d) // 2][0]:.0f} m, 90% dalam {d[int(len(d) * .9)][0]:.0f} m, lebih 1 km: {sum(x > 1000 for x, _ in d)}")
    return rows, error


if __name__ == "__main__":
    main()
