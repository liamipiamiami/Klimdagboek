import json
import unittest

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


if __name__ == "__main__":
    unittest.main()
