import importlib
import json
import os
import sqlite3
import sys
import tempfile
import unittest
from pathlib import Path

import database
import routines


def workout(name):
    return {"naam": name, "modus": "reps", "sets": 3, "doel": 8, "rust": 90}


class LeesSetsTests(unittest.TestCase):
    def test_accepts_pause_between_workouts(self):
        parsed = routines.lees_sets(json.dumps([
            workout("Pull-up"),
            {"pauze": True, "doel": 60},
            workout("Push-up"),
        ]))

        self.assertEqual(parsed[1], {"pauze": True, "doel": 60})

    def test_enforces_maximum_workouts_even_with_pauses(self):
        rows = []
        for i in range(routines.MAX_OEFENINGEN + 1):
            if rows:
                rows.append({"pauze": True, "doel": 60})
            rows.append(workout(f"Workout {i}"))

        with self.assertRaises(ValueError):
            routines.lees_sets(json.dumps(rows))


class SharedRoutineMigrationTests(unittest.TestCase):
    def test_migrates_first_admin_routines_but_not_personal_routines(self):
        with tempfile.TemporaryDirectory() as folder:
            path = str(Path(folder) / "test.db")
            with sqlite3.connect(path) as conn:
                conn.execute("CREATE TABLE gebruikers (id INTEGER PRIMARY KEY, beheerder INTEGER)")
                conn.execute("INSERT INTO gebruikers VALUES (1, 1)")
                conn.execute("INSERT INTO gebruikers VALUES (2, 0)")
                conn.execute("""CREATE TABLE routines (
                    id INTEGER PRIMARY KEY, gebruiker INTEGER NOT NULL, naam TEXT NOT NULL COLLATE NOCASE,
                    modus TEXT NOT NULL DEFAULT 'reps', sets TEXT NOT NULL, UNIQUE (gebruiker, naam))""")
                conn.execute("INSERT INTO routines VALUES (1, 1, 'Admin routine', 'reps', '[]')")
                conn.execute("INSERT INTO routines VALUES (2, 2, 'Personal routine', 'reps', '[]')")

            database.init(path)

            with sqlite3.connect(path) as conn:
                rows = conn.execute("SELECT naam, gebruiker FROM routines ORDER BY id").fetchall()
            self.assertEqual(rows, [("Admin routine", 0), ("Personal routine", 2)])

    def test_downloaded_routine_is_a_persistent_user_snapshot(self):
        with tempfile.TemporaryDirectory() as folder:
            path = str(Path(folder) / "test.db")
            database.init(path)
            source_sets = json.dumps([workout("Pull-up")])
            with sqlite3.connect(path) as conn:
                conn.execute("INSERT INTO routines (gebruiker, naam, modus, sets) VALUES (0, ?, 'reps', ?)",
                             ("Shared routine", source_sets))
                download = """INSERT OR IGNORE INTO routines_bewaard
                    (gebruiker, bron_id, naam, modus, sets)
                    SELECT ?, id, naam, modus, sets FROM routines WHERE id=? AND gebruiker=0"""
                conn.execute(download, (7, 1))
                conn.execute(download, (7, 1))
                conn.execute("DELETE FROM routines WHERE id=1")

            database.init(path)
            with sqlite3.connect(path) as conn:
                saved = conn.execute(
                    "SELECT naam, sets FROM routines_bewaard WHERE gebruiker=7").fetchall()
            self.assertEqual(saved, [("Shared routine", source_sets)])


class MyRoutineRouteTests(unittest.TestCase):
    """Gebruikers passen hun eigen gedownloade routine aan of verwijderen hem, zonder de catalogus te raken."""

    @classmethod
    def setUpClass(cls):
        cls.folder = tempfile.TemporaryDirectory()
        os.environ.update(KD_SECRET="test", KD_INSECURE="1", KD_DB=str(Path(cls.folder.name) / "test.db"))
        sys.modules.pop("app", None)
        cls.app_module = importlib.import_module("app")

    @classmethod
    def tearDownClass(cls):
        cls.folder.cleanup()

    def setUp(self):
        mod = self.app_module
        with sqlite3.connect(mod.DB_PATH) as conn:
            conn.execute("DELETE FROM routines_bewaard")
            conn.execute("DELETE FROM routines")
            conn.execute("DELETE FROM gebruikers")
            for uid_, naam in ((1, "anna"), (2, "bob")):
                conn.execute("INSERT INTO gebruikers (id, naam, wachtwoord, beheerder) VALUES (?,?,?,0)",
                             (uid_, naam, "hash"))
            conn.execute("INSERT INTO routines (id, gebruiker, naam, modus, sets) VALUES (1, 0, 'Catalogus', 'reps', ?)",
                         (json.dumps([workout("Pull-up")]),))
            conn.execute("INSERT INTO routines_bewaard (id, gebruiker, bron_id, naam, modus, sets) VALUES (10, 1, 1, 'Catalogus', 'reps', ?)",
                         (json.dumps([workout("Pull-up")]),))
            conn.execute("INSERT INTO routines_bewaard (id, gebruiker, bron_id, naam, modus, sets) VALUES (20, 2, 1, 'Catalogus', 'reps', ?)",
                         (json.dumps([workout("Pull-up")]),))
        self.client = mod.app.test_client()
        with self.client.session_transaction() as s:
            s["uid"] = 1
            s["v"] = mod.fingerprint("hash")
            s["csrf"] = "tok"

    def post(self, url, **data):
        return self.client.post(url, data={"csrf": "tok", **data})

    def test_user_edits_own_routine_only(self):
        res = self.post("/routines/mijn/opslaan", id="10", naam="Mijn versie", oefeningen=json.dumps([workout("Push-up")]))
        self.assertEqual(res.status_code, 200)
        self.assertEqual(res.get_json()["routines"][0]["naam"], "Mijn versie")
        with sqlite3.connect(self.app_module.DB_PATH) as conn:
            self.assertEqual(conn.execute("SELECT naam FROM routines WHERE id=1").fetchone()[0], "Catalogus")
            self.assertEqual(conn.execute("SELECT naam FROM routines_bewaard WHERE id=20").fetchone()[0], "Catalogus")

    def test_user_cannot_edit_someone_elses_routine(self):
        res = self.post("/routines/mijn/opslaan", id="20", naam="Gekaapt", oefeningen=json.dumps([workout("Push-up")]))
        self.assertEqual(res.status_code, 404)
        with sqlite3.connect(self.app_module.DB_PATH) as conn:
            self.assertEqual(conn.execute("SELECT naam FROM routines_bewaard WHERE id=20").fetchone()[0], "Catalogus")

    def test_user_deletes_own_routine_and_can_download_again(self):
        res = self.post("/routines/mijn/10/verwijder")
        self.assertEqual(res.get_json()["routines"], [])
        with sqlite3.connect(self.app_module.DB_PATH) as conn:
            self.assertEqual(conn.execute("SELECT COUNT(*) FROM routines_bewaard WHERE gebruiker=2").fetchone()[0], 1)
            self.assertEqual(conn.execute("SELECT COUNT(*) FROM routines WHERE id=1").fetchone()[0], 1)
        self.assertFalse(self.client.get("/routines/catalogus").get_json()["routines"][0]["gedownload"])

    def test_user_cannot_delete_someone_elses_routine(self):
        self.post("/routines/mijn/20/verwijder")
        with sqlite3.connect(self.app_module.DB_PATH) as conn:
            self.assertEqual(conn.execute("SELECT COUNT(*) FROM routines_bewaard WHERE id=20").fetchone()[0], 1)


if __name__ == "__main__":
    unittest.main()


class RoutineInAgendaTests(MyRoutineRouteTests):
    """Een routine staat in de agenda als één regel met de naam van de routine."""

    def setUp(self):
        super().setUp()
        with sqlite3.connect(self.app_module.DB_PATH) as conn:
            conn.execute("DELETE FROM trainingen")

    def live(self, routine):
        import time
        now = int(time.time()) - 600
        return self.post("/workouts/opslaan", live_id="a" * 32, soort="Kracht", start=str(now), eind=str(now + 300),
                         routine=routine, sets=json.dumps([{"naam": "Pull-up", "reps": 8, "kg": None},
                                                           {"naam": "Pull-up", "reps": 8, "kg": None},
                                                           {"naam": "Push-up", "reps": 10, "kg": None}]))

    def test_routine_is_one_row_in_the_log(self):
        res = self.live("Mijn routine")
        self.assertEqual(res.status_code, 200)
        day = res.get_json()["datum"]
        with sqlite3.connect(self.app_module.DB_PATH) as conn:
            self.assertEqual(conn.execute("SELECT routine FROM trainingen").fetchone()[0], "Mijn routine")
        page = self.client.get("/?maand=" + day[:7] + "&dag=" + day).get_data(as_text=True)
        self.assertEqual(page.count('class="werk-kaart routine-rij"'), 1)
        self.assertIn("Mijn routine", page)

    def test_losse_workout_heeft_geen_routine(self):
        self.live("")
        with sqlite3.connect(self.app_module.DB_PATH) as conn:
            self.assertIsNone(conn.execute("SELECT routine FROM trainingen").fetchone()[0])

    def test_routine_blijft_bij_opslaan_van_het_formulier(self):
        day = self.live("Mijn routine").get_json()["datum"]
        with sqlite3.connect(self.app_module.DB_PATH) as conn:
            entry = conn.execute("SELECT id FROM trainingen").fetchone()[0]
        form = {"datum": day, "type": "Kracht", "routine": "Mijn routine",
                "set_oefening": ["__eigen", "__eigen"], "set_eigen": ["Pull-up", "Push-up"], "set_modus": ["reps", "reps"],
                "set_sets": ["2", "1"], "set_reps": ["8", "10"], "set_sec": ["", ""], "set_kg": ["", ""]}
        self.assertEqual(self.post("/opslaan/%d" % entry, **form).status_code, 302)
        with sqlite3.connect(self.app_module.DB_PATH) as conn:
            self.assertEqual(conn.execute("SELECT routine FROM trainingen WHERE id=?", (entry,)).fetchone()[0], "Mijn routine")
        del form["routine"]
        self.post("/opslaan/%d" % entry, **form)
        with sqlite3.connect(self.app_module.DB_PATH) as conn:
            self.assertIsNone(conn.execute("SELECT routine FROM trainingen WHERE id=?", (entry,)).fetchone()[0])

    def test_sets_gaan_in_de_training_van_de_sessietimer(self):
        import time
        now = int(time.time())
        res = self.post("/sessie/bijwerken", start=str((now - 600) * 1000))
        draft = res.get_json()["id"]
        sets = json.dumps([{"naam": "Pull-up", "reps": 8, "kg": None}])
        live = dict(live_id="b" * 32, soort="Kracht", start=str(now - 300), eind=str(now), routine="Mijn routine", sets=sets, concept=str(draft))
        self.assertEqual(self.post("/workouts/opslaan", **live).get_json()["id"], draft)
        live["sets"] = json.dumps([{"naam": "Pull-up", "reps": 8, "kg": None}, {"naam": "Push-up", "reps": 10, "kg": None}])
        self.assertEqual(self.post("/workouts/opslaan", **live).get_json()["id"], draft)
        with sqlite3.connect(self.app_module.DB_PATH) as conn:
            rows = conn.execute("SELECT id, concept, routine, start_tijd FROM trainingen").fetchall()
            self.assertEqual(len(rows), 1)
            self.assertEqual(rows[0][1:3], (1, "Mijn routine"))
            self.assertEqual(len(json.loads(conn.execute("SELECT sets FROM trainingen").fetchone()[0])), 2)


class FaseDagenTests(MyRoutineRouteTests):
    """Een fase geldt precies voor de gekozen dagen, niet voor hele weken."""

    def test_fase_van_12_tot_20_januari(self):
        with sqlite3.connect(self.app_module.DB_PATH) as conn:
            conn.execute("DELETE FROM dagfases")
        res = self.post("/fases", actie="nieuw", fase="kracht", van="2027-01-12", tot="2027-01-20")
        self.assertEqual(res.status_code, 302)
        with sqlite3.connect(self.app_module.DB_PATH) as conn:
            days = [r[0] for r in conn.execute("SELECT dag FROM dagfases ORDER BY dag")]
        self.assertEqual(days[0], "2027-01-12")
        self.assertEqual(days[-1], "2027-01-20")
        self.assertEqual(len(days), 9)
        self.post("/fases", actie="weg", van="2027-01-15", tot="2027-01-16")
        with sqlite3.connect(self.app_module.DB_PATH) as conn:
            self.assertEqual(conn.execute("SELECT COUNT(*) FROM dagfases").fetchone()[0], 7)
        page = self.client.get("/fases").get_data(as_text=True)
        self.assertIn("12 jan – 14 jan 2027", page)
