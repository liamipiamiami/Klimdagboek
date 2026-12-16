"""Oefeningen om te bladeren en te bewaren: de klimoefeningen (Fingers) en wat de beheerder zelf toevoegt
(eigen categorieën, oefeningen en plaatjes). De online oefeningenbibliotheek is verwijderd."""
import sqlite3

import klimmen

FINGERS = "Fingers"


def _lees(db_path, sql, args=()):
    conn = sqlite3.connect(db_path, timeout=10)
    conn.row_factory = sqlite3.Row
    try:
        return conn.execute(sql, args).fetchall()
    finally:
        conn.close()


def foto_url(bestand):
    return "/oefening-foto/" + bestand


def categorieen(db_path):
    return [{"id": r["id"], "naam": r["naam"]} for r in _lees(db_path, "SELECT id, naam FROM oefening_categorieen ORDER BY naam")]


def extra(db_path):
    """De door de beheerder toegevoegde oefeningen, in dezelfde vorm als de klimoefeningen."""
    uit = []  # categorie: None = geen, 0 = Fingers, anders het id van een eigen categorie
    for r in _lees(db_path, "SELECT e.*, c.naam AS cat FROM oefeningen_extra e "
                            "LEFT JOIN oefening_categorieen c ON c.id = e.categorie ORDER BY e.naam"):
        cat = FINGERS if r["categorie"] == 0 else r["cat"]
        uit.append({"id": r["id"], "naam": r["naam"], "info": " · ".join(x for x in (cat, r["info"]) if x),
                    "fotos": [foto_url(r["foto"])] if r["foto"] else [],
                    "uitleg": [x for x in (r["uitleg"] or "").splitlines() if x.strip()],
                    "stretch": bool(r["stretch"]), "spier": "klimmen" if r["categorie"] == 0 else f"c{r['categorie']}" if r["categorie"] else "overig",
                    "categorie": r["categorie"], "modus": r["modus"], "sets": r["sets"], "doel": r["doel"], "rust": r["rust"]})
    return uit


def klim(db_path):
    """De klimoefeningen, met de naam, tekst en het plaatje die de beheerder eventueel zelf koos.
    'sleutel' is de originele naam, 'aangepast' zegt of de beheerder er iets aan veranderde."""
    eigen = {r["naam"]: r for r in _lees(db_path, "SELECT naam, nieuwe_naam, tekst, foto, categorie FROM oefening_aanpassingen")}
    bestaand = {f"c{c['id']}" for c in categorieen(db_path)} | {"overig"}
    uit = []
    for e in klimmen.OEFENINGEN:
        o = eigen.get(e["naam"])
        uit.append({**e, "sleutel": e["naam"], "aangepast": bool(o)} if not o else
                   {**e, "sleutel": e["naam"], "aangepast": True, "naam": o["nieuwe_naam"] or e["naam"],
                    "spier": o["categorie"] if o["categorie"] in bestaand else "klimmen",
                    "uitleg": [x for x in o["tekst"].splitlines() if x.strip()] if o["tekst"] is not None else e["uitleg"],
                    "fotos": [foto_url(o["foto"])] if o["foto"] else e["fotos"]})
    return uit


def alle(db_path):
    return klim(db_path) + extra(db_path)


def namen(db_path):
    return [e["naam"] for e in alle(db_path)]


def chips(db_path):
    """Categorie-tabs; alleen als de beheerder iets heeft toegevoegd of verplaatst, anders is er alleen Fingers."""
    cats = categorieen(db_path)
    if not cats and not extra(db_path) and all(e["spier"] == "klimmen" for e in klim(db_path)):
        return []
    return [["", "Alles"], ["klimmen", FINGERS]] + [[f"c{c['id']}", c["naam"]] for c in cats]


def groepen(db_path):
    """[(groepsnaam, [namen])] voor de keuzelijst van het trainingsformulier."""
    per_spier = {}
    for e in alle(db_path):
        per_spier.setdefault(e["spier"], []).append(e["naam"])
    uit = [(FINGERS, per_spier.get("klimmen", []))]
    uit += [(c["naam"], sorted(per_spier.get(f"c{c['id']}", []))) for c in categorieen(db_path)]
    uit = [(n, items) for n, items in uit if items]
    return uit + ([("Overig", sorted(per_spier["overig"]))] if per_spier.get("overig") else [])


def zoek(db_path, filter_, tekst, pagina, bewaard=None, per_pagina=30):
    """bewaard: naam -> {basis, eigen} van dit account, nieuwste eerst."""
    bewaard = bewaard or {}
    lijst = alle(db_path)
    if filter_ == "bewaard":
        bekend = {e["naam"]: e for e in lijst}
        lijst = [{**(bekend.get(r["basis"]) or {"info": "Eigen oefening", "fotos": [], "uitleg": [], "stretch": False}),
                  "naam": n, "basis": r["basis"]}
                 for n, r in bewaard.items() if r["basis"] in bekend or not klimmen.vervallen(r["basis"])]
    elif filter_ == "klimmen":
        lijst = [e for e in lijst if e["spier"] == "klimmen"]
    elif filter_:
        lijst = [e for e in lijst if e["spier"] == filter_]
    woorden = tekst.lower().split()
    gevonden = [e for e in lijst if all(w in e["naam"].lower() for w in woorden)]
    return {"items": [{**e, "bewaard": e["naam"] in bewaard, "eigen": bewaard.get(e["naam"], {}).get("eigen")}
                      for e in gevonden[(pagina - 1) * per_pagina:pagina * per_pagina]],
            "meer": pagina * per_pagina < len(gevonden), "melding": None}


def vind(db_path, naam):
    """Een door de AI genoemde oefening uit de lijst; alles anders is een eigen oefening (naam blijft zoals die is)."""
    naam = klimmen.nieuwe_naam(" ".join(str(naam).split())[:80])
    for e in alle(db_path):
        if e["naam"].lower() == naam.lower():
            return e["naam"]
    return naam
