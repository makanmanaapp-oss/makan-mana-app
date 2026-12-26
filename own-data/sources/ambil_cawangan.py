#!/usr/bin/env python3
"""Cari cawangan rangkaian restoran yang belum ada dalam senarai kedai sumber kita.

    python3 own-data/sources/ambil_cawangan.py --kedai own-data/sumber/sumber-kedai.json \\
        --tempat places.parquet --keluar own-data/sumber

Senarai cawangan datang daripada laman rasmi (rangkaian.py). `places.parquet` ialah simpanan ambil_overture.py;
ia digunakan untuk mencari lokasi alamat yang tiada koordinat, melalui tempat lain di jalan atau pusat beli-belah
yang sama. Tiada data Google. Cawangan yang lokasinya tidak pasti ditinggalkan dan disenaraikan, bukan diteka.
"""
import argparse, collections, csv, html, json, os, re, sys, unicodedata, uuid
import numpy as np, pyarrow.parquet as pq
from scipy.spatial import cKDTree
import rangkaian
from ambil_overture import COLUMNS, clean
from ambil_waktu import match, metres
from kawasan import AREA, OTHER, SAYS, STATE, own_area

SAME_SHOP = 250     # Jenama sama sedekat ini (meter) ialah cawangan yang sama.
SHOWN = 0.6         # Kedai di bawah keyakinan ini tidak dipapar pada peta.
OFFICIAL = 0.95     # Keyakinan bagi cawangan yang ada dalam senarai rasmi rangkaian itu sendiri.
STREET = re.compile(r"\b(?:jalan|jln|jl|persiaran|psn|lebuhraya|lebuh|lorong|lrg)\b\.? *([^,;]+?)(?=,|;| taman | bandar | seksyen | section | \d{5}\b|$)")


def fold(text):
    return re.sub(r"\s+", " ", unicodedata.normalize("NFKD", text or "").encode("ascii", "ignore").decode().lower()).strip()


def streets(address):
    """'No. 5, Jalan Plumbum R7/R, Seksyen 7' -> {'plumbum7/r'}. 'SS 2/64' dan 'Jalan SS2/64' sama."""
    text, found = fold(address), set()
    for m in STREET.finditer(text):
        code = re.search(r"^([a-z]+).*?(\d+[a-z]?) ?/ ?([a-z0-9]+)", m[1])
        found.add(code[1] + code[2] + "/" + code[3] if code else re.sub(r"[^a-z0-9]", "", m[1]))
    found |= {re.sub(r" ", "", m[0]) for m in re.finditer(r"\b(?:ss|pju|pjs) ?\d+[a-z]?/\d+[a-z]?\b", text)}
    return {f for f in found if len(f) >= 4 and not f.isdigit()}


BUILDING = re.compile(r"\b(mall|shopping|plaza|centre|center|hypermarket|lotus'?s?|giant|aeon|square|petronas|shell|caltex|petron|bhp\w*|station|stesen|"
                      r"avenue|walk|gallery|labs|empire|curve|starling|fresco|capitol|alfresco)\b")


def buildings(name, address):
    """Bahagian alamat yang menamakan bangunan: 'IOI Mall Puchong', 'Petronas Kota Damansara'."""
    parts = [re.sub(r"\b(\d{5}|no\.? ?\d+\w*|selangor|malaysia|station|stesen)\b.*$|^(the|at) ", "", p.strip(" .-")).strip(" .-")
             for p in re.split(r"[,;()@|]| - ", fold(address))]
    parts = [re.sub(r"(\b(shopping (centre|center|mall|gallery)|mall)\b).*", r"\1", p) for p in parts]
    return [p for p in parts if len(p) >= 8 and " " in p and BUILDING.search(p) and not re.match(r"(lot|unit|level|ground|first|jalan|jln|persiaran|kawasan|km)\b", p)]


KEEP = {"dt", "ss2", "pj", "kl", "aeon", "ioi", "ttdi", "uitm", "lrt", "mrt", "bhp", "ipc", "sacc", "tsb", "vsq", "obr", "msu", "nsk", "sb", "pkns", "us", "kfc", "chagee"}


def title(brand, name, pattern):
    """'BANDAR UTAMA/ONE UTAMA' bagi KFC -> 'KFC Bandar Utama/One Utama'."""
    brand = {"Coffee Bean": "The Coffee Bean & Tea Leaf"}.get(brand, brand)
    rest = re.sub(rf"^(the )?({pattern}|{re.escape(brand)})\S*( &)?( coffee)?( donuts & coffee)?", "", clean(name).replace("’", "'"), flags=re.I).strip(" -–,&")
    if sum(c.isupper() for c in rest) > 0.7 * sum(c.isalpha() for c in rest): rest = rest.title().replace("'S", "'s")
    rest = re.sub(r"[A-Za-z0-9]+", lambda m: m[0].upper() if m[0].lower() in KEEP else m[0], re.sub(r",? (selangor|negeri sembilan|terengganu|kelantan)$", "", rest, flags=re.I))
    return f"{ {'Big Apple': 'Big Apple Donuts & Coffee', 'Bask Bear': 'Bask Bear Coffee'}.get(brand, brand)} {rest}".strip()[:120]


def code(text):
    """Poskod, bukan nombor lot seperti 'PT 46622'. Yang terakhir dalam alamat."""
    found = [m[0] for m in re.finditer(r"\b\d{5}\b", text) if not re.search(r"\b(lot|pt|p\.t|hs|hsd|hs\(d\)|no|gm|lama)\b[\W\d]*$", text[:m.start()], re.I)]
    return found[-1] if found else ""


def number(address):
    m = re.match(r"\D{0,12}?(\d{1,3})(?!\d)", fold(address))
    return int(m[1]) if m else None


def same_shop(ours, name, address, at):
    """Cawangan ini sudah ada dalam senarai kita: sangat dekat, atau dekat dan bernama/berbangunan sama."""
    d, text, inside = metres((ours["lat"], ours["lng"]), at), fold(f"{ours['name']} {ours['address']}"), buildings(name, address)
    return d <= SAME_SHOP or d <= 300 and not inside or d <= 700 and (fold(ours["name"]) == fold(name) or any(b in text for b in inside))


class Map:
    """Tempat dalam data terbuka, dicari mengikut jalan dan mengikut bangunan."""

    def __init__(self, path, branches):
        rows = pq.read_table(path, columns=COLUMNS).to_pylist()
        # Cawangan rasmi yang ada titik turut membantu: Kenangan di IOI Mall Puchong menunjukkan di mana Tealive di mall yang sama.
        rows += [{"bbox": {"ymin": b["at"][0], "xmin": b["at"][1]}, "names": {"primary": b["name"]}, "confidence": 1, "taxonomy": None,
                  "addresses": [{"freeform": b["address"]}], "of": b["brand"]} for b in branches if b["at"]]
        self.of = [r.get("of") for r in rows]
        self.xy = np.array([(r["bbox"]["ymin"], r["bbox"]["xmin"]) for r in rows])
        self.road, self.text, own, malls = collections.defaultdict(list), [], [], collections.defaultdict(list)
        for i, r in enumerate(rows):
            a, name = (r["addresses"] or [{}])[0], (r["names"] or {}).get("primary") or ""
            free = a.get("freeform") or ""
            own.append(own_area(a, a.get("postcode") if re.fullmatch(r"\d{5}", a.get("postcode") or "") else code(free)))
            self.text.append(fold(f"{name} | {free}"))
            if r["confidence"] < 0.5: continue
            for s in streets(free): self.road[s].append((i, number(free)))
            if (r["taxonomy"] or {}).get("primary") in ("shopping_mall", "shopping_center", "department_store", "hypermarket", "supermarket"):
                malls[fold(clean(name))].append(i)
        known = [i for i, o in enumerate(own) if o]
        self.label, self.near = [own[i] for i in known], cKDTree(self.xy[known])
        self.around = [collections.Counter(self.label[n] for n in five).most_common(1)[0][0] for five in self.near.query(self.xy, k=5)[1]]
        self.whole, self.homes = "\n".join(self.text), {}
        self.starts = np.cumsum([0] + [len(t) + 1 for t in self.text])
        generic = re.compile(r"^(the |aeon|giant|lotus'?s?|tesco|mydin|econsave|jaya grocer|village grocer|nsk|99 speedmart|speedmart|mall|shopping (mall|centre))$")
        malls = {n for n in malls if len(n) >= 6 and not generic.match(n)}
        self.malls = sorted(malls | {m for n in malls if len(m := re.sub(r" (shopping )?(centre|center|mall|gallery|complex)$", "", n)) >= 6}, key=len, reverse=True)

    def middle(self, found, spread):
        """Titik tengah, jika sekurang-kurangnya tiga tempat bersetuju dalam jarak `spread` meter (70% daripadanya)."""
        found = [i for i in found if self.of[i] is None or self.of[i] != self.asking]  # Jangan ukur dengan jawapannya sendiri.
        if len(found) < 3: return None
        p = self.xy[found]
        mid = np.median(p, axis=0)
        far = np.hypot(*((p - mid) * [111200, 111000]).T)
        return (float(mid[0]), float(mid[1])) if np.quantile(far, 0.7) <= spread or len(found) >= 12 and np.quantile(far, 0.5) <= spread else None

    def area(self, at, own):
        """Kawasan mengikut 15 tempat berdekatan; poskod sendiri menang di sempadan."""
        votes = collections.Counter(self.label[n] for n in self.near.query(at, k=15)[1])
        return AREA[own] if own and votes[AREA[own]] >= 3 else votes.most_common(1)[0][0]

    def locate(self, name, address, brand=None):
        """(titik, cara) daripada nombor rumah berdekatan di jalan sama, bangunan sama, atau jalan yang pendek."""
        own, self.asking = code(address), brand
        text, no = fold(f"{name} {address}"), number(address)
        named = [m for m in self.malls if m in text and re.search(rf"\b{re.escape(m)}\b", text)][:3]  # Nama terpanjang dahulu.
        for building in named + buildings(name, address):
            if (building, brand) not in self.homes:
                spots = [m.start() for m in re.finditer(re.escape(building), self.whole)]
                self.homes[building, brand] = self.middle(sorted(set(np.searchsorted(self.starts, spots, "right") - 1)), 200)
            if self.homes[building, brand]: return self.homes[building, brand], "bangunan"
        for s in sorted(streets(address), key=lambda s: ("/" not in s, -len(s))):
            on = [(i, n) for i, n in self.road.get(s, []) if not own or AREA.get(own, OTHER) in (OTHER, self.around[i])]
            if no is not None:
                close = [i for i, n in on if n is not None and abs(n - no) <= 8]
                at = self.middle(close, 90)
                if at: return at, "nombor berdekatan"
            at = self.middle([i for i, _ in on], 130)
            if at: return at, "jalan pendek"
        return None, None


def find(shops, branches, where):
    """(cawangan baharu, kedai kita yang disahkan, tidak dapat diletakkan, ukuran ketepatan lokasi)."""
    fresh, sure, lost, error = [], {}, [], []
    for brand, (name, never, site, _, kind) in rangkaian.BRANDS.items():
        ours = [s for s in shops if re.search(name, s["name"], re.I) and not re.search(never, s["name"], re.I)]
        theirs = [b for b in branches if b["brand"] == brand]
        pairs, taken = collections.defaultdict(list), set()
        for o, t, _, _ in match(ours, theirs): pairs[id(t)].append(o)
        for t in theirs:
            text = f"{t['name']} {t['address']}"
            own = code(t["address"])
            away, own = own and own not in AREA, own if own in AREA else ""
            # Alamatnya sendiri mesti menyebut kawasan kita; titik pada laman rasmi pun kadang-kadang tersalah negeri.
            if not own and not re.search(r"\bselangor\b", text, re.I) and not any(p.search(text) for p in SAYS.values()): continue
            guess, how = where.locate(t["name"], t["address"], brand)
            at = t["at"]
            if at and guess: error.append((metres(at, guess), how, t))
            # Titik mereka jauh daripada alamat mereka sendiri: percayai alamat.
            if at and guess and metres(at, guess) > 1500: at = guess
            if not at: at, how = guess, how
            else: how = "titik rasmi"
            # Alamat yang serupa tetapi jauh ialah cawangan lain.
            for o in pairs[id(t)]:
                d = metres((o["lat"], o["lng"]), at) if at else None
                if d is not None and d <= 400 or any("/" in x for x in streets(t["address"]) & streets(o["address"])): sure[o["id"]] = (brand, t)
                # Rekod lemah yang tidak dapat disahkan tidak dipapar, jadi ia tidak boleh menutup cawangan sebenar.
                if (d is None or d <= 1000) and (o["confidence"] >= SHOWN or o["id"] in sure): taken.add(id(t))
            if id(t) in taken: continue
            if not at:
                if own or any(p.search(text) for p in SAYS.values()): lost.append(t)
                continue
            area = where.area(at, own)
            if area == OTHER or away and not SAYS[area].search(text): continue
            called = title(brand, t["name"], name)
            near = [o for o in ours if same_shop(o, called, t["address"], at) and (o["confidence"] >= SHOWN or metres((o["lat"], o["lng"]), at) <= 60)]
            if near:
                if all(o["confidence"] < SHOWN for o in near): sure[near[0]["id"]] = (brand, t)
                continue
            if any(f["_"][0] == brand and metres((f["lat"], f["lng"]), at) <= 60 for f in fresh): continue
            address = clean(html.unescape(t["address"]))
            if address in STATE.values(): address = title("", t["name"], name)
            elif address.lower().startswith(t["name"].lower() + " "): address = address[len(t["name"]):].strip(" ,")
            fresh.append({"id": str(uuid.uuid5(uuid.NAMESPACE_URL, f"https://{site}/{fold(t['name'])}|{fold(t['address'])}")), "name": called,
                          "address": address[:300], "area": area, "state": STATE[area], "postcode": own,
                          "lat": round(at[0], 6), "lng": round(at[1], 6), "category": kind, "terms": brand.lower(), "confidence": OFFICIAL,
                          "dataset": f"official:{site}", "license": "CC0-1.0" if rangkaian.BRANDS[brand][3] else "Official-Site", "_": (brand, how, t["name"])})
    return fresh, sure, lost, error


def main():
    args = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    args.add_argument("--kedai", required=True, help="sumber-kedai.json")
    args.add_argument("--tempat", required=True, help="simpanan parquet daripada ambil_overture.py")
    args.add_argument("--keluar", required=True, help="folder hasil")
    args.add_argument("--larian", default="", help="larian All The Places; kosong = terbaru")
    args.add_argument("--simpan", default="", help="folder simpanan halaman untuk ulangan")
    a = args.parse_args()
    rangkaian.CACHE = a.simpan
    if a.simpan: os.makedirs(a.simpan, exist_ok=True)
    run = a.larian or rangkaian.latest_run()
    data = json.load(open(a.kedai, encoding="utf-8"))
    branches = rangkaian.everything(run)
    if not branches: sys.exit("Tiada cawangan dibaca.")
    where = Map(a.tempat, branches)
    fresh, sure, lost, error = find(data["places"], branches, where)
    raised = []
    for s in data["places"]:
        if s["id"] not in sure or s["confidence"] >= SHOWN: continue
        address = clean(sure[s["id"]][1]["address"])[:300]
        own = code(address) if code(address) in AREA else ""
        raised.append(s | {"confidence": 0.9, "address": address, "postcode": own, "area": where.area((s["lat"], s["lng"]), own)})
    raised = [r | {"state": STATE[r["area"]]} for r in raised if r["area"] != OTHER]

    os.makedirs(a.keluar, exist_ok=True)
    fresh.sort(key=lambda f: (f["_"][0], f["area"], f["id"]))
    with open(os.path.join(a.keluar, "cawangan-rasmi.json"), "w", encoding="utf-8") as f:
        json.dump({"release": f"{run[:10]}.0", "source": "Laman rasmi rangkaian", "confirmed": raised,
                   "places": [{k: v for k, v in x.items() if k != "_"} for x in fresh]}, f, ensure_ascii=False, separators=(",", ":"))
    with open(os.path.join(a.keluar, "cawangan-rasmi.csv"), "w", encoding="utf-8-sig", newline="") as f:
        w = csv.writer(f)
        w.writerow(["status", "jenama", "cawangan", "kawasan", "alamat", "poskod", "latitude", "longitude", "cara_lokasi", "sumber", "id"])
        safe = lambda v: "'" + v if str(v)[:1] in tuple("=+-@") else v
        for x in fresh: w.writerow(["baharu", x["_"][0], safe(x["_"][2]), x["area"], safe(x["address"]), x["postcode"], x["lat"], x["lng"], x["_"][1], x["dataset"], x["id"]])
        for x in raised: w.writerow(["disahkan", sure[x["id"]][0], safe(f"{x['name']} = {sure[x['id']][1]['name']}"), x["area"], safe(x["address"]), x["postcode"], x["lat"], x["lng"], "", x["dataset"], x["id"]])
        for t in lost: w.writerow(["lokasi tidak pasti", t["brand"], safe(t["name"]), "", safe(t["address"]), "", "", "", "", t["site"], ""])

    new, seen, miss = (collections.Counter(x) for x in ([x["_"][0] for x in fresh], [x[0] for x in sure.values()], [t["brand"] for t in lost]))
    print(f"{'jenama':<22}{'sudah ada':>10}{'BAHARU':>8}{'tak pasti':>11}")
    for b in rangkaian.BRANDS: print(f"{b:<22}{seen[b]:>10}{new[b]:>8}{miss[b]:>11}")
    print(f"{len(fresh)} cawangan baharu, {len(raised)} kedai lama disahkan, {len(lost)} tidak dapat diletakkan ({run})")
    for how in ("bangunan", "nombor berdekatan", "jalan pendek"):
        d = sorted(e for e, h, _ in error if h == how)
        if d: print(f"  ketepatan '{how}': {len(d)} ujian, separuh dalam {d[len(d) // 2]:.0f} m, 90% dalam {d[int(len(d) * .9)]:.0f} m")
    return error


if __name__ == "__main__":
    main()
