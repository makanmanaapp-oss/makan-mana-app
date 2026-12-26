"""python3 own-data/test/gerai_test.py  (perlu pyarrow, requests, numpy dan scipy)"""
import os, sys, unittest

sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "sources"))
from ambil_overture import NOT_A_SHOP
from ambil_senarai import phrases, town
from gabung import brand, merge, thresholds
from gerai import market, mislabelled, without_side_job


class Markets(unittest.TestCase):
    def test_a_market_by_its_own_name(self):
        for name, kind in {"Pasar Malam Taman Maznah": "Pasar malam", "Maphilindo Pasar Malam": "Pasar malam", "Uptown Kota Bharu": "Pasar malam", "Pasar Tani Setia Alam": "Pasar tani",
                           "Sg Buloh Morning Market": "Pasar pagi", "Medan Selera Kemasik": "Medan selera", "KB Mall Food Court": "Medan selera", "Pasar Besar Marang": "Pasar awam",
                           "Pasar Malam Padang Tembak (& Ramadhan Bazaar)": "Pasar malam"}.items(): self.assertEqual(market(name), kind, name)

    def test_not_a_market(self):
        for name in ("Bazar Ramadhan Gombak Setia", "Chiang Heng Jewellery Uptown", "De Uptown Hotel", "Kak Yam Itik Serati Pasar Besar Siti Aisyah", "Nasi Lemak Pasar Malam",
                     "Fedex, Damansara Uptown", "Restoran Ali"): self.assertIsNone(market(name), name)

    def test_a_shop_in_uptown_keeps_its_own_kind(self):
        self.assertIsNone(market("MK Hotpot Uptown", food=True))
        self.assertEqual(market("Uptown Senawang", food=True), "Pasar malam")


class Stalls(unittest.TestCase):
    def test_kept(self):
        for name, tax in {"Warung bulqini": "grocery_store", "Nasi Dagang Din": "professional_service", "Laksa Penang Bawah Pokok": "arcade", "Keropok Lekor Wawan": "specialty_foods_store",
                          "Seniman Kitchen": "grocery_store", "十分粥道": "professional_service", "Pasar Malam Bachok": "night_market"}.items(): self.assertTrue(mislabelled(name, tax), name)

    def test_left_out(self):
        for name, tax in {"Kedai Dobi Millenium": "laundromat", "KAFE DOBI": "food_delivery_service", "Western Union": "money_transfer_service", "Pangsapuri Laksamana Block E": "historic_site",
                          "Kabinet Dapur Murah": "furniture_store", "Pembekal Ayam Borong": "food_and_beverage_store", "Kedai Makanan Kucing": "grocery_store", "Masjid Kampung Nasi Dingin": "mosque",
                          "Best Western Hotel": "hotel", "Bazar Ramadhan Puchong": "night_market", "Wilion Kitchen Cabinet": "grocery_store", "Nurul's Cafe": "laundromat"}.items():
            self.assertFalse(mislabelled(name, tax), name)

    def test_a_shop_that_also_caters(self):
        shop = lambda n, food=True: not NOT_A_SHOP.search(without_side_job(n, food))
        self.assertTrue(shop("Impian Cafe & Catering") and shop("Restoran Resepi Bonda") and shop("Waks Shake HQ"))
        self.assertFalse(shop("Laksa D'Pokok Catering") or shop("Roti Canai Frozen") or shop("Ayam Kicap Gaduh HQ", False))


class Lists(unittest.TestCase):
    def test_town(self):
        self.assertEqual([town(a, s) for a, s in (("No 2, 83000 Batu Pahat, Johor", "Johor"), ("5, 84900 Tangkak Johor", "Johor"), ("1, 75000 MELAKA", "Melaka"), ("Lot 5, Jalan Besar", "Perak"))],
                         ["Batu Pahat", "Tangkak", "Melaka", "Perak"])

    def test_phrases(self):
        self.assertEqual(phrases("Lot L1-09, Netizen Residensi, Jalan Besar, 43200 Cheras"), ["netizen residensi"])

    def test_merge(self):
        shop = lambda i, name, c, lat=3.1, area="Klang": {"id": i, "name": name, "confidence": c, "lat": lat, "lng": 101.5, "area": area}
        rows, gone = merge([shop("a", "Zus Coffee", 0.4), shop("b", "Zus Coffee", 0.5, 3.2), shop("c", "Kedai", 0.4), shop("d", "Zus Coffee", 0.77)],
                           [{"confirmed": [shop("d", "ZUS Coffee Klang", 0.9)], "places": [shop("e", "ZUS Coffee Meru", 0.95, 3.3)]}])
        self.assertEqual(gone, {"a"})  # Rekod lemah di sebelah cawangan yang disahkan.
        self.assertEqual({p["id"]: p["name"] for p in rows}["d"], "ZUS Coffee Klang")
        self.assertEqual(brand("Shin Zushi"), None)

    def test_thresholds(self):
        rows = [{"area": "Klang", "confidence": 0.9}] * 5000 + [{"area": "Banting", "confidence": 0.9}, {"area": "Seremban", "confidence": 0.9}, {"area": "Puncak Alam", "confidence": 0.9}]
        self.assertEqual(thresholds(rows), {"Klang": 0.6, "Banting": 0.3, "Seremban": 0.3, "Puncak Alam": 0.2})


if __name__ == "__main__":
    unittest.main()
