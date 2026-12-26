import sys, unittest
from datetime import date, timedelta
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import scores

DAG = date(2026, 12, 26)


def nacht(i, **extra):
    return {"dag": (DAG - timedelta(i)).isoformat(), "slaap_min": 490, "bed_min": 515, "diep": 120, "rem": 155,
            "hrv": 60, "rust_hr": 50, "slaap_van": "23:00", **extra}


class Scores(unittest.TestCase):
    def test_honderd_alleen_na_kalibratie(self):
        rows = [nacht(i) for i in range(31)]
        self.assertEqual(scores.slaapscore(rows[0], rows), 100)
        self.assertEqual(scores.slaapscore(rows[0], rows[:5]), 90)

    def test_streng(self):
        rows = [nacht(i) for i in range(30)]
        self.assertLess(scores.slaapscore(nacht(0, slaap_min=390, bed_min=420, diep=70, rem=80), rows), 70)

    def test_herstel_daalt_na_zware_training(self):
        rows = [nacht(i) for i in range(31)]
        eerder = [{"datum": (DAG - timedelta(i)).isoformat(), "type": "Boulderen", "duur_min": 90, "hr": None,
                   "intensiteit": None, "concept": None} for i in range(5, 40, 3)]
        zwaar = {"datum": DAG.isoformat(), "type": "Boulderen", "duur_min": 200, "hr": None, "intensiteit": None, "concept": None}
        vers = scores.herstel(DAG, rows, eerder, 190)
        self.assertIsNone(vers["kalibratie"])
        self.assertLess(scores.herstel(DAG, rows, eerder + [zwaar], 190)["score"], vers["score"] - 15)
        self.assertIn("kalibratie", scores.herstel(DAG, rows, [zwaar], 190))
        self.assertNotIn("Training laatste dagen", [d["naam"] for d in scores.herstel(DAG, rows, [zwaar], 190)["delen"]])
        self.assertIsNone(scores.herstel(DAG, [], [zwaar], 190))


if __name__ == "__main__":
    unittest.main()
