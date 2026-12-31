"""python3 own-data/test/alamat_dekat_test.py (perlu shapely)"""
import pathlib
import sys
import unittest

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[1] / "sources"))
from alamat_dekat import addresses, usable  # noqa: E402


def road(way, name, lat, kind="residential"):
    return (way, name, kind, [(lat, 101.0), (lat, 101.01)])


def shop(lat, area="Puncak Alam", state="Selangor"):
    return {"id": "src-1", "lat": lat, "lng": 101.005, "area": area, "state": state}


class Addresses(unittest.TestCase):
    def one(self, s, *roads):
        return addresses([s], list(roads))[0]

    def test_nearest_named_road(self):
        row = self.one(shop(3.0), road(1, "Jalan Jauh", 3.0008), road(2, "Jln Dekat", 3.0002))
        self.assertEqual(row, {
            "id": "src-1",
            "address": "Berhampiran Jalan Dekat, Puncak Alam",
            "from": "openstreetmap:way/2",
        })

    def test_highway_only_when_nothing_else_is_close(self):
        near = road(1, "Lebuhraya Contoh", 3.0002, "motorway")
        self.assertIn("Jalan Biasa", self.one(shop(3.0), near, road(2, "Jalan Biasa", 3.0004))["address"])
        self.assertIn("Lebuhraya", self.one(shop(3.0), near)["address"])

    def test_area_when_no_road_is_near(self):
        far = road(1, "Jalan Jauh", 3.002)
        self.assertEqual(self.one(shop(3.0), far)["address"], "Puncak Alam, Selangor")
        self.assertEqual(self.one(shop(3.0), far)["from"], "area")
        for area, state in [("Selangor", "Selangor"), ("Kajang", None)]:
            self.assertEqual(self.one(shop(3.0, area, state), far)["address"], area)

    def test_names_that_help_nobody(self):
        for name in ["Jalan", "12", "Jalan Tanpa Nama", "Parking B1", "Susur Keluar", "x" * 71]:
            self.assertFalse(usable(name), name)
        self.assertTrue(usable("Jalan 7/2"))


if __name__ == "__main__":
    unittest.main()
