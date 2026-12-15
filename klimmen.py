"""Klimoefeningen. Maten van de Beastmaker-grepen volgens thehangboard.com/pages/beastmaker-1000-vs-2000;
ze zijn niet officieel en bronnen verschillen, dus controleer ze op je eigen bord."""

# (soort, vingers, diepte in mm; None = onbekend)
BORDEN = {
    "1000": [("edge", 4, 50), ("edge", 4, 45), ("edge", 3, 30), ("edge", 4, 20), ("edge", 4, 15),
             ("pocket", 3, 45), ("pocket", 3, 20), ("pocket", 2, 50), ("pocket", 2, 25)],
    "2000": [("edge", 4, 50), ("edge", 4, 33), ("edge", 4, 20), ("edge", 4, 15),
             ("pocket", 3, 40), ("pocket", 3, 20), ("pocket", 2, 30), ("pocket", 2, 20), ("back 2", 2, None),
             ("mono", 1, 55), ("mono", 1, 25)],
}
HANG = ["Warm eerst goed op.", "Hang met aangespannen schouders en licht gebogen ellebogen.",
        "Stop bij pijn in een vinger of elleboog."]
EEN_ARM = ["Alleen als je dit met twee armen ruim beheerst.",
           "Te zwaar? Haal gewicht weg met een katrol of elastiek en vul kg negatief in."]


def _greep(soort, vingers, mm):
    naam = {"edge": "edge" if vingers == 4 else f"{vingers}-vinger edge", "pocket": f"{vingers}-vinger pocket",
            "mono": "mono", "back 2": "back 2 pocket"}[soort]
    return f"{naam} {mm} mm" if mm else naam


def plaatje(soort, vingers, mm):
    return f"/static/klim-{soort.replace(' ', '')}-{vingers}-{mm or 0}.svg"


def _item(naam, info, foto, uitleg, arm, **standaard):
    return {"naam": naam, "info": info, "fotos": [foto], "uitleg": uitleg, "arm": arm,
            "stretch": False, "spier": "klimmen", **standaard}


def _alles():
    hang = {"modus": "tijd", "sets": 3, "doel": 10, "rust": 180}
    uit = [_item("One arm pull-up", "Overig", "/static/klim-onearm.svg",
                 ["Trek jezelf op met één arm; wissel per set van arm."] + EEN_ARM, "1",
                 modus="reps", sets=3, doel=2, rust=180),
           _item("Pinch block pick-up", "Overig", "/static/klim-pinch.svg",
                 ["Knijp het blok tussen duim en vingers en til het met gewicht van de grond.",
                  "Houd je pols recht en doe beide handen."], "", modus="reps", sets=4, doel=5, rust=120)]
    for bord, grepen in BORDEN.items():
        for soort, vingers, mm in grepen:
            for arm, label in (("2", "2 armen"), ("1", "1 arm")):
                uit.append(_item(f"BM{bord} {_greep(soort, vingers, mm)} · {label}",
                                 f"Beastmaker {bord} · {vingers} {'vinger' if vingers == 1 else 'vingers'}",
                                 plaatje(soort, vingers, mm), HANG + (EEN_ARM if arm == "1" else []), arm, **hang))
    return uit


OEFENINGEN = _alles()
