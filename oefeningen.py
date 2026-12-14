"""Oefeningenlijst van exercise-api.com (CC BY 4.0), wekelijks opgehaald en lokaal bewaard."""
import json, os, threading, time, urllib.request

URL = "https://exercise-api.com/v1/exercises?limit=200"
VERS = 7 * 86400  # de gratis API staat 100 aanvragen per dag toe
OPNIEUW = 3600    # na een mislukte poging pas na een uur weer proberen

# deze staan niet (allemaal) in de API, maar horen bij klimmen
KLIMMEN = ["Max hang", "Repeaters", "Dead hang", "Pull-up", "Lock-off", "Campus board", "Front lever",
           "Scapular pull-up", "Wrist curl", "Reverse wrist curl"]

SPIEREN = {"abs": "Buik", "biceps": "Biceps", "calves": "Kuiten", "chest": "Borst", "forearms": "Onderarmen",
           "front_delts": "Schouders voor", "glutes": "Billen", "hamstrings": "Hamstrings", "lats": "Lats",
           "lower_back": "Onderrug", "quads": "Bovenbenen", "rear_delts": "Schouders achter",
           "side_delts": "Schouders zij", "traps": "Trapezius", "triceps": "Triceps", "upper_back": "Bovenrug"}

_lock = threading.Lock()
_poging = 0.0


def _pad(db_path):
    return os.path.join(os.path.dirname(os.path.abspath(db_path)), "oefeningen.json")


def _ophalen(pad):
    try:
        req = urllib.request.Request(URL, headers={"User-Agent": "Klimdagboek/1.0", "Accept": "application/json"})
        with urllib.request.urlopen(req, timeout=20) as res:
            data = json.load(res)["data"]
        lijst = [{"naam": str(e["name"])[:80], "spier": str(e.get("primary_muscle") or "")} for e in data if e.get("name")]
        if not lijst:
            return
        with open(pad + ".tmp", "w") as f:
            json.dump(lijst, f)
        os.replace(pad + ".tmp", pad)
    except (OSError, ValueError, KeyError, TypeError) as fout:
        print(f"Oefeningen ophalen mislukt: {fout}", flush=True)


def verversen(db_path):
    """Haalt op de achtergrond een nieuwe lijst op als de oude verlopen is."""
    global _poging
    pad = _pad(db_path)
    try:
        if time.time() - os.path.getmtime(pad) < VERS:
            return
    except OSError:
        pass
    with _lock:
        if time.time() - _poging < OPNIEUW:
            return
        _poging = time.time()
    threading.Thread(target=_ophalen, args=(pad,), daemon=True).start()


def groepen(db_path):
    """[(groepsnaam, [oefeningen])] voor de keuzelijst; werkt ook als de API onbereikbaar is."""
    verversen(db_path)
    try:
        with open(_pad(db_path)) as f:
            lijst = json.load(f)
    except (OSError, ValueError):
        lijst = []
    per_spier = {}
    for e in lijst:
        per_spier.setdefault(SPIEREN.get(e["spier"], "Overig"), []).append(e["naam"])
    return [("Klimmen", KLIMMEN)] + [(groep, sorted(namen)) for groep, namen in sorted(per_spier.items())]


def tekst(s):
    """Eén workoutregel als leesbare tekst."""
    delen = [s["naam"]]
    maat = f'{s["reps"]} reps' if s.get("reps") else f'{s["sec"]} sec' if s.get("sec") else ""
    if s.get("sets"):
        maat = f'{s["sets"]} x {maat}' if maat else f'{s["sets"]} sets'
    if maat:
        delen.append(maat)
    if s.get("kg") is not None:
        delen.append(f'{s["kg"]:g} kg')
    return ", ".join(delen)
