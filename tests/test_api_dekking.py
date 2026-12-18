"""Houdt de API gelijk met de website: elke route van de website staat hier met zijn API-tegenhanger.

Komt er een route bij op de website (nieuwe pagina of knop) en staat hij hier niet, dan faalt deze test. Dan
moet er óf een /api/v1-endpoint voor komen (zodat de iPhone-app het ook kan), óf het hoort bewust alleen op
de website en komt hier met een reden in BEWUST_ALLEEN_WEB."""
import importlib
import os
import sqlite3
import sys
import tempfile
import unittest

from werkzeug.security import generate_password_hash

# website-endpoint -> api-pad (begin van de route) dat hetzelfde doet
API_TEGENHANGER = {
    "index": "/api/v1/agenda", "more_months": "/api/v1/agenda", "login": "/api/v1/login", "logout": "/api/v1/uitloggen",
    "save": "/api/v1/training", "delete": "/api/v1/training", "questionnaire": "/api/v1/dag",
    "session_update": "/api/v1/sessie", "session_discard": "/api/v1/sessie",
    "workout_page": "/api/v1/workouts", "workout_exercises": "/api/v1/workouts", "workout_save": "/api/v1/workouts/log",
    "workout_bookmark": "/api/v1/workouts/bewaar", "workout_customize": "/api/v1/workouts/aanpassen",
    "exercise_photo": "/api/v1/workouts",  # foto's komen als volledige url mee in de workoutlijst
    "routine_overview": "/api/v1/routines", "routine_mine": "/api/v1/routines", "routine_catalog": "/api/v1/routines",
    "routine_download": "/api/v1/routines", "routine_mine_save": "/api/v1/routines/mijn/opslaan",
    "routine_mine_delete": "/api/v1/routines/mijn", "routine_save": "/api/v1/routines/catalogus",
    "routine_delete": "/api/v1/routines/catalogus",
    "fases_page": "/api/v1/fases", "set_phase_names": "/api/v1/fases/namen",
    "coach": "/api/v1/coach", "coach_count": "/api/v1/coach", "coach_ask": "/api/v1/coach", "coach_key": "/api/v1/beheer/ai",
    "save_ai_settings": "/api/v1/beheer/ai", "research": "/api/v1/beheer/onderzoek",
    "add_research_study": "/api/v1/beheer/onderzoek", "delete_research_study": "/api/v1/beheer/onderzoek",
    "add_exercise_category": "/api/v1/beheer/categorie", "delete_exercise_category": "/api/v1/beheer/categorie",
    "save_exercise": "/api/v1/beheer/oefening", "update_website": "/api/v1/beheer/update", "settings_page": "/api/v1/beheer",
    "account_page": "/api/v1/ik", "set_password": "/api/v1/wachtwoord", "avatar": "/api/v1/avatar", "set_avatar": "/api/v1/avatar",
    "links": "/api/v1/koppelingen", "boardsesh_sync": "/api/v1/koppelingen/boardsesh/sync",
    "boardsesh_stop": "/api/v1/koppelingen/boardsesh", "export_json": "/api/v1/export", "export_csv": "/api/v1/export.csv",
}

BEWUST_ALLEEN_WEB = {
    "boardsesh_app": "inloggen bij Boardsesh gaat via de browser",
    "boardsesh_connect": "inloggen bij Boardsesh gaat via de browser",
    "boardsesh_callback": "terugkeer-adres van Boardsesh in de browser",
    "set_theme": "kleuren staan per apparaat; de app heeft eigen instellingen",
    "privacy": "vaste tekstpagina",
}


class ApiDekking(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = tempfile.TemporaryDirectory()
        os.environ["KD_DB"] = os.path.join(cls.tmp.name, "klimdagboek.db")
        os.environ["KD_SECRET"] = "testgeheim-dekking"
        os.environ["KD_INSECURE"] = "1"
        sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
        for name in ("app", "api"):
            sys.modules.pop(name, None)
        cls.app = importlib.import_module("app")
        conn = sqlite3.connect(os.environ["KD_DB"])
        conn.execute("INSERT INTO gebruikers (naam, wachtwoord, beheerder) VALUES (?,?,1)",
                     ("liam", generate_password_hash("lang-wachtwoord")))
        conn.commit()
        conn.close()
        cls.client = cls.app.app.test_client()

    def test_elke_webroute_heeft_een_api_tegenhanger(self):
        regels = list(self.app.app.url_map.iter_rules())
        api_regels = [r.rule for r in regels if r.endpoint.startswith("api.")]
        ontbreekt = []
        for regel in regels:
            if regel.endpoint.startswith("api.") or regel.endpoint == "static":
                continue
            if regel.endpoint in BEWUST_ALLEEN_WEB:
                continue
            pad = API_TEGENHANGER.get(regel.endpoint)
            if pad is None or not any(r == pad or r.startswith(pad + "/") for r in api_regels):
                ontbreekt.append(f"{regel.endpoint} ({regel.rule})")
        self.assertFalse(ontbreekt, "Deze websiteroutes hebben (nog) geen API: " + ", ".join(sorted(set(ontbreekt))))

    def test_status_noemt_alle_functies(self):
        antwoord = self.client.get("/api/v1/status").get_json()
        for naam in ("agenda", "dag", "training", "workouts", "routines", "fases", "coach", "avatar"):
            self.assertIn(naam, antwoord["functies"])

    def test_formulier_op_de_site_neemt_lopende_sessie_op(self):
        """Een sessie die je via het formulier afrondt, laat geen 'niet afgeronde' sessie van de timer achter."""
        token = {"Authorization": "Bearer " + self.client.post(
            "/api/v1/login", json={"naam": "liam", "wachtwoord": "lang-wachtwoord"}).get_json()["token"]}
        conn = sqlite3.connect(os.environ["KD_DB"])
        conn.execute("INSERT INTO trainingen (datum, type, duur_min, start_tijd, eind_tijd, gebruiker, concept, "
                     "gewijzigd, sets, live_id) VALUES ('2026-12-18','Boulderen',40,'18:00','18:40',1,1,"
                     "'2026-12-18 17:40:00','[{\"naam\":\"x\",\"sets\":1,\"reps\":5}]','" + "a" * 32 + "')")
        conn.commit()
        conn.close()
        self.client.post("/api/v1/training", headers=token, json={
            "datum": "2026-12-18", "type": "Boulderen", "start_tijd": "18:05", "eind_tijd": "19:00"})
        dag = self.client.get("/api/v1/dag/2026-12-18", headers=token).get_json()
        self.assertEqual([t.get("concept") for t in dag["trainingen"]], [None])
        self.assertTrue(dag["trainingen"][0]["sets"])  # de workout-sets zijn meegekomen


if __name__ == "__main__":
    unittest.main()
