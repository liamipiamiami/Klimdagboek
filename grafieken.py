"""Server-side SVG-grafieken (CSP staat geen inline scripts of styles toe)."""
from datetime import datetime
from markupsafe import Markup, escape

ZONES = (.5, .6, .7, .8, .9)
FASEN = {"AWAKE": (0, "Wakker"), "REM": (1, "REM"), "LIGHT": (2, "Kern"), "DEEP": (3, "Diep")}


def zone(bpm, max_hr):
    return sum(bpm >= z * max_hr for z in ZONES)


def _svg(h, label, parts):
    return Markup(f'<svg class="graf" viewBox="0 0 320 {h}" role="img" aria-label="{escape(label)}">{"".join(parts)}</svg>')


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
    parts = [_text(0, 20 + row * 32, naam) + f'<line class="raster" x1="0" x2="292" y1="{30 + row * 32}" y2="{30 + row * 32}"/>'
             for row, naam in FASEN.values()]
    vorige = None
    for a, b, soort in stages:
        if soort not in FASEN:
            continue
        row = FASEN[soort][0]
        x, w = 44 + (a - start) / (end - start) * 248, max(1.5, (b - a) / (end - start) * 248)
        if vorige is not None and vorige != row:
            parts.append(f'<line class="raster" x1="{x:.1f}" x2="{x:.1f}" y1="{17 + vorige * 32}" y2="{17 + row * 32}"/>')
        parts.append(f'<rect class="s-{soort}" x="{x:.1f}" y="{8 + row * 32}" width="{w:.1f}" height="18" rx="3"/>')
        vorige = row
    parts += _hr(samples, start, end, 44, 248, 8, 114)
    parts += [_text(44, 144, _klok(start, tz)), _text(292, 144, _klok(end, tz), "end")]
    return _svg(150, "Slaapfasen en hartslag", parts)


def sessie(tijdlijn, samples, namen, max_hr, tz):
    """Grafiek plus per onderdeel gemiddelde hartslag en zone."""
    if not tijdlijn and not samples:
        return None
    tijden = [t for _, a, b in tijdlijn for t in (a, b)] + [t for t, _ in samples]
    start, end = min(tijden), max(max(tijden), min(tijden) + 60)
    parts, rijen = [], []
    for nr, (key, a, b) in enumerate(tijdlijn):
        x, w = (a - start) / (end - start) * 292, (b - a) / (end - start) * 292
        parts.append(f'<rect class="band b{nr % 6}" x="{x:.1f}" y="4" width="{w:.1f}" height="112"/>')
        parts.append(_text(x + 3, 14, str(nr + 1)))
        hr = [v for t, v in samples if a <= t <= b]
        gem = round(sum(hr) / len(hr)) if hr else None
        rijen.append({"nr": nr, "naam": namen.get(key, key), "min": max(1, round((b - a) / 60)), "gem": gem,
                      "zone": zone(gem, max_hr) if gem else None})
    parts += _hr(samples, start, end, 0, 292, 20, 96)
    parts += [_text(0, 132, _klok(start, tz)), _text(292, 132, _klok(end, tz), "end")]
    per = [sum(zone(v, max_hr) == z for _, v in samples) for z in range(6)]
    zones = [{"z": z, "pct": round(100 * n / len(samples))} for z, n in enumerate(per) if n] if samples else []
    return {"svg": _svg(138, "Onderdelen en hartslag", parts), "rijen": rijen, "zones": zones}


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
