#!/usr/bin/env python3
"""Masukkan senarai kedai yang sudah merujuk rekod data terbuka (ID Overture), di mana-mana negeri di Malaysia.

    python3 own-data/sources/ambil_rekod.py --senarai mamak-tomyam.csv --nama mamak-tomyam --tempat malaysia.parquet \\
        --kedai own-data/sumber/sumber-kedai.json own-data/sumber/cawangan-rasmi.json own-data/sumber/senarai-zus-coffee.json \\
        --keluaran 2026-12-26.0 --keluar own-data/sumber

CSV: rekod (satu atau lebih ID, yang utama dahulu), negeri, jenis (kosong = ikut nama), tanda (kata carian tambahan).
Nama, alamat, lokasi, keyakinan dan lesen diambil daripada rekod asal, bukan daripada senarai itu. Peraturan membuang
rekod sama seperti ambil_overture.py. Kedai dalam senarai yang sudah ada tetapi tersorok kerana keyakinan 0.3 hingga 0.6
dipapar juga (`shown`), dengan keyakinan asalnya, jadi ia masih di bawah kedai yang lebih pasti.
"""
import argparse, collections, csv, json, os, re
import numpy as np, pyarrow as pa, pyarrow.compute as pc, pyarrow.parquet as pq
from scipy.spatial import cKDTree
from ambil_overture import BRAND_WORDS, BY_NAME, EVERYTHING, LABEL, LICENSES, MIN_CONFIDENCE, NOT_A_SHOP, clean, key
from ambil_senarai import ALIAS, CITY, UNCLEAR, Places, flat
from gabung import merge, thresholds
from gerai import without_side_job
from kawasan import AREA, STATE
from malam import night

PREFIX = re.compile(r"^(restoran|restaurant|kedaimakan|kedaimakanan|warung|cafe|kafe)|(restoran|restaurant|cafe|kafe|malaysia)$")
TOWN = 20           # Nama pekan yang ditulis oleh kurang daripada 20 tempat lazimnya salah eja atau nama taman.
FAR_TOWN = 15_000   # meter
# Facebook meletakkan banyak kedai Kuala Rompin (Pahang) di Rompin, Negeri Sembilan.
MISPLACED = {"26800": "Negeri Sembilan", "26810": "Negeri Sembilan", "26820": "Negeri Sembilan"}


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
        self.rows, self.keys, self.new = list(shops), [self.short(p["name"]) for p in shops], []
        self.tree = cKDTree(flat([(p["lat"], p["lng"]) for p in self.rows]))

    @staticmethod
    def short(name): return PREFIX.sub("", key(name)) or key(name)

    def same(self, name, at):
        """Nama sama dalam 200 m, atau satu nama sambungan nama lain dalam 60 m."""
        mine, near = self.short(name), [(self.rows[i], self.keys[i]) for i in self.tree.query_ball_point(flat(at), 200)] + self.new
        for p, k in near:
            d = np.hypot(*(flat(at) - flat((p["lat"], p["lng"]))))
            a, b = sorted((mine, k), key=len)
            if d <= 200 and mine == k or d <= 60 and len(a) >= 5 and b.startswith(a): return p
        return None

    def add(self, p): self.new.append((p, self.short(p["name"])))


def main():
    args = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    for name, text in {"senarai": "CSV: rekod, negeri, jenis, tanda", "nama": "nama pendek senarai untuk fail hasil", "tempat": "simpanan parquet seluruh Malaysia",
                       "keluaran": "tarikh senarai, contoh 2026-12-26.0", "keluar": "folder hasil"}.items():
        args.add_argument(f"--{name}", required=True, help=text)
    args.add_argument("--kedai", required=True, nargs="+", help="sumber-kedai.json dahulu, kemudian hasil skrip lain")
    a = args.parse_args()
    rows = list(csv.DictReader(open(a.senarai, encoding="utf-8-sig")))
    first, *more = [json.load(open(f, encoding="utf-8")) for f in a.kedai]
    shops, _ = merge(first["places"], more)
    least, have = thresholds(shops), {p["id"]: p for p in shops}
    seen = Shops([p for p in shops if p["confidence"] >= least[p["area"]] - 1e-9])
    every = cKDTree(flat([(p["lat"], p["lng"]) for p in shops]))

    places, table = Places(a.tempat, re.compile("$^")), pq.read_table(a.tempat)
    wanted = {i for r in rows for i in r["rekod"].split()}
    record = {r["id"]: r for r in table.filter(pc.is_in(table["id"], pa.array(sorted(wanted), pa.string()))).to_pylist()}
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
            votes = collections.Counter(shops[n]["area"] for n in every.query(flat(at), k=15)[1])
            area = AREA[code] if votes[AREA.get(code)] >= 3 else votes.most_common(1)[0][0]
        elif r["negeri"] in CITY: area = r["negeri"]
        else: area = town if town.lower() in towns.trees and not UNCLEAR.search(town) else places.around(at)
        if x["confidence"] < EVERYTHING.get(area, MIN_CONFIDENCE): return "keyakinan terlalu rendah", out
        if x["operating_status"] not in (None, "open"): return "ditanda tutup", out
        if not licenses or not set(licenses) <= LICENSES: return "lesen tidak dikenali", out
        if len(key(name)) < 2 or len(name) > 120 or not re.search(r"[^\W\d_]", name): return "nama tidak sah", out
        if NOT_A_SHOP.search(without_side_job(BRAND_WORDS.sub(" ", name), True)): return "katering/pembekal/bukan kedai", out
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

    confirmed, fresh, shown, status, why = {}, [], set(), [], collections.Counter()
    # Rekod yang sudah ada dahulu, kemudian yang paling pasti: salinannya yang lain tidak ditambah.
    rows.sort(key=lambda r: (not any(i in have for i in r["rekod"].split()), -max([record[i]["confidence"] for i in r["rekod"].split() if i in record], default=0), r["rekod"]))
    for r in rows:
        mine = max((have[i] for i in r["rekod"].split() if i in have), key=lambda p: p["confidence"], default=None)
        if mine:
            hidden = mine["confidence"] < least[mine["area"]] - 1e-9
            twin = hidden and seen.same(mine["name"], (mine["lat"], mine["lng"]))
            reason, p = ("sudah ada di bawah rekod lain", twin) if twin else ("tersorok, kini dipapar" if hidden else "sudah ada", mine)
            if not twin:
                p = confirmed[p["id"]] = tagged(p | ({"category": r["jenis"], "night": p["night"] or night(f"{p['name']} {r['tanda']}", p["address"])} if r["jenis"] else {}), r)
                if hidden: seen.add(p); shown.add(p["id"])
        else:
            reason, p = judge(r)
            twin = not reason and seen.same(p["name"], (p["lat"], p["lng"]))
            if twin: reason = "sudah ada di bawah rekod lain"
            if not reason: reason, p = "baharu", tagged(p, r); fresh.append(p); seen.add(p); shown.add(p["id"])
        why[reason] += 1
        status.append((reason, r, p or {}))
    result = {"release": a.keluaran, "source": f"Senarai {a.nama}", "confirmed": list(confirmed.values()), "duplicates": [], "shown": sorted(shown), "places": fresh}
    assert len({p["id"] for p in fresh} | set(confirmed)) == len(fresh) + len(confirmed)
    with open(os.path.join(a.keluar, f"senarai-{a.nama}.json"), "w", encoding="utf-8") as f: json.dump(result, f, ensure_ascii=False, separators=(",", ":"))
    with open(os.path.join(a.keluar, f"senarai-{a.nama}.csv"), "w", encoding="utf-8-sig", newline="") as f:
        w = csv.writer(f)
        w.writerow(["status", "nama", "negeri", "kawasan", "jenis", "alamat", "latitude", "longitude", "keyakinan", "id"])
        safe = lambda v: "'" + v if str(v)[:1] in tuple("=+-@") else v
        for reason, r, p in sorted(status, key=lambda s: s[0]):
            w.writerow([reason, safe(p.get("name", "")), p.get("state", r["negeri"]), p.get("area", ""), p.get("category", ""), safe(p.get("address", "")), p.get("lat", ""), p.get("lng", ""), p.get("confidence", ""), p.get("id", r["rekod"])])
    print(f"{len(rows)} lokasi:")
    for reason, n in why.most_common(): print(f"{n:>7}  {reason}")
    for state, n in collections.Counter(p["state"] for p in fresh).most_common(): print(f"{n:>7}  baharu di {state}")


if __name__ == "__main__":
    main()
