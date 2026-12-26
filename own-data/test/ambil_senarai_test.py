"""python3 own-data/test/ambil_senarai_test.py  (perlu pyarrow, numpy dan scipy; tiada rangkaian)"""
import csv, json, os, subprocess, sys, tempfile, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "sources")); sys.path.insert(0, HERE)
import pyarrow as pa, pyarrow.parquet as pq
import ambil_senarai as s, ambil_overture as o
from ambil_cawangan_test import STREET, place

SITE = "official:mcdonalds.com.my"
HEAD = ["nama", "alamat", "negeri", "sumber", "lat", "lng", "titik", "rekod_dipilih"]


class Lots(unittest.TestCase):
    def test_lot_numbers(self):
        self.assertEqual(s.lots("Lot Nos. 5730, 5731 & 5732, Jalan Jelawat"), {"5730", "5731", "5732"})
        self.assertEqual(s.lots("PT 1536, Jalan Semenyih, 43500 Semenyih"), {"1536"})
        self.assertEqual(s.lots("No. 5, Jalan Kenari 5, 47100 Puchong"), set())

    def test_town_names_are_towns(self):
        for bad in ("Mukim Tebrau", "Jalan Delima", "Johor", "Daerah Langkawi"): self.assertTrue(s.UNCLEAR.search(bad), bad)
        for good in ("Johor Bahru", "Kuah", "Batu Pahat"): self.assertFalse(s.UNCLEAR.search(good), good)
        self.assertEqual(s.town("1, Jalan A, 10050 Georgetown, Pulau Pinang", "Pulau Pinang"), "George Town")


class Branches(unittest.TestCase):
    def run_list(self, rows, places=()):
        """Jalankan skrip atas senarai cawangan; pulangkan (hasil, peta nama -> cawangan)."""
        data = STREET + list(places)
        with tempfile.TemporaryDirectory() as d:
            at = lambda f: os.path.join(d, f)
            pq.write_table(pa.Table.from_pylist(data), at("t.parquet"))
            with open(at("k.json"), "w") as f: json.dump(o.build(data, "2026-12-16.0")[0], f)
            with open(at("s.csv"), "w", newline="") as f: csv.writer(f).writerows([HEAD, *rows])
            done = subprocess.run([sys.executable, s.__file__, "--senarai", at("s.csv"), "--jenama", "McDonald's", "--corak", r"\bma?c ?donald", "--bukan", "kiosk", "--kedai", at("k.json"),
                            "--tempat", at("t.parquet"), "--jenis", "Makanan segera", "--keluar", d, "--keluaran", "2026-12-26.0"], capture_output=True, text=True)
            self.assertEqual(done.returncode, 0, done.stderr[-900:])
            with open(at("senarai-mcdonald-s.json")) as f: got = json.load(f)
        return got, {p["name"]: p for p in got["places"] + got["confirmed"]}

    def test_official_pin_is_kept_when_it_fits_the_address(self):
        got, by = self.run_list([["McDonald's Kenari DT", "Lot 9, Jalan Kenari 5, 47100 Puchong, Selangor", "Selangor", SITE, 3.0462, 101.6201, "rasmi", ""]])
        p = by["McDonald's Kenari DT"]
        self.assertEqual((p["lat"], p["lng"], p["dataset"], p["license"], p["area"]), (3.0462, 101.6201, SITE, "CC0-1.0", "Puchong"))

    def test_official_pin_far_from_its_address_is_not_used(self):
        _, by = self.run_list([["McDonald's Kenari DT", "9, Jalan Kenari 5, 47100 Puchong, Selangor", "Selangor", SITE, 2.13036, 111.51651, "rasmi", ""]])
        self.assertAlmostEqual(by["McDonald's Kenari DT"]["lat"], 3.0459, 3)

    def test_unofficial_pin_is_never_stored(self):
        got, _ = self.run_list([["McDonald's Entah", "Jalan Tiada, 47100 Puchong, Selangor", "Selangor", SITE, 3.05, 101.63, "", ""]])
        self.assertEqual(got["places"] + got["confirmed"], [])

    def test_same_lot_finds_the_branch_and_the_copied_wrong_pin_is_dropped(self):
        real = place(40, "McDonald's", "5730 Jalan Jelawat", lat=3.052)
        copy = place(41, "McDonald's", "Lot Nos. 5730, 5731 & 5732, Jalan Jelawat", lat=3.09)
        got, by = self.run_list([["McDonald's Caltex Prai DT", "Lot Nos. 5730, 5731 & 5732, Jalan Jelawat, 47100 Puchong, Selangor", "Selangor", SITE, 3.09, 101.62, "salah", ""]], [real, copy])
        self.assertEqual((by["McDonald's Caltex Prai DT"]["id"], got["duplicates"]), (real["id"], [copy["id"]]))

    def test_records_of_one_branch_become_one(self):
        near, bare, other = place(50, "McDonald's", "Jalan Kenari 5", lat=3.0461), place(51, "Mcdonalds", "", lat=3.052), place(52, "McDonald's Ice Cream Kiosk", "Jalan Kenari 5", lat=3.0463)
        got, by = self.run_list([["McDonald's Kenari DT", "Jalan Kenari 5, 47100 Puchong, Selangor", "Selangor", SITE, 3.0462, 101.62, "rasmi", ""]], [near, bare, other])
        self.assertEqual((by["McDonald's Kenari DT"]["id"], by["McDonald's Kenari DT"]["lat"], got["duplicates"]), (near["id"], 3.0462, [bare["id"]]))


if __name__ == "__main__":
    unittest.main()
