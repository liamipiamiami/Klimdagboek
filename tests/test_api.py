"""De iPhone-app praat met /api/v1, niet met de HTML-site."""
import importlib
import os
import sqlite3
import sys
import tempfile
import time
import unittest

from werkzeug.security import generate_password_hash


class ApiTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = tempfile.TemporaryDirectory()
        os.environ["KD_DB"] = os.path.join(cls.tmp.name, "klimdagboek.db")
        os.environ["KD_SECRET"] = "testgeheim-api"
        os.environ["KD_INSECURE"] = "1"
        sys.path.insert(0, str(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
        for name in ("app", "api"):
            sys.modules.pop(name, None)
        cls.app = importlib.import_module("app")
        conn = sqlite3.connect(os.environ["KD_DB"])
        conn.execute("INSERT INTO gebruikers (naam, wachtwoord, beheerder) VALUES (?,?,0)",
                     ("liam", generate_password_hash("lang-wachtwoord")))
        conn.commit()
        conn.close()
        cls.client = cls.app.app.test_client()

    def token(self):
        antwoord = self.client.post("/api/v1/login", json={"naam": "liam", "wachtwoord": "lang-wachtwoord"})
        self.assertEqual(antwoord.status_code, 200, antwoord.get_data(as_text=True))
        return {"Authorization": "Bearer " + antwoord.get_json()["token"]}

    def test_status_zonder_login(self):
        self.assertEqual(self.client.get("/api/v1/status").get_json()["api"], 1)

    def test_website_houdt_csrf(self):
        self.assertEqual(self.client.post("/login", data={"naam": "liam", "wachtwoord": "x"}).status_code, 400)

    def test_login_agenda_en_sessie(self):
        self.assertEqual(self.client.post("/api/v1/login", json={"naam": "liam", "wachtwoord": "fout"}).status_code, 401)
        self.assertEqual(self.client.get("/api/v1/agenda").status_code, 401)
        headers = self.token()
        agenda = self.client.get("/api/v1/agenda?aantal=1", headers=headers)
        self.assertEqual(agenda.status_code, 200)
        self.assertTrue(agenda.get_json()["maanden"])
        gemaakt = self.client.post("/api/v1/training", headers=headers, json={
            "datum": "2026-12-17", "type": "Boulderen",
            "start_tijd": "18:00", "eind_tijd": "20:00",
            "gevoel": 4, "plezier": 3.5, "notities": "harde moves",
            "blokken": {"warmup": {"min": 15, "info": "schouders"}},
            "boulders": [{"graad": "6B", "naam": "maan", "status": "flash"}],
            "sets": [{"naam": "Pull-up", "sets": 3, "reps": 8}],
        })
        self.assertEqual(gemaakt.status_code, 200, gemaakt.get_data(as_text=True))
        self.assertEqual(gemaakt.get_json()["training"]["duur_min"], 120)
        dag = self.client.get("/api/v1/dag/2026-12-17", headers=headers).get_json()
        self.assertEqual(dag["trainingen"][0]["type"], "Boulderen")
        self.assertEqual(dag["trainingen"][0]["boulders"][0]["status"], "flash")
        sessie = self.client.post("/api/v1/sessie", headers=headers, json={"start": int(time.time() * 1000) - 60_000})
        self.assertEqual(sessie.status_code, 200, sessie.get_data(as_text=True))
        self.assertTrue(sessie.get_json()["id"])
        weg = self.client.delete(f"/api/v1/sessie/{sessie.get_json()['id']}", headers=headers)
        self.assertEqual(weg.status_code, 200)
        workouts = self.client.get("/api/v1/workouts?spier=klimmen", headers=headers)
        self.assertEqual(workouts.status_code, 200)
        self.assertTrue(workouts.get_json()["items"])
        self.client.post("/api/v1/workouts/bewaar", headers=headers, json={"naam": "Pull-up", "aan": True})
        fases = self.client.post("/api/v1/fases", headers=headers, json={
            "actie": "nieuw", "van": "2026-12-14", "tot": "2026-12-20", "fase": "kracht"})
        self.assertEqual(fases.status_code, 200, fases.get_data(as_text=True))
        self.assertEqual(fases.get_json()["perioden"][0]["fase"], "kracht")
        self.assertIn("mijn", self.client.get("/api/v1/routines", headers=headers).get_json())
        export = self.client.get("/api/v1/export", headers=headers)
        self.assertEqual(export.status_code, 200, export.get_data(as_text=True))
        self.assertEqual(export.get_json()["trainingen"][0]["datum"], "2026-12-17")
        self.assertEqual(self.client.get("/api/v1/export.csv", headers=headers).status_code, 200)
        koppel = self.client.get("/api/v1/koppelingen", headers=headers).get_json()
        self.assertFalse(koppel["verbonden"])
        self.assertEqual(self.client.get("/api/v1/beheer", headers=headers).status_code, 403)
        self.assertEqual(self.client.post("/api/v1/beheer/categorie", headers=headers, json={"naam": "Hangboard"}).status_code, 403)


if __name__ == "__main__":
    unittest.main()
