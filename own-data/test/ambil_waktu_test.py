"""python3 own-data/test/ambil_waktu_test.py  (tiada rangkaian diperlukan)"""
import os, sys, unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "sources"))
import ambil_waktu as w

every = lambda *spans: [[list(s) for s in spans] for _ in range(7)]


def shop(name="KFC", address="", postcode="40100", lat=3.07, lng=101.55, **k):
    return {"id": k.get("id", "x"), "name": name, "address": address, "postcode": postcode, "lat": lat, "lng": lng}


def branch(name="KFC", address="", at=(3.07, 101.55), week=None):
    return {"brand": "KFC", "name": name, "address": address, "at": at, "week": week or every((600, 1320)), "raw": "x"}


class Hours(unittest.TestCase):
    def test_osm(self):
        self.assertEqual(w.from_osm("Mo-Su 10:00-22:00"), every((600, 1320)))
        self.assertEqual(w.from_osm("24/7"), every((0, 1440)))
        self.assertEqual(w.from_osm("10:00-15:00, 17:00-22:00"), every((600, 900), (1020, 1320)))
        self.assertEqual(w.from_osm("Mo-Su,PH 09:00-22:00; PH off"), every((540, 1320)))
        self.assertEqual(w.from_osm("Mo-Fr 07:00-00:00; Sa, Su 07:00-1:00")[4:], [[[420, 1440]], [[420, 1500]], [[420, 1500]]])
        self.assertIsNone(w.from_osm("Mo-Su 17:00-12:30", 1320))
        self.assertIsNone(w.from_osm("20:00-03:00"))
        self.assertEqual(w.from_osm("20:00-03:00", 1320), every((1200, 1620)))
        self.assertEqual(w.from_osm("Mo-Su 00:00-02:00,08:00-24:00"), every((480, 1560)))
        self.assertEqual(w.from_osm("Mo-Th 10:30-23:00; Fr-Su 10:30-24:00")[3:5], [[[630, 1380]], [[630, 1440]]])

    def test_words(self):
        self.assertEqual(w.from_words("Business Hours: 7:00am - 12:30am"), every((420, 1470)))
        self.assertEqual(w.from_words("Daily 10:00am - 10:00pm"), every((600, 1320)))
        self.assertEqual(w.from_words("Sun - Thur 9:00 am - 10:00pm / Fri & Sat 9:00 am - 10:30pm")[3:7],
                         [[[540, 1320]], [[540, 1350]], [[540, 1350]], [[540, 1320]]])

    def test_doubtful_hours_are_dropped(self):
        for text in ["Mo-Su 10:00-11:00", "Mo-Su 14:00-21:00", "Mo-Su 12:00-22:00", "entah", ""]:
            self.assertIsNone(w.from_osm(text), text)
        self.assertIsNone(w.from_words("Ask in store"))


class Match(unittest.TestCase):
    def names(self, ours, theirs): return [(o["id"], t["name"]) for o, t, _, _ in w.match(ours, theirs)]

    def test_near(self):
        self.assertEqual(self.names([shop()], [branch("A")]), [("x", "A")])
        self.assertEqual(self.names([shop()], [branch("A", at=(3.074, 101.55))]), [])

    def test_two_records_of_one_shop(self):
        self.assertEqual(self.names([shop(id="a"), shop(id="b", lat=3.0701)], [branch("A")]), [("a", "A"), ("b", "A")])

    def test_two_branches_equally_near(self):
        two = [branch("A", at=(3.0703, 101.55)), branch("B", at=(3.0697, 101.55), week=every((480, 1320)))]
        self.assertEqual(self.names([shop()], two), [])

    def test_another_road_is_another_shop(self):
        self.assertEqual(self.names([shop(address="Jalan 22/19")], [branch("A", "Jalan 52/4")]), [])

    def test_no_coordinates(self):
        mall = branch("Tealive IOI Mall Damansara, Petaling Jaya", "Lot CC-K44, IOI Mall Damansara, 47410 Petaling Jaya", at=None)
        other = branch("Tealive Aman Suria", "Jalan PJU 1/43, 47301 Petaling Jaya", at=None, week=every((480, 1320)))
        self.assertEqual(self.names([shop("Tealive", "IOI Mall Damansara", "47410")], [mall, other]), [("x", mall["name"])])
        self.assertEqual(self.names([shop("Tealive", "Paradigm Mall", "47301")], [mall, other]), [])


if __name__ == "__main__":
    unittest.main()
