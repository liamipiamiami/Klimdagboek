import os, sys, tempfile, unittest
from datetime import datetime
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
folder = tempfile.mkdtemp()
os.environ.update(KD_DB=os.path.join(folder, "test.db"), KD_SECRET="test", KD_INSECURE="1")

import app as web
import google_health


class GezondheidTests(unittest.TestCase):
    def test_parse_keeps_longest_sleep_per_wake_day(self):
        def night(minutes):
            return {"sleep": {"interval": {"endTime": "2026-03-03T23:30:00Z", "endUtcOffset": "3600s"},
                              "summary": {"minutesAsleep": str(minutes), "minutesInSleepPeriod": "500",
                                          "stagesSummary": [{"type": "DEEP", "minutes": "80"}]}}}
        day = {"year": 2026, "month": 3, "day": 4}
        days = google_health.parse(
            [{"dailyRestingHeartRate": {"date": day, "beatsPerMinute": "56"}}],
            [{"dailyHeartRateVariability": {"date": day, "averageHeartRateVariabilityMilliseconds": 62.5}}],
            [night(450), night(30)])
        self.assertEqual(days["2026-03-04"]["slaap_min"], 450)
        self.assertEqual(days["2026-03-04"]["rust_hr"], 56)
        self.assertEqual(days["2026-03-04"]["diep"], 80)

    def test_pages(self):
        with web.app.app_context():
            conn = web.db()
            conn.execute("INSERT INTO gebruikers (naam, wachtwoord, beheerder) VALUES ('t', 'hash', 1)")
            today = datetime.now(web.TZ).date().isoformat()
            conn.execute("""INSERT INTO trainingen (datum, type, duur_min, gebruiker, blokken, boulders)
                VALUES (?, 'Boulderen', 90, 1, '{"warmup": {"min": 20}}', '[{"graad": "6A", "naam": "x"}]')""", (today,))
            conn.commit()
        client = web.app.test_client()
        with client.session_transaction() as s:
            s["uid"], s["v"] = 1, web.fingerprint("hash")
        self.assertEqual(client.get("/").headers["Location"], "/vandaag")
        for url in ("/vandaag", "/gezondheid", "/gezondheid?dagen=7", "/gezondheid?van=2026-03-10&tot=2026-03-01", "/gezondheid?van=x&tot=", "/gezondheid/koppelen",
                    "/?dicht=1", f"/?dag={today}", "/account"):
            self.assertEqual(client.get(url).status_code, 200, url)
        page = client.get("/gezondheid").get_data(as_text=True)
        self.assertIn("1 u 30", page)
        self.assertIn("6A", page)
        self.assertIn("Score <strong>", page)
        self.assertIn("VRAAG COACH", page)
        self.assertIn("VRAAG COACH", client.get("/?dicht=1").get_data(as_text=True))
        self.assertIn("LOG DATA", client.get("/vandaag").get_data(as_text=True))
        self.assertNotIn('id="sessie"', client.get("/?dicht=1").get_data(as_text=True))


if __name__ == "__main__":
    unittest.main()
