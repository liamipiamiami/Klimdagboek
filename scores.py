"""Slaapscore en herstelscore, naar het model van Garmin (eigen schatting, niet Garmins formule)."""
import json
from datetime import date, timedelta
from statistics import mean, median, pstdev

KALIBRATIE = 30          # nachten met HRV en dagen training voordat je eigen basislijn telt
VENSTER = 60             # de basislijn kijkt zoveel dagen terug
SLAAP_DOEL = 480         # 8 uur
FASE_DOEL = 270          # 4,5 uur diep + REM samen


def _klem(x):
    return min(max(x, 0), 1)


def _voor(rows, dag, dagen):
    """Rijen van de `dagen` dagen vóór `dag` (dag zelf niet)."""
    van = (date.fromisoformat(dag) - timedelta(days=dagen)).isoformat()
    return [r for r in rows if van <= r["dag"] < dag]


def basislijn(rows, dag, key):
    """(gemiddelde, spreiding, aantal nachten); gemiddelde is None zolang er niet genoeg nachten zijn."""
    waarden = [r[key] for r in _voor(rows, dag, VENSTER) if r[key]]
    if len(waarden) < KALIBRATIE:
        return None, None, len(waarden)
    return mean(waarden), pstdev(waarden), len(waarden)


def _bedtijd(tekst):
    uur, minuut = map(int, tekst.split(":"))
    return (uur * 60 + minuut + 720) % 1440      # rond middernacht geen sprong


def slaapscore(r, rows):
    """0-100. 100 kan alleen met 8 u slaap, 4,5 u diep+REM, gekalibreerde goede HRV, weinig wakker,
    normale rusthartslag en een vaste bedtijd."""
    if not all(r[k] for k in ("slaap_min", "bed_min", "diep", "rem")):
        return None
    duur = _klem(r["slaap_min"] / SLAAP_DOEL) ** 2.5
    fasen = _klem((r["diep"] + r["rem"]) / FASE_DOEL) ** 2
    basis, sd, _ = basislijn(rows, r["dag"], "hrv")
    kalibratie = basis is None or not r["hrv"]
    hrv = .5 if kalibratie else _klem(1 + ((r["hrv"] - basis) / max(sd, basis * .08) + .5) / 2)
    rustig = _klem((r["slaap_min"] / r["bed_min"] - .75) / .17)
    rust_basis = basislijn(rows, r["dag"], "rust_hr")[0]
    hart = .5 if rust_basis is None or not r["rust_hr"] else _klem(1 - (r["rust_hr"] - rust_basis - 1) / 7)
    tijden = [_bedtijd(n["slaap_van"]) for n in _voor(rows, r["dag"], 7) if n["slaap_van"]]
    vast = .5 if len(tijden) < 3 or not r["slaap_van"] else _klem(1 - (abs(_bedtijd(r["slaap_van"]) - median(tijden)) - 30) / 120)
    score = int(35 * duur + 30 * fasen + 15 * hrv + 10 * rustig + 5 * hart + 5 * vast + 1e-9)
    return min(score, 90) if kalibratie else score


def slaapscore_uitleg(r, rows):
    """Korte, controleerbare uitleg van de onderdelen die de geschatte slaapscore bepalen."""
    if slaapscore(r, rows) is None:
        return []
    duur = r["slaap_min"]
    fasen = (r["diep"] or 0) + (r["rem"] or 0)
    efficiency = round(100 * duur / r["bed_min"]) if r["bed_min"] else None
    hrv_basis, _, hrv_n = basislijn(rows, r["dag"], "hrv")
    rust_basis, _, _ = basislijn(rows, r["dag"], "rust_hr")
    tijden = [_bedtijd(n["slaap_van"]) for n in _voor(rows, r["dag"], 7) if n["slaap_van"]]
    vast = len(tijden) >= 3 and bool(r.get("slaap_van"))
    return [
        f"Slaapduur (35%): {duur // 60} u {duur % 60:02d} min; doel is 8 uur.",
        f"Diep + REM (30%): {fasen // 60} u {fasen % 60:02d} min; doel is samen 4,5 uur.",
        f"HRV (15%): {'basislijn nog niet gekalibreerd (' + str(hrv_n) + '/30 nachten)' if hrv_basis is None else 'vergeleken met je persoonlijke basislijn'}.",
        f"Slaapefficiëntie (10%): {efficiency if efficiency is not None else '–'}% van de tijd in bed.",
        f"Rusthartslag (5%): {'persoonlijke basislijn nog niet beschikbaar' if rust_basis is None or not r.get('rust_hr') else str(r['rust_hr']) + ' bpm, vergeleken met je basislijn'}.",
        f"Regelmaat (5%): {'nog te weinig bedtijden om te vergelijken' if not vast else 'vergeleken met je bedtijd van de afgelopen 7 dagen'}.",
    ]


def belasting(entry, max_hr):
    """Trainingsbelasting van één sessie: met hartslag per zone, anders duur maal intensiteit."""
    if entry["type"] == "Rust":
        return 0
    duur = entry["duur_min"] or 0
    hr = json.loads(entry["hr"]) if entry["hr"] else []
    if hr and duur:
        gewicht = (.5, 1, 1.5, 2.5, 3.5, 4.5)
        return duur * mean(gewicht[sum(v >= z * max_hr for z in (.5, .6, .7, .8, .9))] for _, v in hr)
    return duur * (.6 + entry["intensiteit"] / 4 if entry["intensiteit"] else 1.8)


def gewend(per, dag):
    """(normale sessiebelasting van de afgelopen tijd, dagen sinds je eerste training).
    De belasting is None zolang er geen 30 dagen (en minstens 4 sessies) zijn."""
    eerder = {d: b for d, b in per.items() if b and d < dag.isoformat()}
    dagen = (dag - date.fromisoformat(min(eerder))).days if eerder else 0
    recent = [b for d, b in eerder.items() if d >= (dag - timedelta(VENSTER)).isoformat()]
    if dagen < KALIBRATIE or len(recent) < 4:
        return None, min(dagen, KALIBRATIE)
    return median(recent), KALIBRATIE


def herstel(dag, nachten, trainingen, max_hr):
    """Herstelscore voor `dag` (date), zoals Garmins trainingsgereedheid. None zonder metingen."""
    sleutel = dag.isoformat()
    per_dag = {r["dag"]: r for r in nachten}
    nacht = per_dag.get(sleutel)
    delen = []                                       # (naam, fractie, gewicht, uitleg)
    score_nacht = slaapscore(nacht, nachten) if nacht else None
    if score_nacht is not None:
        delen.append(("Slaap vannacht", _klem((score_nacht - 30) / 65), 25, f"{score_nacht}/100"))
    recent = [s for i in range(3) if (n := per_dag.get((dag - timedelta(i)).isoformat()))
              and (s := slaapscore(n, nachten)) is not None]
    if recent:
        delen.append(("Slaap 3 nachten", _klem((mean(recent) - 30) / 65), 15, f"gem. {round(mean(recent))}"))
    morgen = (dag + timedelta(1)).isoformat()
    hrv7 = [r["hrv"] for r in _voor(nachten, morgen, 7) if r["hrv"]]
    basis, sd, aantal = basislijn(nachten, (dag - timedelta(6)).isoformat(), "hrv")
    if basis is None:
        basis, sd, aantal = basislijn(nachten, sleutel, "hrv")
    if hrv7 and basis is not None:
        z = (mean(hrv7) - basis) / max(sd, basis * .08)
        delen.append(("HRV 7 dagen", _klem(1 + (z + .5) / 2), 20,
                      "in balans" if z >= -.5 else "iets laag" if z >= -1.5 else "laag"))
    rust_basis = basislijn(nachten, sleutel, "rust_hr")[0]
    if nacht and nacht["rust_hr"] and rust_basis is not None:
        verschil = round(nacht["rust_hr"] - rust_basis)
        delen.append(("Rusthartslag", _klem(1 - (verschil - 1) / 7), 10, f"{verschil:+d} bpm"))
    if not delen:
        return None                                  # zonder metingen geen score op alleen training
    per = {}
    for e in trainingen:
        if not e["concept"]:
            per[e["datum"]] = per.get(e["datum"], 0) + belasting(e, max_hr)
    last = lambda i: per.get((dag - timedelta(i)).isoformat(), 0)
    normaal, trainingsdagen = gewend(per, dag)
    if normaal:                                      # pas na de kalibratie weten we wat zwaar is voor jou
        vers = sum(f * last(i) for i, f in enumerate((1, .8, .5, .3))) / normaal
        fractie = _klem(1 - (vers - .3) / 2.3)
        week = sum(map(last, range(7)))
        gewoon = sum(map(last, range(7, VENSTER))) / (min(VENSTER, (dag - date.fromisoformat(min(per))).days + 1) - 7) * 7
        if gewoon and week > 1.3 * gewoon:           # deze week veel meer dan gewend
            fractie = _klem(fractie - min(.3, week / gewoon - 1.3))
        zwaarte = "licht" if fractie > .8 else "stevig" if fractie > .45 else "zwaar"
        delen.append(("Training laatste dagen", fractie, 30, f"{zwaarte} voor jou"))
    score = round(100 * sum(f * g for _, f, g, _ in delen) / sum(g for _, _, g, _ in delen))
    if score_nacht is not None and score_nacht < 40:
        score = min(score, 49)
    hrv_nachten = basislijn(nachten, morgen, "hrv")[2]
    if basis is None or not normaal:
        score = min(score, 90)
    niveau, kleur = next((n, k) for grens, n, k in ((95, "Uitstekend", "top"), (75, "Hoog", "hoog"), (50, "Redelijk", "midden"),
                                                     (25, "Laag", "laag"), (0, "Slecht", "slecht")) if score >= grens)
    return {"score": score, "niveau": niveau, "kleur": kleur,
            "delen": [{"naam": n, "uitleg": u, "pct": round(100 * f)} for n, f, _, u in delen],
            "kalibratie": None if basis is not None and normaal else
            f"{min(hrv_nachten, KALIBRATIE)}/{KALIBRATIE} nachten, {trainingsdagen}/{KALIBRATIE} dagen training"}
