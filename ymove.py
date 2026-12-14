"""Oefeningen van ymove.app. De sleutel blijft op de server; video-links (48 uur geldig) bewaren we niet."""
import json, os, time, urllib.error, urllib.parse, urllib.request

BASIS = "https://exercise-api.ymove.app/api/v2"
SPIEREN = [("chest", "Borst"), ("back", "Rug"), ("shoulders", "Schouders"), ("biceps", "Biceps"),
           ("triceps", "Triceps"), ("forearms", "Onderarmen"), ("core", "Core"), ("quads", "Bovenbenen"),
           ("hamstrings", "Hamstrings"), ("glutes", "Billen"), ("calves", "Kuiten"), ("neck", "Nek"),
           ("full_body", "Hele lichaam"), ("cardio", "Cardio")]
_cache = {}  # alleen lijsten zonder video, 10 minuten


def _pad(db_path):
    return os.path.join(os.path.dirname(os.path.abspath(db_path)), "ymove.json")


def sleutel(db_path):
    try:
        with open(_pad(db_path)) as f:
            return json.load(f).get("key", "")
    except (OSError, ValueError, AttributeError):
        return ""


def bewaar_sleutel(db_path, key):
    _cache.clear()
    if not key:
        if os.path.exists(_pad(db_path)):
            os.remove(_pad(db_path))
        return
    with os.fdopen(os.open(_pad(db_path), os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600), "w") as f:
        json.dump({"key": key}, f)


def _haal(db_path, pad, params):
    url = f"{BASIS}{pad}?{urllib.parse.urlencode(params)}"
    req = urllib.request.Request(url, headers={"X-API-Key": sleutel(db_path), "User-Agent": "Klimdagboek/1.0",
                                               "Accept": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=20) as res:
            return json.load(res)
    except urllib.error.HTTPError as e:
        if e.code in (401, 403):
            raise RuntimeError("ymove weigert de sleutel. Controleer hem bij Instellingen.")
        if e.code == 429:
            raise RuntimeError("De limiet van ymove is even bereikt. Probeer het straks opnieuw.")
        raise RuntimeError(f"ymove gaf fout {e.code}.")
    except (OSError, ValueError):
        raise RuntimeError("ymove is nu niet bereikbaar.")


def _https(url):
    return url if isinstance(url, str) and url.startswith("https://") else None


def _oefening(e):
    vertaald = e.get("translation") if isinstance(e.get("translation"), dict) else {}
    spier = str(e.get("muscleGroup") or "")
    materiaal = e.get("equipment")
    if isinstance(materiaal, list):
        materiaal = ", ".join(map(str, materiaal))
    return {"id": str(e["id"]), "naam": str(vertaald.get("title") or e["title"])[:80],
            "info": " · ".join(x for x in (dict(SPIEREN).get(spier, spier), str(materiaal or "").replace("_", " ")) if x),
            "foto": _https(e.get("thumbnailUrl")), "video": bool(e.get("hasVideo"))}


def lijst(db_path, spier, zoek, pagina):
    params = {"page": pagina, "pageSize": 20, "lang": "nl"}
    if spier in dict(SPIEREN):
        params["muscleGroup"] = spier
    if zoek:
        params["search"] = zoek
    sleutel_cache = tuple(sorted(params.items()))
    oud = _cache.get(sleutel_cache)
    if oud and time.time() - oud[0] < 600:
        return oud[1]
    data = _haal(db_path, "/exercises", params)
    try:
        uit = {"items": [_oefening(e) for e in data["data"]],
               "meer": pagina < int((data.get("pagination") or {}).get("totalPages") or 1)}
    except (KeyError, TypeError, ValueError):
        raise RuntimeError("Onverwacht antwoord van ymove.")
    if len(_cache) > 200:
        _cache.clear()
    _cache[sleutel_cache] = (time.time(), uit)
    return uit


def detail(db_path, oefening_id):
    """Uitleg en video van één oefening; pas opgehaald als je erop tikt (dat telt bij ymove mee)."""
    data = _haal(db_path, f"/exercises/{urllib.parse.quote(oefening_id, safe='')}", {"lang": "nl"})
    try:
        e = data["data"]
        vertaald = e.get("translation") if isinstance(e.get("translation"), dict) else {}
        uitleg = vertaald.get("instructions") or e.get("instructions") or e.get("description") or []
        uitleg = [str(x)[:600] for x in (uitleg if isinstance(uitleg, list) else [uitleg]) if x][:20]
        videos = [v for v in e.get("videos") or [] if isinstance(v, dict)]
        videos.sort(key=lambda v: not v.get("isPrimary"))
        video = _https(e.get("videoUrl")) or next((u for v in videos if (u := _https(v.get("videoUrl")))), None)
        return {"uitleg": uitleg, "video": video, "foto": _https(e.get("thumbnailUrl"))}
    except (KeyError, TypeError, AttributeError):
        raise RuntimeError("Onverwacht antwoord van ymove.")
