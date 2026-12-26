import unittest

import invoer
import workoutnotities


class VerwerkTest(unittest.TestCase):
    def test_onbruikbaar_antwoord_wordt_notitie(self):
        for antwoord in ("geen idee", "{}", "{kapot"):
            nieuw, _ = invoer.verwerk(antwoord, None, [], "mijn kat keek mee")
            self.assertEqual(nieuw, {"notities": "mijn kat keek mee"})

    def test_rest_wordt_aan_notitie_toegevoegd(self):
        nieuw, _ = invoer.verwerk('{"gevoel": 9, "weer": "koud", "cafeine": "koffie"}', {"notities": "eerder",
                                  **dict.fromkeys(("cafeine", "blokken"))}, [], "x")
        self.assertEqual(nieuw["cafeine"], "koffie")
        self.assertEqual(nieuw["notities"], "eerder\nGevoel: 9\nweer: koud")

    def test_workouts_met_titel_en_beschrijving(self):
        nieuw, _ = invoer.verwerk('{"workouts": [{"titel": "Hangboard", "tekst": "5 x 10 s\\n20 mm"}, "Pull-ups"]}',
                                  {"oefeningen": "Oud", "blokken": None}, [], "x")
        self.assertEqual(workoutnotities.lezen(nieuw["oefeningen"]),
                         [("Oud", ""), ("Hangboard", "5 x 10 s\n20 mm"), ("Pull-ups", "")])


if __name__ == "__main__":
    unittest.main()
