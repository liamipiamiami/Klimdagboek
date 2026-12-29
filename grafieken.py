"""Server-side SVG-grafieken (CSP staat geen inline scripts of styles toe)."""
import json
from datetime import datetime
from markupsafe import Markup, escape

ZONES = (30, 98, 120, 147)
FASEN = {"AWAKE": (0, "Wakker"), "REM": (1, "REM"), "LIGHT": (2, "Kern"), "DEEP": (3, "Diep")}


def zone(bpm, max_hr):
    return sum(bpm >= z for z in ZONES)


def _svg(h, label, parts, data=None):
    extra = f'data-graf="{escape(json.dumps(data))}" ' if data else ""
    return Markup(f'<svg class="graf" {extra}viewBox="0 0 320 {h}" role="img" aria-label="{escape(label)}">{"".join(parts)}</svg>')


def _text(x, y, text, anchor="start"):
    return f'<text x="{x:.0f}" y="{y:.0f}" text-anchor="{anchor}">{escape(text)}</text>'


def kromme(pts):
    """Vloeiende lijn door de punten, zoals een kaartgrafiek."""
    if len(pts) < 2:
        return ""
    if len(pts) == 2:
        return f"M{pts[0][0]:.1f},{pts[0][1]:.1f} L{pts[1][0]:.1f},{pts[1][1]:.1f}"
    delen = [f"M{pts[0][0]:.1f},{pts[0][1]:.1f}"]
    for i in range(len(pts) - 1):
        p0 = pts[i - 1] if i else pts[i]
        p1, p2 = pts[i], pts[i + 1]
        p3 = pts[i + 2] if i + 2 < len(pts) else p2
        c1 = (p1[0] + (p2[0] - p0[0]) / 6, p1[1] + (p2[1] - p0[1]) / 6)
        c2 = (p2[0] - (p3[0] - p1[0]) / 6, p2[1] - (p3[1] - p1[1]) / 6)
        delen.append(f"C{c1[0]:.1f},{c1[1]:.1f} {c2[0]:.1f},{c2[1]:.1f} {p2[0]:.1f},{p2[1]:.1f}")
    return "".join(delen)


def _hr(samples, start, end, x0, width, top, height, soort="hr", inzet=0):
    """Hartslaglijn met vlak eronder en eigen schaal rechts; een gat van 10 minuten breekt de lijn."""
    punten = [(t, v) for t, v in samples if start <= t <= end]
    if not punten:
        return []
    low, high = min(v for _, v in punten) - 5, max(v for _, v in punten) + 5
    onder = top + height
    stukken, stuk, vorige = [], [], None
    for t, v in punten:
        x = x0 + (t - start) / (end - start) * width
        y = top + (high - v) / (high - low) * height
        if vorige is None or t - vorige > 600:
            if stuk:
                stukken.append(stuk)
            stuk = [(x, y)]
        else:
            stuk.append((x, y))
        vorige = t
    if stuk:
        stukken.append(stuk)
    tekens = []
    for seg in stukken:
        d = kromme(seg)
        if len(seg) >= 2:
            # Vervagend vlak onder de lijn, zoals bij het sessieverloop
            tekens.append(
                f'<path class="{soort}-vlak" d="{d} L{seg[-1][0]:.1f},{onder:.1f} L{seg[0][0]:.1f},{onder:.1f} Z"/>'
            )
        tekens.append(f'<path class="{soort}-lijn" d="{d}"/>')
    return [f'<g class="{soort}">{"".join(tekens)}', _text(320, top + 8 + inzet, str(high), "end"),
            _text(320, top + height - inzet, str(low), "end"), "</g>"]


def _klok(t, tz):
    return datetime.fromtimestamp(t, tz).strftime("%H:%M")


def _duur(sec):
    minuten = round(sec / 60)
    return f"{minuten // 60} u {minuten % 60:02d}" if minuten >= 60 else f"{minuten} min"


def _schaal(punten, top, height):
    """[boven, hoogte, laag, hoog] van de hartslaglijn, voor het punt onder je vinger."""
    waarden = [v for _, v in punten]
    return [top, height, min(waarden) - 5, max(waarden) + 5] if waarden else None


def _data_hr(samples, start, end):
    return [[t, v] for t, v in samples if start <= t <= end]


def hypnogram(stages, samples, tz, hrv=()):
    """Slaapfasen zoals in Apple Gezondheid: per fase een rij, met de hartslag eroverheen."""
    if not stages:
        return ""
    start, end = stages[0][0], max(s[1] for s in stages)
    parts = [_text(0, 23 + row * 46, naam) + f'<line class="raster" x1="0" x2="292" y1="{36 + row * 46}" y2="{36 + row * 46}"/>'
             for row, naam in FASEN.values()]
    vorige = None
    for a, b, soort in stages:
        if soort not in FASEN:
            continue
        row = FASEN[soort][0]
        x, w = 44 + (a - start) / (end - start) * 248, max(1.5, (b - a) / (end - start) * 248)
        if vorige is not None and vorige != row:
            parts.append(f'<line class="raster" x1="{x:.1f}" x2="{x:.1f}" y1="{21 + vorige * 46}" y2="{21 + row * 46}"/>')
        parts.append(f'<rect class="s-{soort}" x="{x:.1f}" y="{8 + row * 46}" width="{w:.1f}" height="26" rx="3"/>')
        vorige = row
    parts += _hr(samples, start, end, 44, 248, 8, 166)
    parts += _hr(hrv, start, end, 44, 248, 8, 166, "hrv", 16)
    parts += [_text(44, 200, _klok(start, tz)), _text(292, 200, _klok(end, tz), "end")]
    punten = _data_hr(samples, start, end)
    geslapen = sum(b - a for a, b, s in stages if s in FASEN and s != "AWAKE")
    hrv_punten = _data_hr(hrv, start, end)
    data = {"van": start, "tot": end, "x": 44, "w": 248, "h": 186, "hr": punten, "hrv": hrv_punten,
            "schaal": _schaal(punten, 8, 166), "schaal_hrv": _schaal(hrv_punten, 8, 166) if hrv_punten else None,
            "kop": [_duur(geslapen), "Geslapen", f"{_klok(start, tz)} – {_klok(end, tz)}"],
            "delen": [[a, b, FASEN[s][1], "s-" + s] for a, b, s in stages if s in FASEN]}
    return _svg(206, "Slaapfasen en hartslag", parts, data)


def _fasen(tijdlijn, blokken, start, end, eigen=()):
    """De fasen uit de urenverdeling: [(key, van, tot, gemeten)].
    Klopt de live gelogde tijdlijn nog met de urenverdeling, dan de echte tijden; anders achter elkaar."""
    gelogd = {}
    for key, a, b in tijdlijn:
        gelogd[key] = gelogd.get(key, 0) + (b - a) / 60
    if tijdlijn and (not blokken or (gelogd.keys() == blokken.keys()
                                     and all(abs(gelogd[k] - m) <= 2 for k, m in blokken.items()))):
        if not eigen:
            return [(k, a, b, True) for k, a, b in tijdlijn]
        # zelf gesleepte volgorde: dezelfde duur per stuk, opnieuw achter elkaar gelegd
        uit, t = [], tijdlijn[0][1]
        for key, a, b in sorted(tijdlijn, key=lambda d: eigen.index(d[0]) if d[0] in eigen else len(eigen)):
            uit.append((key, t, t + b - a, True))
            t += b - a
        return uit
    volgorde = [k for k in dict.fromkeys([*eigen, *(k for k, _, _ in tijdlijn)]) if k in blokken]
    volgorde += [k for k in blokken if k not in volgorde]
    som = sum(blokken.values()) * 60
    krimp = min(1, (end - start) / som) if som else 1
    uit, t = [], start
    for key in volgorde:
        tot = t + blokken[key] * 60 * krimp
        uit.append((key, round(t), round(tot), False))
        t = tot
    return uit


def sessie(tijdlijn, samples, blokken, namen, max_hr, tz, begin=None, eind=None, volgorde=(), hrv=()):
    """Grafiek met fasenbalk, plus per fase de minuten, gemiddelde hartslag en zone.
    blokken: {key: minuten} uit de urenverdeling; begin/eind: tijdstippen van de sessie, als die bekend zijn."""
    if not tijdlijn and not samples and not blokken:
        return None
    tijden = [t for _, a, b in tijdlijn for t in (a, b)] + [t for t, _ in samples]
    tijden += [t for t in (begin, eind) if t is not None]
    relatief = not tijden                   # alleen minuten ingevuld, geen kloktijden
    start = min(tijden, default=0)
    end = max(max(tijden, default=0), start + max(60, sum(blokken.values()) * 60 if relatief else 0))
    fasen = _fasen(tijdlijn, blokken, start, end, list(volgorde))
    waarden = [v for _, v in samples]
    onder = 204 if samples else 0           # meer verticale ruimte voor de hartslaggrafiek
    top = onder + 12 if samples else 4
    parts = [f'<rect class="fase-leeg" x="0" y="{top}" width="276" height="22" rx="5"/>']
    schaal = None
    if samples:
        laag = min([round(max_hr * .5) - 10] + [v - 5 for v in waarden])
        hoog = max([max_hr] + [v + 5 for v in waarden])
        schaal = [8, 196, laag, hoog]
        y = lambda v: 8 + (hoog - v) / (hoog - laag) * 196
        parts.append('<rect class="stipvak" x="0" y="8" width="276" height="196"/>')
        zones_svg = []
        for z, bpm in enumerate(ZONES, 1):
            lijn = y(bpm)
            zones_svg.append(f'<line class="zonelijn z{z}" x1="0" x2="276" y1="{lijn:.1f}" y2="{lijn:.1f}"/>')
            zones_svg.append(_text(320, lijn - 2, f"{('Licht', 'Gemiddeld', 'Energiek', 'Piek')[z-1]}", "end"))
    kleur = {k: i % 7 for i, k in enumerate(namen)}      # elke fase een vaste kleur
    rijen, delen = {}, []
    for key, a, b, gemeten in fasen:
        x, w = (a - start) / (end - start) * 276, (b - a) / (end - start) * 276
        naam, nr = namen.get(key, key), kleur.get(key, 0)
        parts.append(f'<rect class="fase b{nr}" x="{x:.1f}" y="{top}" width="{max(1, w - 2):.1f}" height="22" rx="5"/>')
        if w > len(naam) * 6:
            parts.append(f'<text class="fasenaam" x="{x + w / 2:.0f}" y="{top + 15}" text-anchor="middle">{escape(naam)}</text>')
        delen.append([a, b, naam, f"b{nr}"])
        rij = rijen.setdefault(key, {"nr": nr, "naam": naam, "sec": 0, "hr": []})
        rij["sec"] += b - a
        if gemeten:                         # geschatte tijden krijgen geen hartslag
            rij["hr"] += [v for t, v in samples if a <= t <= b]
    regels = []
    for key, rij in rijen.items():
        gem = round(sum(rij["hr"]) / len(rij["hr"])) if rij["hr"] else None
        minuten = blokken.get(key) or max(1, round(rij["sec"] / 60))
        regels.append({"key": key, "nr": rij["nr"], "naam": rij["naam"], "min": minuten, "gem": gem,
                       "zone": zone(gem, max_hr) if gem else None})
    # Vloeiende hartslag: een vervagend vlak, de lijn in de vaste zonekleuren.
    if samples:
        stukken, stuk, vorige_t = [], [], None
        for t, v in samples:
            pt = ((t - start) / (end - start) * 276, y(v), zone(v, max_hr))
            if vorige_t is not None and t - vorige_t > 600:
                if len(stuk) >= 2:
                    stukken.append(stuk)
                stuk = [pt]
            else:
                stuk.append(pt)
            vorige_t = t
        if len(stuk) >= 2:
            stukken.append(stuk)
        vlakken, lijnen = [], []
        for stuk in stukken:
            xy = [(p[0], p[1]) for p in stuk]
            d = kromme(xy)
            vlakken.append(f'<path class="hr-vlak" d="{d} L{xy[-1][0]:.1f},204 L{xy[0][0]:.1f},204 Z"/>')
            run = [stuk[0]]
            for pt in stuk[1:]:
                if pt[2] != run[-1][2]:
                    run.append(pt)
                    lijnen.append(f'<path class="hr-lijn z{run[0][2]}" d="{kromme([(p[0], p[1]) for p in run])}"/>')
                    run = [pt]
                else:
                    run.append(pt)
            if len(run) >= 2:
                lijnen.append(f'<path class="hr-lijn z{run[0][2]}" d="{kromme([(p[0], p[1]) for p in run])}"/>')
        if vlakken:
            parts.append(f'<g class="hr">{"".join(vlakken)}</g>')
        parts += zones_svg
        if lijnen:
            parts.append(f'<g class="hr">{"".join(lijnen)}</g>')
    if samples and (lijn := _hr(hrv, start, end, 0, 276, 8, 196, "hrv")):
        parts += [lijn[0], lijn[-1]]        # zonder eigen schaal: rechts staan de zones al
    uren = f"{_klok(start, tz)} – {_klok(end, tz)}" if not relatief else "Geen tijden ingevuld"
    if not relatief:
        parts += [_text(0, top + 38, _klok(start, tz)), _text(276, top + 38, _klok(end, tz), "end")]
    per = [sum(zone(v, max_hr) == z for v in waarden) for z in range(6)]
    zones = [{"z": z, "pct": round(100 * n / len(samples))} for z, n in enumerate(per) if n] if samples else []
    hrv_punten = _data_hr(hrv, start, end) if hrv else []
    data = {"van": start, "tot": end, "x": 0, "w": 276, "h": top + 22, "hr": samples, "hrv": hrv_punten,
            "schaal": schaal, "schaal_hrv": _schaal(hrv_punten, 8, 196) if hrv_punten else None,
            "relatief": relatief, "kop": [_duur(end - start), "", ""], "delen": delen}
    geschat = any(not gemeten for *_, gemeten in fasen)
    return {"svg": _svg(top + (46 if not relatief else 26), "Fasen, hartslag en zones", parts, data),
            "rijen": regels, "zones": zones, "geschat": geschat and not volgorde}


def staven(label, waarden, eenheid):
    """waarden: [(dag, getal of None)]."""
    vol = [v for _, v in waarden if v]
    if not vol:
        return {"naam": label, "gem": None, "svg": ""}
    top, w = max(vol), 320 / len(waarden)
    parts = [f'<rect class="staaf" x="{i * w + w * .22:.1f}" y="{66 - v / top * 60:.1f}" width="{max(2, w * .56):.1f}" height="{v / top * 60:.1f}" rx="1.8"/>'
             for i, (_, v) in enumerate(waarden) if v]
    parts += [_text(0, 80, waarden[0][0]), _text(320, 80, waarden[-1][0], "end")]
    return {"naam": label, "gem": f"{sum(vol) / len(vol):.{1 if top < 20 else 0}f} {eenheid}", "svg": _svg(84, label, parts)}
