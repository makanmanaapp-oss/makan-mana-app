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
    def run_list(self, rows, places=(), base=()):
        """Jalankan skrip dan gabung.py; pulangkan (hasil, status mengikut ID, fail siap)."""
        with tempfile.TemporaryDirectory() as d:
            at = lambda f: os.path.join(d, f)
            pq.write_table(pa.Table.from_pylist(STREET + FAR + list(places)), at("t.parquet"))
            with open(at("sumber-kedai.json"), "w") as f: json.dump(o.build(STREET + list(base), "2026-12-16.0")[0], f)
            with open(at("s.csv"), "w", newline="") as f: csv.writer(f).writerows([["rekod", "negeri", "jenis", "tanda"], *rows])
            for command in ([s.__file__, "--senarai", at("s.csv"), "--nama", "mamak", "--tempat", at("t.parquet"), "--kedai", at("sumber-kedai.json"), "--keluaran", "2026-12-26.0", "--keluar", d],
                            [gabung.__file__, "--folder", d]):
                with mock.patch.object(sys, "argv", command), contextlib.redirect_stdout(io.StringIO()): (s if command[0] == s.__file__ else gabung).main()
            with open(at("senarai-mamak.json")) as f: got = json.load(f)
            with open(at("senarai-mamak.csv"), encoding="utf-8-sig") as f: status = {r["id"]: r["status"] for r in csv.DictReader(f)}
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

    def test_listed_shop_that_was_too_weak_for_its_area_is_shown(self):
        weak, other = place(908, "Restoran Khulafa", "9, Jalan Kenari 5", confidence=0.45), place(909, "Restoran Entah", "11, Jalan Kenari 5", confidence=0.45)
        with mock.patch.dict(gabung.TARGET, daerah=10):  # Daerah yang sudah cukup kedai: hanya 0.6 ke atas dipapar.
            got, status, done = self.run_list([[weak["id"], "Selangor", "Mamak", "mamak"]], [weak, other], [weak, other])
        self.assertEqual((status[weak["id"]], got["confirmed"][0]["category"], got["confirmed"][0]["confidence"]), ("tersorok, kini dipapar", "Mamak", 0.45))
        self.assertEqual((done["least"]["Puchong"], done["always"]), (0.6, [weak["id"]]))


if __name__ == "__main__":
    unittest.main()
