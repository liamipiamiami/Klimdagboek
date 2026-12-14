"""Boardsesh Partner API (alleen lezen): inloggen met OAuth + PKCE en het logboek bijhouden."""
import base64, hashlib, json, os, secrets, sqlite3, threading, time, urllib.error, urllib.parse, urllib.request
from datetime import datetime
from zoneinfo import ZoneInfo

API = os.environ.get("KD_BOARDSESH_API", "https://api.boardsesh.com")
RESOURCE = "https://api.boardsesh.com/v1"
SCOPE = "logbook:read offline_access"
TZ = ZoneInfo("Europe/Amsterdam")
LOCK = threading.Lock()  # nooit twee verversingen tegelijk (refresh-tokens werken maar een keer)


class BoardseshError(Exception):
    def __init__(self, message, status=None, code=None):
        super().__init__(message)
        self.status, self.code = status, code


TOKENS = ("access", "refresh")


def _file(db_path, name):
    return os.path.join(os.path.dirname(os.path.abspath(db_path)), name)


def _read(path):
    try:
        with open(path) as f:
            return json.load(f)
    except (OSError, ValueError):
        return {}


def _write(path, data):
    with os.fdopen(os.open(path + ".tmp", os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600), "w") as f:
        json.dump(data, f)
    os.replace(path + ".tmp", path)


def load(db_path, user):
    """De geregistreerde app (voor iedereen gelijk) plus de sleutels van dit account."""
    return {**_read(_file(db_path, "boardsesh.json")), **_read(_file(db_path, f"boardsesh-{user}.json"))}


def save_app(db_path, data):
    _write(_file(db_path, "boardsesh.json"), data)


def save(db_path, user, data):
    save_app(db_path, {k: v for k, v in data.items() if k not in TOKENS})
    _write(_file(db_path, f"boardsesh-{user}.json"), {k: data[k] for k in TOKENS if k in data})


def _request(method, path, form=None, token=None, basic=None):
    headers = {"User-Agent": "klimdagboek/1.0", "Accept": "application/json"}
    if token:
        headers["Authorization"] = f"Bearer {token}"
    if basic:
        pair = ":".join(urllib.parse.quote(v, safe="") for v in basic)
        headers["Authorization"] = "Basic " + base64.b64encode(pair.encode()).decode()
    body = urllib.parse.urlencode(form).encode() if form else None
    req = urllib.request.Request(API + path, body, headers, method=method)
    try:
        with urllib.request.urlopen(req, timeout=30) as res:
            raw = res.read()
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        try:
            info = json.load(e)
            code = info.get("error")
            detail = info.get("error_description") or info.get("message") or code
        except Exception:
            code, detail = None, e.reason
        raise BoardseshError(f"Boardsesh gaf fout {e.code}: {str(detail)[:200]}", e.code, code)
    except (OSError, ValueError):
        raise BoardseshError("Boardsesh is niet bereikbaar. Probeer het later opnieuw.")


def start(client_id, redirect_uri):
    """Geeft (url om heen te sturen, state, verifier)."""
    state, verifier = secrets.token_urlsafe(24), secrets.token_urlsafe(48)
    challenge = base64.urlsafe_b64encode(hashlib.sha256(verifier.encode()).digest()).rstrip(b"=").decode()
    query = urllib.parse.urlencode({
        "response_type": "code", "client_id": client_id, "redirect_uri": redirect_uri, "scope": SCOPE,
        "resource": RESOURCE, "state": state, "code_challenge": challenge, "code_challenge_method": "S256"})
    return f"{API}/api/auth/oauth2/authorize?{query}", state, verifier


def _token(db_path, user, settings, grant):
    form = {**grant, "client_id": settings["client_id"], "resource": RESOURCE}

    def send(method):
        if method == "basic":
            return _request("POST", "/api/auth/oauth2/token", form,
                            basic=(settings["client_id"], settings["client_secret"]))
        return _request("POST", "/api/auth/oauth2/token", {**form, "client_secret": settings["client_secret"]})

    method = settings.get("method", "basic")
    try:
        tokens = send(method)
    except BoardseshError as e:
        other = "post" if method == "basic" else "basic"
        if f"client_secret_{other}" not in str(e):  # alleen wisselen als Boardsesh om de andere manier vraagt
            raise
        method = other
        tokens = send(method)
    settings.update(access=tokens["access_token"], refresh=tokens["refresh_token"], method=method)
    save(db_path, user, settings)  # eerst bewaren: het oude refresh-token is nu ongeldig


def finish(db_path, user, code, verifier, redirect_uri):
    with LOCK:
        _token(db_path, user, load(db_path, user), {"grant_type": "authorization_code", "code": code,
                                                    "code_verifier": verifier, "redirect_uri": redirect_uri})
        with sqlite3.connect(db_path, timeout=10) as conn:
            conn.execute("DELETE FROM boardsesh_sync WHERE gebruiker=?", (user,))


def _call(db_path, user, method, path):
    settings = load(db_path, user)
    try:
        return _request(method, path, token=settings.get("access"))
    except BoardseshError as e:
        if e.status != 401:
            raise
    try:
        _token(db_path, user, settings, {"grant_type": "refresh_token", "refresh_token": settings.get("refresh", "")})
    except BoardseshError as e:
        if e.code == "invalid_grant":
            settings.pop("access", None)
            settings.pop("refresh", None)
            save(db_path, user, settings)
            raise BoardseshError("De koppeling is verlopen. Verbind Boardsesh opnieuw.")
        raise
    return _request(method, path, token=settings["access"])


def _apply(conn, user, changes):
    for change in changes:
        if change.get("type") == "tick":
            tick = change["tick"]
            when = datetime.fromisoformat(tick["climbedAt"].replace("Z", "+00:00")).astimezone(TZ)
            conn.execute("INSERT OR REPLACE INTO boardsesh_ticks VALUES (?,?,?,?)",
                         (user, tick["id"], when.date().isoformat(), json.dumps(tick)))
        elif change.get("type") == "tick.deleted":
            conn.execute("DELETE FROM boardsesh_ticks WHERE gebruiker=? AND id=?", (user, change["id"]))


def _pages(db_path, user, cursor):
    while True:
        query = {"limit": 200, **({"cursor": cursor} if cursor else {})}
        page = _call(db_path, user, "GET", "/v1/logbook/changes?" + urllib.parse.urlencode(query))
        cursor = page["cursor"]
        yield page["changes"], cursor
        if not page["hasMore"]:
            return


def _sync(db_path, user, conn, cursor):
    if cursor:
        for changes, cursor in _pages(db_path, user, cursor):
            with conn:
                _apply(conn, user, changes)
                conn.execute("UPDATE boardsesh_sync SET cursor=? WHERE gebruiker=?", (cursor, user))
        return
    # volledige download: pas vervangen als alles binnen is
    everything = []
    for changes, cursor in _pages(db_path, user, None):
        everything += changes
    with conn:
        conn.execute("DELETE FROM boardsesh_ticks WHERE gebruiker=?", (user,))
        _apply(conn, user, everything)
        conn.execute("UPDATE boardsesh_sync SET cursor=? WHERE gebruiker=?", (cursor, user))


def sync(db_path, user):
    """Haalt nieuwe beklimmingen op. Geeft None of een foutmelding."""
    if not LOCK.acquire(blocking=False):
        return None
    conn = sqlite3.connect(db_path, timeout=10)
    error = None
    try:
        with conn:
            conn.execute("INSERT OR IGNORE INTO boardsesh_sync (gebruiker) VALUES (?)", (user,))
        cursor = conn.execute("SELECT cursor FROM boardsesh_sync WHERE gebruiker=?", (user,)).fetchone()[0]
        try:
            _sync(db_path, user, conn, cursor)
        except BoardseshError as e:
            if e.status != 410:
                raise
            _sync(db_path, user, conn, None)
    except BoardseshError as e:
        error = str(e)
    except (KeyError, TypeError, ValueError, sqlite3.Error):
        error = "Onverwacht antwoord van Boardsesh."
    finally:
        with conn:
            conn.execute("UPDATE boardsesh_sync SET tijd=?, fout=? WHERE gebruiker=?", (time.time(), error, user))
        conn.close()
        LOCK.release()
    return error


def sync_in_background(db_path, user):
    if not load(db_path, user).get("refresh"):
        return
    with sqlite3.connect(db_path, timeout=10) as conn:
        row = conn.execute("SELECT tijd FROM boardsesh_sync WHERE gebruiker=?", (user,)).fetchone()
    if not row or not row[0] or time.time() - row[0] > 900:  # hooguit eens per 15 minuten
        threading.Thread(target=sync, args=(db_path, user), daemon=True).start()


def disconnect(db_path, user):
    try:
        if load(db_path, user).get("refresh"):
            with LOCK:
                _call(db_path, user, "DELETE", "/v1/connection")
    except BoardseshError:
        pass  # lokaal toch alles wissen
    _write(_file(db_path, f"boardsesh-{user}.json"), {})
    with sqlite3.connect(db_path, timeout=10) as conn:
        conn.execute("DELETE FROM boardsesh_ticks WHERE gebruiker=?", (user,))
        conn.execute("DELETE FROM boardsesh_sync WHERE gebruiker=?", (user,))


def describe(tick):
    climb = tick.get("climb") or {}
    grade = tick.get("grade") or climb.get("grade") or {}
    status = {"flash": "flash", "send": "getopt"}.get(tick.get("status"), "poging")
    tries = tick.get("attempts") or 1
    return {"naam": climb.get("name") or "Naamloze boulder", "graad": grade.get("font") or grade.get("label") or "?",
            "status": status, "pogingen": tries, "hoek": tick.get("angle"), "opmerking": tick.get("comment")}
