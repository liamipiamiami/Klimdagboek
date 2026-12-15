"""Klimoefeningen: pull-ups en alle grepen van de Beastmaker 1000 en 2000, met twee of één arm.
Nummers en maten komen uit de overzichtsplaatjes van beide borden; static/klim-bm<bord>-<nummer>.jpg
toont waar de greep zit."""
import re

# nummer op het overzichtsplaatje -> greep
BORDEN = {
    "1000": {1: "4-vinger edge 15 mm", 2: "3-vinger edge 30 mm", 3: "4-vinger edge 45 mm",
             4: "diepe 2-vinger pocket 50 mm", 5: "diepe 3-vinger pocket 45 mm", 6: "4-vinger edge 50 mm",
             7: "4-vinger edge 20 mm", 8: "2-vinger pocket 25 mm", 9: "3-vinger pocket 20 mm"},
    "2000": {1: "4-vinger edge 33 mm", 2: "mono 55 mm", 3: "back 2 pocket 35 mm (50 mm)",
             4: "2-vinger pocket 30 mm", 5: "3-vinger pocket 40 mm", 6: "4-vinger edge 50 mm",
             7: "3-vinger pocket 20 mm", 8: "4-vinger edge 15 mm", 9: "mono 25 mm",
             10: "2-vinger pocket 20 mm", 11: "2-vinger pocket 20 mm", 12: "4-vinger edge 20 mm"},
}
HANG = ["Warm eerst goed op.", "Hang met aangespannen schouders en licht gebogen ellebogen.",
        "Voor pull-ups op deze greep: zet bij de oefening 'soort' op Reps.",
        "Stop bij pijn in een vinger of elleboog."]
EEN_ARM = ["Alleen als je dit met twee armen ruim beheerst.",
           "Te zwaar? Haal gewicht weg met een katrol of elastiek en vul kg negatief in."]


def _item(naam, info, foto, uitleg, arm, **standaard):
    return {"naam": naam, "info": info, "fotos": [foto], "uitleg": uitleg, "arm": arm,
            "stretch": False, "spier": "klimmen", **standaard}


def _alles():
    hang = {"modus": "tijd", "sets": 3, "doel": 10, "rust": 180}
    uit = [_item("Pull-up", "2 armen", "/static/klim-pullup.svg",
                 ["Hang met twee handen en trek tot je kin boven de greep is.", "Zak rustig terug."],
                 "2", modus="reps", sets=3, doel=8, rust=120),
           _item("One arm pull-up", "1 arm", "/static/klim-onearm.svg",
                 ["Trek jezelf op met één arm; wissel per set van arm."] + EEN_ARM,
                 "1", modus="reps", sets=3, doel=2, rust=180)]
    for bord, grepen in BORDEN.items():
        for nummer, greep in grepen.items():
            for arm, label in (("2", "2 armen"), ("1", "1 arm")):
                uit.append(_item(f"BM{bord} #{nummer} {greep} · {label}", f"Beastmaker {bord} · greep {nummer}",
                                 f"/static/klim-bm{bord}-{nummer}.jpg",
                                 HANG + (EEN_ARM if arm == "1" else []), arm, **hang))
    return uit


OEFENINGEN = _alles()


def vervallen(naam):
    """Namen uit de vorige klimlijst, die nog bij Bewaard in de database kunnen staan."""
    return naam == "Pinch block pick-up" or bool(re.match(r"BM(1000|2000) (?!#)", naam))
