"""python3 own-data/test/ambil_rekod_test.py  (perlu pyarrow, numpy dan scipy; tiada rangkaian)"""
import contextlib, csv, io, json, os, sys, tempfile, unittest
from unittest import mock

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "sources")); sys.path.insert(0, HERE)
import pyarrow as pa, pyarrow.parquet as pq
import ambil_rekod as s, ambil_overture as o, gabung
from ambil_cawangan_test import STREET, place

FAR = [place(800 + n, f"Kedai Utara {n}", f"{n} Jalan Utara", lat=5.4100 + n / 9000, lng=100.3300, locality="George Town", postcode="10050") for n in range(30)]


class Records(unittest.TestCase):
    @staticmethod
    def loaded(n, name, address, lat, lng, area):
        """Kedai yang sudah dimuat daripada senarai terdahulu."""
        return {"id": place(n, name, address)["id"], "name": name, "address": address, "lat": lat, "lng": lng, "confidence": 0.9, "postcode": "", "area": area, "state": "Lain", "terms": "", "category": "Restoran",
                "night": "", "dataset": "meta", "license": "CDLA-Permissive-2.0"}

    def run_list(self, rows, places=(), base=(), osm=None, hours=(), loaded=()):
        """Jalankan skrip dan gabung.py; pulangkan (hasil, status mengikut ID, fail siap)."""
        with tempfile.TemporaryDirectory() as d:
            at = lambda f: os.path.join(d, f)
            pq.write_table(pa.Table.from_pylist(STREET + FAR + list(places)), at("t.parquet"))
            with open(at("sumber-kedai.json"), "w") as f: json.dump(o.build(STREET + list(base), "2026-12-16.0")[0], f)
            with open(at("s.csv"), "w", newline="") as f: csv.writer(f).writerows([["rekod", "negeri", "jenis", "tanda", "semak"], *rows])
            with open(at("waktu-kedai.json"), "w") as f: json.dump({"places": list(hours)}, f)
            with open(at("senarai-lama.json"), "w") as f: json.dump({"release": "2026-12-26.0", "confirmed": [], "duplicates": [], "shown": [], "places": list(loaded)}, f)
            with open(at("osm.json"), "w") as f: json.dump({"elements": osm or []}, f)
            for command in ([s.__file__, "--senarai", at("s.csv"), "--nama", "mamak", "--tempat", at("t.parquet"), "--kedai", at("sumber-kedai.json"), at("senarai-lama.json"), "--waktu", at("waktu-kedai.json"), "--keluaran", "2026-12-26.0", "--keluar", d, "--osm", at("osm.json") if osm else ""],
                            [gabung.__file__, "--folder", d]):
                with mock.patch.object(sys, "argv", command), contextlib.redirect_stdout(io.StringIO()): (s if command[0] == s.__file__ else gabung).main()
            with open(at("senarai-mamak.json")) as f: got = json.load(f)
            if osm:
                with open(at("waktu-mamak.json")) as f: self.hours = json.load(f)["places"]
            with open(at("senarai-mamak.csv"), encoding="utf-8-sig") as f: status = {r["rekod"]: r["status"] for r in csv.DictReader(f)}
            with open(at("kedai-siap.json")) as f: return got, status, json.load(f)

    def test_new_shop_takes_everything_from_its_own_record(self):
        new = place(900, "Nasi Kandar Utara", "5 Jalan Utara", lat=5.4120, lng=100.3310, locality="george town", postcode="10050", confidence=0.4)
        got, _, done = self.run_list([[new["id"], "Pulau Pinang", "Mamak", "mamak"]], [new])
        p = got["places"][0]
        self.assertEqual((p["id"], p["name"], p["area"], p["state"], p["category"], p["night"], p["confidence"], p["license"]),
                         (new["id"], "Nasi Kandar Utara", "George Town", "Pulau Pinang", "Mamak", "type", 0.4, "CDLA-Permissive-2.0"))
        self.assertIn("mamak", p["terms"].split())
        self.assertIn(p["id"], {x["id"] for x in done["places"]})

    def test_pin_and_address_in_different_states_is_refused(self):
        wrong = place(901, "Tomyam Sesat", "5 Jalan Utara", lat=3.05, lng=101.62, locality="Puchong", postcode="10050")
        got, status, _ = self.run_list([[wrong["id"], "Selangor", "Thai", "tomyam"]], [wrong])
        self.assertEqual((got["places"], status[wrong["id"]]), ([], "pin bercanggah dengan alamat"))

    def test_rompin_of_pahang_is_not_put_in_negeri_sembilan(self):
        pile = [place(910 + n, f"Kedai Rompin {n}", "", lat=2.7150 + n / 9000, lng=102.5100, locality="Rompin", postcode="26800") for n in range(20)]
        bare = place(940, "Tomyam Rompin", "", lat=2.7151, lng=102.5101, locality="Rompin", postcode=None)
        _, status, _ = self.run_list([[pile[3]["id"], "Negeri Sembilan", "", ""], [bare["id"], "Negeri Sembilan", "Thai", "tomyam"], [pile[4]["id"], "Pahang", "", ""]], [*pile, bare])
        self.assertEqual([status[i] for i in (pile[3]["id"], bare["id"], pile[4]["id"])], ["pin bercanggah dengan alamat"] * 2 + ["baharu"])

    def test_gone_closed_and_catering_are_refused(self):
        at = dict(lat=5.4120, lng=100.3310, locality="George Town", postcode="10050")
        gone, closed, cater = place(902, "Mamak Lama", "1 Jalan Utara", confidence=0.2, **at), place(903, "Mamak Tutup", "2 Jalan Utara", **at), place(904, "Katering Nasi Kandar", "3 Jalan Utara", **at)
        closed["operating_status"] = "permanently_closed"
        got, status, _ = self.run_list([[x["id"], "Pulau Pinang", "Mamak", "mamak"] for x in (gone, closed, cater)], [gone, closed, cater])
        self.assertEqual((got["places"], [status[x["id"]] for x in (gone, closed, cater)]), ([], ["keyakinan terlalu rendah", "ditanda tutup", "katering/pembekal/bukan kedai"]))

    def test_same_shop_under_two_records_is_added_once(self):
        at = dict(locality="George Town", postcode="10050", lng=100.3310)
        one, two, both = place(905, "Restoran Subaidah", "1 Jalan Utara", lat=5.4120, **at), place(906, "Subaidah", "", lat=5.4125, **at), place(907, "Line Clear", "", lat=5.4110, **at)
        got, status, _ = self.run_list([[two["id"], "Pulau Pinang", "Mamak", ""], [one["id"], "Pulau Pinang", "Mamak", ""], [f"{both['id']} {one['id']}", "Pulau Pinang", "Mamak", ""]], [one, two, both])
        self.assertEqual(len(got["places"]), 2)
        self.assertEqual(sorted(status.values()), ["baharu", "baharu", "sudah ada di bawah rekod lain"])

    def test_same_shop_with_its_words_in_another_order(self):
        at = lambda n: dict(lat=5.4100 + n / 111_200, lng=100.3400, locality="George Town", postcode="10050")
        first = place(920, "Nasi Kandar Subaidah", "1 Jalan Utara", confidence=0.95, **at(0))
        for n, (name, metres, copy) in enumerate([("Subaidah Nasi Kandar", 180, True), ("Restorant Subaidah Bistro", 90, True), ("Subaidah Maju Seksyen Tiga", 50, True), ("Subaidah Maju Seksyen Tiga", 90, False),
                                                  ("Nasi Kandar Subaidah", 230, False), ("Nasi Kandar Khulafa", 10, False), ("Nasi Kandar", 10, True), ("Nasi Kandar George Town", 10, False)]):
            other = place(930 + n, name, "3 Jalan Utara", confidence=0.8, **at(metres))
            _, status, _ = self.run_list([[first["id"], "Pulau Pinang", "Mamak", ""], [other["id"], "Pulau Pinang", "Mamak", ""]], [first, other])
            self.assertEqual("sudah ada di bawah rekod lain" in status.values(), copy, (name, metres))

    def test_openstreetmap_record_keeps_its_number_licence_and_hours(self):
        tags = {"name": "Nasi Kandar Utara", "amenity": "restaurant", "addr:housenumber": "5", "addr:street": "Jalan Utara", "addr:postcode": "10050", "opening_hours": "18:00-02:00"}
        node = {"type": "node", "id": 77, "lat": 5.4120, "lon": 100.3310, "tags": tags}
        way = {"type": "way", "id": 78, "nodes": [1, 2, 1], "tags": {"name": "Tomyam Siang", "amenity": "restaurant", "opening_hours": "pagi sahaja"}}
        corners = [{"type": "node", "id": n, "lat": 5.4130 + n / 5000, "lon": 100.3310} for n in (1, 2)]
        gone = {"type": "node", "id": 79, "lat": 5.4140, "lon": 100.3310, "tags": {"name": "Mamak Dulu", "disused:amenity": "restaurant"}}
        bus = {"type": "node", "id": 81, "lat": 5.4150, "lon": 100.3310, "tags": {"name": "Rest. Nasi Kandar", "public_transport": "stop_position"}}
        got, status, done = self.run_list([["node/77", "Pulau Pinang", "Mamak", "mamak"], ["way/78", "Pulau Pinang", "Thai", "tomyam"], ["node/79", "Pulau Pinang", "Mamak", ""],
                                           ["node/80", "Pulau Pinang", "Mamak", ""], ["node/81", "Pulau Pinang", "Mamak", ""]], osm=[node, way, *corners, gone, bus])
        a, b = sorted(got["places"], key=lambda p: p["name"])
        self.assertEqual((a["dataset"], a["license"], a["address"], a["postcode"], a["confidence"], a["night"]), ("openstreetmap:node/77", "ODbL-1.0", "5, Jalan Utara", "10050", 0.6, "type"))
        self.assertEqual((b["dataset"], b["lat"]), ("openstreetmap:way/78", 5.4133))
        self.assertEqual(self.hours, [{"id": "src-" + a["id"], "hours": [[[1080, 1560]]] * 7, "source": "openstreetmap.org"}])
        self.assertEqual(sorted(status.values()), ["baharu", "baharu", "bukan kedai yang dibuka", "bukan kedai yang dibuka", "rekod tiada dalam keluaran ini"])
        self.assertLessEqual({a["id"], b["id"]}, {p["id"] for p in done["places"]})

    def test_place_words_and_chains_do_not_make_two_shops_one(self):
        at = lambda n: dict(lat=5.4100 + n / 111_200, lng=100.3400, locality="George Town", postcode="10050")
        road = [self.loaded(950 + n, f"Kedai Kain {n}", f"{n} Jalan Klebang", 5.4130, 100.3400, "George Town") for n in range(5)]
        twins = lambda one, two: "sudah ada di bawah rekod lain" in self.run_list([[x["id"], "Pulau Pinang", "", ""] for x in (one, two)], [one, two], loaded=road)[1].values()
        shop = lambda n, name, metres: place(960 + n, name, "3 Jalan Utara", **at(metres))
        self.assertFalse(twins(shop(0, "Asam Pedas Klebang", 0), shop(1, "Nasi Lemak Berlauk Klebang", 20)))  # Empat alamat berdekatan menulis Klebang.
        self.assertTrue(twins(shop(0, "Asam Pedas Rahmah", 0), shop(1, "Nasi Lemak Berlauk Rahmah", 20)))
        self.assertFalse(twins(shop(0, "KFC Rahmah", 0), shop(1, "Asam Pedas Rahmah", 20)))
        self.assertTrue(twins(shop(0, "KFC", 0), shop(1, "KFC Drive-Thru Jitra", 140)))
        self.assertFalse(twins(shop(0, "KFC", 0), shop(1, "KFC Drive-Thru Jitra", 160)))

    def test_pair_already_checked_by_hand_stays_two_shops(self):
        at = dict(lng=100.3310, locality="George Town", postcode="10050")
        one, two = place(970, "Asam Pedas Rahmah", "1 Jalan Utara", lat=5.4120, confidence=0.9, **at), place(971, "Rahmah Kari", "2 Jalan Utara", lat=5.4121, confidence=0.8, **at)
        for checked, n in (("", 1), ("beza", 2)):
            got, *_ = self.run_list([[one["id"], "Pulau Pinang", "", "", ""], [two["id"], "Pulau Pinang", "", "", checked]], [one, two])
            self.assertEqual(len(got["places"]), n, checked)

    def test_openstreetmap_hours_reach_the_same_shop_but_never_replace_its_website(self):
        at = dict(lng=100.3310, locality="George Town", postcode="10050")
        one, two, near = (place(980 + n, name, f"{n} Jalan Utara", lat=lat, **at) for n, name, lat in ((0, "Restoran Subaidah", 5.4120), (1, "Line Clear", 5.4140), (2, "Hameediyah Lama", 5.4160)))
        node = lambda n, name, lat: {"type": "node", "id": n, "lat": lat, "lon": 100.3310, "tags": {"name": name, "amenity": "restaurant", "opening_hours": "08:00-20:00"}}
        week = lambda a, b: [[[a, b]]] * 7
        old = [{"id": "src-" + two["id"], "hours": week(600, 700), "source": "lineclear.my"}, {"id": "src-lama", "hours": week(60, 900), "source": "openstreetmap.org"}]
        _, status, _ = self.run_list([[x["id"], "Pulau Pinang", "Mamak", ""] for x in (one, two, near)], [one, two, near])
        self.assertEqual(set(status.values()), {"baharu"})
        got, status, _ = self.run_list([*([x["id"], "Pulau Pinang", "Mamak", ""] for x in (one, two, near)), *([f"node/{n}", "Pulau Pinang", "", ""] for n in (1, 2, 3))], [one, two, near],
                                       osm=[node(1, "Subaidah", 5.4121), node(2, "Line Clear", 5.4141), node(3, "Hameediyah", 5.4161)], hours=old)
        self.assertEqual([status[f"node/{n}"] for n in (1, 2, 3)], ["sudah ada di bawah rekod lain"] * 3)
        self.assertEqual({h["id"]: h["hours"] for h in self.hours}, {"src-" + one["id"]: week(480, 1200), "src-lama": week(60, 900)})  # "Hameediyah" hanya mirip.

    def test_openstreetmap_kind_and_name_come_from_its_tags(self):
        self.assertEqual([s.osm_kind(t) for t in ({"amenity": "restaurant", "cuisine": "Chinese;noodle"}, {"amenity": "restaurant", "cuisine": "noodle"}, {"amenity": "fast_food"}, {"shop": "bakery"})],
                         ["chinese_restaurant", "restaurant", "fast_food_restaurant", "bakery"])
        node = {"type": "node", "id": 5, "lat": 5.4120, "lon": 100.3310, "tags": {"name:ms": "Dapur Homemade Recipe", "name:zh": "家", "amenity": "restaurant", "cuisine": "malay"}}
        got, *_ = self.run_list([["node/5", "Pulau Pinang", "", ""]], osm=[node])
        self.assertEqual([(p["name"], p["category"]) for p in got["places"]], [("Dapur Homemade Recipe", "Masakan Malaysia")])

    def test_shop_at_the_border_joins_an_area_of_a_known_state(self):
        perak = [self.loaded(1000 + n, f"Kedai Perak {n}", "", 3.0500 + n / 90000, 101.6200, "Tanjung Malim") for n in range(20)]
        shop = place(1050, "Nasi Ayam Sempadan", "", lat=3.0501, lng=101.6201, locality="Puchong", postcode=None)
        got, *_ = self.run_list([[shop["id"], "Selangor", "", ""]], [shop], loaded=perak)
        self.assertEqual([(p["area"], p["state"]) for p in got["places"]], [("Puchong", "Selangor")])

    def test_openstreetmap_licence_is_refused_without_the_option(self):
        shop = place(911, "Mamak Terbuka", "5 Jalan Utara", lat=5.4120, lng=100.3310, locality="George Town", postcode="10050")
        shop["sources"] = [{"dataset": "OpenStreetMap", "license": "ODbL-1.0"}]
        got, status, _ = self.run_list([[shop["id"], "Pulau Pinang", "Mamak", ""]], [shop])
        self.assertEqual((got["places"], status[shop["id"]]), ([], "lesen tidak dikenali"))

    def test_listed_shop_that_was_too_weak_for_its_area_is_shown(self):
        weak, other = place(908, "Restoran Khulafa", "9, Jalan Kenari 5", confidence=0.45), place(909, "Restoran Entah", "11, Jalan Kenari 5", confidence=0.45)
        with mock.patch.dict(gabung.TARGET, daerah=10):  # Daerah yang sudah cukup kedai: hanya 0.6 ke atas dipapar.
            got, status, done = self.run_list([[weak["id"], "Selangor", "Mamak", "mamak"]], [weak, other], [weak, other])
        self.assertEqual((status[weak["id"]], got["confirmed"][0]["category"], got["confirmed"][0]["confidence"]), ("tersorok, kini dipapar", "Mamak", 0.45))
        self.assertEqual((done["least"]["Puchong"], done["always"]), (0.6, [weak["id"]]))


if __name__ == "__main__":
    unittest.main()
