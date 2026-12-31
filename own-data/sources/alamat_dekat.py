#!/usr/bin/env python3
"""Beri alamat anggaran kepada kedai yang tiada alamat.

Alamatnya ialah jalan bernama yang terdekat dalam OpenStreetMap (ODbL):
"Berhampiran Jalan Contoh 1, Puncak Alam". Tiada jalan dalam 100 m: kawasannya
sahaja. Ia tidak pernah mendakwa alamat sebenar atau nombor lot.

    pip install osmium shapely numpy
    python3 -I own-data/sources/alamat_dekat.py kawasan.osm.pbf kedai.json alamat.json

kedai.json: [{"id": "src-…", "lat": 3.2, "lng": 101.4, "area": "Puncak Alam",
"state": "Selangor"}]. alamat.json sedia untuk own_data_address_load_v1.
"""
import json
import re
import sys

NEAR = 100  # meter
# Darjah kepada meter di sekitar khatulistiwa; ralatnya bawah 1% di Malaysia.
LAT_M, LNG_M = 111_000.0, 110_800.0
ROADS = {
    "motorway", "trunk", "primary", "secondary", "tertiary", "unclassified",
    "residential", "living_street", "service", "pedestrian", "road",
}
# Nama yang tidak membantu sesiapa mencari kedai.
NOT_A_NAME = re.compile(
    r"^(lorong|jalan|jln)?\s*(tanpa nama|unnamed|private|persendirian)?$|^[\d\W]+$"
    r"|parking|drive.?thru|ramp|exit|susur|interchange|persimpangan",
    re.I,
)


def usable(name):
    return len(name) <= 70 and "\n" not in name and not NOT_A_NAME.search(name)


def read_roads(path):
    """[(id, nama, jenis, [(lat, lng), …])] daripada fail .osm.pbf."""
    import osmium

    roads = []
    ways = (
        osmium.FileProcessor(path, osmium.osm.NODE | osmium.osm.WAY)
        .with_locations()
        .with_filter(osmium.filter.EmptyTagFilter())
    )
    for way in ways:
        if not way.is_way() or "name" not in way.tags:
            continue
        kind = way.tags.get("highway")
        if kind not in ROADS or not usable(way.tags["name"]):
            continue
        points = [(n.lat, n.lon) for n in way.nodes if n.location.valid()]
        if len(points) > 1:
            roads.append((way.id, way.tags["name"], kind, points))
    return roads


def addresses(shops, roads):
    from shapely import LineString, Point, STRtree

    lines = [LineString([(a * LAT_M, b * LNG_M) for a, b in r[3]]) for r in roads]
    tree = STRtree(lines)
    rows = []
    for shop in shops:
        here = Point(shop["lat"] * LAT_M, shop["lng"] * LNG_M)
        best = None
        for i in tree.query(here, predicate="dwithin", distance=NEAR):
            way, name, kind, _ = roads[i]
            # Kedai jarang benar-benar berada di tepi lebuh raya.
            away = lines[i].distance(here) + (40 if kind in ("motorway", "trunk") else 0)
            if away <= NEAR and (best is None or away < best[0]):
                best = (away, name, way)
        area, state = shop["area"], shop.get("state")
        if best:
            road = re.sub(r"^Jln\.? ", "Jalan ", best[1])
            row = {"address": f"Berhampiran {road}, {area}", "from": f"openstreetmap:way/{best[2]}"}
        else:
            place = area if not state or state in area else f"{area}, {state}"
            row = {"address": place, "from": "area"}
        rows.append({"id": shop["id"], **row})
    return rows


def main(pbf, shops, out):
    with open(shops, encoding="utf-8") as f:
        rows = addresses(json.load(f), read_roads(pbf))
    with open(out, "w", encoding="utf-8") as f:
        json.dump(rows, f, ensure_ascii=False)
    near = sum(r["from"] != "area" for r in rows)
    print(f"{len(rows)} kedai: {near} dengan jalan, {len(rows) - near} kawasan sahaja")


if __name__ == "__main__":
    main(*sys.argv[1:])
