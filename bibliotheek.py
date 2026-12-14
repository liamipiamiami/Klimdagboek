"""Oefeningen met foto's uit free-exercise-db (publiek domein). Geen sleutel nodig."""
import json, os, threading, time, urllib.parse, urllib.request

import oefeningen

BRON = "https://raw.githubusercontent.com/yuhonas/free-exercise-db/main/"
VERS = 7 * 86400
SPIEREN = {"abdominals": "Buik", "abductors": "Abductoren", "adductors": "Liezen", "biceps": "Biceps",
           "calves": "Kuiten", "chest": "Borst", "forearms": "Onderarmen", "glutes": "Billen",
           "hamstrings": "Hamstrings", "lats": "Lats", "lower back": "Onderrug", "middle back": "Bovenrug",
           "neck": "Nek", "quadriceps": "Bovenbenen", "shoulders": "Schouders", "traps": "Trapezius",
           "triceps": "Triceps"}
_lock = threading.Lock()
_geheugen = (0.0, [])  # (tijd van het bestand, lijst)
_poging = 0.0


def _pad(db_path):
    return os.path.join(os.path.dirname(os.path.abspath(db_path)), "bibliotheek.json")


def _foto(deel):
    return BRON + "exercises/" + urllib.parse.quote(str(deel))


def omzetten(data):
    uit = []
    for e in data:
        if not isinstance(e, dict) or not e.get("name"):
            continue
        spieren = e.get("primaryMuscles") or [""]
        materiaal = e.get("equipment")
        uit.append({
            "naam": str(e["name"])[:80], "stretch": e.get("category") == "stretching", "spier": str(spieren[0]),
            "info": " · ".join(x for x in (SPIEREN.get(spieren[0], ""), str(materiaal or "").replace("body only", "")) if x),
            "fotos": [_foto(p) for p in (e.get("images") or [])[:2]],
            "uitleg": [str(x)[:600] for x in (e.get("instructions") or [])[:12]]})
    return sorted(uit, key=lambda e: e["naam"].lower())


def _ophalen(pad):
    try:
        req = urllib.request.Request(BRON + "dist/exercises.json", headers={"User-Agent": "Klimdagboek/1.0"})
        with urllib.request.urlopen(req, timeout=20) as res:
            lijst = omzetten(json.load(res))
        if lijst:
            with open(pad + ".tmp", "w") as f:
                json.dump(lijst, f)
            os.replace(pad + ".tmp", pad)
    except (OSError, ValueError, TypeError) as fout:
        print(f"Oefeningenbibliotheek ophalen mislukt: {fout}", flush=True)


def _lijst(db_path):
    """De bewaarde lijst; de eerste keer direct ophalen, daarna wekelijks op de achtergrond."""
    global _geheugen, _poging
    pad = _pad(db_path)
    with _lock:
        try:
            tijd = os.path.getmtime(pad)
        except OSError:
            tijd = 0
        if time.time() - tijd > VERS and time.time() - _poging > 600:
            _poging = time.time()
            if tijd:
                threading.Thread(target=_ophalen, args=(pad,), daemon=True).start()
            else:
                _ophalen(pad)
                tijd = os.path.getmtime(pad) if os.path.exists(pad) else 0
        if tijd and tijd != _geheugen[0]:
            try:
                with open(pad) as f:
                    _geheugen = (tijd, json.load(f))
            except (OSError, ValueError):
                pass
        return _geheugen[1]


def chips(db_path):
    aanwezig = {e["spier"] for e in _lijst(db_path)}
    return ([["stretch", "Stretches"], ["klimmen", "Klimmen"], ["", "Alles"]]
            + sorted([[k, v] for k, v in SPIEREN.items() if k in aanwezig], key=lambda c: c[1]))


def zoek(db_path, filter_, tekst, pagina, per_pagina=30):
    lijst = _lijst(db_path)
    klimmen = [{"naam": n, "info": "Klimmen", "fotos": [], "uitleg": [], "stretch": False, "spier": "klimmen"}
               for n in oefeningen.KLIMMEN]
    if filter_ == "klimmen":
        lijst = klimmen
    elif filter_ == "stretch":
        lijst = [e for e in lijst if e["stretch"]]
    elif filter_:
        lijst = [e for e in lijst if e["spier"] == filter_]
    else:
        lijst = klimmen + lijst
    woorden = tekst.lower().split()
    gevonden = [e for e in lijst if all(w in e["naam"].lower() for w in woorden)]
    fout = None if _geheugen[1] or filter_ == "klimmen" else "De oefeningenlijst kon niet worden opgehaald. Probeer het later opnieuw."
    return {"items": gevonden[(pagina - 1) * per_pagina:pagina * per_pagina],
            "meer": pagina * per_pagina < len(gevonden), "melding": fout}
