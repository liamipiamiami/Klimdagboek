"""Routines: een eigen reeks sets met per set reps of seconden, gewicht, rust en een eigen plaatje."""
import json
import re

FOTO_NAAM = re.compile(r"[0-9a-f]{16}\.jpg")
MAX_SETS = 20
MAX_OEFENINGEN = 30
MAX_ROUTINES = 50


def _getal(waarde, laag, hoog, float_=False):
    getal = float(waarde) if float_ else int(waarde)
    if not laag <= getal <= hoog:
        raise ValueError(waarde)
    return getal


def lees_sets(raw):
    """De oefeningen uit het formulier controleren; ValueError als er iets niet klopt."""
    data = json.loads(raw)
    if not isinstance(data, list) or not 1 <= len(data) <= 2 * MAX_OEFENINGEN:
        raise ValueError("oefeningen")
    if any(not isinstance(s, dict) for s in data):
        raise ValueError("oefeningen")
    oefeningen = [s for s in data if not s.get("pauze")]
    if not 1 <= len(oefeningen) <= MAX_OEFENINGEN:
        raise ValueError("oefeningen")
    uit = []
    for s in data:
        if s.get("pauze"):  # een pauze tussen twee oefeningen
            uit.append({"pauze": True, "doel": _getal(s["doel"], 1, 900)})
            continue
        modus = s.get("modus")
        if modus not in ("reps", "tijd"):
            raise ValueError("modus")
        naam = " ".join(str(s["naam"]).split())[:80]
        if not naam:
            raise ValueError("naam")
        kg = s.get("kg")
        basis = " ".join(str(s.get("basis") or "").split())[:80]
        uit.append({"naam": naam, "basis": basis, "modus": modus, "sets": _getal(s.get("sets", 1), 1, MAX_SETS),
                    "doel": _getal(s["doel"], 1, 7200 if modus == "tijd" else 1000), "rust": _getal(s.get("rust", 0), 0, 900),
                    "kg": _getal(kg, -200, 500, True) if kg not in (None, "") else None})
    return uit


def als_json(rij, fotos_voor, foto_url):
    """Een routine voor de browser. Oude routines (een rij per set met eigen plaatje) worden omgezet naar oefeningen."""
    uit = []
    for i, s in enumerate(json.loads(rij["sets"]), 1):
        if s.get("pauze"):
            uit.append({"pauze": True, "doel": s["doel"]})
            continue
        oud = "naam" not in s
        uit.append({"naam": s.get("naam") or f"{rij['naam']} set {i}", "basis": s.get("basis") or "", "modus": s.get("modus") or rij["modus"],
                    "sets": s.get("sets", 1), "doel": s["doel"], "kg": s.get("kg"), "rust": s.get("rust", 0),
                    "fotos": [foto_url(s["foto"])] if oud and s.get("foto") else fotos_voor(s.get("basis") or s["naam"]) if not oud else []})
    return {"id": rij["id"], "naam": rij["naam"], "oefeningen": uit}


def fotos(sets_json):
    return {s["foto"] for s in json.loads(sets_json) if s.get("foto")}
