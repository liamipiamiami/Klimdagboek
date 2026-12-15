"""Trainingsfases per week: kleuren in de agenda, door jou of de AI-coach ingesteld."""
import json, re
from datetime import date, timedelta

# id -> (naam, uitleg); de kleuren staan in static/style.css (data-fase)
FASEN = {
    "basis": ("Basis", "Conditie en techniek opbouwen"),
    "kracht": ("Kracht", "Maximale kracht en vingerkracht"),
    "volume": ("Volume", "Veel trainingsuren en herhalingen"),
    "piek": ("Piek", "Scherp worden voor je doel"),
    "herstel": ("Herstel", "Rustweek of deload"),
}
MAX_WEKEN = 52

BLOK = re.compile(r"\[\[(SCHEMA|WORKOUTS)\]\](.*?)(?:\[\[/\1\]\]|\Z)", re.S | re.I)

PLANNER = """
Je kunt de agenda en de bewaarde workouts van de klimmer direct bijwerken. Doe dat alleen als de klimmer hier zelf om vraagt \
(een schema, trainingsfases of weekindeling, of trainingen, workouts of stretches bewaren). Schrijf dan eerst een kort gewoon antwoord en zet er \
helemaal onderaan een of beide blokken achter, exact in dit formaat, met geldige JSON op een regel:
[[SCHEMA]]{{"start":"JJJJ-MM-DD","fases":[{{"fase":"basis","weken":4}},{{"fase":"kracht","weken":3}},{{"fase":"herstel","weken":1}}]}}[[/SCHEMA]]
[[WORKOUTS]]{{"oefeningen":[{{"naam":"Pull-up","modus":"reps","sets":3,"doel":8,"rust":120,"kg":null}}]}}[[/WORKOUTS]]
Regels: de fases (id's) zijn basis, kracht, volume, piek en herstel ("geen" laat weken leeg). De klimmer noemt ze: {namen}. \
Gebruik in het JSON-blok altijd de id's, en noem in je antwoord de namen van de klimmer. start is een maandag; de fases volgen \
elkaar op, samen hooguit 52 weken. Bij workouts is modus "reps" of "tijd" (doel = aantal reps of seconden), rust in seconden, \
kg mag null zijn, hooguit 12 oefeningen. Een training, workout of stretchroutine die de klimmer vraagt bewaar je hier: elke oefening of stretch \
wordt een bewaarde kaart onder Workouts → Bewaard (stretches: modus "tijd", doel 30 tot 60 seconden per kant, rust 10 tot 20). Voor pull-ups en hangboardgrepen gebruik je exact een naam uit deze lijst: {klim}. \
Voor stretches kies je bij voorkeur een naam uit deze lijst: {stretch}. Andere oefeningen noem je met hun gewone Engelse naam, zoals "Plank". De klimmer ziet de blokken niet: zeg in je antwoord \
kort welke weken en fases je hebt ingesteld en welke workouts je hebt bewaard. Vraagt de klimmer hier niet om, gebruik de \
blokken dan niet.
Vandaag is {vandaag} ({dag}). Fases die al in de agenda staan: {fases}. Al bewaarde oefeningen: {bewaard}."""


NAAM_MAX = 24


def eigen(conn, user):
    """De eigen namen die de klimmer aan fases heeft gegeven: {id: naam}."""
    rows = conn.execute("SELECT fase, naam FROM fasenamen WHERE gebruiker=?", (user,)).fetchall()
    return {r[0]: r[1] for r in rows if r[0] in FASEN}


def namen(conn, user):
    """Zoals FASEN, maar met de eigen namen van de klimmer."""
    mijn = eigen(conn, user)
    return {id: (mijn.get(id, f[0]), f[1]) for id, f in FASEN.items()}


def namen_lezen(form):
    """Namen uit het instellingenformulier: {id: naam}. Leeg = standaardnaam. ValueError bij dubbele namen."""
    uit = {}
    for id in FASEN:
        naam = " ".join(form.get("naam_" + id, "").split())[:NAAM_MAX]
        if naam and naam.isprintable() and naam != FASEN[id][0]:
            uit[id] = naam
    effectief = [uit.get(id, f[0]).lower() for id, f in FASEN.items()]
    if len(set(effectief)) != len(effectief):
        raise ValueError("dubbel")
    return uit


def namen_opslaan(conn, user, uit):
    """Geen commit."""
    conn.execute("DELETE FROM fasenamen WHERE gebruiker=?", (user,))
    conn.executemany("INSERT INTO fasenamen (gebruiker, fase, naam) VALUES (?,?,?)",
                     [(user, id, naam) for id, naam in uit.items()])


def maandag(d):
    return d - timedelta(days=d.weekday())


def laden(conn, user, eerste, laatste):
    """{maandag (iso): fase} voor de weken waarin eerste t/m laatste vallen."""
    rows = conn.execute("SELECT week, fase FROM weekfases WHERE gebruiker=? AND week BETWEEN ? AND ?",
                        (user, maandag(eerste).isoformat(), laatste.isoformat())).fetchall()
    return {r[0]: r[1] for r in rows if r[1] in FASEN}


def zetten(conn, user, weken):
    """weken: {maandag (iso): fase of None}. Geen commit."""
    for week, fase in weken.items():
        if fase in FASEN:
            conn.execute("INSERT OR REPLACE INTO weekfases (gebruiker, week, fase) VALUES (?,?,?)", (user, week, fase))
        else:
            conn.execute("DELETE FROM weekfases WHERE gebruiker=? AND week=?", (user, week))


def prompt(conn, user, vandaag, dagnamen, klimnamen, bewaard, stretches=()):
    huidig = maandag(vandaag)
    bekend = laden(conn, user, huidig - timedelta(weeks=2), huidig + timedelta(weeks=MAX_WEKEN))
    mijn = namen(conn, user)
    fases = ", ".join(f"{w}: {f}" for w, f in sorted(bekend.items())[:40]) or "geen"
    return PLANNER.format(namen=", ".join(f"{id} = {n[0]}" for id, n in mijn.items()), klim=", ".join(klimnamen), stretch=", ".join(stretches) or "geen lijst beschikbaar", vandaag=vandaag.isoformat(), dag=dagnamen[vandaag.weekday()],
                          fases=fases, bewaard=", ".join(bewaard[:30]) or "geen")


def _json(tekst):
    tekst = re.sub(r"^```(?:json)?|```$", "", tekst.strip(), flags=re.I).strip()
    try:
        data = json.loads(tekst)
    except ValueError:
        return None
    return data if isinstance(data, dict) else None


def uit_antwoord(tekst):
    """(schone tekst, schema-gegevens of None, workout-gegevens of None). De blokken zijn nooit voor de klimmer bedoeld."""
    schema = workouts = None
    for naam, inhoud in ((m[1].upper(), m[2]) for m in BLOK.finditer(tekst)):
        data = _json(inhoud)
        if naam == "SCHEMA":
            schema = data or schema
        else:
            workouts = data or workouts
    return BLOK.sub("", tekst).strip(), schema, workouts


def schema_weken(data, vandaag, mijn=None):
    """Het schema als {maandag: fase of None}; ValueError als het niet klopt."""
    try:
        start = maandag(date.fromisoformat(str(data.get("start") or maandag(vandaag).isoformat())))
    except ValueError:
        raise ValueError("start")
    if not maandag(vandaag) - timedelta(weeks=8) <= start <= maandag(vandaag) + timedelta(weeks=MAX_WEKEN):
        raise ValueError("start")
    blokken = data.get("fases")
    if not isinstance(blokken, list):
        raise ValueError("fases")
    uit, week = {}, start
    for blok in blokken[:30]:
        fase = str(blok.get("fase", "")).lower() if isinstance(blok, dict) else ""
        fase = {n[0].lower(): id for id, n in (mijn or {}).items()}.get(fase, fase)  # ook de eigen naam is goed
        fase = "volume" if fase == "power" else fase  # oude naam
        if fase != "geen" and fase not in FASEN:
            raise ValueError("fase")
        aantal = int(blok["weken"])
        if not 1 <= aantal <= MAX_WEKEN:
            raise ValueError("weken")
        for _ in range(aantal):
            if len(uit) >= MAX_WEKEN:
                break
            uit[week.isoformat()] = fase if fase in FASEN else None
            week += timedelta(weeks=1)
    if not uit:
        raise ValueError("leeg")
    return uit
