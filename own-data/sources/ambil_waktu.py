#!/usr/bin/env python3
"""Ambil waktu operasi rangkaian restoran, dan padankan dengan kedai sumber kita.

    python3 own-data/sources/ambil_waktu.py --kedai own-data/sumber/sumber-kedai.json --keluar own-data/sumber

Sumber: All The Places (CC0, dikumpul daripada laman rasmi rangkaian) serta laman
rasmi Tealive dan The Coffee Bean & Tea Leaf. Tiada data Google. Hanya halaman yang
dibenarkan oleh robots.txt dibaca. Yang meragukan ditinggalkan, bukan diteka.
"""
import argparse, collections, csv, html, json, math, os, re, sys, time, unicodedata, urllib.request

AGENT = "MakanBot/1.0 (opening hours)"
ATP = "https://alltheplaces-data.openaddresses.io/runs/{}/output/{}.geojson"
WEST, SOUTH, EAST, NORTH = 101.30, 2.87, 101.75, 3.36
DAY = 1440
DAYS = ["mo", "tu", "we", "th", "fr", "sa", "su"]
# Rangkaian yang buka kurang enam jam, atau hanya mulai tengah hari: hampir pasti silap taip.
MIN_OPEN, LATE = 360, 720

# jenama: (nama dalam data kita, nama yang bukan kedai itu, laman rasmi, spider All The Places)
BRANDS = {
    "KFC": (r"\bkfc\b", r"kiosk", "kfc.com.my", "kfc_my"),
    "McDonald's": (r"mc ?donald", r"mc ?caf|dessert|kiosk", "mcdonalds.com.my", "mcdonalds_my"),
    "Burger King": (r"burger king", r"kiosk", "burgerking.com.my", "burger_king_my"),
    "Nando's": (r"\bnando", r"kiosk", "nandos.com.my", "nandos_my"),
    "Pizza Hut": (r"pizza hut", r"kiosk", "pizzahut.com.my", "pizza_hut_my"),
    "4Fingers": (r"\b(4|four) ?fingers", r"kiosk", "4fingers.com.my", "four_fingers_my"),
    "Five Guys": (r"five guys", r"kiosk", "fiveguys.my", "five_guys_my"),
    "Tealive": (r"\btea ?live", r"plus|kiosk", "tealive.com.my", None),
    "Coffee Bean": (r"coffee bean", r"kiosk", "coffeebean.com.my", None),
}


def get(url):
    for attempt in range(3):
        try:
            with urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": AGENT}), timeout=60) as r:
                return r.read().decode("utf-8", "replace")
        except OSError:
            if attempt == 2: raise
            time.sleep(8 * (attempt + 1))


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


def tidy(week):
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
            last = b
        if len(d) > 2 or d and (d[0][0] >= LATE or sum(b - a for a, b in d) < MIN_OPEN): return None
    return week if any(d for d in week) else None


def from_osm(text):
    """opening_hours yang mudah sahaja: '24/7', 'Mo-Th 10:00-22:00; Fr 10:00-12:30,14:30-22:00'."""
    text = (text or "").strip().lower()
    if text == "24/7": return [[[0, DAY]] for _ in range(7)]
    week = [None] * 7
    for rule in filter(None, (r.strip() for r in text.split(";"))):
        m = re.fullmatch(r"([a-z,\-]+) (off|closed|[\d:,\-]+)", rule)
        days = m and day_list(m[1])
        if not days: return None
        spans = []
        if m[2] not in ("off", "closed"):
            for s in m[2].split(","):
                t = re.fullmatch(r"(\d\d):(\d\d)-(\d\d):(\d\d)", s)
                if not t: return None
                a, b = int(t[1]) * 60 + int(t[2]), int(t[3]) * 60 + int(t[4])
                if b >= DAY - 5: b = DAY  # 23:55 dan 23:59 bermaksud tengah malam.
                spans.append([a, b if b > a else b + DAY])
        for d in days: week[d] = [list(s) for s in spans]
    return tidy(week)


CLOCK = r"(\d{1,2})(?:[:.](\d\d))? ?([ap])m"
SPAN = re.compile(CLOCK + r" ?(?:-|to) ?" + CLOCK)
NAMES = [("daily", "mo-su"), ("everyday", "mo-su"), ("mondays?", "mo"), ("tuesdays?", "tu"), ("wednesdays?", "we"), ("thursdays?", "th"),
         ("thurdays?", "th"), ("fridays?", "fr"), ("saturdays?", "sa"), ("sundays?", "su"), ("mon", "mo"), ("tues?", "tu"), ("wed", "we"),
         ("thurs?", "th"), ("thu", "th"), ("fri", "fr"), ("sat", "sa"), ("sun", "su")]


def from_words(text):
    """'Sun - Thur : 10:00am - 10:00pm / Fri & Sat : 10:00am - 10:30pm'."""
    text = re.sub(r"\s+", " ", re.sub(r"[–—]", "-", text.lower())).replace("business hours", "").strip(" :")
    if re.fullmatch(r"(daily )?24 ?(hours|hrs)", text): return [[[0, DAY]] for _ in range(7)]
    week = [None] * 7
    for part in re.split(r" ?/ ?", text):
        spans = []

        def take(m):
            a, b = ((int(m[i]) % 12 + 12 * (m[i + 2] == "p")) * 60 + int(m[i + 1] or 0) for i in (1, 4))
            spans.append([a, b if b > a else b + DAY])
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
    for brand, (_, _, site, spider) in BRANDS.items():
        if not spider: continue
        # Satu cawangan sebaris; fail yang terputus masih boleh dibaca sehingga putus.
        for line in get(ATP.format(run, spider)).splitlines():
            line = line.strip().rstrip(",")
            if not line.startswith('{"type":"Feature"') and not line.startswith('{"type": "Feature"'): continue
            f = json.loads(line)
            p, g = f["properties"], f.get("geometry")
            if p.get("name") == "McCafé": continue  # Kaunter dalam McDonald's yang sama, tanpa waktu sendiri.
            yield {"brand": brand, "site": site, "name": p.get("branch") or p.get("name") or "",
                   "address": p.get("addr:full") or p.get("addr:street_address") or "", "raw": p.get("opening_hours"),
                   "week": from_osm(p.get("opening_hours")), "at": g and (g["coordinates"][1], g["coordinates"][0])}


def tealive():
    for state in ("selangor", "kuala-lumpur"):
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


# ---------------------------------------------------------------- padanan

COMMON = set("""jalan jln lot no ground floor level lower upper first unit block blok taman seksyen section selangor kuala lumpur malaysia darul
ehsan shopping centre center mall plaza complex kompleks city town square park pusat perdagangan bandar off dan the and of at lg ug gf shah alam
petaling jaya puchong setia puncak pj darat persiaran lebuh lorong kawasan kedai restoran restaurant cafe coffee bean tea leaf tealive kfc
mcdonald mcdonalds s dt drive thru burger king pizza hut nando nandos 4fingers fingers four five guys crispy chicken by""".split())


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


def metres(a, b):
    return math.hypot((a[0] - b[0]) * 111200, (a[1] - b[1]) * 111000)


def postcode(text):
    m = re.search(r"\b[4-6]\d{4}\b", text)
    return m and m[0]


def match(ours, theirs):
    """Cawangan rasmi bagi setiap kedai kita, jika jelas. Dua rekod kita boleh merujuk cawangan yang sama."""
    found = []
    for o in ours:
        mine, near = words(f"{o['name']} {o['address']}"), []
        for t in theirs:
            its = words(f"{t['name']} {t['address']}")
            shared, code = mine & its, postcode(t["address"])
            same, exact = len(shared), any(ROAD.fullmatch(w) or w.isdigit() for w in shared)
            agree = bool(code) and code == o["postcode"]
            both_roads = all(any(ROAD.fullmatch(w) for w in x) for x in (mine, its))
            if t["at"]:
                d = metres((o["lat"], o["lng"]), t["at"])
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
    args.add_argument("--kedai", required=True, help="sumber-kedai.json")
    args.add_argument("--keluar", required=True, help="folder hasil")
    args.add_argument("--larian", default="", help="larian All The Places; kosong = terbaru")
    a = args.parse_args()
    shops = json.load(open(a.kedai, encoding="utf-8"))["places"]
    run = a.larian or max(x["run_id"] for x in json.loads(get("https://data.alltheplaces.xyz/runs/history.json")))
    branches = [*all_the_places(run), *tealive(), *coffee_bean()]
    branches = [b for b in branches if not b["at"] or WEST <= b["at"][1] <= EAST and SOUTH <= b["at"][0] <= NORTH]

    rows, report = [], []
    for brand, (name, never, site, _) in BRANDS.items():
        ours = [s for s in shops if re.search(name, s["name"], re.I) and not re.search(never, s["name"], re.I)]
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
    print(f"{'jenama':<14}{'kita':>6}{'rasmi':>7}{'ada waktu':>11}{'ditolak':>9}{'DIPADAN':>9}")
    for r in report: print(f"{r[0]:<14}{r[1]:>6}{r[2]:>7}{r[3]:>11}{r[4]:>9}{r[5]:>9}")
    print(f"{len(rows)} kedai mendapat waktu ({run})")


if __name__ == "__main__":
    main()
