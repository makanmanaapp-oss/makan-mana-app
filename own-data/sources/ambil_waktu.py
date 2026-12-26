#!/usr/bin/env python3
"""Ambil waktu operasi rangkaian restoran, dan padankan dengan kedai sumber kita.

    python3 own-data/sources/ambil_waktu.py --kedai own-data/sumber/sumber-kedai.json own-data/sumber/cawangan-rasmi.json \\
        --keluar own-data/sumber

Sumber: laman rasmi rangkaian (rangkaian.py) dan All The Places (CC0, dikumpul daripada laman rasmi). Tiada data
Google. Hanya halaman yang dibenarkan oleh robots.txt dibaca. Yang meragukan ditinggalkan, bukan diteka.
"""
import argparse, csv, json, math, os, re, sys, unicodedata

import rangkaian
from rangkaian import BRANDS, from_osm, from_words, tidy  # noqa: F401 (diuji melalui modul ini)


# ---------------------------------------------------------------- padanan

COMMON = set("""jalan jln lot no ground floor level lower upper first unit block blok taman seksyen section selangor kuala lumpur malaysia darul
ehsan shopping centre center mall plaza complex kompleks city town square park pusat perdagangan bandar off dan the and of at lg ug gf shah alam
petaling jaya puchong setia puncak pj darat persiaran lebuh lorong kawasan kedai restoran restaurant cafe coffee bean tea leaf tealive kfc
mcdonald mcdonalds s dt drive thru burger king pizza hut nando nandos 4fingers fingers four five guys crispy chicken by secret recipe kenangan kopi texas
chagee marrybrown bask bear big apple donuts donut inside scoop ice cream us baker bakers cottage boat noodle sushi zanmai auntie anne anne's
annes dunkin richiamo familymart family mart gong cha""".split())


ROAD = re.compile(r"\d+[a-z]?/\w+")  # Kod jalan seperti 13/43 atau 7/13a, atau nombor lot yang panjang.


def words(text):
    text = re.sub(r"\b([a-z]+)(\d+[a-z]?/)", r"\1 \2", unicodedata.normalize("NFKD", text.lower()))
    text = re.sub(r"(/\d+)[a-z]\b", r"\1", text)  # 6/18 dan 6/18A selalunya jalan yang sama.
    return {w for w in re.findall(r"[a-z0-9]+(?:/[a-z0-9]+)*", text)
            if w not in COMMON and (len(w) > 2 or not w.isalpha()) and not re.fullmatch(r"\d{1,3}|[4-6]\d{4}", w)}


def branch_in(name, ours):
    """Bilangan perkataan nama cawangan ('Tealive IOI Mall Damansara, Selangor'), jika semuanya ada pada kedai kita."""
    want = set(re.findall(r"[a-z0-9]+", name.lower().split(",")[0])) - {"tealive", "plus", "the"}
    return len(want) if want <= set(re.findall(r"[a-z0-9]+", ours.lower())) else 0


def squash(text):
    return re.sub(r"[^a-z0-9]", "", text.lower())


def metres(a, b):
    return math.hypot((a[0] - b[0]) * 111200, (a[1] - b[1]) * 111000)


def postcode(text):
    m = re.search(r"\b[4-6]\d{4}\b", text)
    return m and m[0]


def match(ours, theirs):
    """Cawangan rasmi bagi setiap kedai kita, jika jelas. Dua rekod kita boleh merujuk cawangan yang sama."""
    found, read = [], [words(f"{t['name']} {t['address']}") for t in theirs]
    for o in ours:
        mine, near = words(f"{o['name']} {o['address']}"), []
        for t, its in zip(theirs, read):
            shared, code = mine & its, postcode(t["address"])
            same, exact = len(shared), any(ROAD.fullmatch(w) or w.isdigit() for w in shared)
            agree = bool(code) and code == o["postcode"]
            both_roads = all(any(ROAD.fullmatch(w) for w in x) for x in (mine, its))
            if t["at"]:
                d = metres((o["lat"], o["lng"]), t["at"])
                # Nama cawangan yang serupa tepat, tetapi pin rasminya salah tempat.
                if d > 1500 and agree and len(o["name"]) >= 15 and squash(o["name"]) == squash(t["name"]): near.append((1, d, same, t)); continue
                if d <= 120 and (same or not both_roads) or d <= 400 and (exact or same >= 2) or d <= 1500 and exact and same >= 2 and agree:
                    near.append((d / (1 + same), d, same, t))
            elif exact or not both_roads:
                named = branch_in(t["name"], f"{o['name']} {o['address']}")
                if agree and (exact or same >= 2 or named >= 2) or named >= 3 and not (code and o["postcode"] and code[:2] != o["postcode"][:2]):
                    near.append((1 / (same + 2 * named), None, same + named, t))
        near.sort(key=lambda x: x[0])
        # Dua cawangan yang hampir sama baik: tinggalkan, melainkan waktunya memang sama.
        if near and all(x[3]["week"] == near[0][3]["week"] or x[0] > near[0][0] * 1.4 + (30 if x[1] is not None else 0) for x in near[1:]):
            found.append((o, near[0][3], near[0][1], near[0][2]))
    return found


def main():
    args = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    args.add_argument("--kedai", required=True, nargs="+", help="kedai-siap.json, atau senarai yang belum digabungkan")
    args.add_argument("--keluar", required=True, help="folder hasil")
    args.add_argument("--larian", default="", help="larian All The Places; kosong = terbaru")
    args.add_argument("--simpan", default="", help="folder simpanan halaman untuk ulangan")
    a = args.parse_args()
    rangkaian.CACHE = a.simpan
    if a.simpan: os.makedirs(a.simpan, exist_ok=True)
    shops = {}
    for path in a.kedai:
        data = json.load(open(path, encoding="utf-8"))
        shops |= {p["id"]: p for p in data["places"] + data.get("confirmed", [])}
    run = a.larian or rangkaian.latest_run()
    branches = rangkaian.everything(run, everywhere=True)

    rows, report = [], []
    for brand, (name, never, site, _, _) in BRANDS.items():
        ours = [s for s in shops.values() if re.search(name, s["name"], re.I) and not re.search(never, s["name"], re.I)]
        # Padankan dengan semua cawangan, termasuk yang tiada waktu, supaya cawangan jiran tidak tersalah ambil.
        theirs = [b for b in branches if b["brand"] == brand]
        got = 0
        for o, t, d, same in match(ours, theirs):
            if not t["week"]: continue
            got += 1
            rows.append({"id": "src-" + o["id"], "hours": t["week"], "source": site, "_": (brand, o, t, d, same)})
        odd = sum(1 for t in theirs if t["raw"] and not t["week"])
        report.append((brand, len(ours), len(theirs), sum(bool(t["week"]) for t in theirs), odd, got))
    if not rows: sys.exit("Tiada waktu dijumpai.")

    os.makedirs(a.keluar, exist_ok=True)
    rows.sort(key=lambda r: r["id"])
    with open(os.path.join(a.keluar, "waktu-kedai.json"), "w", encoding="utf-8") as f:
        json.dump({"release": run, "places": [{k: v for k, v in r.items() if k != "_"} for r in rows]}, f, ensure_ascii=False, separators=(",", ":"))
    with open(os.path.join(a.keluar, "waktu-kedai.csv"), "w", encoding="utf-8-sig", newline="") as f:
        w = csv.writer(f)
        w.writerow(["jenama", "kedai_kita", "alamat_kita", "cawangan_rasmi", "alamat_rasmi", "waktu_asal", "jarak_m", "perkataan_sama", "id"])
        for r in rows:
            brand, o, t, d, same = r["_"]
            w.writerow([("'" + str(v) if str(v)[:1] in tuple("=+-@") else v) for v in
                        (brand, o["name"], o["address"], t["name"], t["address"], t["raw"], "" if d is None else round(d), same, r["id"])])
    print(f"{'jenama':<20}{'kita':>6}{'rasmi':>7}{'ada waktu':>11}{'ditolak':>9}{'DIPADAN':>9}")
    for r in report: print(f"{r[0]:<20}{r[1]:>6}{r[2]:>7}{r[3]:>11}{r[4]:>9}{r[5]:>9}")
    print(f"{len(rows)} kedai mendapat waktu ({run})")


if __name__ == "__main__":
    main()
