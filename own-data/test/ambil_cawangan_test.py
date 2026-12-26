"""python3 own-data/test/ambil_cawangan_test.py  (perlu pyarrow, numpy dan scipy; tiada rangkaian)"""
import os, sys, tempfile, unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "sources"))
import pyarrow as pa, pyarrow.parquet as pq
import ambil_cawangan as c, ambil_overture as o, kawasan, malam, rangkaian as r

FOOD, SHOPPING = ["food_and_drink"], ["shopping"]


def place(n, name, address, lat=3.045, lng=101.62, postcode="47100", kind=FOOD, tax="restaurant", confidence=0.9, locality=None):
    return {"id": f"00000000-0000-4000-8000-{n:012d}", "names": {"primary": name}, "taxonomy": {"primary": tax, "hierarchy": kind}, "confidence": confidence,
            "addresses": [{"freeform": address, "postcode": postcode, "locality": locality}], "sources": [{"dataset": "meta", "license": "CDLA-Permissive-2.0"}],
            "operating_status": "open", "bbox": {"xmin": lng, "xmax": lng, "ymin": lat, "ymax": lat}}


# Dua puluh kedai Puchong, 11 m antara satu sama lain, di jalan yang sama.
STREET = [place(n, f"Kedai Nombor {n}", f"{n}, Jalan Kenari 5", lat=3.045 + n * 0.0001) for n in range(1, 21)]


def branch(name, address, at=None, brand="Tealive"):
    return {"brand": brand, "site": "x", "name": name, "address": address, "raw": "", "week": None, "at": at}


class Filter(unittest.TestCase):
    def kept(self, *rows): return {p["name"]: p for p in o.build(STREET + list(rows), "2026-12-16.0")[0]["places"] if not p["name"].startswith("Kedai")}

    def test_chains_survive_the_word_filter(self):
        got = self.kept(place(30, "Secret Recipe", "1, Jalan A"), place(31, "Pizza Hut Delivery", "2, Jalan B"), place(32, "Resepi Mak Recipe", "3, Jalan C"),
                        place(33, "Nasi Delivery", "4, Jalan D"), place(34, "Secret Recipe HQ", "5, Jalan E"))
        self.assertEqual(set(got), {"Secret Recipe", "Pizza Hut Delivery"})

    def test_chains_filed_as_shops(self):
        got = self.kept(place(30, "FamilyMart", "1, Jalan A", kind=SHOPPING, tax="convenience_store"), place(31, "Kedai Baju", "2, Jalan B", kind=SHOPPING, tax="clothing"),
                        place(32, "Tealive Mart", "3, Jalan C", kind=SHOPPING, tax="shopping"), place(33, "KFC", "9", kind=["lodging"], tax="hotel"))
        self.assertEqual({k: v["category"] for k, v in got.items()}, {"FamilyMart": "Kedai serbaneka"})

    def test_own_address_beats_a_typo(self):
        got = self.kept(place(30, "Betul", "1, Jalan A, Bandar Puchong Jaya", postcode="31650"), place(31, "Lain", "Mid Valley", postcode="59200"),
                        place(32, "Sempadan", "2, Jalan B", locality="Seri Kembangan"), place(33, "Jauh", "3, Jalan C", postcode=None, locality="Kuala Lumpur"))
        self.assertEqual(set(got), {"Betul", "Sempadan"})
        self.assertEqual(got["Betul"]["postcode"], "")


    def test_town_and_state(self):
        far = lambda n, name, address, **k: place(n, name, address, lat=6.12 + n * 0.0001, lng=102.24, **k)
        kota = [far(100 + n, f"Kedai KB {n}", f"{n}, Jalan Temenggong", postcode="15000") for n in range(20)]
        got = self.kept(*kota, far(30, "Burger Abe", "Jalan Hamzah", postcode="15050"), far(31, "Salah Pin", "9, Jalan Merdeka", postcode=None, locality="Shah Alam"),
                        far(32, "Kedai Golok", "Jalan Pracha", postcode="16800") | {"addresses": [{"country": "TH", "freeform": "Sungai Kolok", "postcode": None, "locality": None}]},
                        place(33, "Alamat Kelantan", "1, Jalan A", postcode="15000"), place(34, "Salah Taip", "1, Jalan A, Puchong", postcode="15000"))
        self.assertEqual({k: (v["area"], v["state"], v["night"]) for k, v in got.items()},
                         {"Burger Abe": ("Kota Bharu", "Kelantan", "type"), "Salah Taip": ("Puchong", "Selangor", "")})
        self.assertEqual(got["Salah Taip"]["postcode"], "")


    def test_one_chain_branch_once(self):
        got = self.kept(place(30, "KFC", "G115, Ground Floor"), place(31, "KFC CENTRE POINT", "G115, Ground Floor Centre Point", lat=3.0451), place(32, "KFC Lain", "9, Jalan Z", lat=3.05))
        self.assertEqual(set(got), {"KFC", "KFC Lain"})


class Night(unittest.TestCase):
    def test_names(self):
        for name, want in [("Restoran Al-Haj 24 Jam", "name"), ("Mamak 24/7", "name"), ("Burger Larut Malam", "name"), ("Pasar Malam Batu 8", ""), ("Stall Burger Abe", "type"),
                           ("Restoran Pelita Nasi Kandar", "type"), ("Awe Tomyam & Seafood", "type"), ("Burger King", ""), ("Taman Maju Jaya Cafe", ""), ("Warung Pak Din", ""),
                           ("Restoran Tomyam Sup Gearbox", "type"), ("Kopitiam 24", "")]:
            self.assertEqual(malam.night(name), want, name)
        self.assertEqual(malam.night("Burger Bakar", "Lot 5, AEON Mall Klebang"), "")

    def test_postcodes_do_not_overlap(self):
        codes = [c for towns in kawasan.TOWNS.values() for t in towns.values() for c in t.split()]
        self.assertEqual(len(codes), len(set(codes)))
        self.assertEqual({kawasan.STATE[a] for a in kawasan.AREA.values()}, set(kawasan.TOWNS))


class Reading(unittest.TestCase):
    def test_streets(self):
        self.assertEqual(c.streets("No. 5, Jalan Plumbum R7/R, Seksyen 7"), c.streets("9 Jln Plumbum 7/R"))
        self.assertEqual(c.streets("43, Jalan SS2/64"), c.streets("SS 2/64"))
        self.assertFalse(c.streets("Jalan SS 2/64") & c.streets("Jalan PJU 2/64"))

    def test_code_is_not_a_lot_number(self):
        self.assertEqual(c.code("Lot No PT 46622, HSD 33383, Cyber Valley, 43800 Dengkil"), "43800")
        self.assertEqual(c.code("PT 39738, Mukim Bukit Raja"), "")

    def test_title(self):
        for brand, name, want in [("KFC", "KFC ELMINA TEMU", "KFC Elmina Temu"), ("McDonald's", "Petronas Batu 3 DT", "McDonald's Petronas Batu 3 DT"),
                                  ("Big Apple", "Big Apple Donuts & Coffee SB Mall", "Big Apple Donuts & Coffee SB Mall"), ("Tealive", "Tealive Taman Sri Muda, Selangor", "Tealive Taman Sri Muda")]:
            self.assertEqual(c.title(brand, name, r.BRANDS[brand][0]), want)

    def test_new_hour_wordings(self):
        ten = [[[600, 1320]]] * 7
        for text in ["10.00 AM - 10.00 PM ( Daily )", "10: 00 AM - 10: 00 PM", "Mon – Sun (10 AM – 10 PM)", "10am – 10 pm (Mon - Sun)"]: self.assertEqual(r.from_words(text), ten, text)
        self.assertEqual(r.from_words("10am - 10pm (Sun-Thurs)"), [[[600, 1320]]] * 4 + [None, None, [[600, 1320]]])
        self.assertIsNone(r.from_words("10:00 AM - 10:00 AM"))

    def test_points(self):
        self.assertEqual(r.point("101.6", " 3.1"), (3.1, 101.6))
        self.assertIsNone(r.point("0", "0"))


class Find(unittest.TestCase):
    def setUp(self):
        self.file = tempfile.NamedTemporaryFile(suffix=".parquet")
        pq.write_table(pa.Table.from_pylist(STREET), self.file.name)

    def tearDown(self): self.file.close()

    def find(self, branches, shops=()): return c.find(list(shops), branches, c.Map(self.file.name, branches))

    def test_placed_beside_its_neighbours(self):
        fresh, _, lost, _ = self.find([branch("Tealive Kenari", "10, Jalan Kenari 5, 47100 Puchong, Selangor"), branch("Tealive Entah", "3, Jalan Tiada, 47100 Puchong, Selangor")])
        self.assertEqual([(f["name"], f["area"], f["license"], f["dataset"]) for f in fresh], [("Tealive Kenari", "Puchong", "Official-Site", "official:tealive.com.my")])
        self.assertLess(c.metres((fresh[0]["lat"], fresh[0]["lng"]), (3.046, 101.62)), 60)
        self.assertEqual([t["name"] for t in lost], ["Tealive Entah"])

    def test_same_id_every_time(self):
        one = [branch("Tealive Kenari", "10, Jalan Kenari 5, 47100 Puchong, Selangor")]
        self.assertEqual(self.find(one)[0][0]["id"], self.find(one)[0][0]["id"])

    def test_another_state_is_never_placed_here(self):
        self.assertEqual(self.find([branch("Tealive Temerloh", "8, Jalan Kenari 5, 28000 Temerloh, Pahang"), branch("Tealive X", "Johor, Malaysia", (3.046, 101.62))])[0], [])

    def test_one_we_already_have(self):
        ours = {"id": "a", "name": "Tealive", "address": "10, Jalan Kenari 5", "postcode": "47100", "lat": 3.046, "lng": 101.62, "confidence": 0.4}
        fresh, sure, _, _ = self.find([branch("Tealive Kenari", "10, Jalan Kenari 5, 47100 Puchong, Selangor")], [ours])
        self.assertEqual((fresh, list(sure)), ([], ["a"]))


if __name__ == "__main__":
    unittest.main()
