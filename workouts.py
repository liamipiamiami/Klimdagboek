"""Live workouts: kant-en-klare schema's en het controleren van gedane sets."""
import json

SOORTEN = ["Kracht", "Vingerkracht", "Conditie", "Mobiliteit"]


def _oefening(naam, modus, sets, doel, rust, kg=None):
    return {"naam": naam, "modus": modus, "sets": sets, "doel": doel, "rust": rust, "kg": kg}


# startpunten; sets, reps, tijd en gewicht pas je op de pagina aan
SCHEMAS = [
    {"naam": "Vingerkracht", "soort": "Vingerkracht", "items": [
        _oefening("Dead hang", "tijd", 3, 10, 120), _oefening("Max hang", "tijd", 4, 10, 180),
        _oefening("Scapular pull-up", "reps", 3, 8, 90)]},
    {"naam": "Trekkracht", "soort": "Kracht", "items": [
        _oefening("Pull-up", "reps", 4, 5, 150), _oefening("Lock-off", "tijd", 3, 8, 120),
        _oefening("Scapular pull-up", "reps", 3, 8, 90)]},
    {"naam": "Core", "soort": "Kracht", "items": [
        _oefening("Front lever", "tijd", 4, 8, 90), _oefening("Plank", "tijd", 3, 45, 60),
        _oefening("Hanging knee raise", "reps", 3, 10, 60)]},
    {"naam": "Balans", "soort": "Kracht", "items": [
        _oefening("Push-up", "reps", 3, 12, 90), _oefening("Wrist curl", "reps", 3, 15, 60),
        _oefening("Reverse wrist curl", "reps", 3, 15, 60)]},
]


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


def als_schema(sets_json):
    """Een eerder gedane workout als uitgangspunt om te herhalen."""
    return [_oefening(s["naam"], "tijd" if s.get("sec") else "reps", s.get("sets") or 1,
                      s.get("sec") or s.get("reps") or 8, 90, s.get("kg")) for s in json.loads(sets_json)]
