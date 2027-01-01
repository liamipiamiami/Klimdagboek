import re
import math
import csv, hashlib, hmac, io, json, os, queue, re, secrets, sqlite3, threading, time, calendar
from datetime import date, datetime, timedelta
from urllib.parse import urlsplit
from zoneinfo import ZoneInfo
from flask import Flask, Response, abort, g, redirect, render_template, request, send_file, session, url_for
from PIL import Image, ImageOps
from werkzeug.security import check_password_hash, generate_password_hash

import grafieken, invoer
import scores as scores_mod
import ai, bibliotheek, boardsesh, database, fases, google_health, klimmen, oefeningen, onderzoek, routines, workoutnotities, workouts

DB_PATH = os.environ.get("KD_DB", "klimdagboek.db")
PUBLIC_URL = os.environ.get("KD_URL", "https://klimdagboek.nblocks.nl").rstrip("/")
TZ = ZoneInfo("Europe/Amsterdam")
TYPES = ["Boulderen", "Lead", "Toprope", "Vingerkracht", "Kracht", "Conditie", "Mobiliteit", "Rust", "Anders"]
MAANDEN = ["januari", "februari", "maart", "april", "mei", "juni", "juli",
           "augustus", "september", "oktober", "november", "december"]
DAGEN = ["maandag", "dinsdag", "woensdag", "donderdag", "vrijdag", "zaterdag", "zondag"]
FIELDS = ["datum", "type", "duur_min", "intensiteit", "niveau", "oefeningen",
          "gevoel", "slaap_uren", "pijn", "notities",
          "start_tijd", "eind_tijd", "slaap_van", "slaap_tot", "blokken",
          "cafeine", "eten_voor", "eten_na", "plezier", "boulders", "gewicht", "supplementen", "sets", "routine"]
BLOKKEN = [("warmup", "Warm up"), ("comp", "Comp blocks"), ("power", "Power blocks"),
           ("slab", "Slab blocks"), ("spray", "Spray wall"), ("board", "Board stijl")]

def voorkeur():
    row = db().execute("SELECT * FROM voorkeuren WHERE gebruiker=?", (uid(),)).fetchone()
    return {"onderdelen": json.loads(row["onderdelen"]) if row and row["onderdelen"] else [list(b) for b in BLOKKEN],
            "max_hr": row and row["max_hr"] or 190}


def blokken(*entries):
    """Eigen keuzes van de klimmer; oude onderdelen in een training blijven zichtbaar."""
    out = [tuple(b) for b in voorkeur()["onderdelen"]]
    for e in entries:
        for key in json.loads(e["blokken"] or "{}") if e else {}:
            if key not in dict(out):
                out.append((key, dict(BLOKKEN).get(key, key.replace("_", " ").capitalize())))
    return out


app = Flask(__name__)
app.config.update(
    SECRET_KEY=os.environ["KD_SECRET"],
    SESSION_COOKIE_SECURE=os.environ.get("KD_INSECURE") != "1",
    SESSION_COOKIE_HTTPONLY=True,
    SESSION_COOKIE_SAMESITE="Lax",
    PERMANENT_SESSION_LIFETIME=timedelta(days=30),
    MAX_CONTENT_LENGTH=12 * 1024 * 1024,  # ruimte voor een profielfoto
)
DUMMY_HASH = generate_password_hash(secrets.token_hex(8))  # even lang rekenen bij een onbekende naam
Image.MAX_IMAGE_PIXELS = 50_000_000
failed = {}  # ip -> tijdstippen van mislukte logins


def db():
    if "db" not in g:
        g.db = sqlite3.connect(DB_PATH, timeout=10)
        g.db.row_factory = sqlite3.Row
    return g.db


@app.teardown_appcontext
def close_db(_):
    conn = g.pop("db", None)
    if conn:
        conn.close()


database.init(DB_PATH)


def csrf_token():
    if "csrf" not in session:
        session["csrf"] = secrets.token_hex(16)
    return session["csrf"]


app.jinja_env.globals["csrf_token"] = csrf_token


def asset(name):
    """Versie in de URL, zodat Cloudflare na een update geen oude CSS/JS serveert."""
    return url_for("static", filename=name, v=int(os.path.getmtime(os.path.join(app.static_folder, name))))


app.jinja_env.globals["asset"] = asset
app.jinja_env.filters["blokken"] = lambda raw: json.loads(raw) if raw else {}
app.jinja_env.filters["lijst"] = lambda raw: json.loads(raw) if raw else []


def fingerprint(password_hash):
    """Verandert het wachtwoord, dan vervallen alle oude logins."""
    return hashlib.sha256(password_hash.encode()).hexdigest()[:16]


def uid():
    return g.user["id"]


@app.before_request
def guard():
    if request.method == "POST":
        sent = request.form.get("csrf", "")
        if not sent or not hmac.compare_digest(sent.encode(), session.get("csrf", "").encode()):
            abort(400, "Formulier verlopen, ga terug en herlaad de pagina.")
    if request.endpoint in ("login", "static", "privacy"):
        return
    user = db().execute("SELECT * FROM gebruikers WHERE id=?", (session.get("uid"),)).fetchone()
    if not user or session.get("v") != fingerprint(user["wachtwoord"]):
        session.clear()
        return redirect(url_for("login"))
    g.user = user


@app.after_request
def headers(resp):
    policy = "default-src 'self'; frame-ancestors 'none'; form-action 'self'"
    resp.headers["Content-Security-Policy"] = policy
    resp.headers["X-Content-Type-Options"] = "nosniff"
    resp.headers["Referrer-Policy"] = "same-origin"
    # Pagina's en gegevens nooit bewaren; bestanden met een versie in de URL (?v=) wel, zodat de app sneller opstart.
    endpoint, found = request.endpoint, resp.status_code in (200, 206, 304)
    if endpoint == "static" and found:
        resp.headers["Cache-Control"] = ("public, max-age=31536000, immutable" if request.args.get("v")
                                         else "public, max-age=604800")  # plaatjes van de grepen: een week
    elif endpoint == "avatar" and found and request.args.get("v"):
        resp.headers["Cache-Control"] = "private, max-age=31536000, immutable"
    elif endpoint == "exercise_photo" and found:
        resp.headers["Cache-Control"] = "private, max-age=2592000"
    else:
        resp.headers["Cache-Control"] = "no-store"
    return resp


@app.route("/login", methods=["GET", "POST"])
def login():
    error = None
    if request.method == "POST":
        ip = request.headers.get("CF-Connecting-IP", request.remote_addr)
        now = time.time()
        recent = [t for t in failed.get(ip, []) if now - t < 900]
        if len(recent) >= 8:
            error = "Te veel pogingen. Probeer het over 15 minuten opnieuw."
        else:
            user = db().execute("SELECT * FROM gebruikers WHERE naam=?",
                                (request.form.get("naam", "").strip(),)).fetchone()
            good = check_password_hash(user["wachtwoord"] if user else DUMMY_HASH,
                                       request.form.get("wachtwoord", ""))
            if user and good:
                failed.pop(ip, None)
                session.clear()
                session["uid"], session["v"] = user["id"], fingerprint(user["wachtwoord"])
                session.permanent = True
                return redirect(url_for("index"))
            failed[ip] = recent + [now]
            error = "Onjuiste naam of wachtwoord."
    return render_template("login.html", error=error)


@app.post("/uitloggen")
def logout():
    session.clear()
    return redirect(url_for("login"))


def parse_date(text):
    try:
        d = date.fromisoformat(text or "")
    except ValueError:
        return None
    return d if 2000 <= d.year <= 2100 else None


def number(name, low, high, kind=int):
    raw = request.form.get(name, "").strip().replace(",", ".")
    if not raw:
        return None
    try:
        value = kind(raw)
    except ValueError:
        abort(400, f"Ongeldige waarde bij {name}.")
    if not low <= value <= high:
        abort(400, f"{name} moet tussen {low} en {high} liggen.")
    return value


def clock(name):
    raw = request.form.get(name, "").strip()
    if not raw:
        return None
    try:
        return datetime.strptime(raw[:5], "%H:%M").strftime("%H:%M")
    except ValueError:
        abort(400, f"Ongeldige tijd bij {name}.")


def span(start, end):
    """Minuten tussen twee tijden, ook over middernacht."""
    if not start or not end:
        return None
    mins = lambda t: int(t[:2]) * 60 + int(t[3:])
    return (mins(end) - mins(start)) % 1440 or None


def stars(name):
    value = number(name, 0.5, 5, float)
    if value is not None and value * 2 % 1:
        abort(400, f"{name} gaat in halve sterren.")
    return value


STATUSSEN = ["flash", "getopt", "poging"]  # ook de volgorde in de lijst
V_NAAR_FONT = ["4", "5", "5+", "6A", "6B", "6C", "7A", "7A+", "7B", "7C", "7C+",
               "8A", "8A+", "8B", "8B+", "8C", "8C+", "9A"]


def grade_rank(grade):
    """Hoger is moeilijker; onbekende graden komen onderaan."""
    text = (grade or "").strip().upper()
    v = re.match(r"V\s*(\d{1,2})", text)
    if v:
        text = V_NAAR_FONT[min(int(v[1]), len(V_NAAR_FONT) - 1)]
    font = re.match(r"([3-9])\s*([ABC]?)\s*(\+?)", text)
    if not font:
        return -1
    return int(font[1]) * 10 + {"": 0, "A": 1, "B": 4, "C": 7}[font[2]] + (1 if font[3] else 0)


def boulder_rows(imported, own):
    """Flashes, dan tops, dan pogingen; binnen elke groep de moeilijkste bovenaan."""
    rows = [{**c, "eigen": False} for c in imported]
    rows += [{**b, "status": b.get("status") or "getopt", "eigen": True} for b in own]
    return sorted(rows, key=lambda r: (STATUSSEN.index(r["status"]), -grade_rank(r["graad"])))


app.jinja_env.globals["boulder_rows"] = boulder_rows

# Solar Dusk: licht of donker, per apparaat in een cookie.
# Oude cookies (grijs, paars, blauw, vuur) vallen terug op donker, behalve als de eerste keuze licht was.
MODI = ("donker", "licht")


def theme():
    mode = request.cookies.get("thema", "").split(".")[0]
    return {"mode": mode if mode in MODI else "donker"}


app.jinja_env.globals["theme"] = theme
app.jinja_env.globals["fasen_standaard"] = fases.FASEN


@app.context_processor
def phase_names():
    """In elke pagina: de fases met de eigen namen van de ingelogde klimmer."""
    user = g.get("user")
    return {"fasen": fases.namen(db(), user["id"]) if user else fases.FASEN}


app.add_template_filter(workoutnotities.lezen, "workoutlijst")


def boulder_list():
    rows = zip(request.form.getlist("boulder_graad"), request.form.getlist("boulder_naam"),
               request.form.getlist("boulder_status"))
    items = [{"graad": g.strip()[:20], "naam": n.strip()[:200], "status": s if s in STATUSSEN else "getopt"}
             for g, n, s in rows if g.strip() or n.strip()]
    return json.dumps(items[:200]) if items else None


def workout_list():
    """De gekozen oefeningen: reps of tijd, met gewicht."""
    def num(text, low, high, kind=int):
        try:
            value = kind(text.strip().replace(",", "."))
        except ValueError:
            return None
        return value if low <= value <= high else None

    names = ("set_oefening", "set_eigen", "set_modus", "set_sets", "set_reps", "set_sec", "set_kg")
    out = []
    for name, own, mode, sets, reps, sec, kg in list(zip(*(request.form.getlist(n) for n in names)))[:60]:
        name = (own if name == "__eigen" else name).strip()[:80]
        if not name:
            continue
        item = {"naam": name, "sets": num(sets, 1, 100), "kg": num(kg, -200, 500, float)}
        if mode == "tijd":
            item["sec"] = num(sec, 1, 7200)
        else:
            item["reps"] = num(reps, 1, 1000)
        out.append(item)
    return json.dumps(out) if out else None


def routine_name(has_sets):
    """Naam van de routine waar de sets uit komen; alleen als er sets zijn."""
    names = []
    for n in request.form.getlist("routine"):
        n = n.strip()[:80]
        if n and n not in names:
            names.append(n)
    return " + ".join(names)[:160] if names and has_sets else None


def form_values(old=None):
    d = parse_date(request.form.get("datum"))
    kind = request.form.get("type")
    if not d or kind not in TYPES:
        abort(400, "Datum of type is ongeldig.")
    text = lambda n: request.form.get(n, "").strip()[:4000] or None

    blocks = {}
    for key, _ in blokken(old):
        minutes, info = number(f"min_{key}", 0, 1440), text(f"info_{key}")
        if minutes or info:
            blocks[key] = {"min": minutes, "info": info}

    start, end = clock("start_tijd"), clock("eind_tijd")
    sleep_from, sleep_to = clock("slaap_van"), clock("slaap_tot")
    duration = span(start, end)
    if duration is None:
        # oude invoer zonder tijden houdt zijn duur, anders tellen de blokken
        duration = old["duur_min"] if old and not old["start_tijd"] else None
        duration = duration or sum(b["min"] or 0 for b in blocks.values()) or None
    sleep = span(sleep_from, sleep_to)
    if sleep is not None:
        sleep = round(sleep / 60, 2)
    elif old and not old["slaap_van"]:
        sleep = old["slaap_uren"]

    sets = workout_list()
    lines = [x.strip() for x in request.form.getlist("oefening") if x.strip()]
    for title, body in zip(request.form.getlist("oefening_titel"), request.form.getlist("oefening_tekst")):
        lines += workoutnotities.regels(title, body)
    exercises = "\n".join(lines)[:4000] or None
    return [d.isoformat(), kind, duration, (old["intensiteit"] if old else None), (old["niveau"] if old else None), exercises,
            stars("gevoel"), sleep, text("pijn"), text("notities"),
            start, end, sleep_from, sleep_to, json.dumps(blocks) if blocks else None,
            text("cafeine"), text("eten_voor"), text("eten_na"), stars("plezier"), boulder_list(),
            number("gewicht", 20, 250, float), text("supplementen"), sets, routine_name(bool(sets))]


def month_data(year, month, per_day, fasen=None):
    fasen = fasen or {}
    days = []
    for n in range(1, calendar.monthrange(year, month)[1] + 1):
        d = date(year, month, n)
        rows = per_day.get(d.isoformat(), [])
        minutes = sum(r["duur_min"] or 0 for r in rows if r["type"] != "Rust")
        trained = any(r["type"] != "Rust" for r in rows)
        level = min(8, max(1, int(minutes / 60 + 0.5))) if minutes else 1 if trained else 0
        days.append({"date": d, "level": level, "logged": d.isoformat() in per_day, "minutes": minutes,
                     "fase": fasen.get(d.isoformat())})
    return [days[i:i + 7] for i in range(0, len(days), 7)]


def months_between(first, count):
    """count maanden vanaf first (jaar, maand), met de trainingen erbij."""
    index = first[0] * 12 + first[1] - 1
    wanted = [(i // 12, i % 12 + 1) for i in range(index, index + count) if 2000 <= i // 12 <= 2100]
    if not wanted:
        return []
    rows = db().execute("SELECT datum, type, duur_min FROM trainingen WHERE gebruiker=? AND datum BETWEEN ? AND ?",
                        (uid(), "%d-%02d-01" % wanted[0], "%d-%02d-31" % wanted[-1])).fetchall()
    per_day = {}
    for r in rows:
        per_day.setdefault(r["datum"], []).append(r)
    ticked = db().execute("SELECT DISTINCT datum FROM boardsesh_ticks WHERE gebruiker=? AND datum BETWEEN ? AND ?",
                          (uid(), "%d-%02d-01" % wanted[0], "%d-%02d-31" % wanted[-1])).fetchall()
    for r in ticked:
        per_day.setdefault(r["datum"], [])
    fasen = fases.laden(db(), uid(), date(*wanted[0], 1), date(*wanted[-1], calendar.monthrange(*wanted[-1])[1]))
    return [{"id": "%d-%02d" % (y, m), "naam": MAANDEN[m - 1], "jaar": y,
             "weeks": month_data(y, m, per_day, fasen)} for y, m in wanted]


def parse_month(text):
    d = parse_date((text or "") + "-01")
    return (d.year, d.month) if d else None


def shift(month, by):
    index = month[0] * 12 + month[1] - 1 + by
    return index // 12, index % 12 + 1


LOS_BLIJFT = ("notities", "gevoel", "plezier", "pijn", "boulders", "oefeningen", "blokken")


def parse_session(raw, day, entries):
    """Sessie van de timer (start-eind in seconden) en de losse live workouts die er binnen vielen."""
    m = re.fullmatch(r"(\d{9,11})-(\d{9,11})", raw or "")
    if not m:
        return None, None, []
    start, end = int(m[1]), int(m[2])
    if not 0 < end - start <= 24 * 3600 or end > time.time() + 300:
        return None, None, []
    merge = []
    for r in entries:
        if r["concept"] or not (r["live_id"] and r["sets"] and r["start_tijd"]) or any(r[f] for f in LOS_BLIJFT):
            continue
        began = datetime.combine(date.fromisoformat(r["datum"]), datetime.strptime(r["start_tijd"], "%H:%M").time(), TZ)
        if start - 120 <= began.timestamp() <= end + 120:
            merge.append(r)
    return start, end, merge


def day_row(day, prefer=None):
    """Er is één sessie per dag (oude extra rijen: de lopende, anders de nieuwste)."""
    return db().execute("SELECT * FROM trainingen WHERE gebruiker=? AND datum=? ORDER BY id=? DESC, concept IS NULL, id DESC",
                        (uid(), day, prefer)).fetchone()


def session_done(row):
    """Een afgeronde sessie; een losse live workout telt niet, die kan nog in een sessie opgaan."""
    return bool(row and not row["concept"] and row["start_tijd"] and row["eind_tijd"]
                and not (row["live_id"] and not row["tijdlijn"] and not row["blokken"]))


def draft_row(entry_id):
    return db().execute("SELECT * FROM trainingen WHERE id=? AND gebruiker=? AND concept=1", (entry_id, uid())).fetchone()


@app.post("/sessie/bijwerken")
def session_update():
    """De sessietimer houdt een training bij: aanmaken bij de start, elke minuut de eindtijd en duur bijwerken."""
    now = datetime.now(TZ)
    try:
        began = datetime.fromtimestamp(int(request.form.get("start", "")) / 1000, TZ)
    except (ValueError, OverflowError, OSError):
        abort(400, "Ongeldige starttijd.")
    if not timedelta(0) - timedelta(minutes=5) <= now - began <= timedelta(hours=24):
        abort(400, "Ongeldige starttijd.")
    began = min(began, now)
    minutes = max(1, round((now - began).total_seconds() / 60))
    db().execute("DELETE FROM trainingen WHERE gebruiker=? AND concept=1 AND gewijzigd < datetime('now', '-3 days')", (uid(),))
    entry_id = request.form.get("id", type=int)
    if entry_id:
        if not draft_row(entry_id):  # verwijderd of afgerond: niet opnieuw aanmaken
            db().commit()
            return app.json.response(id=None)
        db().execute("UPDATE trainingen SET eind_tijd=?, duur_min=?, gewijzigd=CURRENT_TIMESTAMP WHERE id=?",
                     (now.strftime("%H:%M"), minutes, entry_id))
    elif row := day_row(began.date().isoformat()):
        if session_done(row):
            return app.json.response(id=None)
        entry_id = row["id"]
        db().execute("UPDATE trainingen SET concept=1, start_tijd=?, eind_tijd=?, duur_min=? WHERE id=?",
                     (began.strftime("%H:%M"), now.strftime("%H:%M"), minutes, entry_id))
    else:
        entry_id = db().execute(
            "INSERT INTO trainingen (datum, type, duur_min, start_tijd, eind_tijd, gebruiker, concept) VALUES (?,?,?,?,?,?,1)",
            (began.date().isoformat(), TYPES[0], minutes, began.strftime("%H:%M"), now.strftime("%H:%M"), uid())).lastrowid
    db().execute("UPDATE trainingen SET timer=? WHERE id=?", (timer_stand(int(request.form["start"])), entry_id))
    db().commit()
    return app.json.response(id=entry_id)


@app.post("/sessie/<int:entry_id>/volgorde")
def session_order(entry_id):
    """Sessieverloop: de fasen in de gesleepte volgorde. De gemeten tijdlijn zelf blijft ongewijzigd."""
    row = db().execute("SELECT * FROM trainingen WHERE id=? AND gebruiker=? AND concept IS NULL", (entry_id, uid())).fetchone()
    if not row:
        abort(404)
    bekend = dict(blokken(row))
    keys = [k for k in dict.fromkeys(request.form.get("volgorde", "").split(",")) if k in bekend]
    if not keys:
        abort(400, "Ongeldige volgorde.")
    db().execute("UPDATE trainingen SET volgorde=?, gewijzigd=CURRENT_TIMESTAMP WHERE id=?", (json.dumps(keys), entry_id))
    db().commit()
    return app.json.response(ok=True)


def timer_stand(start):
    """De lopende timer zoals de telefoon hem bijhoudt, als reserve voor als de app die kwijt is."""
    try:
        marks = [[k if k is None else str(k)[:40], int(t)] for k, t in json.loads(request.form.get("marks") or "[]")][:200]
    except (ValueError, TypeError):
        abort(400, "Ongeldige onderdelen.")
    return json.dumps({"start": start, "marks": marks, "v": request.form.get("v", 0, type=int)})


def running_timer():
    """De timer van een sessie die nog loopt (hooguit 24 uur oud), of None."""
    for row in db().execute("SELECT id, timer FROM trainingen WHERE gebruiker=? AND concept=1 AND timer IS NOT NULL "
                            "ORDER BY id DESC", (uid(),)):
        stand = json.loads(row["timer"])
        if 0 <= time.time() - stand["start"] / 1000 <= 24 * 3600:
            return {**stand, "id": row["id"]}
    return None


@app.post("/sessie/<int:entry_id>/weg")
def session_discard(entry_id):
    """Te vroeg gestopt of geannuleerd: de training die de timer aanmaakte verdwijnt weer."""
    if row := draft_row(entry_id):
        if any(row[f] for f in LOS_BLIJFT + ("sets", "cafeine", "eten_voor", "eten_na", "supplementen", "gewicht")):
            db().execute("UPDATE trainingen SET concept=NULL, start_tijd=NULL, eind_tijd=NULL, duur_min=NULL WHERE id=?", (entry_id,))
        else:
            db().execute("DELETE FROM trainingen WHERE id=?", (entry_id,))
        db().commit()
    return app.json.response(ok=True)


@app.get("/")
def index():
    if not request.args:  # app openen: begin op Vandaag
        return redirect(url_for("today_page"))
    today = datetime.now(TZ).date()
    picked = parse_date(request.args.get("dag"))
    if picked:
        return day_page(picked)
    focus = parse_month(request.args.get("maand")) or (today.year, today.month)
    boardsesh.sync_in_background(DB_PATH, uid())
    return render_template("index.html", today=today, months=months_between(shift(focus, -6), 13),  # de rest laadt bij het scrollen
                           focus="%d-%02d" % focus)


def hours(minutes):
    minutes = round(minutes)
    return f"{minutes // 60} u {minutes % 60:02d}"


def own_boulders(rows):
    return [b for r in rows if r["boulders"] for b in json.loads(r["boulders"])]


@app.get("/vandaag")
def today_page():
    return day_page(datetime.now(TZ).date())


def day_page(day):
    """De pagina van één dag; alleen vandaag heeft de sessietimer."""
    today = datetime.now(TZ).date()
    boardsesh.sync_in_background(DB_PATH, uid())
    google_health.sync_in_background(DB_PATH, uid())
    night = night_of(day)
    night["slaap"] = hours(night["slaap_min"]) if night.get("slaap_min") else None
    entry = day_row(day.isoformat())
    return render_template(
        "vandaag.html", vandaag=day == today, day=day, today=today,
        datum=f"{DAGEN[day.weekday()].capitalize()} {day.day} {MAANDEN[day.month - 1]}" + ("" if day.year == today.year else f" {day.year}"),
        gereed=readiness(day) if day == today else None,
        klaar=session_done(entry), blokken=blokken(entry), keuzes=blokken(), max_hr=voorkeur()["max_hr"], slaap=sleep_chart(night),
        verloop=session_chart(entry), types=TYPES, nacht=night, entry=entry, climbs=ticks_between(day, day).get(day.isoformat(), []),
        oefengroepen=oefeningen.groepen(DB_PATH),
        loopt=running_timer() if day == today else None,
        verbonden=bool(google_health.tokens(DB_PATH, uid()).get("refresh")))


def readiness(day):
    entries = db().execute("SELECT * FROM trainingen WHERE gebruiker=? AND datum BETWEEN ? AND ?",
                           (uid(), (day - timedelta(days=scores_mod.VENSTER + scores_mod.KALIBRATIE)).isoformat(), day.isoformat())).fetchall()
    return scores_mod.herstel(day, all_nights(), entries, voorkeur()["max_hr"] or 190)


NACHT_VELDEN = (
    ("inslapen", "Tijd om in slaap te vallen", "{:.0f} min"), ("wakker", "Wakker tijdens de nacht", "{:.0f} min"),
    ("keer_wakker", "Keer wakker", "{:.0f}"), ("kort_wakker", "Korte ontwakingen", "{:.0f}"),
    ("na_wakker", "In bed na wakker worden", "{:.0f} min"), ("uit_bed", "Uit bed", "{:.0f} min"),
    ("hrv_diep", "HRV in diepe slaap", "{:.0f} ms"), ("entropie", "HRV-entropie", "{:.2f}"),
    ("hr_nonrem", "Hartslag in non-REM", "{:.0f} bpm"), ("spo2", "Zuurstof (SpO2)", "{:.1f}%"),
    ("spo2_min", "SpO2 ondergrens", "{:.1f}%"), ("spo2_max", "SpO2 bovengrens", "{:.1f}%"),
    ("adem", "Ademhaling", "{:.1f} /min"), ("adem_diep", "Ademhaling diep", "{:.1f} /min"),
    ("adem_licht", "Ademhaling kern", "{:.1f} /min"), ("adem_rem", "Ademhaling REM", "{:.1f} /min"),
    ("temp", "Huidtemperatuur", "{:.1f} °C"))
SESSIE_VELDEN = (
    ("stappen", "Stappen", "{:.0f}"), ("zone_min", "Actieve zoneminuten", "{:.0f}"),
    ("zone_vet", "Zoneminuten vetverbranding", "{:.0f}"), ("zone_cardio", "Zoneminuten cardio", "{:.0f}"),
    ("zone_piek", "Zoneminuten piek", "{:.0f}"), ("activiteit", "Herkend door Fitbit", "{}"),
    ("act_kcal", "Energie van die activiteit", "{:.0f} kcal"), ("act_hr", "Hartslag van die activiteit", "{:.0f} bpm"),
    ("hoogte", "Hoogtewinst", "{:.1f} m"))


def meetregels(ruw, velden):
    """De extra metingen van Google Health als [(naam, tekst)]; wat niet gemeten is valt weg."""
    data = json.loads(ruw or "{}")
    return [(naam, vorm.format(data[key])) for key, naam, vorm in velden if data.get(key) is not None]


def nacht_regels(night):
    regels = meetregels(night.get("extra"), NACHT_VELDEN)
    data = json.loads(night.get("extra") or "{}")
    if data.get("temp") is not None and data.get("temp_basis") is not None:
        regels.append(("Temperatuur t.o.v. je basis", f"{data['temp'] - data['temp_basis']:+.1f} °C"))
    if night.get("slaap_min") and night.get("bed_min"):
        regels.insert(0, ("Slaapefficiëntie", f"{round(100 * night['slaap_min'] / night['bed_min'])}%"))
    return regels


def hrv_cijfers(ruw):
    waarden = [v for _, v in json.loads(ruw or "[]")]
    return {"gem": round(sum(waarden) / len(waarden)), "min": min(waarden), "max": max(waarden)} if waarden else None


def night_of(day):
    row = db().execute("SELECT * FROM gezondheid_dag WHERE gebruiker=? AND dag=?", (uid(), day.isoformat())).fetchone()
    night = dict(row) if row else {}
    if night:
        history = all_nights()
        night["score"] = scores_mod.slaapscore(night, history)
        night["score_uitleg"] = scores_mod.slaapscore_uitleg(night, history)
        night["onrust"] = restlessness(night)
    return night


@app.post("/vandaag/opslaan")
def today_save():
    """Automatisch opslaan van het logboek op Vandaag; een lopende sessie blijft lopen."""
    day = (parse_date(request.form.get("dag")) or datetime.now(TZ).date()).isoformat()
    row = day_row(day, request.form.get("id", type=int))
    values = form_values(row)
    values[0] = day
    if row:
        if row["concept"] or not (values[FIELDS.index("start_tijd")] or values[FIELDS.index("eind_tijd")]):
            for f in ("start_tijd", "eind_tijd", "duur_min"):
                values[FIELDS.index(f)] = row[f]
        db().execute(f"UPDATE trainingen SET {','.join(f + '=?' for f in FIELDS)}, gewijzigd=CURRENT_TIMESTAMP WHERE id=?",
                     values + [row["id"]])
        entry_id = row["id"]
    else:
        entry_id = db().execute(f"INSERT INTO trainingen ({','.join(FIELDS)}, gebruiker) VALUES ({','.join('?' * len(FIELDS))}, ?)",
                                values + [uid()]).lastrowid
    google_health.fill_sleep(db(), uid())
    db().commit()
    return app.json.response(id=entry_id)


@app.post("/sessie/<int:entry_id>/klaar")
def session_finish(entry_id):
    """Stop: eindtijd en onderdelen vastleggen en losse workouts uit de sessie samenvoegen."""
    row = draft_row(entry_id)
    start, end = request.form.get("start", type=int), request.form.get("eind", type=int)
    if not row or not start or not end:
        return app.json.response(ok=False)
    entries = db().execute("SELECT * FROM trainingen WHERE gebruiker=? AND datum=?", (uid(), row["datum"])).fetchall()
    start, end, merge = parse_session(f"{start // 1000}-{end // 1000}", None, entries)
    if not start:
        abort(400, "Ongeldige sessie.")
    blocks = json.loads(row["blokken"] or "{}")
    for key, minutes in re.findall(r"(\w+):(\d{1,4})", request.form.get("blokken", "")):
        if key in dict(blokken(row)) and not blocks.get(key, {}).get("min"):
            blocks[key] = {"min": min(int(minutes), 1440), "info": blocks.get(key, {}).get("info")}
    sets = [s for r in [row] + merge if r["sets"] for s in json.loads(r["sets"])]
    db().execute("UPDATE trainingen SET concept=NULL, eind_tijd=?, duur_min=?, blokken=?, sets=?, gewijzigd=CURRENT_TIMESTAMP WHERE id=?",
                 (datetime.fromtimestamp(end, TZ).strftime("%H:%M"), max(1, round((end - start) / 60)),
                  json.dumps(blocks) if blocks else None, json.dumps(sets) if sets else None, entry_id))
    tijdlijn = [[k, int(a) // 1000, int(b) // 1000] for k, a, b in
                re.findall(r"(\w+):(\d{10,14}):(\d{10,14})", request.form.get("tijdlijn", ""))][:100]
    band = [[int(t) // 1000, int(v)] for t, v in re.findall(r"(\d{10,14}):(\d{2,3})", request.form.get("hr", ""))][:600]
    db().execute("UPDATE trainingen SET tijdlijn=?, hr=COALESCE(?, hr) WHERE id=?",
                 (json.dumps(tijdlijn) if tijdlijn else None, json.dumps(band) if band else None, entry_id))
    for r in merge:
        db().execute("DELETE FROM trainingen WHERE id=?", (r["id"],))
    db().commit()
    return app.json.response(ok=True)


def all_nights():
    return db().execute("SELECT * FROM gezondheid_dag WHERE gebruiker=?", (uid(),)).fetchall()


def recovery(rows, history, compare_rows=None):
    def mean(values):
        values = [v for v in values if v]
        return sum(values) / len(values) if values else None
    metrics = {"slaap": mean(r["slaap_min"] for r in rows),
               "rust_hr": mean(r["rust_hr"] for r in rows),
               "hrv": mean(r["hrv"] for r in rows)}
    compare_rows = compare_rows or []
    baseline = {"slaap": mean(r["slaap_min"] for r in compare_rows),
                "rust_hr": mean(r["rust_hr"] for r in compare_rows),
                "hrv": mean(r["hrv"] for r in compare_rows)}
    delta = {}
    for key, value in metrics.items():
        old = baseline[key]
        pct = round((value - old) / old * 100) if value is not None and old else None
        # Meer slaap en hogere HRV zijn gunstig; een lagere rusthartslag is gunstig.
        delta[key] = {"pct": pct, "goed": (pct >= 0 if key in ("slaap", "hrv") else pct <= 0)} if pct is not None else None
    sleep = metrics["slaap"]
    with_bed = [r for r in rows if r["slaap_min"] and r["bed_min"]]
    stages = [(label, mean(r[key] for r in rows)) for key, label in (("diep", "Diep"), ("rem", "REM"), ("licht", "Licht"))]
    total = sum(v or 0 for _, v in stages)
    scores = [s for s in (scores_mod.slaapscore(r, history) for r in rows) if s is not None]
    return {"hrv": metrics["hrv"], "rust_hr": metrics["rust_hr"], "delta": delta,
            "slaap": hours(sleep) if sleep else None,
            "efficientie": round(100 * sum(r["slaap_min"] for r in with_bed) / sum(r["bed_min"] for r in with_bed))
            if with_bed else None,
            "score": round(sum(scores) / len(scores)) if scores else None,
            "fasen": [{"key": label.lower(), "naam": label, "tijd": hours(value), "pct": round(100 * value / total),
                       "x": round(100 * sum(v or 0 for _, v in stages[:i]) / total, 2),
                       "breed": round(100 * value / total, 2)}
                      for i, (label, value) in enumerate(stages) if value]}


def training_load(rows):
    rows = [r for r in rows if not r["concept"] and r["type"] != "Rust"]
    keuzes = blokken(*rows)
    split = dict.fromkeys((k for k, _ in keuzes), 0)
    for r in rows:
        for key, block in (json.loads(r["blokken"]) if r["blokken"] else {}).items():
            if key in split:
                split[key] += block.get("min") or 0
    total, x, parts = sum(split.values()), 0, []
    for nr, (key, name) in enumerate(keuzes):
        if split[key]:
            width = 100 * split[key] / total
            parts.append({"nr": nr % 6, "naam": name, "tijd": hours(split[key]), "x": round(x, 2),
                          "breed": round(max(width - 1, .5), 2)})
            x += width
    return {"totaal": hours(sum(r["duur_min"] or 0 for r in rows)), "sessies": len(rows), "delen": parts}


def muscle_load(parts):
    """Schatting 0-3 per spiergroep uit de namen van de onderdelen."""
    regels = (("vinger|hang", "onderarm"), ("boulder|klim|techniek|project|volume", "onderarm rug schouder core"),
              ("kracht|pull", "rug arm schouder"), ("push|borst", "borst arm schouder"), ("core|buik", "core"),
              ("been|squat|loop|cardio", "been"))
    load = dict.fromkeys(("schouder", "borst", "arm", "onderarm", "rug", "core", "been"), 0)
    for part in parts:
        for woorden, spieren in regels:
            if re.search(woorden, part["naam"], re.I):
                for spier in spieren.split():
                    load[spier] += part["breed"]
    top = max(load.values()) or 1
    return {k: math.ceil(3 * v / top) for k, v in load.items()}


def week_load(today):
    start = today - timedelta(days=today.weekday() + 49)
    rows = db().execute("SELECT datum, duur_min FROM trainingen WHERE gebruiker=? AND datum>=? AND type!='Rust' "
                        "AND IFNULL(concept,0)=0", (uid(), start.isoformat())).fetchall()
    sums = [0] * 8
    for r in rows:
        nr = (parse_date(r["datum"]) - start).days // 7
        if 0 <= nr < 8:
            sums[nr] += r["duur_min"] or 0
    top = max(sums) or 1
    return [{"naam": f"wk {(start + timedelta(weeks=i)).isocalendar()[1]}", "breed": round(100 * m / top),
             "tijd": hours(m) if m else "–"} for i, m in enumerate(sums)]


def sleep_chart(night):
    return grafieken.hypnogram(json.loads(night.get("stages") or "[]"), json.loads(night.get("hr") or "[]"), TZ,
                              json.loads(night.get("hrv_reeks") or "[]"))


def session_chart(entry):
    if not entry or entry["concept"]:  # pas als de sessie klaar is
        return None
    begin = eind = None
    if entry["start_tijd"]:
        def tijdstip(klok):
            return int(datetime.combine(date.fromisoformat(entry["datum"]),
                                        datetime.strptime(klok, "%H:%M").time(), TZ).timestamp())
        begin = tijdstip(entry["start_tijd"])
        if entry["eind_tijd"]:
            eind = tijdstip(entry["eind_tijd"])
            if eind < begin:                # over middernacht
                eind += 24 * 3600
    minuten = {k: b["min"] for k, b in json.loads(entry["blokken"] or "{}").items() if b.get("min")}
    verloop = grafieken.sessie(json.loads(entry["tijdlijn"] or "[]"), json.loads(entry["hr"] or "[]"), minuten,
                            dict(blokken(entry)), voorkeur()["max_hr"], TZ, begin, eind,
                            json.loads(entry["volgorde"] or "[]"), json.loads(entry["hrv_reeks"] or "[]"))
    if verloop:
        verloop["id"] = entry["id"]
        getraind = (span(entry["start_tijd"], entry["eind_tijd"]) or entry["duur_min"]
                    or sum(r["min"] for r in verloop["rijen"]))
        verloop["getraind"] = hours(getraind) if getraind else None
        hart = [v for _, v in json.loads(entry["hr"] or "[]")]
        verloop["gem"] = round(sum(hart) / len(hart)) if hart else None
    return verloop


def restlessness(night):
    """Rusteloosheid uit de slaapfasen (eigen indeling, geen officiële score)."""
    stages = json.loads(night.get("stages") or "[]")
    totaal = sum(b - a for a, b, _ in stages)
    if not totaal:
        return None
    wakker = [b - a for a, b, soort in stages if soort == "AWAKE"]
    pct = round(100 * sum(wakker) / totaal)
    return {"keer": len(wakker), "min": round(sum(wakker) / 60), "pct": pct,
            "niveau": "Rustig" if pct < 8 else "Matig" if pct < 15 else "Onrustig"}


def finished_row(entry_id):
    row = db().execute("SELECT * FROM trainingen WHERE id=? AND gebruiker=? AND concept IS NULL", (entry_id, uid())).fetchone()
    if not row:
        abort(404)
    return row


@app.get("/sessie/<int:entry_id>")
def session_page(entry_id):
    row = finished_row(entry_id)
    verloop = session_chart(row)
    rijen = verloop["rijen"] if verloop else []
    duur = span(row["start_tijd"], row["eind_tijd"]) or row["duur_min"] or sum(r["min"] for r in rijen)
    hart = [v for _, v in json.loads(row["hr"] or "[]")]
    zones = []
    for nr, naam in enumerate(("Licht", "Gemiddeld", "Energiek", "Piek"), 1):
        deel = sum(max(1, grafieken.zone(v, 0)) == nr for v in hart) / len(hart) if hart else 0
        zones.append({"nr": nr, "naam": naam, "min": round(duur * deel), "pct": round(100 * deel)})
    per_fase = {r["key"]: r["min"] for r in rijen}
    namen = dict(blokken(row))
    keys = [*per_fase, *(k for k in namen if k not in per_fase)]
    kleur = {k: i % 7 for i, k in enumerate(namen)}
    datum = date.fromisoformat(row["datum"])
    return render_template(
        "sessie.html", entry=row, verloop=verloop, duur=duur, zones=zones,
        hrv=hrv_cijfers(row["hrv_reeks"]), nacht=night_of(datum), metingen=meetregels(row["extra"], SESSIE_VELDEN),
        gem=round(sum(hart) / len(hart)) if hart else None, hoogste=max(hart, default=None),
        som=sum(per_fase.values()) or 1, bewerk=request.args.get("bewerk") == "1",
        fasen=[(k, namen.get(k, k), kleur.get(k, 0), per_fase.get(k, 0)) for k in keys],
        totaal=max(duur or 600, sum(per_fase.values())),
        datum=f"{DAGEN[datum.weekday()].capitalize()} {datum.day} {MAANDEN[datum.month - 1]}",
        terug=url_for("today_page") if datum == datetime.now(TZ).date() else url_for("index", dag=row["datum"]))


@app.post("/sessie/<int:entry_id>/fasen")
def session_phases(entry_id):
    """Bewerken: minuten en volgorde van de fasen, samen niet langer dan de sessie."""
    row = finished_row(entry_id)
    bekend = dict(blokken(row))
    keys = [k for k in dict.fromkeys(request.form.getlist("key")) if k in bekend]
    minuten = {k: max(0, request.form.get("min_" + k, 0, type=int)) for k in keys}
    verloop = session_chart(row)
    oud = sum(r["min"] for r in verloop["rijen"]) if verloop else 0
    duur = span(row["start_tijd"], row["eind_tijd"]) or row["duur_min"] or 600
    if not keys or sum(minuten.values()) > max(duur, oud):
        abort(400, "De fasen zijn samen langer dan de sessie.")
    blocks = json.loads(row["blokken"] or "{}")
    for key in keys:
        info = blocks.get(key, {}).get("info")
        if minuten[key] or info:
            blocks[key] = {"min": minuten[key] or None, "info": info}
        else:
            blocks.pop(key, None)
    db().execute("UPDATE trainingen SET blokken=?, volgorde=?, gewijzigd=CURRENT_TIMESTAMP WHERE id=?",
                 (json.dumps(blocks) if blocks else None, json.dumps(keys), entry_id))
    db().commit()
    return redirect(url_for("session_page", entry_id=entry_id))


@app.get("/slaap/<dag>")
def sleep_page(dag):
    day = parse_date(dag)
    night = night_of(day) if day else {}
    if not night.get("slaap_min"):
        abort(404)
    stages = json.loads(night.get("stages") or "[]")
    totaal = sum(b - a for a, b, _ in stages) or 1
    fasen = []
    for soort, (_, naam) in grafieken.FASEN.items():
        sec = sum(b - a for a, b, s in stages if s == soort)
        if sec:
            fasen.append({"soort": soort, "naam": naam, "tijd": hours(sec / 60), "pct": round(100 * sec / totaal)})
    return render_template(
        "slaap.html", nacht=night, metingen=nacht_regels(night), slaap=sleep_chart(night), fasen=fasen, duur=hours(night["slaap_min"]),
        datum=f"{DAGEN[day.weekday()].capitalize()} {day.day} {MAANDEN[day.month - 1]}",
        terug=url_for("today_page") if day == datetime.now(TZ).date() else url_for("index", dag=dag))


@app.post("/gezondheid/verversen")
def health_refresh():
    session["ververs"] = google_health.sync(DB_PATH, uid())
    terug = request.form.get("terug")
    if terug == "gezondheid":
        return redirect(url_for("health_page"))
    return redirect(url_for("index", dag=terug) if parse_date(terug) else url_for("today_page"))


def sparkline(waarden):
    """Lijn, vlak en gestippelde gemiddelde voor een kaartgrafiek (viewBox 100×30).
    None bij minder dan twee metingen."""
    vol = [(i, v) for i, v in enumerate(waarden) if v]
    if len(vol) < 2:
        return None
    laag, hoog = min(v for _, v in vol), max(v for _, v in vol)
    span = hoog - laag

    def y(v):
        return 26 - 20 * ((v - laag) / span if span else .5)

    pts = [(100 * i / (len(waarden) - 1), y(v)) for i, v in vol]
    lijn = grafieken.kromme(pts)
    vlak = lijn + f" L{pts[-1][0]:.1f},30 L{pts[0][0]:.1f},30 Z"
    gem_y = y(sum(v for _, v in vol) / len(vol))
    return {"lijn": lijn, "vlak": vlak, "gem": f"M0,{gem_y:.1f} L100,{gem_y:.1f}"}


def trends(nights, entries, first, days):
    nacht = {r["dag"]: r for r in nights}
    alle = all_nights()
    dagen = [first + timedelta(days=i) for i in range(days)]
    reeks = lambda f: [(f"{d.day}-{d.month}", f(d.isoformat())) for d in dagen]
    uit = lambda key, deel=1: reeks(lambda d: nacht[d][key] / deel if d in nacht and nacht[d][key] else None)
    return [grafieken.staven("Slaap", uit("slaap_min", 60), "u"),
            grafieken.staven("Slaapscore (schatting)", reeks(lambda d: scores_mod.slaapscore(nacht[d], alle) if d in nacht else None), ""),
            grafieken.staven("HRV", uit("hrv"), "ms"), grafieken.staven("Rusthartslag", uit("rust_hr"), "bpm"),
            grafieken.staven("Trainingstijd", reeks(lambda d: sum(e["duur_min"] or 0 for e in entries if e["datum"] == d and e["type"] != "Rust")), "min"),
            grafieken.staven("Gevoel", reeks(lambda d: max((e["gevoel"] or 0 for e in entries if e["datum"] == d), default=0)), "/ 5")]


def parse_blocks(entry):
    namen = dict(blokken(entry))
    return [(namen.get(k, k), b.get("min"), b.get("info")) for k, b in json.loads(entry["blokken"] or "{}").items()]


@app.route("/data", methods=["GET", "POST"])
def data_page():
    text, regels, fout = request.form.get("tekst", "").strip()[:4000], [], None
    if request.method == "POST" and text:
        settings, today = ai.load(DB_PATH), datetime.now(TZ).date().isoformat()
        row = db().execute("SELECT * FROM trainingen WHERE gebruiker=? AND datum=? ORDER BY concept IS NULL, id DESC",
                           (uid(), today)).fetchone()
        keuzes = blokken(row)
        try:
            answer = ai.ask(settings, invoer.PROMPT + json.dumps(dict(keuzes), ensure_ascii=False),
                            [{"role": "user", "content": text}])
            new, regels = invoer.verwerk(answer, row, keuzes, text)
        except RuntimeError as e:
            new, fout = {}, str(e)
        except (ValueError, TypeError, KeyError, AttributeError):
            # antwoord met een onverwachte vorm: het hele bericht bij de notities zetten
            new, regels = invoer.verwerk("", row, keuzes, text)
        if new:
            entry_id = row["id"] if row else db().execute(
                "INSERT INTO trainingen (datum, type, gebruiker) VALUES (?, 'Boulderen', ?)", (today, uid())).lastrowid
            sleep = span(new.get("slaap_van", row and row["slaap_van"]), new.get("slaap_tot", row and row["slaap_tot"]))
            if sleep:
                new["slaap_uren"] = round(sleep / 60, 2)
            db().execute(f"UPDATE trainingen SET {','.join(k + '=?' for k in new)}, gewijzigd=CURRENT_TIMESTAMP WHERE id=?",
                         [*new.values(), entry_id])
            google_health.fill_sleep(db(), uid())
            db().commit()
            text = ""
        elif not fout:
            fout = "Niets gevonden om op te slaan."
    if request.method == "POST" and "application/json" in request.headers.get("Accept", ""):
        return app.json.response(ok=not fout and bool(regels), melding=fout or "Opgeslagen: " + ", ".join(regels))
    return render_template("data.html", tekst=text, regels=regels, fout=fout)


@app.post("/instellingen/training")
def set_training():
    old = {name: key for key, name in [*BLOKKEN, *voorkeur()["onderdelen"]]}
    items, keys = [], set()
    for name in request.form.get("onderdelen", "").splitlines():
        name = name.strip()[:30]
        key = old.get(name) or re.sub(r"\W+", "_", name.lower()).strip("_")
        if name and key and key not in keys:
            keys.add(key)
            items.append([key, name])
    db().execute("INSERT OR REPLACE INTO voorkeuren (gebruiker, onderdelen, max_hr) VALUES (?,?,?)",
                 (uid(), json.dumps(items[:20]) if items else None, number("max_hr", 120, 230)))
    db().commit()
    session["melding"] = "Trainingsinstellingen opgeslagen."
    return redirect(url_for("settings_page"))


@app.get("/gezondheid")
def health_page():
    days = request.args.get("dagen", 30, type=int)
    days = days if days in (7, 30, 90) else 30
    today = datetime.now(TZ).date()
    first, last = today - timedelta(days=days - 1), today
    van, tot = parse_date(request.args.get("van")), parse_date(request.args.get("tot"))
    if van and tot:  # eigen periode: volgorde maakt niet uit, niet in de toekomst, hooguit een jaar
        last = min(max(van, tot), today)
        first = max(min(van, tot, last), last - timedelta(days=365))
        days = (last - first).days + 1
    span_ = (uid(), first.isoformat(), last.isoformat())
    google_health.sync_in_background(DB_PATH, uid())
    nights = db().execute("SELECT * FROM gezondheid_dag WHERE gebruiker=? AND dag BETWEEN ? AND ?", span_).fetchall()
    entries = db().execute("SELECT * FROM trainingen WHERE gebruiker=? AND datum BETWEEN ? AND ?", span_).fetchall()
    climbs = [c for day in ticks_between(first, last).values() for c in day]
    counts = {}
    for b in boulder_rows(climbs, own_boulders(entries)):
        grade = (b["graad"] or "").strip().upper()
        if grade and b["status"] != "poging":
            counts[grade] = counts.get(grade, 0) + 1
    top = max(counts.values(), default=1)
    state = db().execute("SELECT tijd, fout FROM gezondheid_sync WHERE gebruiker=?", (uid(),)).fetchone()
    night = night_of(today)
    history = all_nights()
    night_baseline = [r for r in history if (today - timedelta(days=30)).isoformat() <= r["dag"] < today.isoformat()]
    previous_first = first - timedelta(days=days)
    previous = db().execute("SELECT * FROM gezondheid_dag WHERE gebruiker=? AND dag BETWEEN ? AND ?",
                            (uid(), previous_first.isoformat(), (first - timedelta(days=1)).isoformat())).fetchall()
    vandaag = db().execute("SELECT * FROM trainingen WHERE gebruiker=? AND datum=?", (uid(), today.isoformat())).fetchall()
    if night:
        night["slaap"] = hours(night["slaap_min"]) if night.get("slaap_min") else None
    dagen14 = [(today - timedelta(days=i)).isoformat() for i in range(13, -1, -1)]
    per_dag = {r["dag"]: r for r in history}
    lijnen = {k: sparkline([per_dag[d][k] if d in per_dag else None for d in dagen14]) for k in ("slaap_min", "rust_hr", "hrv")}
    lijnen["score"] = sparkline([scores_mod.slaapscore(per_dag[d], history) if d in per_dag else None for d in dagen14])
    getraind = dict(db().execute("SELECT datum, SUM(duur_min) FROM trainingen WHERE gebruiker=? AND datum BETWEEN ? AND ? "
                                 "AND type!='Rust' AND IFNULL(concept,0)=0 GROUP BY datum", (uid(), dagen14[0], dagen14[-1])).fetchall())
    lijnen["training"] = sparkline([getraind.get(d) or 0 for d in dagen14])
    return render_template(
        "gezondheid.html", gereed=readiness(today), lijnen=lijnen, week=hours(sum(getraind.get(d) or 0 for d in dagen14[7:])),
        gemiddeld_open=bool(request.args.get("dagen") or request.args.get("van")), dagen=days, trends=trends(nights, entries, first, days), nacht=night, slaap=sleep_chart(night),
        nacht_slaap=hours(night["slaap_min"]) if night.get("slaap_min") else None,
        vandaag=[{"e": e, "blokken": parse_blocks(e), "verloop": session_chart(e)} for e in vandaag],
        eigen=bool(van and tot), van=first.isoformat(), tot=last.isoformat(), vandaag_iso=today.isoformat(),
        bereik=" – ".join(f"{d.day} {MAANDEN[d.month - 1][:3]}" + ("" if d.year == today.year else f" {d.year}") for d in (first, last)),
        herstel=recovery(nights, history, previous), nacht_delta=recovery([night] if night else [], history, night_baseline)["delta"],
        belasting=training_load(entries), spier=muscle_load(training_load(entries)["delen"]), weken=week_load(today), getopt=sum(counts.values()),
        graden=[(g_, n, round(100 * n / top)) for g_, n in sorted(counts.items(), key=lambda c: -grade_rank(c[0]))],
        verbonden=bool(google_health.tokens(DB_PATH, uid()).get("refresh")), fout=state["fout"] if state else None,
        laatst=datetime.fromtimestamp(state["tijd"], TZ).strftime("%d-%m %H:%M") if state and nights else None)


def health_redirect_uri():
    return PUBLIC_URL + "/gezondheid/terug"


@app.get("/gezondheid/koppelen")
def health_link():
    return render_template(
        "gezondheid_koppelen.html", heeft_app=bool(google_health.app_settings(DB_PATH).get("client_id")),
        verbonden=bool(google_health.tokens(DB_PATH, uid()).get("refresh")),
        melding=session.pop("melding", None), url=PUBLIC_URL, redirect_uri=health_redirect_uri())


@app.post("/gezondheid/app")
def health_app():
    admin_only()
    client_id = request.form.get("client_id", "").strip()
    secret = request.form.get("client_secret", "").strip()
    if not all(v and v.isascii() and v.isprintable() and len(v) < 500 for v in (client_id, secret)):
        abort(400, "Vul beide velden in.")
    google_health.save_app(DB_PATH, client_id, secret)
    return redirect(url_for("health_link"))


@app.post("/gezondheid/verbind")
def health_connect():
    client_id = google_health.app_settings(DB_PATH).get("client_id")
    if not client_id:
        return redirect(url_for("health_link"))
    target, state, verifier = google_health.start(client_id, health_redirect_uri())
    session["google_oauth"] = [state, verifier, uid()]
    return render_template("doorsturen.html", target=target, dienst="Google Health",
                           terug=url_for("health_link"))


@app.get("/gezondheid/terug")
def health_callback():
    state, verifier, user = session.pop("google_oauth", [None, None, None])
    code = request.args.get("code")
    if not state or user != uid() or request.args.get("state", "") != state or not code:
        session["melding"] = "Verbinden is afgebroken. Probeer het opnieuw."
    else:
        try:
            google_health.finish(DB_PATH, uid(), code, verifier, health_redirect_uri())
            session["melding"] = google_health.sync(DB_PATH, uid())
        except (google_health.HealthError, KeyError) as e:
            session["melding"] = f"Verbinden mislukt. {e}"
    return redirect(url_for("health_link"))


@app.post("/gezondheid/sync")
def health_sync():
    session["melding"] = google_health.sync(DB_PATH, uid())
    return redirect(url_for("health_link"))


@app.post("/gezondheid/stop")
def health_stop():
    google_health.disconnect(DB_PATH, uid())
    return redirect(url_for("health_link"))


@app.get("/workouts")
def workout_page():
    return render_template("workouts.html", soorten=workouts.SOORTEN)


def saved_rows():
    """naam -> {basis, eigen}, nieuwste eerst."""
    return {r["naam"]: {"basis": r["basis"] or r["naam"], "eigen": json.loads(r["instellingen"] or "null")}
            for r in db().execute("SELECT naam, basis, instellingen FROM bewaard WHERE gebruiker=? "
                                  "ORDER BY tijd DESC, rowid DESC", (uid(),))}


@app.post("/workouts/aanpassen")
def workout_customize():
    """Naam en waarden van een bewaarde oefening wijzigen."""
    old = request.form.get("oud", "").strip()[:80]
    name = request.form.get("naam", "").strip()[:80]
    try:
        values = workouts.lees_instellingen(request.form)
    except (ValueError, TypeError, KeyError, AttributeError):
        return {"fout": "Controleer de ingevulde waarden."}, 400
    row = db().execute("SELECT basis FROM bewaard WHERE gebruiker=? AND naam=?", (uid(), old)).fetchone()
    if not name or not row:
        return {"fout": "Geef de bewaarde oefening een naam."}, 400
    if name != old and name in saved_rows():
        return {"fout": "Je hebt al een bewaarde oefening met die naam."}, 400
    db().execute("UPDATE bewaard SET naam=?, basis=?, instellingen=? WHERE gebruiker=? AND naam=?",
                 (name, row["basis"] or old, json.dumps(values), uid(), old))
    db().commit()
    return {"ok": True, "naam": name, "eigen": values}


@app.post("/workouts/bewaar")
def workout_bookmark():
    name = request.form.get("naam", "").strip()[:80]
    if not name:
        abort(400, "Geen oefening.")
    if request.form.get("aan") == "1":
        if len(saved_rows()) >= 500:
            abort(400, "Je hebt al 500 oefeningen bewaard.")
        db().execute("INSERT OR IGNORE INTO bewaard (gebruiker, naam) VALUES (?,?)", (uid(), name))
    else:
        db().execute("DELETE FROM bewaard WHERE gebruiker=? AND naam=?", (uid(), name))
    db().commit()
    return {"ok": True}


@app.get("/workouts/oefeningen")
def workout_exercises():
    chosen = request.args.get("spier", "")[:40]
    query = request.args.get("q", "").strip()[:60]
    page = min(500, max(1, request.args.get("pagina", 1, type=int)))
    found = bibliotheek.zoek(DB_PATH, chosen, query, page, saved_rows())
    return {**found, "spieren": bibliotheek.chips(DB_PATH)}


@app.post("/workouts/opslaan")
def workout_save():
    """Na elke set: de hele workout tot nu toe bij de dag bijwerken."""
    live_id = request.form.get("live_id", "")
    kind = request.form.get("soort")
    try:
        start, end = int(request.form["start"]), int(request.form["eind"])
        done = workouts.lees_sets(request.form["sets"])
        routine = request.form.get("routine", "").strip()[:80] or None
    except (KeyError, ValueError, TypeError, AttributeError, OverflowError):
        abort(400, "Ongeldige workout.")
    now = time.time()
    if (not re.fullmatch(r"[0-9a-f]{32}", live_id) or kind not in workouts.SOORTEN
            or not now - 2 * 86400 <= start <= now + 300 or not start <= end <= min(start + 12 * 3600, now + 300)):
        abort(400, "Ongeldige workout.")
    old = db().execute("SELECT * FROM trainingen WHERE gebruiker=? AND live_id=?", (uid(), live_id)).fetchone()
    # loopt de sessietimer, dan horen de sets bij de training van die sessie en komt er geen nieuwe bij
    draft = None if old else draft_row(request.form.get("concept", type=int) or 0)
    if draft:
        db().execute("UPDATE trainingen SET live_id=? WHERE id=?", (live_id, draft["id"]))
        old = draft
    if not old:
        old = day_row(datetime.fromtimestamp(start, TZ).date().isoformat())
    # sets van andere workouts op deze dag blijven staan ("w" = van welke workout)
    keep = [{**s, "w": s.get("w") or "dag"} for s in json.loads(old["sets"] or "[]")
            if s.get("w") != live_id and (s.get("w") or old["live_id"] != live_id)] if old else []
    if old and done:
        db().execute("UPDATE trainingen SET live_id=? WHERE id=?", (live_id, old["id"]))
    if not done:
        if old and keep:
            db().execute("UPDATE trainingen SET sets=? WHERE id=?", (json.dumps(keep), old["id"]))
            db().commit()
        elif old and old["live_id"] == live_id:
            if old["concept"]:
                db().execute("UPDATE trainingen SET sets=NULL, routine=NULL, live_id=NULL WHERE id=?", (old["id"],))
            elif any(old[f] for f in LOS_BLIJFT):
                db().execute("UPDATE trainingen SET sets=NULL WHERE id=?", (old["id"],))
            else:
                db().execute("DELETE FROM trainingen WHERE id=?", (old["id"],))
            db().commit()
        return {"id": None}
    began = datetime.fromtimestamp(start, TZ)
    minutes = max(1, round((end - start) / 60))
    values = (minutes, began.strftime("%H:%M"), (began + timedelta(minutes=minutes)).strftime("%H:%M"), json.dumps(keep + [{**s, "w": live_id} for s in done]))
    if old and (old["concept"] or keep or any(old[f] for f in LOS_BLIJFT)):  # de tijden van de sessie blijven staan
        db().execute("UPDATE trainingen SET sets=?, routine=?, gewijzigd=CURRENT_TIMESTAMP WHERE id=?",
                     (values[3], routine, old["id"]))
        entry, day = old["id"], old["datum"]
    elif old:
        db().execute("UPDATE trainingen SET duur_min=?, start_tijd=?, eind_tijd=?, sets=?, routine=?, gewijzigd=CURRENT_TIMESTAMP "
                     "WHERE id=?", values + (routine, old["id"]))
        entry, day = old["id"], old["datum"]
    else:
        day = began.date().isoformat()
        entry = db().execute("INSERT INTO trainingen (duur_min, start_tijd, eind_tijd, sets, routine, datum, type, gebruiker, live_id) "
                             "VALUES (?,?,?,?,?,?,?,?,?)", values + (routine,) + (day, kind, uid(), live_id)).lastrowid
    db().commit()
    return {"id": entry, "datum": day}


FASEN_WEKEN = 40  # weken die de fasepagina toont, vanaf twee weken terug


@app.route("/fases", methods=["GET", "POST"])
def fases_page():
    today = datetime.now(TZ).date()
    if request.method == "POST":
        action = request.form.get("actie", "")
        if request.form.get("wis") == "1":
            db().execute("DELETE FROM dagfases WHERE gebruiker=?", (uid(),))
        elif action in ("nieuw", "weg"):
            first, last = parse_date(request.form.get("van")), parse_date(request.form.get("tot"))
            phase = request.form.get("fase") if action == "nieuw" else None
            if not first or not last or last < first or (last - first).days > 7 * fases.MAX_WEKEN \
                    or (action == "nieuw" and phase not in fases.FASEN):
                return redirect(url_for("settings_page", tab="fases", fout=1))
            fases.dagen_zetten(db(), uid(), first, last, phase)  # precies de gekozen dagen
        db().commit()
        return redirect(url_for("settings_page", tab="fases", ok=1))
    return redirect(url_for("settings_page", tab="fases"))


@app.get("/maanden")
def more_months():
    """Extra maanden voor het eindeloos scrollen."""
    before, after = parse_month(request.args.get("voor")), parse_month(request.args.get("na"))
    if before:
        months = [m for m in months_between(shift(before, -12), 12)]
    elif after:
        months = months_between(shift(after, 1), 12)
    else:
        abort(400)
    return render_template("maanden.html", months=months, today=datetime.now(TZ).date())


def back(day_text):
    """Terug naar de agenda (zonder pop-up), bij de juiste maand."""
    d = parse_date(day_text) or datetime.now(TZ).date()
    return redirect(url_for("index", maand=d.strftime("%Y-%m")))


def merge_live(day):
    """De live workouts die in de sessie zijn opgegaan, staan nu in de sessie zelf: los weghalen."""
    ids = [int(x) for x in re.findall(r"\d+", request.form.get("samenvoegen", ""))[:20]]
    for entry_id in ids:
        row = db().execute("SELECT * FROM trainingen WHERE id=? AND gebruiker=? AND datum=? AND live_id IS NOT NULL",
                           (entry_id, uid(), day)).fetchone()
        if row and not row["concept"] and not any(row[f] for f in LOS_BLIJFT):
            db().execute("DELETE FROM trainingen WHERE id=?", (entry_id,))


def _minuten(tijd):
    uur, minuut = str(tijd).split(":")[:2]
    return int(uur) * 60 + int(minuut)


def absorb_concepts(day):
    """Een sessie die is afgerond (bijvoorbeeld via het formulier op de website) hoort geen 'niet afgeronde' timersessie
    meer naast zich te hebben: die lopende sessie wordt erin opgenomen (zijn workout-sets blijven bewaard) en verdwijnt.
    Dezelfde sessie = de tijden overlappen, of de afgeronde sessie is bewaard nadat de timer voor het laatst tikte."""
    rows = db().execute("SELECT * FROM trainingen WHERE gebruiker=? AND datum=?", (uid(), day)).fetchall()
    klaar = [r for r in rows if not r["concept"]]
    for open_ in [r for r in rows if r["concept"]]:
        for f in klaar:
            try:
                overlapt = (_minuten(open_["start_tijd"]) <= _minuten(f["eind_tijd"] or f["start_tijd"])
                            and _minuten(f["start_tijd"]) <= _minuten(open_["eind_tijd"] or open_["start_tijd"]))
            except (AttributeError, ValueError, TypeError):
                overlapt = False
            jonger = (f["gewijzigd"] or "") >= (open_["gewijzigd"] or "")
            if overlapt or jonger:
                db().execute("DELETE FROM trainingen WHERE id=?", (open_["id"],))
                if open_["sets"] and not f["sets"]:
                    db().execute("UPDATE trainingen SET sets=?, routine=?, live_id=? WHERE id=?",
                                 (open_["sets"], open_["routine"], open_["live_id"], f["id"]))
                break


@app.post("/opslaan")
@app.post("/opslaan/<int:entry_id>")
def save(entry_id=None):
    old = draft = None
    if entry_id is not None:
        old = db().execute("SELECT * FROM trainingen WHERE id=? AND gebruiker=?", (entry_id, uid())).fetchone() or abort(404)
    elif request.form.get("concept", type=int):
        draft = draft_row(request.form.get("concept", type=int))
    values = form_values(old or draft)
    if not old and not draft and (same := day_row(values[0])):  # geen tweede sessie op dezelfde dag
        old, entry_id = same, same["id"]
    if draft:  # de timer maakte deze training al aan: nu afmaken in plaats van een tweede te maken
        db().execute(f"UPDATE trainingen SET {','.join(f + '=?' for f in FIELDS)}, concept=NULL, "
                     "gewijzigd=CURRENT_TIMESTAMP WHERE id=? AND gebruiker=?", values + [draft["id"], uid()])
        merge_live(values[0])
    elif entry_id is None:
        db().execute(f"INSERT INTO trainingen ({','.join(FIELDS)}, gebruiker) VALUES ({','.join('?' * len(FIELDS))}, ?)",
                     values + [uid()])
        merge_live(values[0])
    else:  # een bestaande sessie opslaan rondt hem ook af: een lopende timersessie blijft dus niet "niet afgerond"
        db().execute(f"UPDATE trainingen SET {','.join(f + '=?' for f in FIELDS)}, concept=NULL, "
                     "gewijzigd=CURRENT_TIMESTAMP WHERE id=? AND gebruiker=?", values + [entry_id, uid()])
    absorb_concepts(values[0])
    google_health.fill_sleep(db(), uid())
    db().commit()
    return back(values[0])


@app.post("/verwijderen/<int:entry_id>")
def delete(entry_id):
    day = request.form.get("dag")
    if request.form.get("zeker") != "ja":
        abort(400, "Vink eerst 'zeker weten' aan om te verwijderen.")
    db().execute("DELETE FROM trainingen WHERE id=? AND gebruiker=?", (entry_id, uid()))
    db().commit()
    # vanaf de sessiekaart op Vandaag: daar blijven
    return redirect(url_for("today_page")) if request.form.get("terug") == "vandaag" else back(day)


def all_rows():
    columns = ",".join(["id"] + FIELDS + ["aangemaakt", "gewijzigd"])
    rows = db().execute(f"SELECT {columns} FROM trainingen WHERE gebruiker=? ORDER BY datum, id", (uid(),))
    return [dict(r) for r in rows]


@app.get("/export.json")
def export_json():
    ticks = [json.loads(r["data"]) for r in db().execute("SELECT data FROM boardsesh_ticks WHERE gebruiker=? ORDER BY datum", (uid(),))]
    resp = app.json.response(trainingen=all_rows(), boardsesh=ticks)
    resp.headers["Content-Disposition"] = "attachment; filename=klimdagboek.json"
    return resp


@app.get("/export.csv")
def export_csv():
    safe = lambda v: "'" + v if isinstance(v, str) and v[:1] in ("=", "+", "-", "@") else v
    out = io.StringIO()
    writer = csv.writer(out)
    cols = ["id"] + FIELDS
    writer.writerow(cols)
    for r in all_rows():
        writer.writerow([safe(r[c]) for c in cols])
    return Response(out.getvalue(), mimetype="text/csv",
                    headers={"Content-Disposition": "attachment; filename=klimdagboek.csv"})


def weeks_value(raw):
    try:
        return min(520, max(1, int(raw)))
    except (TypeError, ValueError):
        return 4


def diary_text(weeks):
    today = datetime.now(TZ).date()
    start = today - timedelta(days=weeks * 7 - 1)
    rows = db().execute("SELECT * FROM trainingen WHERE gebruiker=? AND datum BETWEEN ? AND ? ORDER BY datum, id",
                        (uid(), start.isoformat(), today.isoformat())).fetchall()
    text = ai.diary(rows, dict(blokken(*rows)), weeks)
    climbs = ticks_between(start, today)
    if climbs:
        text += "\n\nBeklimmingen uit Boardsesh:"
        for datum, items in climbs.items():
            text += f"\n- {datum}: " + "; ".join(
                f'{c["graad"]} {c["status"]} ({c["pogingen"]}x, {c["hoek"]} graden)' for c in items[:60])
    return text, len(rows)


@app.get("/ai")
def coach():
    return render_template("ai.html", providers=ai.available(ai.load(DB_PATH)),
                           can_choose_provider=bool(g.user["beheerder"]))


@app.get("/onderzoek")
def research():
    settings = ai.load(DB_PATH)
    sources = ai.selected_sources(settings)
    return render_template("onderzoek.html", bronnen=sources,
                           coach_prompt=ai.system_prompt(settings, "coach"))


@app.get("/ai/aantal")
def coach_count():
    return {"aantal": diary_text(weeks_value(request.args.get("weken")))[1]}


def apply_ai_actions(user, today, schema, plan):
    """Schema (weekfases) en workouts die de AI-coach op verzoek van de klimmer voorstelt, na controle opslaan."""
    done = []
    conn = sqlite3.connect(DB_PATH, timeout=10)
    try:
        with conn:
            if schema:
                try:
                    weeks = fases.schema_weken(schema, today, fases.namen(conn, user))
                    fases.zetten(conn, user, weeks)
                    n = len(weeks)
                    done.append({"tekst": f"{n} {'week' if n == 1 else 'weken'} in je agenda gekleurd", "href": "/fases"})
                except (ValueError, TypeError, KeyError, AttributeError):
                    app.logger.info("AI-schema genegeerd: ongeldig")
            items = plan.get("oefeningen") if isinstance(plan, dict) else None
            if isinstance(items, list):
                saved = conn.execute("SELECT COUNT(*) FROM bewaard WHERE gebruiker=?", (user,)).fetchone()[0]
                n = 0
                for item in items[:12]:
                    if not isinstance(item, dict) or saved + n >= 500:
                        continue
                    name = bibliotheek.vind(DB_PATH, item.get("naam", ""))
                    if not name:
                        continue
                    form = {}
                    for key in ("modus", "sets", "doel", "rust", "kg"):
                        value = item.get(key)
                        if isinstance(value, float) and value.is_integer() and key != "kg":
                            value = int(value)
                        form[key] = "" if value is None else str(value)
                    try:
                        values = json.dumps(workouts.lees_instellingen(form))
                    except (ValueError, TypeError, KeyError, AttributeError):
                        values = None
                    added = conn.execute("INSERT OR IGNORE INTO bewaard (gebruiker, naam, basis, instellingen) "
                                         "VALUES (?,?,?,?)", (user, name, name, values)).rowcount
                    if not added and values:  # al bewaard zonder eigen waarden: die van de coach erbij
                        added = conn.execute("UPDATE bewaard SET instellingen=? WHERE gebruiker=? AND naam=? "
                                             "AND instellingen IS NULL", (values, user, name)).rowcount
                    n += added
                if n:
                    done.append({"tekst": f"{n} {'workout' if n == 1 else 'workouts'} bewaard", "href": "/workouts"})
    finally:
        conn.close()
    return done


@app.post("/ai/vraag")
def coach_ask():
    question = request.form.get("vraag", "").strip()[:4000]
    if not question:
        return {"fout": "Typ eerst een vraag."}, 400
    settings = ai.load(DB_PATH)
    requested_provider = request.form.get("provider") if g.user["beheerder"] else None
    provider = ai.choose_provider(settings, requested_provider)
    if not ai.key_for(settings, provider):
        return {"fout": f"Er is nog geen {ai.PROVIDERS[provider]['label']}-sleutel ingesteld."}, 400
    try:
        history = json.loads(request.form.get("gesprek", "[]"))
        history = [{"role": m["role"], "content": str(m["content"])[:6000]} for m in history[-6:]
                   if m["role"] in ("user", "assistant")]
    except (ValueError, KeyError, TypeError):
        history = []
    while history and history[0]["role"] != "user":
        history.pop(0)
    text, _ = diary_text(weeks_value(request.form.get("weken")))
    kind = "onderzoek" if request.form.get("soort") == "onderzoek" else "coach"
    system = ai.system_prompt(settings, kind)
    user, today = uid(), datetime.now(TZ).date()
    if kind == "coach":
        system += "\n\n" + fases.prompt(db(), user, today, DAGEN, bibliotheek.namen(DB_PATH),
                                       list(saved_rows()))
    stand = "high" if request.form.get("stand") == "grondig" else "low"
    messages = history + [{"role": "user", "content": question}]
    result = queue.Queue()

    def work():
        try:
            answer = ai.ask(settings, system + "\n\n" + text, messages, stand, provider)
            clean, schema, plan = fases.uit_antwoord(answer)  # de blokken zijn nooit voor de klimmer bedoeld
            done = []
            if kind == "coach" and (schema or plan):
                try:
                    done = apply_ai_actions(user, today, schema, plan)
                except Exception:
                    app.logger.exception("AI-acties opslaan mislukte")
            result.put(("antwoord", clean or ("Klaar, zie hieronder wat ik heb ingesteld." if done else answer), done))
        except RuntimeError as e:
            result.put(("fout", str(e)))
        except Exception:
            app.logger.exception("AI-aanvraag via %s mislukte", provider)
            result.put(("fout", f"Er ging iets mis bij {ai.PROVIDERS[provider]['label']}. Probeer het opnieuw."))

    threading.Thread(target=work, daemon=True).start()

    def stream():
        """Houd de verbinding levend zolang een traag model nog bezig is."""
        started = time.monotonic()
        while True:
            try:
                kind, value, *extra = result.get(timeout=5)
            except queue.Empty:
                yield " " * 512
                continue
            took = time.monotonic() - started
            if kind == "antwoord":
                app.logger.info("AI %s antwoordde in %.1fs", provider, took)
            else:
                app.logger.warning("AI %s faalde na %.1fs: %s", provider, took, value)
            yield json.dumps({kind: value, **({"acties": extra[0]} if extra and extra[0] else {})})
            return

    return Response(stream(), mimetype="application/json")


@app.post("/ai/sleutel")
def coach_key():
    admin_only()
    provider = request.form.get("provider", "")
    if provider not in ai.PROVIDERS:
        abort(400, "Kies eerst een AI-provider.")
    key = request.form.get("key", "").strip()
    if key and not (key.isascii() and key.isprintable() and len(key) < 300):
        abort(400, "Die sleutel ziet er niet goed uit.")
    clear_key = request.form.get("wissen") == "1"
    model = request.form.get("model", "").strip()
    if model and not (model.isascii() and model.isprintable() and len(model) < 100):
        abort(400, "Die modelnaam ziet er niet goed uit.")
    settings = ai.load(DB_PATH)
    keys = settings.get("keys") if isinstance(settings.get("keys"), dict) else {}
    if clear_key:
        keys.pop(provider, None)
        settings.pop(f"{provider}_key", None)
    elif key:
        keys[provider] = key
    settings["keys"] = keys
    models = settings.get("models") if isinstance(settings.get("models"), dict) else {}
    if model:
        models[provider] = model
    else:
        models.pop(provider, None)
    settings["models"] = models
    # oude sleutel- en modelvelden van bestaande installaties gelijk houden
    if provider == "gemini":
        if clear_key:
            settings.pop("gemini_key", None)
            settings.pop("key", None)
        elif key:
            settings["gemini_key"] = settings["key"] = key
        if model:
            settings["model"] = model
        else:
            settings.pop("model", None)
    elif provider == "groq":
        if clear_key:
            settings.pop("groq_key", None)
        elif key:
            settings["groq_key"] = key
        if model:
            settings["groq_model"] = model
        else:
            settings.pop("groq_model", None)
    ai.save(DB_PATH, settings)
    return redirect(url_for("settings_page"))


def ticks_between(start, end):
    days = {}
    for r in db().execute("SELECT datum, data FROM boardsesh_ticks WHERE gebruiker=? AND datum BETWEEN ? AND ? ORDER BY datum",
                          (uid(), start.isoformat(), end.isoformat())):
        days.setdefault(r["datum"], []).append(boardsesh.describe(json.loads(r["data"])))
    return days


def redirect_uri():
    return PUBLIC_URL + "/koppelingen/boardsesh/terug"


@app.get("/privacy")
def privacy():
    return render_template("privacy.html")


@app.get("/koppelingen")
def links():
    settings = boardsesh.load(DB_PATH, uid())
    state = db().execute("SELECT tijd, fout FROM boardsesh_sync WHERE gebruiker=?", (uid(),)).fetchone()
    when = datetime.fromtimestamp(state["tijd"], TZ).strftime("%d-%m %H:%M") if state and state["tijd"] else None
    return render_template(
        "koppelingen.html", heeft_app=bool(settings.get("client_id")), verbonden=bool(settings.get("refresh")),
        aantal=db().execute("SELECT COUNT(*) FROM boardsesh_ticks WHERE gebruiker=?", (uid(),)).fetchone()[0], laatst=when,
        fout=session.pop("melding", None) or (state["fout"] if state else None),
        url=PUBLIC_URL, redirect_uri=redirect_uri())


@app.post("/koppelingen/boardsesh/app")
def boardsesh_app():
    admin_only()
    client_id = request.form.get("client_id", "").strip()
    secret = request.form.get("client_secret", "").strip()
    if not all(v and v.isascii() and v.isprintable() and len(v) < 500 for v in (client_id, secret)):
        abort(400, "Vul beide velden in.")
    boardsesh.save_app(DB_PATH, {"client_id": client_id, "client_secret": secret})
    return redirect(url_for("links"))


@app.post("/koppelingen/boardsesh/verbind")
def boardsesh_connect():
    settings = boardsesh.load(DB_PATH, uid())
    if not settings.get("client_id"):
        return redirect(url_for("links"))
    target, state, verifier = boardsesh.start(settings["client_id"], redirect_uri())
    session["oauth"] = [state, verifier]
    # gewone link i.p.v. redirect: de beveiligingsregel form-action staat geen andere site toe
    return render_template("doorsturen.html", target=target)


@app.get("/koppelingen/boardsesh/terug")
def boardsesh_callback():
    state, verifier = session.pop("oauth", [None, None])
    code = request.args.get("code")
    if not state or request.args.get("state", "") != state or not code:
        session["melding"] = "Verbinden is afgebroken. Probeer het opnieuw."
    else:
        try:
            boardsesh.finish(DB_PATH, uid(), code, verifier, redirect_uri())
            session["melding"] = boardsesh.sync(DB_PATH, uid())
        except (boardsesh.BoardseshError, KeyError) as e:
            session["melding"] = f"Verbinden mislukt. {e}"
    return redirect(url_for("links"))


@app.post("/koppelingen/boardsesh/sync")
def boardsesh_sync():
    session["melding"] = boardsesh.sync(DB_PATH, uid())
    return redirect(url_for("links"))


@app.post("/koppelingen/boardsesh/stop")
def boardsesh_stop():
    boardsesh.disconnect(DB_PATH, uid())
    return redirect(url_for("links"))


@app.get("/account")
def account_page():
    return redirect(url_for("settings_page", tab="account"))


@app.get("/instellingen")
def settings_page():
    training = voorkeur()
    settings = ai.load(DB_PATH)
    data_dir = os.path.dirname(os.path.abspath(DB_PATH))
    try:
        with open(os.path.join(data_dir, "versie")) as version_file:
            version = version_file.read().strip()
            current_version = version[:40] if re.fullmatch(r"[0-9a-f]{40}", version) else "Onbekend"
    except OSError:
        current_version = "Onbekend"
    try:
        with open(os.path.join(os.path.dirname(os.path.abspath(DB_PATH)), "versie-branch")) as branch_file:
            current_branch = branch_file.read().strip()
            if not re.fullmatch(r"[A-Za-z0-9._/-]{1,100}", current_branch):
                current_branch = "main"
    except OSError:
        current_branch = "main"
    try:
        with open(os.path.join(data_dir, "update-status")) as status_file:
            update_status = status_file.read().strip()[:500]
    except OSError:
        update_status = "Nog geen website-update aangevraagd."
    today = datetime.now(TZ).date()
    known = db().execute("SELECT dag, fase FROM dagfases WHERE gebruiker=?", (uid(),)).fetchall()
    periods = fases.perioden({r["dag"]: r["fase"] for r in known if r["fase"] in fases.FASEN})
    for p in periods:
        p["label"] = f"{p['start'].day} {MAANDEN[p['start'].month - 1][:3]} – {p['eind'].day} {MAANDEN[p['eind'].month - 1][:3]} {p['eind'].year}"
        p["nu"] = p["start"] <= today <= p["eind"]
    return render_template(
        "instellingen.html", training=training, oef=oefening_beheer() if g.user["beheerder"] else None, current_version=current_version, current_branch=current_branch, update_status=update_status,
        ai_providers=ai.status(settings), available_providers=ai.available(settings),
        research_studies=ai.research_studies(settings),
        selected_study_ids=[study["id"] for _, study in ai.selected_sources(settings)],
        ai_prompts={kind: (settings.get("prompts", {}).get(kind, default)
                           if isinstance(settings.get("prompts"), dict) else default)
                    for kind, default in ai.PROMPTS.items()},
        default_provider=ai.choose_provider(settings), fasen_eigen=fases.eigen(db(), uid()),
        boardsesh_on=bool(boardsesh.load(DB_PATH, uid()).get("refresh")),
        periodes=periods, fases_vandaag=today, fases_einde=today + timedelta(days=27),
        fases_ok=request.args.get("ok"), fases_fout=request.args.get("fout"),
        melding=session.pop("melding", None))


@app.post("/instellingen/fases")
def set_phase_names():
    try:
        fases.namen_opslaan(db(), uid(), fases.namen_lezen(request.form))
        db().commit()
        session["melding"] = "Namen van de fases bewaard."
    except ValueError:
        session["melding"] = "Elke fase heeft een eigen naam nodig, geen twee dezelfde."
    return redirect(url_for("settings_page"))


@app.post("/instellingen/thema")
def set_theme():
    mode = request.form.get("mode", "")
    if mode not in MODI:
        mode = theme()["mode"]
    resp = redirect(url_for("settings_page"))
    resp.set_cookie("thema", mode, max_age=400 * 86400, samesite="Lax",
                    secure=app.config["SESSION_COOKIE_SECURE"], httponly=True)
    return resp


def admin_only():
    if not g.user["beheerder"]:
        abort(403, "Alleen de beheerder kan dit aanpassen.")


# ---------- oefeningen beheren (alleen de beheerder) ----------
FOTO_NAAM = re.compile(r"[0-9a-f]{16}\.jpg")


def foto_map():
    return os.path.join(os.path.dirname(os.path.abspath(DB_PATH)), "oefening-fotos")


def oefening_beheer():
    """Alles wat het beheerformulier nodig heeft: de categorieën en elke oefening met haar huidige naam, tekst en plaatje."""
    items = [{"waarde": f"e:{e['id']}", "groep": "Toegevoegd", "naam": e["naam"], "tekst": "\n".join(e["uitleg"]),
              "foto": e["fotos"][0] if e["fotos"] else "", "aangepast": False,
              "categorie": "klimmen" if e["spier"] == "klimmen" else str(e["categorie"] or "")}
             for e in bibliotheek.extra(DB_PATH)]
    items += [{"waarde": "k:" + e["sleutel"], "groep": "Fingers", "naam": e["naam"], "tekst": "\n".join(e["uitleg"]),
               "foto": e["fotos"][0] if e["fotos"] else "", "aangepast": e["aangepast"],
               "categorie": e["spier"][1:] if e["spier"].startswith("c") and e["spier"] != "overig" else "klimmen" if e["spier"] == "klimmen" else ""}
              for e in bibliotheek.klim(DB_PATH)]
    return {"categorieen": db().execute("SELECT id, naam FROM oefening_categorieen ORDER BY naam").fetchall(), "items": items}


def bewaar_foto(upload):
    """Plaatje van de beheerder: nette JPEG van hooguit 900 px, zonder locatie of andere gegevens. None als het niet lukt."""
    try:
        image = Image.open(upload.stream, formats=["JPEG", "PNG", "WEBP", "MPO"])
        image = ImageOps.exif_transpose(image).convert("RGB")
        image.thumbnail((900, 900), Image.LANCZOS)
    except Exception:
        return None
    name = secrets.token_hex(8) + ".jpg"
    os.makedirs(foto_map(), mode=0o700, exist_ok=True)
    image.save(os.path.join(foto_map(), name), "JPEG", quality=88)
    return name


def verwijder_foto(name):
    """Het bestand weghalen als geen enkele oefening het nog gebruikt."""
    if not name or not FOTO_NAAM.fullmatch(name):
        return
    used = db().execute("SELECT 1 FROM oefeningen_extra WHERE foto=? UNION SELECT 1 FROM oefening_aanpassingen WHERE foto=? "
                        "UNION SELECT 1 FROM routines WHERE sets LIKE ? "
                        "UNION SELECT 1 FROM routines_bewaard WHERE sets LIKE ?", (name, name, f"%{name}%", f"%{name}%")).fetchone()
    if not used:
        try:
            os.remove(os.path.join(foto_map(), name))
        except OSError:
            pass


@app.get("/oefening-foto/<name>")
def exercise_photo(name):
    path = os.path.join(foto_map(), name)
    if not FOTO_NAAM.fullmatch(name) or not os.path.exists(path):
        abort(404)
    return send_file(path, mimetype="image/jpeg", max_age=30 * 86400)


def routine_rows():
    return db().execute("SELECT * FROM routines WHERE gebruiker=0 ORDER BY naam").fetchall()


def routine_list(rows=None):
    bekend = {e["naam"].lower(): e["fotos"] for e in bibliotheek.alle(DB_PATH)}
    basis = {n.lower(): r["basis"].lower() for n, r in saved_rows().items()}
    fotos_voor = lambda naam: bekend.get(naam.lower()) or bekend.get(basis.get(naam.lower(), "")) or []
    to_url = lambda name: url_for("exercise_photo", name=name)
    return {"routines": [routines.als_json(r, fotos_voor, to_url) for r in (routine_rows() if rows is None else rows)]}


@app.get("/routines/lijst")
def routine_overview():
    return routine_list()


@app.get("/routines/catalogus")
def routine_catalog():
    data = routine_list()
    gedownload = {r["bron_id"] for r in db().execute(
        "SELECT bron_id FROM routines_bewaard WHERE gebruiker=?", (uid(),)).fetchall()}
    for r in data["routines"]:
        r["gedownload"] = r["id"] in gedownload
    return data


@app.get("/routines/mijn")
def routine_mine():
    rows = db().execute("SELECT * FROM routines_bewaard WHERE gebruiker=? ORDER BY naam", (uid(),)).fetchall()
    return routine_list(rows)


@app.post("/routines/<int:routine_id>/download")
def routine_download(routine_id):
    source = db().execute("SELECT * FROM routines WHERE id=? AND gebruiker=0", (routine_id,)).fetchone()
    if not source:
        return {"fout": "Die routine bestaat niet meer."}, 404
    db().execute("INSERT OR IGNORE INTO routines_bewaard (gebruiker, bron_id, naam, modus, sets) "
                 "VALUES (?,?,?,?,?)", (uid(), source["id"], source["naam"], source["modus"], source["sets"]))
    db().commit()
    rows = db().execute("SELECT * FROM routines_bewaard WHERE gebruiker=? ORDER BY naam", (uid(),)).fetchall()
    return routine_list(rows)


def routine_mine_rows():
    return db().execute("SELECT * FROM routines_bewaard WHERE gebruiker=? ORDER BY naam", (uid(),)).fetchall()


@app.post("/routines/mijn/opslaan")
def routine_mine_save():
    """Een gebruiker past zijn eigen gedownloade routine aan; de gedeelde catalogus blijft zoals hij is."""
    name = " ".join(request.form.get("naam", "").split())[:60]
    try:
        items = routines.lees_sets(request.form.get("oefeningen", ""))
    except (ValueError, TypeError, KeyError, AttributeError):
        return {"fout": "Controleer de oefeningen: reps of tijd, sets, gewicht en rust."}, 400
    if not name:
        return {"fout": "Geef de routine een naam."}, 400
    old = db().execute("SELECT * FROM routines_bewaard WHERE id=? AND gebruiker=?",
                       (request.form.get("id", ""), uid())).fetchone()
    if not old:
        return {"fout": "Die routine bestaat niet meer."}, 404
    if db().execute("SELECT 1 FROM routines_bewaard WHERE gebruiker=? AND naam=? AND id!=?", (uid(), name, old["id"])).fetchone():
        return {"fout": "Je hebt al een routine met die naam."}, 400
    db().execute("UPDATE routines_bewaard SET naam=?, sets=? WHERE id=? AND gebruiker=?",
                 (name, json.dumps(items), old["id"], uid()))
    db().commit()
    for gone in routines.fotos(old["sets"]):
        verwijder_foto(gone)
    return routine_list(routine_mine_rows())


@app.post("/routines/mijn/<int:routine_id>/verwijder")
def routine_mine_delete(routine_id):
    """Een gebruiker haalt een routine uit zijn eigen lijst; in de catalogus kan hij hem opnieuw downloaden."""
    row = db().execute("SELECT * FROM routines_bewaard WHERE id=? AND gebruiker=?", (routine_id, uid())).fetchone()
    if row:
        db().execute("DELETE FROM routines_bewaard WHERE id=? AND gebruiker=?", (routine_id, uid()))
        db().commit()
        for gone in routines.fotos(row["sets"]):
            verwijder_foto(gone)
    return routine_list(routine_mine_rows())


@app.post("/routines/opslaan")
def routine_save():
    """Een beheerder maakt de gedeelde lijst routines: oefeningen met reps of tijd, sets, gewicht en rust."""
    if not g.user["beheerder"]:
        abort(403, "Alleen de beheerder kan routines aanpassen.")
    name = " ".join(request.form.get("naam", "").split())[:60]
    rid = request.form.get("id", "")
    try:
        items = routines.lees_sets(request.form.get("oefeningen", ""))
    except (ValueError, TypeError, KeyError, AttributeError):
        return {"fout": "Controleer de oefeningen: reps of tijd, sets, gewicht en rust."}, 400
    if not name:
        return {"fout": "Geef de routine een naam."}, 400
    old = None
    if rid:
        old = db().execute("SELECT * FROM routines WHERE id=? AND gebruiker=0", (rid,)).fetchone()
        if not old:
            return {"fout": "Die routine bestaat niet meer."}, 404
    elif db().execute("SELECT COUNT(*) FROM routines WHERE gebruiker=0").fetchone()[0] >= routines.MAX_ROUTINES:
        return {"fout": "Je hebt al 50 routines."}, 400
    if db().execute("SELECT 1 FROM routines WHERE gebruiker=0 AND naam=? AND id IS NOT ?", (name, old["id"] if old else None)).fetchone():
        return {"fout": "Je hebt al een routine met die naam."}, 400
    old_photos = routines.fotos(old["sets"]) if old else set()
    if old:
        db().execute("UPDATE routines SET naam=?, modus='reps', sets=? WHERE id=? AND gebruiker=0", (name, json.dumps(items), old["id"]))
    else:
        db().execute("INSERT INTO routines (gebruiker, naam, modus, sets) VALUES (0,?,?,?)", (name, "reps", json.dumps(items)))
    db().commit()
    if not old or not db().execute(
            "SELECT 1 FROM routines_bewaard WHERE bron_id=? LIMIT 1", (old["id"],)).fetchone():
        for gone in old_photos:  # gedownloade routines kunnen oude foto's nog gebruiken
            verwijder_foto(gone)
    return routine_list()


@app.post("/routines/<int:routine_id>/verwijder")
def routine_delete(routine_id):
    if not g.user["beheerder"]:
        abort(403, "Alleen de beheerder kan routines aanpassen.")
    row = db().execute("SELECT * FROM routines WHERE id=? AND gebruiker=0", (routine_id,)).fetchone()
    if row:
        db().execute("DELETE FROM routines WHERE id=?", (routine_id,))
        db().commit()
        if not db().execute(
                "SELECT 1 FROM routines_bewaard WHERE bron_id=? LIMIT 1", (routine_id,)).fetchone():
            for gone in routines.fotos(row["sets"]):
                verwijder_foto(gone)
    return routine_list()


def rename_saved(old, new):
    """Een oefening kreeg een andere naam: ieders bewaarde kaart gaat mee."""
    if old == new:
        return
    conn = db()
    conn.execute("UPDATE bewaard SET basis=? WHERE basis=? AND naam!=?", (new, old, old))
    for rowid, user in conn.execute("SELECT rowid, gebruiker FROM bewaard WHERE naam=?", (old,)).fetchall():
        if conn.execute("SELECT 1 FROM bewaard WHERE gebruiker=? AND naam=?", (user, new)).fetchone():
            conn.execute("DELETE FROM bewaard WHERE rowid=?", (rowid,))
        else:
            conn.execute("UPDATE bewaard SET naam=?, basis=? WHERE rowid=?", (new, new, rowid))


@app.post("/instellingen/categorie/toevoegen")
def add_exercise_category():
    admin_only()
    name = " ".join(request.form.get("naam", "").split())[:30]
    if not name or name.lower() in ("alles", "fingers", "vingers", "overig"):
        session["melding"] = "Kies een andere naam voor de categorie."
    elif db().execute("SELECT 1 FROM oefening_categorieen WHERE naam=?", (name,)).fetchone():
        session["melding"] = "Die categorie bestaat al."
    else:
        db().execute("INSERT INTO oefening_categorieen (naam) VALUES (?)", (name,))
        db().commit()
        session["melding"] = f"Categorie {name} toegevoegd."
    return redirect(url_for("settings_page", tab="website"))


@app.post("/instellingen/categorie/<int:cat_id>/verwijderen")
def delete_exercise_category(cat_id):
    admin_only()
    db().execute("UPDATE oefeningen_extra SET categorie=NULL WHERE categorie=?", (cat_id,))
    db().execute("UPDATE oefening_aanpassingen SET categorie=NULL WHERE categorie=?", (f"c{cat_id}",))
    db().execute("DELETE FROM oefening_aanpassingen WHERE nieuwe_naam IS NULL AND tekst IS NULL AND foto IS NULL AND categorie IS NULL")
    db().execute("DELETE FROM oefening_categorieen WHERE id=?", (cat_id,))
    db().commit()
    session["melding"] = "Categorie verwijderd. De oefeningen erin staan nu bij Alles."
    return redirect(url_for("settings_page", tab="website"))


@app.post("/instellingen/oefening/opslaan")
def save_exercise():
    """Een nieuwe oefening maken, of naam, tekst en plaatje van een bestaande aanpassen (ook de ingebouwde)."""
    admin_only()
    back = redirect(url_for("settings_page", tab="website"))
    conn = db()
    target, action = request.form.get("oefening", "nieuw"), request.form.get("actie", "opslaan")
    kind, _, key = target.partition(":")
    extra_row = built_in = None
    if target == "nieuw":
        kind = "nieuw"
    elif kind == "e" and key.isdigit():
        extra_row = conn.execute("SELECT * FROM oefeningen_extra WHERE id=?", (int(key),)).fetchone() or abort(400, "Onbekende oefening.")
    elif kind == "k" and key in {e["naam"] for e in klimmen.OEFENINGEN}:
        built_in = conn.execute("SELECT * FROM oefening_aanpassingen WHERE naam=?", (key,)).fetchone()
    else:
        abort(400, "Kies een oefening.")
    shown = (extra_row["naam"] if extra_row else (built_in["nieuwe_naam"] if built_in and built_in["nieuwe_naam"] else key))
    old_photo = extra_row["foto"] if extra_row else (built_in["foto"] if built_in else None)

    if action == "verwijder" and extra_row:
        conn.execute("DELETE FROM oefeningen_extra WHERE id=?", (extra_row["id"],))
        conn.commit()
        verwijder_foto(old_photo)
        session["melding"] = "Oefening verwijderd. Waar iemand hem bewaarde, blijft hij als eigen oefening staan."
        return back
    if action == "terugzetten" and built_in is not None:
        rename_saved(shown, key)
        conn.execute("DELETE FROM oefening_aanpassingen WHERE naam=?", (key,))
        conn.commit()
        verwijder_foto(old_photo)
        session["melding"] = "Standaardoefening teruggezet."
        return back

    name = " ".join(request.form.get("naam", shown).split())[:80]
    lines = [" ".join(x.split())[:600] for x in request.form.get("tekst", "").splitlines() if x.strip()][:12]
    taken = {n.lower() for n in bibliotheek.namen(DB_PATH)} - {shown.lower()} if kind != "nieuw" else {n.lower() for n in bibliotheek.namen(DB_PATH)}
    if not name or name.lower() in taken:
        session["melding"] = "Geef de oefening een naam die nog niet bestaat."
        return back
    photo = old_photo
    upload = request.files.get("foto")
    if action == "foto-wissen":
        photo = None
    elif upload and upload.filename:
        photo = bewaar_foto(upload)
        if not photo:
            session["melding"] = "Dat plaatje kon ik niet lezen. Kies een JPG, PNG of WEBP."
            return back

    raw_cat = request.form.get("categorie", "")
    cat_id = int(raw_cat) if raw_cat.isdigit() and conn.execute("SELECT 1 FROM oefening_categorieen WHERE id=?", (int(raw_cat),)).fetchone() else None
    if kind == "k":
        # onderdeel van een ingebouwde oefening: None = standaard (Fingers)
        built_cat = None if raw_cat == "klimmen" else f"c{cat_id}" if cat_id else "overig"
        default = "\n".join(next(e["uitleg"] for e in klimmen.OEFENINGEN if e["naam"] == key))
        text = None if "\n".join(lines) == default else "\n".join(lines)
        new_name = name if name != key else None
        if new_name is None and text is None and photo is None and built_cat is None:
            conn.execute("DELETE FROM oefening_aanpassingen WHERE naam=?", (key,))
        else:
            conn.execute("INSERT OR REPLACE INTO oefening_aanpassingen (naam, nieuwe_naam, tekst, foto, categorie) VALUES (?,?,?,?,?)",
                         (key, new_name, text, photo, built_cat))
        rename_saved(shown, name)
    else:
        cat = 0 if raw_cat == "klimmen" else cat_id  # 0 = Fingers, None = geen onderdeel
        if extra_row:
            conn.execute("UPDATE oefeningen_extra SET naam=?, uitleg=?, foto=?, categorie=? WHERE id=?",
                         (name, "\n".join(lines), photo, cat, extra_row["id"]))
            rename_saved(shown, name)
        else:
            conn.execute("INSERT INTO oefeningen_extra (naam, categorie, uitleg, foto) VALUES (?,?,?,?)",
                         (name, cat, "\n".join(lines), photo))
    conn.commit()
    if photo != old_photo:
        verwijder_foto(old_photo)
    session["melding"] = f"{name} bewaard."
    return back


@app.post("/instellingen/ai")
def save_ai_settings():
    admin_only()
    settings = ai.load(DB_PATH)
    provider = request.form.get("provider", "")
    if provider and (provider not in ai.PROVIDERS or not ai.key_for(settings, provider)):
        abort(400, "Kies een AI-provider met een ingestelde sleutel.")
    prompts = {}
    for kind in ai.PROMPTS:
        prompt = request.form.get(f"prompt_{kind}", "").strip()
        if not prompt or len(prompt) > 12000:
            abort(400, "Elke AI-instructie moet 1 tot 12.000 tekens bevatten.")
        prompts[kind] = prompt
    allowed_sources = {study["id"] for study in ai.research_studies(settings)}
    selected = request.form.getlist("research_study")
    if any(study_id not in allowed_sources for study_id in selected):
        abort(400, "Een gekozen onderzoek is ongeldig.")
    settings["provider"] = provider
    settings["prompts"] = prompts
    settings["research_study_ids"] = list(dict.fromkeys(selected))
    ai.save(DB_PATH, settings)
    session["melding"] = "AI-instellingen opgeslagen."
    return redirect(url_for("settings_page"))


@app.post("/instellingen/onderzoek/toevoegen")
def add_research_study():
    admin_only()
    title = request.form.get("titel", "").strip()
    url = request.form.get("url", "").strip()
    summary = request.form.get("samenvatting", "").strip()
    try:
        parsed = urlsplit(url)
        hostname = parsed.hostname
    except ValueError:
        abort(400, "Vul een geldige http- of https-link naar het onderzoek in.")
    if not title or len(title) > 200:
        abort(400, "Vul een titel in van maximaal 200 tekens.")
    if (len(url) > 2000 or parsed.scheme not in ("http", "https") or not hostname
            or parsed.username or parsed.password):
        abort(400, "Vul een geldige http- of https-link naar het onderzoek in.")
    if len(summary) > 4000:
        abort(400, "De samenvatting mag maximaal 4.000 tekens bevatten.")
    settings = ai.load(DB_PATH)
    studies = ai.research_studies(settings)
    if len(studies) >= 100:
        abort(400, "Je kunt maximaal 100 onderzoeken toevoegen.")
    study = {"id": secrets.token_hex(12), "titel": title, "url": url, "samenvatting": summary}
    studies.append(study)
    settings["research_studies"] = studies
    selected = settings.get("research_study_ids")
    selected = selected if isinstance(selected, list) else []
    if request.form.get("gebruiken") == "1":
        settings["research_study_ids"] = [*selected, study["id"]]
    ai.save(DB_PATH, settings)
    session["melding"] = "Onderzoek toegevoegd."
    return redirect(url_for("settings_page"))


@app.post("/instellingen/onderzoek/<study_id>/verwijderen")
def delete_research_study(study_id):
    admin_only()
    settings = ai.load(DB_PATH)
    studies = ai.research_studies(settings)
    if not any(study["id"] == study_id for study in studies):
        abort(404)
    settings["research_studies"] = [study for study in studies if study["id"] != study_id]
    selected = settings.get("research_study_ids")
    if isinstance(selected, list):
        settings["research_study_ids"] = [item for item in selected if item != study_id]
    ai.save(DB_PATH, settings)
    session["melding"] = "Onderzoek verwijderd."
    return redirect(url_for("settings_page"))


@app.post("/instellingen/update")
def update_website():
    admin_only()
    branch = request.form.get("branch", "").strip()
    if not re.fullmatch(r"[A-Za-z0-9._/-]{1,100}", branch):
        abort(400, "Vul een geldige GitHub-branchnaam in.")
    request_path = os.path.join(os.path.dirname(os.path.abspath(DB_PATH)), "update-request")
    try:
        flags = os.O_WRONLY | os.O_CREAT | os.O_TRUNC | getattr(os, "O_NOFOLLOW", 0)
        fd = os.open(request_path, flags, 0o600)
        with os.fdopen(fd, "w") as request_file:
            request_file.write(branch + "\n")
            request_file.flush()
            os.fsync(request_file.fileno())
        session["melding"] = f"Update van branch {branch} aangevraagd. De status verschijnt hieronder."
    except OSError as error:
        app.logger.exception("Website-update aanvragen mislukt")
        session["melding"] = f"Update aanvragen is mislukt: {error.strerror or 'controleer de rechten op de datamap.'}"
    return redirect(url_for("settings_page"))


def avatar_path():
    return os.path.join(os.path.dirname(os.path.abspath(DB_PATH)), "avatars", f"{uid()}.jpg")


def avatar_url():
    try:
        return url_for("avatar", v=int(os.path.getmtime(avatar_path())))
    except OSError:
        return None


app.jinja_env.globals["avatar_url"] = avatar_url


@app.get("/profielfoto")
def avatar():
    if not os.path.exists(avatar_path()):
        abort(404)
    return send_file(avatar_path(), mimetype="image/jpeg")


@app.post("/instellingen/foto")
def set_avatar():
    if request.form.get("wissen"):
        if os.path.exists(avatar_path()):
            os.remove(avatar_path())
        return redirect(url_for("settings_page", tab="account"))
    upload = request.files.get("foto")
    try:
        image = Image.open(upload.stream, formats=["JPEG", "PNG", "WEBP", "MPO"])
        # opnieuw opslaan haalt ook locatie en andere gegevens uit de foto
        image = ImageOps.fit(ImageOps.exif_transpose(image).convert("RGB"), (512, 512), Image.LANCZOS)
    except Exception:
        session["melding"] = "Die foto kon ik niet lezen. Kies een JPG of PNG."
        return redirect(url_for("settings_page", tab="account"))
    os.makedirs(os.path.dirname(avatar_path()), mode=0o700, exist_ok=True)
    image.save(avatar_path(), "JPEG", quality=92)
    return redirect(url_for("settings_page", tab="account"))


@app.post("/instellingen/wachtwoord")
def set_password():
    new = request.form.get("nieuw", "")
    if not check_password_hash(g.user["wachtwoord"], request.form.get("huidig", "")):
        session["melding"] = "Je huidige wachtwoord klopt niet."
    elif len(new) < 10 or new != request.form.get("nogmaals"):
        session["melding"] = "Het nieuwe wachtwoord moet minstens 10 tekens zijn en twee keer gelijk."
    else:
        hashed = generate_password_hash(new)
        db().execute("UPDATE gebruikers SET wachtwoord=? WHERE id=?", (hashed, uid()))
        db().commit()
        session["v"] = fingerprint(hashed)
        session["melding"] = "Wachtwoord aangepast."
    return redirect(url_for("settings_page", tab="account"))
