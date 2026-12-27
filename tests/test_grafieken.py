import json, sys, unittest
from html import unescape
from pathlib import Path
from zoneinfo import ZoneInfo

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import grafieken

TZ = ZoneInfo("Europe/Amsterdam")
NAMEN = {"warmup": "Warm up", "comp": "Comp blocks"}
T = 1_800_000_000


def data(verloop):
    return json.loads(unescape(verloop["svg"].split('data-graf="')[1].split('"')[0]))


class SessieTests(unittest.TestCase):
    def maak(self, tijdlijn, hr, blokken, begin=None, eind=None):
        return grafieken.sessie(tijdlijn, hr, blokken, NAMEN, 190, TZ, begin, eind)

    def test_balk_uit_urenverdeling(self):
        v = self.maak([], [], {"warmup": 20, "comp": 40}, T, T + 5400)
        self.assertEqual([d[:3] for d in data(v)["delen"]],
                         [[T, T + 1200, "Warm up"], [T + 1200, T + 3600, "Comp blocks"]])
        self.assertTrue(v["geschat"])

    def test_live_tijden_als_ze_kloppen(self):
        tijdlijn = [["comp", T, T + 600], ["warmup", T + 600, T + 900]]
        v = self.maak(tijdlijn, [[T + 100, 150]], {"comp": 10, "warmup": 5})
        self.assertFalse(v["geschat"])
        self.assertEqual(v["rijen"][0]["gem"], 150)

    def test_aangepaste_urenverdeling_wint(self):
        v = self.maak([["comp", T, T + 600]], [[T + 100, 150]], {"comp": 30}, T, T + 3600)
        self.assertTrue(v["geschat"])
        self.assertEqual(v["rijen"][0]["min"], 30)
        self.assertIsNone(v["rijen"][0]["gem"])

    def test_alleen_minuten(self):
        v = self.maak([], [], {"warmup": 15})
        self.assertTrue(data(v)["relatief"])
        self.assertEqual(data(v)["kop"][0], "15 min")

    def test_eigen_volgorde(self):
        tijdlijn = [["comp", T, T + 600], ["warmup", T + 600, T + 900]]
        v = grafieken.sessie(tijdlijn, [[T + 100, 150]], {"comp": 10, "warmup": 5}, NAMEN, 190, TZ,
                             volgorde=["warmup", "comp"])
        self.assertEqual([d[:3] for d in data(v)["delen"]],
                         [[T, T + 300, "Warm up"], [T + 300, T + 900, "Comp blocks"]])
        self.assertEqual(v["rijen"][0]["gem"], 150)

    def test_niets(self):
        self.assertIsNone(self.maak([], [], {}))


if __name__ == "__main__":
    unittest.main()
