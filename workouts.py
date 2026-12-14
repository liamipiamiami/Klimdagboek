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


def als_schema(sets_json):
    """Een eerder gedane workout als uitgangspunt om te herhalen."""
    return [{"naam": s["naam"], "modus": "tijd" if s.get("sec") else "reps", "sets": s.get("sets") or 1,
             "doel": s.get("sec") or s.get("reps") or 8, "rust": 90, "kg": s.get("kg")} for s in json.loads(sets_json)]
