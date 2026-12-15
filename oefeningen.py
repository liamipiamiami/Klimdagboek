"""Keuzelijst voor het logformulier (uit free-exercise-db) en een workoutregel als tekst."""
import bibliotheek
import klimmen


def groepen(db_path):
    """[(groepsnaam, [oefeningen])] voor de keuzelijst; leeg als de bibliotheek nog niet geladen is."""
    per_spier = {}
    for e in bibliotheek._lijst(db_path):
        groep = "Stretches" if e["stretch"] else bibliotheek.SPIEREN.get(e["spier"], "Overig")
        per_spier.setdefault(groep, []).append(e["naam"])
    return [("Klimmen", [e["naam"] for e in klimmen.OEFENINGEN])] + [(g, sorted(set(n))) for g, n in sorted(per_spier.items())]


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
