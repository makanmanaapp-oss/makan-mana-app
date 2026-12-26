#!/usr/bin/env python3
"""Gabungkan semua senarai menjadi satu fail siap muat, dan kira jumlah setiap negeri dan daerah.

    python3 own-data/sources/gabung.py --folder own-data/sumber

Membaca sumber-kedai.json, cawangan-rasmi.json dan senarai-*.json; menulis kedai-siap.json dan kedai-siap.csv.

Berapa rekod yang dipapar bergantung pada kawasan. Di mana kedai sudah banyak, hanya rekod berkeyakinan 0.6 ke atas
dipapar. Di daerah atau negeri yang belum cukup sasaran, rekod 0.3 hingga 0.6 turut dipapar: kebanyakannya gerai kecil
yang benar, tetapi ada yang sudah tutup, jadi pangkalan data meletakkannya di bawah kedai yang lebih pasti.
Kedai dalam `shown` (senarai pemilik daripada ambil_rekod.py) dipapar walaupun di bawah had kawasannya.
"""
import argparse, collections, csv, glob, json, os, re
import numpy as np
from scipy.spatial import cKDTree
from ambil_cawangan import SAME_SHOP, SHOWN
from ambil_overture import EVERYTHING, MIN_CONFIDENCE
from kawasan import DISTRICT, STATE
from rangkaian import BRANDS

TARGET = {"daerah": 5_000, "negeri": 10_000}
CHAINS = {b: (re.compile(yes, re.I), re.compile(no, re.I)) for b, (yes, no, *_) in BRANDS.items()} | {"ZUS Coffee": (re.compile(r"^\W*zus\b|\bzus coffee\b", re.I), re.compile(r"$^"))}


def group(area):
    """Unit sasaran: daerah di Selangor, negeri di tempat lain."""
    return ("daerah", DISTRICT[area]) if area in DISTRICT else ("negeri", STATE.get(area, area))


def brand(name):
    return next((b for b, (yes, no) in CHAINS.items() if yes.search(name) and not no.search(name)), None)


def merge(base, extra):
    """(semua kedai, id yang dibuang). Senarai kemudian mengatasi rekod asal; bayang-bayang cawangan rasmi dibuang."""
    rows = {p["id"]: p for p in base}
    for more in extra:
        for p in more["confirmed"] + more["places"]: rows[p["id"]] = p
    rows = list(rows.values())
    chain = [brand(p["name"]) for p in rows]
    mine = [i for i, b in enumerate(chain) if b]
    at = np.array([(rows[i]["lat"] * 111_200, rows[i]["lng"] * 110_900) for i in mine]).reshape(-1, 2)
    gone = {i for more in extra for i in more.get("duplicates", [])}
    for k, near in enumerate(cKDTree(at).query_ball_point(at, SAME_SHOP) if len(at) else []):
        weak = rows[mine[k]]
        # Rekod lemah di sebelah cawangan yang pasti ialah cawangan yang sama.
        if weak["confidence"] < SHOWN and any(chain[mine[j]] == chain[mine[k]] and rows[mine[j]]["confidence"] >= 0.9 for j in near): gone.add(weak["id"])
    return [p for p in rows if p["id"] not in gone], gone


def thresholds(rows):
    sure = collections.Counter(group(p["area"]) for p in rows if p["confidence"] >= SHOWN)
    return {a: SHOWN if sure[group(a)] >= TARGET[group(a)[0]] else EVERYTHING.get(a, MIN_CONFIDENCE) for a in sorted({p["area"] for p in rows})}


def main():
    args = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    args.add_argument("--folder", required=True, help="folder yang mengandungi hasil skrip lain")
    a = args.parse_args()
    read = lambda f: json.load(open(f, encoding="utf-8"))
    base = read(os.path.join(a.folder, "sumber-kedai.json"))
    extra = [read(f) for f in [os.path.join(a.folder, "cawangan-rasmi.json"), *sorted(glob.glob(os.path.join(a.folder, "senarai-*.json")))] if os.path.exists(f)]
    rows, gone = merge(base["places"], extra)
    least = thresholds(rows)
    weak = lambda p: p["confidence"] < least[p["area"]] - 1e-9
    always = {i for e in extra for i in e.get("shown", [])} & {p["id"] for p in rows if weak(p)}
    rows.sort(key=lambda p: (p["state"], p["area"], -p["confidence"], p["id"]))
    with open(os.path.join(a.folder, "kedai-siap.json"), "w", encoding="utf-8") as f:
        json.dump({"release": base["release"], "official": max([e["release"] for e in extra], default=base["release"]), "least": least, "always": sorted(always), "dropped": sorted(gone), "places": rows},
                  f, ensure_ascii=False, separators=(",", ":"))
    shown = [p for p in rows if not weak(p) or p["id"] in always]
    with open(os.path.join(a.folder, "kedai-siap.csv"), "w", encoding="utf-8-sig", newline="") as f:
        w = csv.writer(f)
        w.writerow(["negeri", "daerah", "kawasan", "nama_kedai", "jenis", "alamat", "poskod", "latitude", "longitude", "tahap"])
        safe = lambda v: "'" + v if v[:1] in tuple("=+-@") else v
        for p in shown:
            w.writerow([p["state"], DISTRICT.get(p["area"], ""), p["area"], safe(p["name"]), safe(p["category"]), safe(p["address"]), p["postcode"], p["lat"], p["lng"],
                        "lebih pasti" if p["confidence"] >= SHOWN else "kurang pasti"])
    for title, key in (("NEGERI", lambda p: p["state"]), ("DAERAH (SELANGOR)", lambda p: DISTRICT.get(p["area"]))):
        every, unsure = collections.Counter(map(key, shown)), collections.Counter(key(p) for p in shown if p["confidence"] < SHOWN)
        print(f"{title:<20}{'DIPAPAR':>9}{'kurang pasti':>14}")
        for k, n in every.most_common():
            if k: print(f"  {k:<18}{n:>9}{unsure[k]:>14}")
    print(f"{len(shown)} dipapar daripada {len(rows)}; {len(gone)} rekod berganda rangkaian dibuang")


if __name__ == "__main__":
    main()
