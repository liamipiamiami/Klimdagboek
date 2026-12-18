"""JSON-API voor de iPhone-app. De app praat alleen hiermee, niet met de HTML-pagina's.

Authenticatie: POST /api/v1/login geeft een token. Daarna Authorization: Bearer <token>.
Het token wordt als sha256-hash in api_tokens bewaard.
"""
import csv
import hashlib
import io
import os
import json
import re
import secrets
import time
from datetime import datetime, timedelta

from flask import Blueprint, Response, g, jsonify, request

bp = Blueprint("api", __name__, url_prefix="/api/v1")


def klim():
    import app as mod
    return mod


class ApiFout(Exception):
    def __init__(self, bericht, status=400):
        self.bericht, self.status = bericht, status


@bp.errorhandler(ApiFout)
def _fout(exc):
    return jsonify(fout=exc.bericht), exc.status


def _hash(raw):
    return hashlib.sha256(raw.encode()).hexdigest()


def _token_user():
    header = request.headers.get("Authorization", "")
    if not header.startswith("Bearer "):
        return None
    raw = header[7:].strip()
    if not raw or len(raw) > 200:
        return None
    k = klim()
    row = k.db().execute(
        "SELECT g.* FROM api_tokens t JOIN gebruikers g ON g.id = t.gebruiker WHERE t.token=?",
        (_hash(raw),)).fetchone()
    if row:
        k.db().execute("UPDATE api_tokens SET laatst=CURRENT_TIMESTAMP WHERE token=?", (_hash(raw),))
    return row


@bp.before_request
def api_guard():
    if request.endpoint in ("api.status", "api.login"):
        return
    user = _token_user()
    if not user:
        return jsonify(fout="Niet ingelogd."), 401
    g.user = user


def _json():
    data = request.get_json(silent=True)
    if not isinstance(data, dict):
        raise ApiFout("Stuur JSON.")
    return data


def _rij(row):
    if row is None:
        return None
    out = dict(row)
    for key in ("blokken", "boulders", "sets", "instellingen"):
        raw = out.get(key)
        if isinstance(raw, str) and raw[:1] in "[{":
            try:
                out[key] = json.loads(raw)
            except ValueError:
                pass
    return out


def _abs(path):
    if not path or str(path).startswith("http"):
        return path
    return request.host_url.rstrip("/") + path


def _foto(item):
    if isinstance(item, dict) and item.get("fotos"):
        item = {**item, "fotos": [_abs(p) for p in item["fotos"]]}
    return item


def _tekst(data, name, limit=4000):
    value = data.get(name)
    if value is None:
        return None
    value = str(value).strip()[:limit]
    return value or None


def _klok(data, name):
    raw = _tekst(data, name, 8)
    if not raw:
        return None
    try:
        return datetime.strptime(raw[:5], "%H:%M").strftime("%H:%M")
    except ValueError:
        raise ApiFout(f"Ongeldige tijd bij {name}.")


def _getal(value, low, high, kind=int, name="waarde"):
    if value in (None, ""):
        return None
    try:
        value = kind(str(value).strip().replace(",", "."))
    except (TypeError, ValueError):
        raise ApiFout(f"Ongeldige waarde bij {name}.")
    if not low <= value <= high:
        raise ApiFout(f"{name} moet tussen {low} en {high} liggen.")
    return value


def _ster(value, name):
    value = _getal(value, 0.5, 5, float, name)
    if value is not None and value * 2 % 1:
        raise ApiFout(f"{name} gaat in halve sterren.")
    return value


def _training_waarden(data, old=None):
    """Zelfde velden als het websiteformulier, maar uit JSON."""
    k = klim()
    dag = k.parse_date(str(data.get("datum") or ""))
    kind = data.get("type")
    if not dag or kind not in k.TYPES:
        raise ApiFout("Datum of type is ongeldig.")
    blocks = {}
    raw_blocks = data.get("blokken") or {}
    if not isinstance(raw_blocks, dict):
        raise ApiFout("Urenverdeling klopt niet.")
    for key, _naam in k.BLOKKEN:
        block = raw_blocks.get(key) or {}
        if isinstance(block, (int, float, str)):
            block = {"min": block}
        if not isinstance(block, dict):
            continue
        minutes = _getal(block.get("min"), 0, 1440, int, key)
        info = str(block.get("info") or "").strip()[:4000] or None
        if minutes is not None or info:
            blocks[key] = {"min": minutes, "info": info}
    start, end = _klok(data, "start_tijd"), _klok(data, "eind_tijd")
    sleep_from, sleep_to = _klok(data, "slaap_van"), _klok(data, "slaap_tot")
    duration = k.span(start, end)
    if duration is None:
        duration = old["duur_min"] if old and not old["start_tijd"] else None
        duration = duration or sum(b["min"] or 0 for b in blocks.values()) or None
    sleep = k.span(sleep_from, sleep_to)
    if sleep is not None:
        sleep = round(sleep / 60, 2)
    elif old and not old["slaap_van"]:
        sleep = old["slaap_uren"]
    sets = _sets(data.get("sets"))
    exercises = data.get("oefeningen")
    if isinstance(exercises, list):
        exercises = "\n".join(str(x).strip() for x in exercises if str(x).strip())
    exercises = (str(exercises).strip()[:4000] if exercises else None) or None
    routine = _tekst(data, "routine", 160) if sets else None
    return [dag.isoformat(), kind, duration, (old["intensiteit"] if old else None), (old["niveau"] if old else None),
            exercises, _ster(data.get("gevoel"), "gevoel"), sleep, _tekst(data, "pijn"), _tekst(data, "notities"),
            start, end, sleep_from, sleep_to, json.dumps(blocks) if blocks else None,
            _tekst(data, "cafeine"), _tekst(data, "eten_voor"), _tekst(data, "eten_na"),
            _ster(data.get("plezier"), "plezier"), _boulders(data.get("boulders")),
            _getal(data.get("gewicht"), 20, 250, float, "gewicht"), _tekst(data, "supplementen"),
            json.dumps(sets) if sets else None, routine]


def _boulders(raw):
    k = klim()
    if not raw:
        return None
    if not isinstance(raw, list):
        raise ApiFout("Boulders kloppen niet.")
    items = []
    for row in raw[:200]:
        if not isinstance(row, dict):
            continue
        graad, naam = str(row.get("graad") or "").strip()[:20], str(row.get("naam") or "").strip()[:200]
        if not graad and not naam:
            continue
        status = row.get("status") if row.get("status") in k.STATUSSEN else "getopt"
        items.append({"graad": graad, "naam": naam, "status": status})
    return json.dumps(items) if items else None


def _sets(raw):
    if not raw:
        return None
    if not isinstance(raw, list):
        raise ApiFout("Workouts kloppen niet.")
    out = []
    for row in raw[:60]:
        if not isinstance(row, dict):
            continue
        name = str(row.get("naam") or "").strip()[:80]
        if not name:
            continue
        item = {"naam": name, "sets": _getal(row.get("sets"), 1, 100, int, "sets"),
                "kg": _getal(row.get("kg"), -200, 500, float, "kg")}
        if row.get("sec") not in (None, ""):
            item["sec"] = _getal(row.get("sec"), 1, 7200, int, "sec")
        elif row.get("reps") not in (None, ""):
            item["reps"] = _getal(row.get("reps"), 1, 1000, int, "reps")
        out.append(item)
    return out or None


def _bewaar(values, entry_id=None, concept=None, samen=None):
    k = klim()
    conn = k.db()
    if concept:
        draft = k.draft_row(concept)
        if not draft:
            raise ApiFout("Die lopende sessie bestaat niet meer.", 404)
        conn.execute(
            f"UPDATE trainingen SET {','.join(f + '=?' for f in k.FIELDS)}, concept=NULL, "
            "gewijzigd=CURRENT_TIMESTAMP WHERE id=? AND gebruiker=?",
            values + [draft["id"], k.uid()])
        entry_id = draft["id"]
    elif entry_id is None:
        entry_id = conn.execute(
            f"INSERT INTO trainingen ({','.join(k.FIELDS)}, gebruiker) VALUES ({','.join('?' * len(k.FIELDS))}, ?)",
            values + [k.uid()]).lastrowid
    else:
        old = conn.execute("SELECT id FROM trainingen WHERE id=? AND gebruiker=?", (entry_id, k.uid())).fetchone()
        if not old:
            raise ApiFout("Die sessie bestaat niet.", 404)
        conn.execute(
            f"UPDATE trainingen SET {','.join(f + '=?' for f in k.FIELDS)}, gewijzigd=CURRENT_TIMESTAMP "
            "WHERE id=? AND gebruiker=?", values + [entry_id, k.uid()])
    day = values[0]
    for other in (samen or [])[:20]:
        try:
            other = int(other)
        except (TypeError, ValueError):
            continue
        row = conn.execute(
            "SELECT * FROM trainingen WHERE id=? AND gebruiker=? AND datum=? AND live_id IS NOT NULL",
            (other, k.uid(), day)).fetchone()
        if row and not row["concept"] and not any(row[f] for f in k.LOS_BLIJFT):
            conn.execute("DELETE FROM trainingen WHERE id=?", (other,))
    k.absorb_concepts(day)
    conn.commit()
    saved = conn.execute("SELECT * FROM trainingen WHERE id=?", (entry_id,)).fetchone()
    return _rij(saved)


def bp_regels():
    from flask import current_app
    return [r for r in current_app.url_map.iter_rules() if r.endpoint.startswith("api.")]


@bp.get("/status")
def status():
    # `functies` wordt vanzelf bijgewerkt als er een endpoint bijkomt: de app kan erop controleren
    functies = sorted({r.rule.split("/api/v1/", 1)[1].split("/")[0].split("<")[0]
                       for r in bp_regels() if "/api/v1/" in r.rule} - {""})
    return jsonify(app="klimdagboek", api=1, functies=functies)


@bp.post("/login")
def login():
    k = klim()
    data = _json()
    ip = request.headers.get("CF-Connecting-IP", request.remote_addr)
    now = time.time()
    recent = [t for t in k.failed.get(ip, []) if now - t < 900]
    if len(recent) >= 8:
        raise ApiFout("Te veel pogingen. Probeer het over 15 minuten opnieuw.", 429)
    naam = str(data.get("naam") or "").strip()
    user = k.db().execute("SELECT * FROM gebruikers WHERE naam=?", (naam,)).fetchone()
    from werkzeug.security import check_password_hash
    good = check_password_hash(user["wachtwoord"] if user else k.DUMMY_HASH, str(data.get("wachtwoord") or ""))
    if not user or not good:
        k.failed[ip] = recent + [now]
        raise ApiFout("Onjuiste naam of wachtwoord.", 401)
    k.failed.pop(ip, None)
    raw = secrets.token_urlsafe(32)
    conn = k.db()
    conn.execute("INSERT INTO api_tokens (token, gebruiker) VALUES (?,?)", (_hash(raw), user["id"]))
    extra = conn.execute(
        "SELECT token FROM api_tokens WHERE gebruiker=? ORDER BY aangemaakt DESC", (user["id"],)).fetchall()
    for old in extra[8:]:
        conn.execute("DELETE FROM api_tokens WHERE token=?", (old["token"],))
    conn.commit()
    return jsonify(token=raw, gebruiker={"id": user["id"], "naam": user["naam"], "beheerder": bool(user["beheerder"])})


@bp.post("/uitloggen")
def logout():
    header = request.headers.get("Authorization", "")
    raw = header[7:].strip() if header.startswith("Bearer ") else ""
    if raw:
        klim().db().execute("DELETE FROM api_tokens WHERE token=?", (_hash(raw),))
        klim().db().commit()
    return jsonify(ok=True)


@bp.get("/ik")
def ik():
    k = klim()
    user = g.user
    namen = k.fases.namen(k.db(), user["id"])
    gekoppeld = bool(k.boardsesh.load(k.DB_PATH, user["id"]).get("refresh"))
    return jsonify(
        id=user["id"], naam=user["naam"], beheerder=bool(user["beheerder"]),
        types=k.TYPES, blokken=[{"id": i, "naam": n} for i, n in k.BLOKKEN],
        fasen=[{"id": i, "naam": n[0], "uitleg": n[1]} for i, n in namen.items()],
        thema=k.THEMA, boardsesh=gekoppeld, avatar=os.path.exists(k.avatar_path()))


@bp.get("/agenda")
def agenda():
    k = klim()
    today = datetime.now(k.TZ).date()
    focus = k.parse_month(request.args.get("van")) or (today.year, today.month)
    count = min(18, max(1, request.args.get("aantal", 3, type=int)))
    k.boardsesh.sync_in_background(k.DB_PATH, k.uid())
    months = []
    for month in k.months_between(focus, count):
        weeks = []
        for week in month["weeks"]:
            weeks.append([{
                "datum": d["date"].isoformat(), "dag": d["date"].day, "level": d["level"],
                "minuten": d["minutes"], "gelogd": d["logged"], "fase": d["fase"],
                "vandaag": d["date"] == today,
            } for d in week])
        months.append({"id": month["id"], "naam": month["naam"], "jaar": month["jaar"], "weken": weeks})
    return jsonify(vandaag=today.isoformat(), maanden=months)


@bp.get("/dag/<dag>")
def dag(dag):
    k = klim()
    day = k.parse_date(dag)
    if not day:
        raise ApiFout("Ongeldige datum.")
    k.absorb_concepts(day.isoformat())  # ruimt een oude 'niet afgeronde' sessie op naast een afgeronde
    k.db().commit()
    rows = k.db().execute("SELECT * FROM trainingen WHERE gebruiker=? AND datum=? ORDER BY id",
                          (k.uid(), day.isoformat())).fetchall()
    k.boardsesh.sync_in_background(k.DB_PATH, k.uid())
    climbs = k.ticks_between(day, day).get(day.isoformat(), [])
    return jsonify(datum=day.isoformat(), trainingen=[_rij(r) for r in rows], boardsesh=climbs,
                   oefengroepen=[{"naam": n, "oefeningen": items} for n, items in k.oefeningen.groepen(k.DB_PATH)])


@bp.post("/sessie")
def sessie_start():
    k = klim()
    data = _json()
    now = datetime.now(k.TZ)
    try:
        began = datetime.fromtimestamp(int(data.get("start")) / 1000, k.TZ)
    except (TypeError, ValueError, OverflowError, OSError):
        raise ApiFout("Ongeldige starttijd.")
    if not timedelta(0) - timedelta(minutes=5) <= now - began <= timedelta(hours=24):
        raise ApiFout("Ongeldige starttijd.")
    began = min(began, now)
    minutes = max(1, round((now - began).total_seconds() / 60))
    conn = k.db()
    conn.execute("DELETE FROM trainingen WHERE gebruiker=? AND concept=1 AND gewijzigd < datetime('now', '-3 days')",
                 (k.uid(),))
    entry_id = data.get("id")
    if entry_id:
        if not k.draft_row(int(entry_id)):
            conn.commit()
            return jsonify(id=None)
        conn.execute("UPDATE trainingen SET eind_tijd=?, duur_min=?, gewijzigd=CURRENT_TIMESTAMP WHERE id=?",
                     (now.strftime("%H:%M"), minutes, int(entry_id)))
    else:
        entry_id = conn.execute(
            "INSERT INTO trainingen (datum, type, duur_min, start_tijd, eind_tijd, gebruiker, concept) "
            "VALUES (?,?,?,?,?,?,1)",
            (began.date().isoformat(), k.TYPES[0], minutes, began.strftime("%H:%M"), now.strftime("%H:%M"),
             k.uid())).lastrowid
    conn.commit()
    return jsonify(id=entry_id)


@bp.delete("/sessie/<int:entry_id>")
def sessie_weg(entry_id):
    k = klim()
    if k.draft_row(entry_id):
        k.db().execute("DELETE FROM trainingen WHERE id=? AND gebruiker=? AND concept=1", (entry_id, k.uid()))
        k.db().commit()
    return jsonify(ok=True)


@bp.post("/training")
def training_nieuw():
    data = _json()
    concept = data.get("concept")
    try:
        concept = int(concept) if concept else None
    except (TypeError, ValueError):
        concept = None
    values = _training_waarden(data, klim().draft_row(concept) if concept else None)
    return jsonify(training=_bewaar(values, concept=concept, samen=data.get("samenvoegen")))


@bp.put("/training/<int:entry_id>")
def training_wijzig(entry_id):
    k = klim()
    old = k.db().execute("SELECT * FROM trainingen WHERE id=? AND gebruiker=?", (entry_id, k.uid())).fetchone()
    if not old:
        raise ApiFout("Die sessie bestaat niet.", 404)
    return jsonify(training=_bewaar(_training_waarden(_json(), old), entry_id=entry_id))


@bp.delete("/training/<int:entry_id>")
def training_weg(entry_id):
    k = klim()
    k.db().execute("DELETE FROM trainingen WHERE id=? AND gebruiker=?", (entry_id, k.uid()))
    k.db().commit()
    return jsonify(ok=True)


@bp.get("/workouts")
def workouts_lijst():
    k = klim()
    import bibliotheek
    gekozen = (request.args.get("spier") or "")[:40]
    query = (request.args.get("q") or "").strip()[:60]
    page = min(500, max(1, request.args.get("pagina", 1, type=int)))
    found = bibliotheek.zoek(k.DB_PATH, gekozen, query, page, k.saved_rows())
    return jsonify(items=[_foto(i) for i in found["items"]], meer=found["meer"],
                   spieren=[{"id": i, "naam": n} for i, n in bibliotheek.chips(k.DB_PATH)],
                   soorten=k.workouts.SOORTEN)


@bp.post("/workouts/bewaar")
def workout_bewaar():
    k = klim()
    data = _json()
    name = str(data.get("naam") or "").strip()[:80]
    if not name:
        raise ApiFout("Geen oefening.")
    if data.get("aan"):
        if len(k.saved_rows()) >= 500:
            raise ApiFout("Je hebt al 500 oefeningen bewaard.")
        k.db().execute("INSERT OR IGNORE INTO bewaard (gebruiker, naam) VALUES (?,?)", (k.uid(), name))
    else:
        k.db().execute("DELETE FROM bewaard WHERE gebruiker=? AND naam=?", (k.uid(), name))
    k.db().commit()
    return jsonify(ok=True)


@bp.post("/workouts/aanpassen")
def workout_aanpassen():
    k = klim()
    data = _json()
    old = str(data.get("oud") or "").strip()[:80]
    name = str(data.get("naam") or "").strip()[:80]
    form = {key: "" if data.get(key) is None else str(data.get(key)) for key in ("modus", "sets", "doel", "rust", "kg")}
    if data.get("perset") is not None:
        form["perset"] = data["perset"] if isinstance(data["perset"], str) else json.dumps(data["perset"])
    try:
        values = k.workouts.lees_instellingen(form)
    except (ValueError, TypeError, KeyError, AttributeError):
        raise ApiFout("Controleer de ingevulde waarden.")
    row = k.db().execute("SELECT basis FROM bewaard WHERE gebruiker=? AND naam=?", (k.uid(), old)).fetchone()
    if not name or not row:
        raise ApiFout("Geef de bewaarde oefening een naam.")
    if name != old and name in k.saved_rows():
        raise ApiFout("Je hebt al een bewaarde oefening met die naam.")
    k.db().execute("UPDATE bewaard SET naam=?, basis=?, instellingen=? WHERE gebruiker=? AND naam=?",
                   (name, row["basis"] or old, json.dumps(values), k.uid(), old))
    k.db().commit()
    return jsonify(ok=True, naam=name, eigen=values)


@bp.post("/workouts/log")
def workout_log():
    """Zelfde regels als /workouts/opslaan, maar JSON in plaats van een formulier."""
    k = klim()
    data = _json()
    live_id = str(data.get("live_id") or "")
    kind = data.get("soort")
    try:
        start, end = int(data["start"]), int(data["eind"])
        done = k.workouts.lees_sets(json.dumps(data.get("sets") or []))
        routine = str(data.get("routine") or "").strip()[:80] or None
    except (KeyError, ValueError, TypeError, AttributeError, OverflowError):
        raise ApiFout("Ongeldige workout.")
    now = time.time()
    if (not re.fullmatch(r"[0-9a-f]{32}", live_id) or kind not in k.workouts.SOORTEN
            or not now - 2 * 86400 <= start <= now + 300 or not start <= end <= min(start + 12 * 3600, now + 300)):
        raise ApiFout("Ongeldige workout.")
    conn = k.db()
    old = conn.execute("SELECT * FROM trainingen WHERE gebruiker=? AND live_id=?", (k.uid(), live_id)).fetchone()
    concept = data.get("concept")
    try:
        concept = int(concept) if concept else 0
    except (TypeError, ValueError):
        concept = 0
    draft = None if old else k.draft_row(concept)
    if draft:
        conn.execute("UPDATE trainingen SET live_id=? WHERE id=?", (live_id, draft["id"]))
        old = draft
    if not done:
        if old:
            if old["concept"]:
                conn.execute("UPDATE trainingen SET sets=NULL, routine=NULL, live_id=NULL WHERE id=?", (old["id"],))
            elif any(old[f] for f in k.LOS_BLIJFT):
                conn.execute("UPDATE trainingen SET sets=NULL WHERE id=?", (old["id"],))
            else:
                conn.execute("DELETE FROM trainingen WHERE id=?", (old["id"],))
            conn.commit()
        return jsonify(id=None)
    began = datetime.fromtimestamp(start, k.TZ)
    minutes = max(1, round((end - start) / 60))
    blob = json.dumps(done)
    if old and (old["concept"] or any(old[f] for f in k.LOS_BLIJFT)):
        conn.execute("UPDATE trainingen SET sets=?, routine=?, gewijzigd=CURRENT_TIMESTAMP WHERE id=?",
                     (blob, routine, old["id"]))
        entry, day = old["id"], old["datum"]
    elif old:
        conn.execute("UPDATE trainingen SET duur_min=?, start_tijd=?, eind_tijd=?, sets=?, routine=?, "
                     "gewijzigd=CURRENT_TIMESTAMP WHERE id=?",
                     (minutes, began.strftime("%H:%M"), (began + timedelta(minutes=minutes)).strftime("%H:%M"),
                      blob, routine, old["id"]))
        entry, day = old["id"], old["datum"]
    else:
        day = began.date().isoformat()
        entry = conn.execute(
            "INSERT INTO trainingen (duur_min, start_tijd, eind_tijd, sets, routine, datum, type, gebruiker, live_id) "
            "VALUES (?,?,?,?,?,?,?,?,?)",
            (minutes, began.strftime("%H:%M"), (began + timedelta(minutes=minutes)).strftime("%H:%M"),
             blob, routine, day, kind, k.uid(), live_id)).lastrowid
    conn.commit()
    return jsonify(id=entry, datum=day)


@bp.get("/routines")
def routines_lijst():
    k = klim()

    def met_fotos(groep):
        for routine in groep.get("routines", []):
            for stap in routine.get("oefeningen", []):
                if stap.get("fotos"):
                    stap["fotos"] = [_abs(p) for p in stap["fotos"]]
        return groep.get("routines", [])

    return jsonify(catalogus=met_fotos(k.routine_catalog()), mijn=met_fotos(k.routine_mine()))


@bp.post("/routines/<int:routine_id>/download")
def routine_download(routine_id):
    antwoord = klim().routine_download(routine_id)
    if isinstance(antwoord, tuple):
        body, status = antwoord
        return jsonify(body), status
    return antwoord


@bp.post("/routines/mijn/opslaan")
def routine_opslaan():
    k = klim()
    data = _json()
    # De bestaande route leest een formulier. Zelfde controles, eigen SQL hieronder.
    name = " ".join(str(data.get("naam") or "").split())[:60]
    try:
        items = k.routines.lees_sets(json.dumps(data.get("oefeningen") or []))
    except (ValueError, TypeError, KeyError, AttributeError):
        raise ApiFout("Controleer de oefeningen: reps of tijd, sets, gewicht en rust.")
    if not name:
        raise ApiFout("Geef de routine een naam.")
    old = k.db().execute("SELECT * FROM routines_bewaard WHERE id=? AND gebruiker=?",
                         (str(data.get("id") or ""), k.uid())).fetchone()
    if not old:
        raise ApiFout("Die routine bestaat niet meer.", 404)
    if k.db().execute("SELECT 1 FROM routines_bewaard WHERE gebruiker=? AND naam=? AND id!=?",
                      (k.uid(), name, old["id"])).fetchone():
        raise ApiFout("Je hebt al een routine met die naam.")
    k.db().execute("UPDATE routines_bewaard SET naam=?, sets=? WHERE id=? AND gebruiker=?",
                   (name, json.dumps(items), old["id"], k.uid()))
    k.db().commit()
    return jsonify(k.routine_list(k.routine_mine_rows()))


@bp.delete("/routines/mijn/<int:routine_id>")
def routine_weg(routine_id):
    return jsonify(klim().routine_mine_delete(routine_id))


@bp.get("/fases")
def fases_lijst():
    k = klim()
    today = datetime.now(k.TZ).date()
    known = k.db().execute("SELECT dag, fase FROM dagfases WHERE gebruiker=?", (k.uid(),)).fetchall()
    periods = k.fases.perioden({r["dag"]: r["fase"] for r in known if r["fase"] in k.fases.FASEN})
    namen = k.fases.namen(k.db(), k.uid())
    return jsonify(vandaag=today.isoformat(), perioden=[{
        "fase": p["fase"], "naam": namen[p["fase"]][0],
        "van": p["start"].isoformat(), "tot": p["eind"].isoformat(),
        "nu": p["start"] <= today <= p["eind"],
    } for p in periods])


@bp.post("/fases")
def fases_zet():
    k = klim()
    data = _json()
    actie = data.get("actie") or ""
    if data.get("wis"):
        k.db().execute("DELETE FROM dagfases WHERE gebruiker=?", (k.uid(),))
    elif actie in ("nieuw", "weg"):
        first, last = k.parse_date(str(data.get("van") or "")), k.parse_date(str(data.get("tot") or ""))
        phase = data.get("fase") if actie == "nieuw" else None
        if not first or not last or last < first or (last - first).days > 7 * k.fases.MAX_WEKEN \
                or (actie == "nieuw" and phase not in k.fases.FASEN):
            raise ApiFout("Kies een geldige periode en fase.")
        k.fases.dagen_zetten(k.db(), k.uid(), first, last, phase)
    else:
        raise ApiFout("Onbekende actie.")
    k.db().commit()
    return fases_lijst()


@bp.post("/fases/namen")
def fases_namen():
    k = klim()
    data = _json()
    namen = data.get("namen") if isinstance(data.get("namen"), dict) else data
    form = {f"naam_{i}": str(namen.get(i) or "") for i in k.fases.FASEN}
    try:
        k.fases.namen_opslaan(k.db(), k.uid(), k.fases.namen_lezen(form))
    except ValueError:
        raise ApiFout("Elke fase heeft een eigen naam nodig, geen twee dezelfde.")
    k.db().commit()
    return ik()


@bp.get("/coach")
def coach_info():
    k = klim()
    settings = k.ai.load(k.DB_PATH)
    weken = k.weeks_value(request.args.get("weken"))
    _tekst, aantal = k.diary_text(weken)
    return jsonify(providers=k.ai.available(settings), aantal=aantal,
                   kan_kiezen=bool(g.user["beheerder"]))


@bp.post("/coach")
def coach_vraag():
    k = klim()
    data = _json()
    question = str(data.get("vraag") or "").strip()[:4000]
    if not question:
        raise ApiFout("Typ eerst een vraag.")
    settings = k.ai.load(k.DB_PATH)
    requested = data.get("provider") if g.user["beheerder"] else None
    provider = k.ai.choose_provider(settings, requested)
    if not k.ai.key_for(settings, provider):
        raise ApiFout(f"Er is nog geen {k.ai.PROVIDERS[provider]['label']}-sleutel ingesteld.")
    history = data.get("gesprek") if isinstance(data.get("gesprek"), list) else []
    history = [{"role": m.get("role"), "content": str(m.get("content") or "")[:6000]}
               for m in history[-6:] if isinstance(m, dict) and m.get("role") in ("user", "assistant")]
    while history and history[0]["role"] != "user":
        history.pop(0)
    text, _ = k.diary_text(k.weeks_value(data.get("weken")))
    system = k.ai.system_prompt(settings, "coach")
    user, today = k.uid(), datetime.now(k.TZ).date()
    import bibliotheek
    system += "\n\n" + k.fases.prompt(k.db(), user, today, k.DAGEN, bibliotheek.namen(k.DB_PATH), list(k.saved_rows()))
    stand = "high" if data.get("stand") == "grondig" else "low"
    try:
        answer = k.ai.ask(settings, system + "\n\n" + text, history + [{"role": "user", "content": question}],
                          stand, provider)
    except RuntimeError as exc:
        raise ApiFout(str(exc))
    except Exception:
        k.app.logger.exception("API-coach mislukte")
        raise ApiFout(f"Er ging iets mis bij {k.ai.PROVIDERS[provider]['label']}. Probeer het opnieuw.")
    clean, schema, plan = k.fases.uit_antwoord(answer)
    done = []
    if schema or plan:
        try:
            done = k.apply_ai_actions(user, today, schema, plan)
        except Exception:
            k.app.logger.exception("AI-acties opslaan mislukte")
    return jsonify(antwoord=clean or ("Klaar." if done else answer), acties=done)


@bp.post("/wachtwoord")
def wachtwoord():
    k = klim()
    from werkzeug.security import check_password_hash, generate_password_hash
    data = _json()
    new = str(data.get("nieuw") or "")
    if not check_password_hash(g.user["wachtwoord"], str(data.get("huidig") or "")):
        raise ApiFout("Je huidige wachtwoord klopt niet.")
    if len(new) < 10 or new != str(data.get("nogmaals") or ""):
        raise ApiFout("Het nieuwe wachtwoord moet minstens 10 tekens zijn en twee keer gelijk.")
    hashed = generate_password_hash(new)
    k.db().execute("UPDATE gebruikers SET wachtwoord=? WHERE id=?", (hashed, k.uid()))
    k.db().execute("DELETE FROM api_tokens WHERE gebruiker=?", (k.uid(),))
    raw = secrets.token_urlsafe(32)
    k.db().execute("INSERT INTO api_tokens (token, gebruiker) VALUES (?,?)", (_hash(raw), k.uid()))
    k.db().commit()
    return jsonify(ok=True, token=raw)


@bp.post("/koppelingen/boardsesh/sync")
def boardsesh_sync():
    k = klim()
    if not k.boardsesh.load(k.DB_PATH, k.uid()).get("refresh"):
        raise ApiFout("Boardsesh is nog niet gekoppeld. Koppel het account op de website; daarna synct de app zelf.")
    fout = k.boardsesh.sync(k.DB_PATH, k.uid())
    if fout:
        raise ApiFout(fout)
    return jsonify(ok=True)


@bp.delete("/koppelingen/boardsesh")
def boardsesh_stop():
    k = klim()
    k.boardsesh.disconnect(k.DB_PATH, k.uid())
    return jsonify(ok=True)


@bp.get("/avatar")
def avatar_geef():
    k = klim()
    if not os.path.exists(k.avatar_path()):
        return jsonify(fout="Geen foto."), 404
    return k.send_file(k.avatar_path(), mimetype="image/jpeg")


@bp.post("/avatar")
def avatar_zet():
    """Body = de afbeelding zelf (JPEG, PNG of WEBP)."""
    k = klim()
    try:
        image = k.Image.open(io.BytesIO(request.get_data()), formats=["JPEG", "PNG", "WEBP", "MPO"])
        image = k.ImageOps.fit(k.ImageOps.exif_transpose(image).convert("RGB"), (512, 512), k.Image.LANCZOS)
    except Exception:
        raise ApiFout("Die foto kon ik niet lezen. Kies een JPG of PNG.")
    os.makedirs(os.path.dirname(k.avatar_path()), mode=0o700, exist_ok=True)
    image.save(k.avatar_path(), "JPEG", quality=92)
    return jsonify(ok=True)


@bp.delete("/avatar")
def avatar_weg():
    k = klim()
    if os.path.exists(k.avatar_path()):
        os.remove(k.avatar_path())
    return jsonify(ok=True)


def _beheerder():
    if not g.user["beheerder"]:
        raise ApiFout("Alleen de beheerder kan dit.", 403)


def _routine_json(items):
    k = klim()
    try:
        return k.routines.lees_sets(json.dumps(items or []))
    except (ValueError, TypeError, KeyError, AttributeError, json.JSONDecodeError):
        raise ApiFout("Controleer de oefeningen: reps of tijd, sets, gewicht en rust.")


@bp.get("/export")
def export():
    """Het hele dagboek, zoals /export.json op de website."""
    k = klim()
    ticks = [json.loads(r["data"]) for r in k.db().execute(
        "SELECT data FROM boardsesh_ticks WHERE gebruiker=? ORDER BY datum", (k.uid(),))]
    return jsonify(trainingen=k.all_rows(), boardsesh=ticks)


@bp.get("/export.csv")
def export_csv():
    k = klim()
    safe = lambda v: "'" + v if isinstance(v, str) and v[:1] in ("=", "+", "-", "@") else v
    out = io.StringIO()
    writer = csv.writer(out)
    cols = ["id"] + k.FIELDS
    writer.writerow(cols)
    for row in k.all_rows():
        writer.writerow([safe(row.get(c)) for c in cols])
    return Response(out.getvalue(), mimetype="text/csv",
                    headers={"Content-Disposition": "attachment; filename=klimdagboek.csv"})


@bp.get("/koppelingen")
def koppelingen():
    k = klim()
    settings = k.boardsesh.load(k.DB_PATH, k.uid())
    state = k.db().execute("SELECT tijd, fout FROM boardsesh_sync WHERE gebruiker=?", (k.uid(),)).fetchone()
    when = datetime.fromtimestamp(state["tijd"], k.TZ).strftime("%d-%m %H:%M") if state and state["tijd"] else None
    aantal = k.db().execute("SELECT COUNT(*) AS n FROM boardsesh_ticks WHERE gebruiker=?", (k.uid(),)).fetchone()["n"]
    return jsonify(
        heeft_app=bool(settings.get("client_id")),
        verbonden=bool(settings.get("refresh")),
        aantal=aantal, laatst=when, fout=state["fout"] if state else None,
        redirect_uri=k.redirect_uri())


@bp.post("/routines/catalogus")
def routine_catalogus_opslaan():
    """Beheerder: gedeelde routine maken of wijzigen. Zelfde regels als /routines/opslaan."""
    _beheerder()
    k = klim()
    data = _json()
    name = " ".join(str(data.get("naam") or "").split())[:60]
    items = _routine_json(data.get("oefeningen"))
    if not name:
        raise ApiFout("Geef de routine een naam.")
    rid = str(data.get("id") or "")
    old = None
    if rid:
        old = k.db().execute("SELECT * FROM routines WHERE id=? AND gebruiker=0", (rid,)).fetchone()
        if not old:
            raise ApiFout("Die routine bestaat niet meer.", 404)
    elif k.db().execute("SELECT COUNT(*) AS n FROM routines WHERE gebruiker=0").fetchone()["n"] >= k.routines.MAX_ROUTINES:
        raise ApiFout("Je hebt al 50 routines.")
    if k.db().execute("SELECT 1 FROM routines WHERE gebruiker=0 AND naam=? AND id IS NOT ?",
                      (name, old["id"] if old else None)).fetchone():
        raise ApiFout("Je hebt al een routine met die naam.")
    if old:
        k.db().execute("UPDATE routines SET naam=?, modus='reps', sets=? WHERE id=? AND gebruiker=0",
                       (name, json.dumps(items), old["id"]))
    else:
        k.db().execute("INSERT INTO routines (gebruiker, naam, modus, sets) VALUES (0,?,?,?)",
                       (name, "reps", json.dumps(items)))
    k.db().commit()
    return jsonify(k.routine_list())


@bp.delete("/routines/catalogus/<int:routine_id>")
def routine_catalogus_weg(routine_id):
    _beheerder()
    k = klim()
    row = k.db().execute("SELECT * FROM routines WHERE id=? AND gebruiker=0", (routine_id,)).fetchone()
    if row:
        k.db().execute("DELETE FROM routines WHERE id=?", (routine_id,))
        k.db().commit()
    return jsonify(k.routine_list())


@bp.get("/beheer")
def beheer():
    """Alles van de instellingenpagina dat de beheerder op de website kan zien, zonder geheime sleutels."""
    _beheerder()
    k = klim()
    beheer_data = k.oefening_beheer()
    settings = k.ai.load(k.DB_PATH)
    data_dir = os.path.dirname(os.path.abspath(k.DB_PATH))
    try:
        with open(os.path.join(data_dir, "versie")) as f:
            version = f.read().strip()
            version = version[:40] if re.fullmatch(r"[0-9a-f]{40}", version) else "Onbekend"
    except OSError:
        version = "Onbekend"
    try:
        with open(os.path.join(data_dir, "versie-branch")) as f:
            branch = f.read().strip()
            if not re.fullmatch(r"[A-Za-z0-9._/-]{1,100}", branch):
                branch = "main"
    except OSError:
        branch = "main"
    try:
        with open(os.path.join(data_dir, "update-status")) as f:
            status = f.read().strip()[:500]
    except OSError:
        status = "Nog geen website-update aangevraagd."
    cats = [{"id": r["id"], "naam": r["naam"]} for r in beheer_data["categorieen"]]
    return jsonify(
        oefeningen=beheer_data["items"], categorieen=cats,
        ai=k.ai.status(settings), providers=k.ai.available(settings),
        prompts={kind: (settings.get("prompts") or {}).get(kind) or k.ai.PROMPTS[kind]
                 if isinstance(settings.get("prompts"), dict) else k.ai.PROMPTS[kind]
                 for kind in k.ai.PROMPTS},
        onderzoeken=k.ai.research_studies(settings),
        gekozen_onderzoeken=[s["id"] for _, s in k.ai.selected_sources(settings)],
        versie=version, branch=branch, update=status)


@bp.post("/beheer/categorie")
def categorie_nieuw():
    _beheerder()
    k = klim()
    name = " ".join(str(_json().get("naam") or "").split())[:30]
    if not name or name.lower() in ("alles", "fingers", "vingers", "overig"):
        raise ApiFout("Kies een andere naam voor de categorie.")
    if k.db().execute("SELECT 1 FROM oefening_categorieen WHERE naam=?", (name,)).fetchone():
        raise ApiFout("Die categorie bestaat al.")
    k.db().execute("INSERT INTO oefening_categorieen (naam) VALUES (?)", (name,))
    k.db().commit()
    return jsonify(ok=True, naam=name)


@bp.delete("/beheer/categorie/<int:cat_id>")
def categorie_weg(cat_id):
    _beheerder()
    k = klim()
    k.db().execute("UPDATE oefeningen_extra SET categorie=NULL WHERE categorie=?", (cat_id,))
    k.db().execute("UPDATE oefening_aanpassingen SET categorie=NULL WHERE categorie=?", (f"c{cat_id}",))
    k.db().execute("DELETE FROM oefening_aanpassingen WHERE nieuwe_naam IS NULL AND tekst IS NULL AND foto IS NULL AND categorie IS NULL")
    k.db().execute("DELETE FROM oefening_categorieen WHERE id=?", (cat_id,))
    k.db().commit()
    return jsonify(ok=True)


@bp.post("/beheer/oefening")
def oefening_zet():
    """Zelfde acties als het beheerformulier: opslaan, verwijderen of een standaardoefening terugzetten."""
    _beheerder()
    k = klim()
    data = _json()
    target, action = str(data.get("oefening") or "nieuw"), str(data.get("actie") or "opslaan")
    kind, _, key = target.partition(":")
    conn = k.db()
    extra_row = built_in = None
    if target == "nieuw":
        kind = "nieuw"
    elif kind == "e" and key.isdigit():
        extra_row = conn.execute("SELECT * FROM oefeningen_extra WHERE id=?", (int(key),)).fetchone()
        if not extra_row:
            raise ApiFout("Onbekende oefening.")
    elif kind == "k" and key in {e["naam"] for e in k.klimmen.OEFENINGEN}:
        built_in = conn.execute("SELECT * FROM oefening_aanpassingen WHERE naam=?", (key,)).fetchone()
    else:
        raise ApiFout("Kies een oefening.")
    shown = extra_row["naam"] if extra_row else (built_in["nieuwe_naam"] if built_in and built_in["nieuwe_naam"] else key)
    old_photo = extra_row["foto"] if extra_row else (built_in["foto"] if built_in else None)
    if action == "verwijder" and extra_row:
        conn.execute("DELETE FROM oefeningen_extra WHERE id=?", (extra_row["id"],))
        conn.commit()
        k.verwijder_foto(old_photo)
        return jsonify(ok=True)
    if action == "terugzetten" and built_in is not None:
        k.rename_saved(shown, key)
        conn.execute("DELETE FROM oefening_aanpassingen WHERE naam=?", (key,))
        conn.commit()
        k.verwijder_foto(old_photo)
        return jsonify(ok=True)
    name = " ".join(str(data.get("naam") or shown or "").split())[:80]
    lines = [" ".join(x.split())[:600] for x in str(data.get("tekst") or "").splitlines() if x.strip()][:12]
    taken = {n.lower() for n in k.bibliotheek.namen(k.DB_PATH)}
    if kind != "nieuw" and shown:
        taken.discard(shown.lower())
    if not name or name.lower() in taken:
        raise ApiFout("Geef de oefening een naam die nog niet bestaat.")
    raw_cat = str(data.get("categorie") or "")
    cat_id = int(raw_cat) if raw_cat.isdigit() and conn.execute(
        "SELECT 1 FROM oefening_categorieen WHERE id=?", (int(raw_cat),)).fetchone() else None
    if kind == "k":
        built_cat = None if raw_cat == "klimmen" else f"c{cat_id}" if cat_id else "overig"
        default = "\n".join(next(e["uitleg"] for e in k.klimmen.OEFENINGEN if e["naam"] == key))
        text = None if "\n".join(lines) == default else "\n".join(lines)
        new_name = name if name != key else None
        if new_name is None and text is None and old_photo is None and built_cat is None:
            conn.execute("DELETE FROM oefening_aanpassingen WHERE naam=?", (key,))
        else:
            conn.execute("INSERT OR REPLACE INTO oefening_aanpassingen (naam, nieuwe_naam, tekst, foto, categorie) VALUES (?,?,?,?,?)",
                         (key, new_name, text, old_photo, built_cat))
        k.rename_saved(shown, name)
    else:
        cat = 0 if raw_cat == "klimmen" else cat_id
        if extra_row:
            conn.execute("UPDATE oefeningen_extra SET naam=?, uitleg=?, categorie=? WHERE id=?",
                         (name, "\n".join(lines), cat, extra_row["id"]))
            k.rename_saved(shown, name)
        else:
            conn.execute("INSERT INTO oefeningen_extra (naam, categorie, uitleg, foto) VALUES (?,?,?,?)",
                         (name, cat, "\n".join(lines), None))
    conn.commit()
    return jsonify(ok=True, naam=name)


@bp.post("/beheer/ai")
def ai_zet():
    _beheerder()
    k = klim()
    data = _json()
    settings = k.ai.load(k.DB_PATH)
    provider = str(data.get("provider") or "")
    if provider and (provider not in k.ai.PROVIDERS or not k.ai.key_for(settings, provider)):
        raise ApiFout("Kies een AI-provider met een ingestelde sleutel.")
    prompts_in = data.get("prompts") if isinstance(data.get("prompts"), dict) else {}
    stored = settings.get("prompts") if isinstance(settings.get("prompts"), dict) else {}
    clean = {}
    for kind in k.ai.PROMPTS:
        prompt = str(prompts_in.get(kind) or stored.get(kind) or k.ai.PROMPTS[kind]).strip()
        if not prompt or len(prompt) > 12000:
            raise ApiFout("Elke AI-instructie moet 1 tot 12.000 tekens bevatten.")
        clean[kind] = prompt
    studies = k.ai.research_studies(settings)
    allowed = {s["id"] for s in studies}
    selected = data.get("onderzoeken") if isinstance(data.get("onderzoeken"), list) else []
    selected = [str(s) for s in selected]
    if any(s not in allowed for s in selected):
        raise ApiFout("Een gekozen onderzoek is ongeldig.")
    settings["provider"] = provider
    settings["prompts"] = clean
    settings["research_study_ids"] = list(dict.fromkeys(selected))
    k.ai.save(k.DB_PATH, settings)
    return jsonify(ok=True)


@bp.post("/beheer/onderzoek")
def onderzoek_nieuw():
    _beheerder()
    k = klim()
    from urllib.parse import urlsplit
    data = _json()
    title, url, summary = str(data.get("titel") or "").strip(), str(data.get("url") or "").strip(), str(data.get("samenvatting") or "").strip()
    try:
        parsed = urlsplit(url)
    except ValueError:
        raise ApiFout("Vul een geldige http- of https-link in.")
    if not title or len(title) > 200:
        raise ApiFout("Vul een titel in van maximaal 200 tekens.")
    if (len(url) > 2000 or parsed.scheme not in ("http", "https") or not parsed.hostname
            or parsed.username or parsed.password):
        raise ApiFout("Vul een geldige http- of https-link in.")
    if len(summary) > 4000:
        raise ApiFout("De samenvatting mag maximaal 4.000 tekens bevatten.")
    settings = k.ai.load(k.DB_PATH)
    studies = k.ai.research_studies(settings)
    if len(studies) >= 100:
        raise ApiFout("Je kunt maximaal 100 onderzoeken toevoegen.")
    study = {"id": secrets.token_hex(12), "titel": title, "url": url, "samenvatting": summary}
    studies.append(study)
    settings["research_studies"] = studies
    selected = settings.get("research_study_ids")
    selected = selected if isinstance(selected, list) else []
    if data.get("gebruiken"):
        settings["research_study_ids"] = [*selected, study["id"]]
    k.ai.save(k.DB_PATH, settings)
    return jsonify(ok=True, id=study["id"])


@bp.delete("/beheer/onderzoek/<study_id>")
def onderzoek_weg(study_id):
    _beheerder()
    k = klim()
    if not re.fullmatch(r"[0-9a-f]{24}", study_id):
        raise ApiFout("Onbekend onderzoek.", 404)
    settings = k.ai.load(k.DB_PATH)
    studies = k.ai.research_studies(settings)
    if not any(s["id"] == study_id for s in studies):
        raise ApiFout("Onbekend onderzoek.", 404)
    settings["research_studies"] = [s for s in studies if s["id"] != study_id]
    selected = settings.get("research_study_ids")
    if isinstance(selected, list):
        settings["research_study_ids"] = [s for s in selected if s != study_id]
    k.ai.save(k.DB_PATH, settings)
    return jsonify(ok=True)


@bp.post("/beheer/update")
def website_update():
    """Zelfde als de updateknop op de website: schrijft de gevraagde branch naar de datamap."""
    _beheerder()
    k = klim()
    branch = str(_json().get("branch") or "").strip()
    if not re.fullmatch(r"[A-Za-z0-9._/-]{1,100}", branch):
        raise ApiFout("Vul een geldige GitHub-branchnaam in.")
    request_path = os.path.join(os.path.dirname(os.path.abspath(k.DB_PATH)), "update-request")
    try:
        flags = os.O_WRONLY | os.O_CREAT | os.O_TRUNC | getattr(os, "O_NOFOLLOW", 0)
        fd = os.open(request_path, flags, 0o600)
        with os.fdopen(fd, "w") as f:
            f.write(branch + "\n")
            f.flush()
            os.fsync(f.fileno())
    except OSError as error:
        raise ApiFout(f"Update aanvragen is mislukt: {error.strerror or 'controleer de datamap.'}")
    return jsonify(ok=True, branch=branch)
