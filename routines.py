"""Routines: een eigen reeks sets met per set reps of seconden, gewicht, rust en een eigen plaatje."""
import json
import re

FOTO_NAAM = re.compile(r"[0-9a-f]{16}\.jpg")
MAX_SETS = 20
MAX_ROUTINES = 50


def _getal(waarde, laag, hoog, float_=False):
    getal = float(waarde) if float_ else int(waarde)
    if not laag <= getal <= hoog:
        raise ValueError(waarde)
    return getal


def lees_sets(raw, modus):
    """De sets uit het formulier controleren; ValueError als er iets niet klopt."""
    if modus not in ("reps", "tijd"):
        raise ValueError("modus")
    data = json.loads(raw)
    if not isinstance(data, list) or not 1 <= len(data) <= MAX_SETS:
        raise ValueError("sets")
    hoogste = 7200 if modus == "tijd" else 1000
    uit = []
    for s in data:
        kg = s.get("kg")
        foto = s.get("foto")
        if foto is not None and not (isinstance(foto, str) and FOTO_NAAM.fullmatch(foto)):
            raise ValueError("foto")
        uit.append({"doel": _getal(s["doel"], 1, hoogste), "rust": _getal(s.get("rust", 0), 0, 900),
                    "kg": _getal(kg, -200, 500, True) if kg not in (None, "") else None, "foto": foto})
    return uit


def als_json(rij, foto_url):
    """Een routine voor de browser; foto_url maakt van een bestandsnaam een adres."""
    return {"id": rij["id"], "naam": rij["naam"], "modus": rij["modus"],
            "sets": [{**s, "foto": foto_url(s["foto"]) if s.get("foto") else None} for s in json.loads(rij["sets"])]}


def fotos(sets_json):
    return {s["foto"] for s in json.loads(sets_json) if s.get("foto")}
