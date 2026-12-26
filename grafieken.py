"""Server-side SVG-grafieken (CSP staat geen inline scripts of styles toe)."""
import json
from datetime import datetime
from markupsafe import Markup, escape

ZONES = (.5, .6, .7, .8, .9)
FASEN = {"AWAKE": (0, "Wakker"), "REM": (1, "REM"), "LIGHT": (2, "Kern"), "DEEP": (3, "Diep")}


def zone(bpm, max_hr):
    return sum(bpm >= z * max_hr for z in ZONES)


def _svg(h, label, parts, data=None):
    extra = f'data-graf="{escape(json.dumps(data))}" ' if data else ""
    return Markup(f'<svg class="graf" {extra}viewBox="0 0 320 {h}" role="img" aria-label="{escape(label)}">{"".join(parts)}</svg>')


def _text(x, y, text, anchor="start"):
    return f'<text x="{x:.0f}" y="{y:.0f}" text-anchor="{anchor}">{escape(text)}</text>'


def _hr(samples, start, end, x0, width, top, height):
    """Hartslaglijn met eigen schaal rechts; een gat van 10 minuten breekt de lijn."""
    punten = [(t, v) for t, v in samples if start <= t <= end]
    if not punten:
        return []
    low, high = min(v for _, v in punten) - 5, max(v for _, v in punten) + 5
    d, vorige = "", None
    for t, v in punten:
        d += f'{"M" if vorige is None or t - vorige > 600 else "L"}{x0 + (t - start) / (end - start) * width:.1f},{top + (high - v) / (high - low) * height:.1f}'
        vorige = t
    return [f'<g class="hr"><path class="hr-lijn" d="{d}"/>', _text(320, top + 8, str(high), "end"), _text(320, top + height, str(low), "end"), "</g>"]


def _klok(t, tz):
    return datetime.fromtimestamp(t, tz).strftime("%H:%M")


def hypnogram(stages, samples, tz):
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
    parts += [_text(44, 200, _klok(start, tz)), _text(292, 200, _klok(end, tz), "end")]
    data = {"van": start, "tot": end, "x": 44, "w": 248, "h": 186, "hr": samples,
            "delen": [[a, b, FASEN[s][1]] for a, b, s in stages if s in FASEN]}
    return _svg(206, "Slaapfasen en hartslag", parts, data)


def sessie(tijdlijn, samples, namen, max_hr, tz):
    """Grafiek plus per onderdeel gemiddelde hartslag en zone."""
    if not tijdlijn and not samples:
        return None
    tijden = [t for _, a, b in tijdlijn for t in (a, b)] + [t for t, _ in samples]
    start, end = min(tijden), max(max(tijden), min(tijden) + 60)
    parts, rijen, delen = ['<rect class="fase-leeg" x="0" y="178" width="276" height="22" rx="5"/>'], [], []
    waarden = [v for _, v in samples]
    laag = min([round(max_hr * .5) - 10] + [v - 5 for v in waarden])
    hoog = max([max_hr] + [v + 5 for v in waarden])
    y = lambda v: 8 + (hoog - v) / (hoog - laag) * 164
    for z, deel in enumerate(ZONES, 1):
        lijn = y(deel * max_hr)
        parts.append(f'<line class="zonelijn z{z}" x1="0" x2="276" y1="{lijn:.1f}" y2="{lijn:.1f}"/>')
        parts.append(_text(320, lijn - 2, f"Z{z} {round(deel * max_hr)}", "end"))
    for nr, (key, a, b) in enumerate(tijdlijn):
        x, w = (a - start) / (end - start) * 276, (b - a) / (end - start) * 276
        naam = namen.get(key, key)
        parts.append(f'<rect class="fase b{nr % 6}" x="{x:.1f}" y="178" width="{max(1, w - 2):.1f}" height="22" rx="5"/>')
        parts.append(f'<text class="fasenaam" x="{x + w / 2:.0f}" y="193" text-anchor="middle">{escape(naam if w > len(naam) * 6 else str(nr + 1))}</text>')
        delen.append([a, b, naam])
        hr = [v for t, v in samples if a <= t <= b]
        gem = round(sum(hr) / len(hr)) if hr else None
        rijen.append({"nr": nr, "naam": naam, "min": max(1, round((b - a) / 60)), "gem": gem,
                      "zone": zone(gem, max_hr) if gem else None})
    d, vorige = "", None
    for t, v in samples:
        d += f'{"M" if vorige is None or t - vorige > 600 else "L"}{(t - start) / (end - start) * 276:.1f},{y(v):.1f}'
        vorige = t
    if d:
        parts.append(f'<g class="hr"><path class="hr-lijn" d="{d}"/></g>')
    parts += [_text(0, 216, _klok(start, tz)), _text(276, 216, _klok(end, tz), "end")]
    per = [sum(zone(v, max_hr) == z for _, v in samples) for z in range(6)]
    zones = [{"z": z, "pct": round(100 * n / len(samples))} for z, n in enumerate(per) if n] if samples else []
    return {"svg": _svg(224, "Onderdelen, hartslag en zones", parts,
                       {"van": start, "tot": end, "x": 0, "w": 276, "h": 200, "hr": samples, "delen": delen}), "rijen": rijen, "zones": zones}


def staven(label, waarden, eenheid):
    """waarden: [(dag, getal of None)]."""
    vol = [v for _, v in waarden if v]
    if not vol:
        return {"naam": label, "gem": None, "svg": ""}
    top, w = max(vol), 320 / len(waarden)
    parts = [f'<rect class="staaf" x="{i * w:.1f}" y="{66 - v / top * 60:.1f}" width="{max(1, w - 1.5):.1f}" height="{v / top * 60:.1f}" rx="1.5"/>'
             for i, (_, v) in enumerate(waarden) if v]
    parts += [_text(0, 80, waarden[0][0]), _text(320, 80, waarden[-1][0], "end")]
    return {"naam": label, "gem": f"{sum(vol) / len(vol):.{1 if top < 20 else 0}f} {eenheid}", "svg": _svg(84, label, parts)}
