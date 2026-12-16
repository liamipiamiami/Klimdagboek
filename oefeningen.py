"""Keuzelijst voor het logformulier en een workoutregel als tekst."""
import klimmen


def groepen(db_path):
    """[(groepsnaam, [oefeningen])] voor de keuzelijst."""
    return [("Fingers", [e["naam"] for e in klimmen.OEFENINGEN])]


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
