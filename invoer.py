"""Data-knop: vrije tekst door de AI laten verdelen over het dagboek."""
import json, re

import workoutnotities

PROMPT = """Verdeel het bericht van een klimmer over de velden van zijn dagboek. Antwoord alleen met JSON, zonder uitleg.
Neem alleen op wat echt gezegd is; laat andere velden weg. Gooi niets weg: alles wat je niet zeker in een ander veld
kunt zetten, komt in "notities", in de woorden van de klimmer. Velden:
"cafeine","eten_voor","eten_na","supplementen","pijn","herstel","notities": tekst.
"gevoel" (hoe sterk) en "plezier": 0.5-5. "gewicht": kg. "slaap_van","slaap_tot": "HH:MM".
"workouts": [{"titel":"korte naam","tekst":"wat er gedaan is: sets, herhalingen, gewicht, hoe het ging"}], een per workout of oefening.
"boulders": [{"graad":"6B","naam":"","status":"flash|getopt|poging"}].
"blokken": {sleutel: minuten} met alleen deze sleutels: """
TEKST = {"cafeine": "Cafeïne", "eten_voor": "Gegeten ervoor", "eten_na": "Gegeten erna",
         "supplementen": "Supplementen", "pijn": "Pijn", "notities": "Notitie"}


def verwerk(antwoord, row, blokken, tekst):
    """Geeft ({kolom: waarde}, [regels voor de klimmer]); bestaande tekst wordt aangevuld.
    Wat niet te verdelen is, komt bij de notities: desnoods het hele bericht (`tekst`)."""
    try:
        data = json.loads(re.search(r"\{.*\}", antwoord, re.S)[0])
        if not isinstance(data, dict):
            data = {}
    except (TypeError, ValueError):
        data = {}
    rest = []  # door de AI genoemd, maar in geen veld te plaatsen
    nieuw, regels = {}, []
    oud = lambda k: row[k] if row and row[k] not in (None, "") else None
    voeg = lambda k, t: nieuw.__setitem__(k, "\n".join(str(x) for x in (nieuw.get(k, oud(k)), t) if x)[:4000])
    for k, naam in TEKST.items():
        if isinstance(data.get(k), str) and data[k].strip():
            voeg(k, data[k].strip())
            regels.append(f"{naam}: {data[k].strip()}")
    if isinstance(data.get("herstel"), str) and data["herstel"].strip():
        voeg("notities", "Herstel: " + data["herstel"].strip())
        regels.append("Herstel: " + data["herstel"].strip())
    for k, low, high in (("gevoel", .5, 5), ("plezier", .5, 5), ("gewicht", 20, 250)):
        v = data.get(k)
        if isinstance(v, (int, float)) and low <= v <= high:
            nieuw[k] = v if k == "gewicht" else round(v * 2) / 2
            regels.append(f"{k.capitalize()}: {nieuw[k]}")
        elif v not in (None, ""):
            rest.append(f"{k.capitalize()}: {v}")
    for k in ("slaap_van", "slaap_tot"):
        if re.fullmatch(r"([01]\d|2[0-3]):[0-5]\d", str(data.get(k))):
            nieuw[k] = data[k]
            regels.append(f"{'Gaan slapen' if k == 'slaap_van' else 'Wakker'}: {data[k]}")
        elif data.get(k) not in (None, ""):
            rest.append(f"{'Gaan slapen' if k == 'slaap_van' else 'Wakker'}: {data[k]}")
    for w in data.get("workouts") or []:
        titel, body = (w.get("titel"), w.get("tekst")) if isinstance(w, dict) else (w, "")
        nieuwe = workoutnotities.regels(str(titel or "")[:80], str(body or "")[:1000])
        if nieuwe:
            voeg("oefeningen", "\n".join(nieuwe))
            regels.append("Workout: " + nieuwe[0])
    boulders = [{"graad": str(b.get("graad") or "")[:20], "naam": str(b.get("naam") or "")[:200],
                 "status": b["status"] if b.get("status") in ("flash", "getopt", "poging") else "getopt"}
                for b in data.get("boulders") or [] if isinstance(b, dict) and (b.get("graad") or b.get("naam"))]
    if boulders:
        nieuw["boulders"] = json.dumps((json.loads(oud("boulders") or "[]") + boulders)[:200])
        regels += [f"Boulder: {b['graad']} {b['naam']} ({b['status']})" for b in boulders]
    blocks, namen = json.loads(oud("blokken") or "{}"), dict(blokken)
    for k, m in (data.get("blokken") or {}).items():
        if k in namen and isinstance(m, (int, float)) and 0 < m <= 1440:
            blocks[k] = {"min": int(m), "info": blocks.get(k, {}).get("info")}
            nieuw["blokken"] = json.dumps(blocks)
            regels.append(f"{namen[k]}: {int(m)} min")
        else:
            rest.append(f"{namen.get(k, k)}: {m}")
    bekend = {*TEKST, "herstel", "gevoel", "plezier", "gewicht", "slaap_van", "slaap_tot", "workouts", "boulders", "blokken"}
    rest += [f"{k}: {v}" for k, v in data.items() if k not in bekend and v not in (None, "", [], {})]
    if not nieuw and not rest:
        rest = [tekst]
    for r in rest:
        voeg("notities", r)
        regels.append(f"Notitie: {r}")
    return nieuw, regels
