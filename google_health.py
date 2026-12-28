"""Google Health API (alleen lezen): slaap, rusthartslag en HRV van o.a. de Fitbit Air, met OAuth + PKCE."""
import base64, hashlib, json, os, secrets, sqlite3, threading, time, urllib.error, urllib.parse, urllib.request
from datetime import datetime, timedelta, timezone
from zoneinfo import ZoneInfo

TZ = ZoneInfo("Europe/Amsterdam")

AUTH_URL = "https://accounts.google.com/o/oauth2/v2/auth"
TOKEN_URL = "https://oauth2.googleapis.com/token"
REVOKE_URL = "https://oauth2.googleapis.com/revoke"
API = os.environ.get("KD_GOOGLE_HEALTH_API", "https://health.googleapis.com/v4")
SCOPE = " ".join(f"https://www.googleapis.com/auth/googlehealth.{s}.readonly"
                 for s in ("health_metrics_and_measurements", "sleep", "activity_and_fitness"))
DAGEN = 89  # de API geeft hooguit 90 dagen per vraag
LOCK = threading.Lock()


class HealthError(Exception):
    pass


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


def app_settings(db_path):
    return _read(_file(db_path, "google-health.json"))


def save_app(db_path, client_id, client_secret):
    _write(_file(db_path, "google-health.json"), {"client_id": client_id, "client_secret": client_secret})


def tokens(db_path, user):
    return _read(_file(db_path, f"google-health-{int(user)}.json"))


def _save_tokens(db_path, user, data):
    _write(_file(db_path, f"google-health-{int(user)}.json"), data)


def _call(request):
    try:
        with urllib.request.urlopen(request, timeout=30) as res:
            raw = res.read()
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        try:
            info = json.load(e)
            error = info.get("error")
            detail = error.get("message") if isinstance(error, dict) else info.get("error_description") or error
        except Exception:
            detail = e.reason
        raise HealthError(f"Google gaf fout {e.code}: {str(detail)[:200]}")
    except (OSError, ValueError):
        raise HealthError("Google Health is niet bereikbaar. Probeer het later opnieuw.")


def _token_request(form):
    return _call(urllib.request.Request(TOKEN_URL, urllib.parse.urlencode(form).encode()))


def start(client_id, redirect_uri):
    """Geeft (url om heen te sturen, state, verifier)."""
    state, verifier = secrets.token_urlsafe(24), secrets.token_urlsafe(48)
    challenge = base64.urlsafe_b64encode(hashlib.sha256(verifier.encode()).digest()).rstrip(b"=").decode()
    query = {"client_id": client_id, "redirect_uri": redirect_uri, "response_type": "code", "scope": SCOPE,
             "access_type": "offline", "prompt": "consent", "state": state,
             "code_challenge": challenge, "code_challenge_method": "S256"}
    return AUTH_URL + "?" + urllib.parse.urlencode(query), state, verifier


def finish(db_path, user, code, verifier, redirect_uri):
    app = app_settings(db_path)
    data = _token_request({"grant_type": "authorization_code", "code": code, "code_verifier": verifier,
                           "redirect_uri": redirect_uri, "client_id": app["client_id"],
                           "client_secret": app["client_secret"]})
    if not data.get("refresh_token"):
        raise HealthError("Google gaf geen blijvende toegang. Probeer het opnieuw.")
    _save_tokens(db_path, user, {"access": data["access_token"], "refresh": data["refresh_token"],
                                 "tot": time.time() + data.get("expires_in", 3600) - 60})


def _access(db_path, user):
    saved, app = tokens(db_path, user), app_settings(db_path)
    if not saved.get("refresh") or not app.get("client_id"):
        raise HealthError("Google Health is niet verbonden.")
    if saved.get("tot", 0) > time.time():
        return saved["access"]
    data = _token_request({"grant_type": "refresh_token", "refresh_token": saved["refresh"],
                           "client_id": app["client_id"], "client_secret": app["client_secret"]})
    saved.update(access=data["access_token"], tot=time.time() + data.get("expires_in", 3600) - 60)
    _save_tokens(db_path, user, saved)
    return saved["access"]


def _points(access, kind, filter_, size):
    page = None
    for _ in range(40):  # ruime bovengrens
        query = {"filter": filter_, "pageSize": size}
        if page:
            query["pageToken"] = page
        data = _call(urllib.request.Request(
            f"{API}/users/me/dataTypes/{kind}/dataPoints?{urllib.parse.urlencode(query)}",
            headers={"Authorization": f"Bearer {access}", "Accept": "application/json"}))
        yield from data.get("dataPoints", [])
        page = data.get("nextPageToken")
        if not page:
            return


def _date(d):
    return "%04d-%02d-%02d" % (d["year"], d["month"], d["day"])


def _wake_day(interval):
    """De dag waarop je wakker werd, in de tijdzone van de meting."""
    end = datetime.fromisoformat(interval["endTime"].replace("Z", "+00:00"))
    offset = float(str(interval.get("endUtcOffset", "0s")).rstrip("s") or 0)
    return (end.astimezone(timezone.utc) + timedelta(seconds=offset)).date().isoformat()


def _clock(interval, which):
    """Kloktijd van begin of einde, in de tijdzone van de meting."""
    if not interval.get(f"{which}Time"):
        return None
    moment = datetime.fromisoformat(interval[f"{which}Time"].replace("Z", "+00:00"))
    offset = float(str(interval.get(f"{which}UtcOffset", "0s")).rstrip("s") or 0)
    return (moment.astimezone(timezone.utc) + timedelta(seconds=offset)).strftime("%H:%M")


def _epoch(text):
    return int(datetime.fromisoformat(text.replace("Z", "+00:00")).timestamp())


def _iso(t):
    return datetime.fromtimestamp(t, timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def _series(access, kind, start, end, veld, waarde):
    """Metingen als gemiddelde per minuut: [[epoch, waarde], ...]."""
    tijd = kind.replace("-", "_") + ".sample_time.physical_time"
    vakken = {}
    for p in _points(access, kind, f'{tijd} >= "{_iso(start)}" AND {tijd} < "{_iso(end)}"', 10000):
        v = p.get(veld, {})
        if v.get(waarde) and v.get("sampleTime", {}).get("physicalTime"):
            vakken.setdefault(_epoch(v["sampleTime"]["physicalTime"]) // 60 * 60, []).append(float(v[waarde]))
    return [[t, round(sum(x) / len(x))] for t, x in sorted(vakken.items())]


def _minutes(access, start, end):
    return _series(access, "heart-rate", start, end, "heartRate", "beatsPerMinute")


def _hrv(access, start, end):
    return _series(access, "heart-rate-variability", start, end, "heartRateVariability",
                   "rootMeanSquareOfSuccessiveDifferencesMilliseconds")


def _kcal(access, start, end):
    """Actief verbrande energie; vraagt de activiteitstoestemming."""
    tijd = "active_energy_burned.interval.start_time"
    punten = _points(access, "active-energy-burned", f'{tijd} >= "{_iso(start)}" AND {tijd} < "{_iso(end)}"', 10000)
    return round(sum(float(p.get("activeEnergyBurned", {}).get("kcal", 0)) for p in punten)) or None


def _som(access, kind, veld, waarde, start, end):
    """Intervalmetingen binnen de sessie, opgeteld per soort hartslagzone ("" als die er niet is)."""
    tijd = kind.replace("-", "_") + ".interval.start_time"
    uit = {}
    for p in _points(access, kind, f'{tijd} >= "{_iso(start)}" AND {tijd} < "{_iso(end)}"', 10000):
        v = p.get(veld, {})
        zone = v.get("heartRateZone", "")
        uit[zone] = uit.get(zone, 0) + int(v.get(waarde) or 0)
    return uit


def _activiteit(access, dag, start, end):
    """De training die Fitbit zelf herkende en die met de sessie overlapt."""
    volgende = (datetime.fromisoformat(dag) + timedelta(days=1)).date().isoformat()
    tijd = "exercise.interval.civil_start_time"
    for p in _points(access, "exercise", f'{tijd} >= "{dag}" AND {tijd} < "{volgende}"', 25):
        v = p.get("exercise", {})
        i = v.get("interval", {})
        if i.get("startTime") and i.get("endTime") and _epoch(i["startTime"]) < end and _epoch(i["endTime"]) > start:
            m = v.get("metricsSummary", {})
            hoogte = _getal(m.get("elevationGainMillimeters"))
            return {"activiteit": v.get("displayName"), "act_kcal": _getal(m.get("caloriesKcal")),
                    "act_hr": _getal(m.get("averageHeartRateBeatsPerMinute")),
                    "hoogte": hoogte / 1000 if hoogte else None}
    return {}


def _sessie_extra(access, dag, start, end):
    uit = {}
    if stappen := _extra(_som, access, "steps", "steps", "count", start, end):
        uit["stappen"] = sum(stappen.values())
    if zones := _extra(_som, access, "active-zone-minutes", "activeZoneMinutes", "activeZoneMinutes", start, end):
        uit["zone_min"] = sum(zones.values())
        uit.update({f"zone_{nl}": zones[en] for nl, en in (("vet", "FAT_BURN"), ("cardio", "CARDIO"), ("piek", "PEAK")) if en in zones})
    uit.update(_extra(_activiteit, access, dag, start, end) or {})
    return {k: v for k, v in uit.items() if v is not None}


def _extra(haal, *args):
    """Extra gegevens: ontbreekt de toestemming of het gegeven, dan gaat de rest gewoon door."""
    try:
        return haal(*args)
    except (HealthError, KeyError, TypeError, ValueError):
        return None


def _fill_heart(db_path, user, access):
    """Hartslag bij de nachten en sessies van de laatste week; mislukt dit, dan blijft de rest staan."""
    since = (datetime.now(TZ) - timedelta(days=7)).date().isoformat()
    conn = sqlite3.connect(db_path, timeout=10)
    try:
        for dag, stages in conn.execute("SELECT dag, stages FROM gezondheid_dag WHERE gebruiker=? AND dag>=? AND stages IS NOT NULL", (user, since)).fetchall():
            s = json.loads(stages)
            if s:
                hr = _minutes(access, s[0][0], s[-1][1])
                with conn:
                    conn.execute("UPDATE gezondheid_dag SET hr=? WHERE gebruiker=? AND dag=?", (json.dumps(hr), user, dag))
                if hrv := _extra(_hrv, access, s[0][0], s[-1][1]):
                    with conn:
                        conn.execute("UPDATE gezondheid_dag SET hrv_reeks=? WHERE gebruiker=? AND dag=?", (json.dumps(hrv), user, dag))
        for entry, dag, van, tot in conn.execute("SELECT id, datum, start_tijd, eind_tijd FROM trainingen WHERE gebruiker=? AND datum>=? "
                                                 "AND start_tijd IS NOT NULL AND eind_tijd IS NOT NULL", (user, since)).fetchall():
            start = datetime.fromisoformat(f"{dag}T{van}").replace(tzinfo=TZ).timestamp()
            end = datetime.fromisoformat(f"{dag}T{tot}").replace(tzinfo=TZ).timestamp()
            end = end if end > start else end + 86400
            if kcal := _extra(_kcal, access, start, end):
                with conn:
                    conn.execute("UPDATE trainingen SET kcal=? WHERE id=?", (kcal, entry))
            hr = _minutes(access, start, end)
            if hr:
                with conn:
                    conn.execute("UPDATE trainingen SET hr=? WHERE id=?", (json.dumps(hr), entry))
            if hrv := _extra(_hrv, access, start, end):
                with conn:
                    conn.execute("UPDATE trainingen SET hrv_reeks=? WHERE id=?", (json.dumps(hrv), entry))
            if meer := _sessie_extra(access, dag, start, end):
                with conn:
                    conn.execute("UPDATE trainingen SET extra=? WHERE id=?", (json.dumps(meer), entry))
    except (HealthError, KeyError, TypeError, ValueError):
        pass
    finally:
        conn.close()


def fill_sleep(conn, user):
    """Gemeten slaap automatisch in de trainingen van die dag zetten; zonder meting blijft de invoer staan."""
    match = "FROM gezondheid_dag d WHERE d.gebruiker=trainingen.gebruiker AND d.dag=trainingen.datum AND d.slaap_min>0"
    conn.execute(f"UPDATE trainingen SET (slaap_uren, slaap_van, slaap_tot) = "
                 f"(SELECT round(d.slaap_min / 60.0, 2), d.slaap_van, d.slaap_tot {match}) "
                 f"WHERE gebruiker=? AND EXISTS (SELECT 1 {match})", (user,))


def _getal(v):
    return None if v is None else float(v)


def parse(rest, hrv, sleep, adem=(), spo2=(), temp=(), adem_fasen=()):
    """Zet de antwoorden van de API om naar een regel per dag."""
    days = {}
    for p in rest:
        v = p.get("dailyRestingHeartRate", {})
        if v.get("date") and v.get("beatsPerMinute"):
            days.setdefault(_date(v["date"]), {})["rust_hr"] = int(v["beatsPerMinute"])
    for p in hrv:
        v = p.get("dailyHeartRateVariability", {})
        if v.get("date") and v.get("averageHeartRateVariabilityMilliseconds"):
            days.setdefault(_date(v["date"]), {})["hrv"] = float(v["averageHeartRateVariabilityMilliseconds"])
    extra = {}  # dag -> alle overige metingen

    def bewaar(dag, **velden):
        extra.setdefault(dag, {}).update({k: n for k, v in velden.items() if (n := _getal(v)) is not None})

    for punten, sleutel, velden in (
            (hrv, "dailyHeartRateVariability", {"hrv_diep": "deepSleepRootMeanSquareOfSuccessiveDifferencesMilliseconds",
                                                "entropie": "entropy", "hr_nonrem": "nonRemHeartRateBeatsPerMinute"}),
            (adem, "dailyRespiratoryRate", {"adem": "breathsPerMinute"}),
            (spo2, "dailyOxygenSaturation", {"spo2": "averagePercentage", "spo2_min": "lowerBoundPercentage",
                                             "spo2_max": "upperBoundPercentage"}),
            (temp, "dailySleepTemperatureDerivations", {"temp": "nightlyTemperatureCelsius",
                                                        "temp_basis": "baselineTemperatureCelsius"})):
        for p in punten:
            v = p.get(sleutel, {})
            if v.get("date"):
                bewaar(_date(v["date"]), **{naam: v.get(veld) for naam, veld in velden.items()})
    for p in adem_fasen:
        v = p.get("respiratoryRateSleepSummary", {})
        t = v.get("sampleTime", {})
        if t.get("physicalTime"):
            dag = _wake_day({"endTime": t["physicalTime"], "endUtcOffset": t.get("utcOffset", "0s")})
            bewaar(dag, **{f"adem_{nl}": v.get(f"{en}SleepStats", {}).get("breathsPerMinute")
                           for nl, en in (("diep", "deep"), ("licht", "light"), ("rem", "rem"))})
    for p in sleep:
        v = p.get("sleep", {})
        summary = v.get("summary", {})
        asleep = int(summary.get("minutesAsleep") or 0)
        if not asleep or not v.get("interval", {}).get("endTime"):
            continue
        day = days.setdefault(_wake_day(v["interval"]), {})
        if asleep <= day.get("slaap_min", 0):  # dutjes: de langste slaap van de dag telt
            continue
        stages = {s.get("type"): int(s.get("minutes") or 0) for s in summary.get("stagesSummary", [])}
        day.update(slaap_min=asleep, slaap_van=_clock(v["interval"], "start"), slaap_tot=_clock(v["interval"], "end"), bed_min=int(summary.get("minutesInSleepPeriod") or 0) or None,
                   licht=stages.get("LIGHT"), diep=stages.get("DEEP"), rem=stages.get("REM"))
        blocks = sorted([_epoch(s["startTime"]), _epoch(s["endTime"]), s.get("type")]
                        for s in v.get("stages", []) if s.get("startTime") and s.get("endTime"))
        day["stages"] = json.dumps(blocks) if blocks else None
        awake = next((s for s in summary.get("stagesSummary", []) if s.get("type") == "AWAKE"), {})
        uit_bed = [_epoch(s["endTime"]) - _epoch(s["startTime"]) for s in v.get("outOfBedSegments", [])]
        bewaar(_wake_day(v["interval"]), inslapen=summary.get("minutesToFallAsleep"), wakker=summary.get("minutesAwake"),
               na_wakker=summary.get("minutesAfterWakeUp"), keer_wakker=awake.get("count"),
               kort_wakker=len(v["shortAwakenings"]) if "shortAwakenings" in v else None,
               uit_bed=round(sum(uit_bed) / 60) if uit_bed else None)
    for dag, velden in extra.items():
        if velden:
            days.setdefault(dag, {})["extra"] = json.dumps(velden)
    return days


COLUMNS = ("rust_hr", "hrv", "slaap_min", "bed_min", "licht", "diep", "rem", "slaap_van", "slaap_tot", "stages", "extra")


def _state(db_path, user, error):
    with sqlite3.connect(db_path, timeout=10) as conn:
        conn.execute("INSERT OR REPLACE INTO gezondheid_sync (gebruiker, tijd, fout) VALUES (?,?,?)",
                     (user, time.time(), error))
    conn.close()


def sync(db_path, user):
    """Haalt de laatste dagen op; geeft een melding terug."""
    with LOCK:
        try:
            access = _access(db_path, user)
            since = (datetime.now(timezone.utc) - timedelta(days=DAGEN)).date().isoformat()
            def haal(kind, filter_, size=1000):
                return _extra(lambda: list(_points(access, kind, filter_, size))) or []

            days = parse(
                _points(access, "daily-resting-heart-rate", f'daily_resting_heart_rate.date >= "{since}"', 1000),
                _points(access, "daily-heart-rate-variability", f'daily_heart_rate_variability.date >= "{since}"', 1000),
                _points(access, "sleep", f'sleep.interval.end_time >= "{since}T00:00:00Z"', 25),
                haal("daily-respiratory-rate", f'daily_respiratory_rate.date >= "{since}"'),
                haal("daily-oxygen-saturation", f'daily_oxygen_saturation.date >= "{since}"'),
                haal("daily-sleep-temperature-derivations", f'daily_sleep_temperature_derivations.date >= "{since}"'),
                haal("respiratory-rate-sleep-summary",
                     f'respiratory_rate_sleep_summary.sample_time.physical_time >= "{since}T00:00:00Z"'))
        except (HealthError, KeyError, TypeError, ValueError) as e:
            message = str(e) if isinstance(e, HealthError) else "Onverwacht antwoord van Google Health."
            _state(db_path, user, message)
            return message
        with sqlite3.connect(db_path, timeout=10) as conn:
            oud = conn.execute("SELECT hr, hrv_reeks, dag FROM gezondheid_dag WHERE gebruiker=? AND dag>=?", (user, since)).fetchall()
            conn.execute("DELETE FROM gezondheid_dag WHERE gebruiker=? AND dag>=?", (user, since))
            conn.executemany(
                f"INSERT OR REPLACE INTO gezondheid_dag (gebruiker, dag, {','.join(COLUMNS)}) "
                f"VALUES (?,?,{','.join('?' * len(COLUMNS))})",
                [(user, day, *(values.get(c) for c in COLUMNS)) for day, values in days.items()])
            conn.executemany("UPDATE gezondheid_dag SET hr=?, hrv_reeks=? WHERE gebruiker=? AND dag=?",
                             [(hr, reeks, user, dag) for hr, reeks, dag in oud])
            fill_sleep(conn, user)
        conn.close()
        _fill_heart(db_path, user, access)
        _state(db_path, user, None)
        return f"Bijgewerkt: {len(days)} dagen."


def sync_in_background(db_path, user):
    """Hooguit eens per kwartier, zonder de pagina te laten wachten."""
    if not tokens(db_path, user).get("refresh"):
        return
    conn = sqlite3.connect(db_path, timeout=10)
    row = conn.execute("SELECT tijd FROM gezondheid_sync WHERE gebruiker=?", (user,)).fetchone()
    conn.close()
    if row and time.time() - row[0] < 900:
        return
    _state(db_path, user, None)  # meteen markeren: niet twee keer starten
    threading.Thread(target=sync, args=(db_path, user), daemon=True).start()


def disconnect(db_path, user):
    saved = tokens(db_path, user)
    if saved.get("refresh"):
        try:
            _call(urllib.request.Request(REVOKE_URL, urllib.parse.urlencode({"token": saved["refresh"]}).encode()))
        except HealthError:
            pass
    try:
        os.remove(_file(db_path, f"google-health-{int(user)}.json"))
    except OSError:
        pass
    with sqlite3.connect(db_path, timeout=10) as conn:
        conn.execute("DELETE FROM gezondheid_dag WHERE gebruiker=?", (user,))
        conn.execute("DELETE FROM gezondheid_sync WHERE gebruiker=?", (user,))
    conn.close()
