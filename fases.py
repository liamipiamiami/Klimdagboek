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
wordt een bewaarde kaart onder Workouts → Mijn oefeningen (stretches: modus "tijd", doel 30 tot 60 seconden per kant, rust 10 tot 20). Voor pull-ups en hangboardgrepen (Fingers) gebruik je exact een naam uit deze lijst: {klim}. \
Andere oefeningen en stretches noem je met een duidelijke gewone naam, zoals \"Plank\" of \"Hamstring stretch\"; ze krijgen geen foto. De klimmer ziet de blokken niet: zeg in je antwoord \
kort welke weken en fases je hebt ingesteld en welke workouts je hebt bewaard. Vraagt de klimmer hier niet om, gebruik de \
blokken dan niet.
Vandaag is {vandaag} ({dag}). Fases die al in de agenda staan: {fases}. Al aanwezige oefeningen in Mijn oefeningen: {bewaard}."""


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
    """{dag (iso): fase} van eerste t/m laatste."""
    rows = conn.execute("SELECT dag, fase FROM dagfases WHERE gebruiker=? AND dag BETWEEN ? AND ?",
                        (user, eerste.isoformat(), laatste.isoformat())).fetchall()
    return {r[0]: r[1] for r in rows if r[1] in FASEN}


def dagen_zetten(conn, user, eerste, laatste, fase):
    """Elke dag van eerste t/m laatste krijgt de fase (None haalt hem weg). Geen commit."""
    dagen = [(eerste + timedelta(days=i)).isoformat() for i in range((laatste - eerste).days + 1)]
    conn.executemany("DELETE FROM dagfases WHERE gebruiker=? AND dag=?", [(user, d) for d in dagen])
    if fase in FASEN:
        conn.executemany("INSERT INTO dagfases (gebruiker, dag, fase) VALUES (?,?,?)", [(user, d, fase) for d in dagen])


def zetten(conn, user, weken):
    """weken: {maandag (iso): fase of None}; elke week is zeven dagen. Geen commit."""
    for week, fase in weken.items():
        start = date.fromisoformat(week)
        dagen_zetten(conn, user, start, start + timedelta(days=6), fase)


def perioden(dagen):
    """Opeenvolgende dagen met dezelfde fase als [{fase, start, eind}]; dagen is {iso: fase}."""
    uit = []
    for dag in sorted(dagen):
        d = date.fromisoformat(dag)
        if uit and uit[-1]["fase"] == dagen[dag] and uit[-1]["eind"] + timedelta(days=1) == d:
            uit[-1]["eind"] = d
        else:
            uit.append({"fase": dagen[dag], "start": d, "eind": d})
    return uit


def prompt(conn, user, vandaag, dagnamen, klimnamen, bewaard):
    huidig = maandag(vandaag)
    bekend = laden(conn, user, huidig - timedelta(weeks=2), huidig + timedelta(weeks=MAX_WEKEN))  # per dag
    mijn = namen(conn, user)
    fases = ", ".join(f"{p['start']} t/m {p['eind']}: {p['fase']}" for p in perioden(bekend)[:40]) or "geen"
    return PLANNER.format(namen=", ".join(f"{id} = {n[0]}" for id, n in mijn.items()), klim=", ".join(klimnamen), vandaag=vandaag.isoformat(), dag=dagnamen[vandaag.weekday()],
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
