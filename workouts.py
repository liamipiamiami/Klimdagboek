"""Live workouts: het controleren van gedane sets."""
import json

SOORTEN = ["Kracht", "Vingerkracht", "Conditie", "Mobiliteit"]


def lees_sets(raw):
    """Controleert de sets uit de browser en telt gelijke sets achter elkaar samen."""
    data = json.loads(raw)
    if not isinstance(data, list) or len(data) > 300:
        raise ValueError("sets")
    out = []
    for s in data:
        naam = str(s["naam"]).strip()[:80]
        if not naam:
            raise ValueError("naam")
        item = {"naam": naam, "sets": 1, "kg": None}
        kg = s.get("kg")
        if kg is not None:
            kg = float(kg)
            if not -200 <= kg <= 500:
                raise ValueError("kg")
            item["kg"] = kg or None
        veld, hoogste = ("sec", 7200) if s.get("sec") is not None else ("reps", 1000)
        maat = int(s[veld])
        if not 1 <= maat <= hoogste:
            raise ValueError(veld)
        item[veld] = maat
        vorige = out[-1] if out else None
        if vorige and vorige["sets"] < 100 and {**vorige, "sets": 1} == item:
            vorige["sets"] += 1
        else:
            out.append(item)
    return out


def _getal(waarde, laag, hoog, float_=False):
    getal = float(waarde) if float_ else int(waarde)
    if not laag <= getal <= hoog:
        raise ValueError(waarde)
    return getal


def lees_instellingen(form):
    """Eigen waarden van een bewaarde oefening, eventueel per set; ValueError als er iets niet klopt."""
    modus = form.get("modus")
    if modus not in ("reps", "tijd"):
        raise ValueError("modus")
    hoogste = 7200 if modus == "tijd" else 1000
    uit = {"modus": modus, "sets": _getal(form.get("sets", ""), 1, 20),
           "doel": _getal(form.get("doel", ""), 1, hoogste), "rust": _getal(form.get("rust", ""), 0, 900)}
    kg = form.get("kg", "").strip().replace(",", ".")
    uit["kg"] = _getal(kg, -200, 500, True) if kg else None
    if form.get("perset"):
        rijen = json.loads(form["perset"])
        if not isinstance(rijen, list) or len(rijen) != uit["sets"]:
            raise ValueError("perset")
        uit["perSet"] = []
        for r in rijen:
            kg = r.get("kg")
            uit["perSet"].append({"doel": _getal(r["doel"], 1, hoogste), "rust": _getal(r["rust"], 0, 900),
                                  "kg": _getal(kg, -200, 500, True) if kg not in (None, "") else None})
    return uit


def als_schema(sets_json):
    """Een eerder gedane workout als uitgangspunt om te herhalen."""
    return [{"naam": s["naam"], "modus": "tijd" if s.get("sec") else "reps", "sets": s.get("sets") or 1,
             "doel": s.get("sec") or s.get("reps") or 8, "rust": 90, "kg": s.get("kg")} for s in json.loads(sets_json)]
