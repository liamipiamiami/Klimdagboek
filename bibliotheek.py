"""Oefeningen om te bladeren en te bewaren: de klimoefeningen (Fingers).
De online oefeningenbibliotheek (free-exercise-db) is verwijderd; andere oefeningen maak je zelf aan."""
import klimmen


def chips(db_path):
    return []  # er is nog maar een groep: Fingers


def zoek(db_path, filter_, tekst, pagina, bewaard=None, arm="2", per_pagina=30):
    """bewaard: naam -> {basis, eigen} van dit account, nieuwste eerst."""
    bewaard = bewaard or {}
    if filter_ == "bewaard":
        bekend = {e["naam"]: e for e in klimmen.OEFENINGEN}
        lijst = [{**(bekend.get(r["basis"]) or {"info": "Eigen oefening", "fotos": [], "uitleg": [], "stretch": False}),
                  "naam": n, "basis": r["basis"]}
                 for n, r in bewaard.items() if not klimmen.vervallen(r["basis"])]
    else:
        lijst = [e for e in klimmen.OEFENINGEN if e["arm"] in ("", arm)]
    woorden = tekst.lower().split()
    gevonden = [e for e in lijst if all(w in e["naam"].lower() for w in woorden)]
    return {"items": [{**e, "bewaard": e["naam"] in bewaard, "eigen": bewaard.get(e["naam"], {}).get("eigen")}
                      for e in gevonden[(pagina - 1) * per_pagina:pagina * per_pagina]],
            "meer": pagina * per_pagina < len(gevonden), "melding": None}


def vind(db_path, naam):
    """Een door de AI genoemde klimoefening; alles anders is een eigen oefening (naam blijft zoals die is)."""
    naam = " ".join(str(naam).split())[:80]
    for e in klimmen.OEFENINGEN:
        if e["naam"].lower() == naam.lower():
            return e["naam"]
    return naam
