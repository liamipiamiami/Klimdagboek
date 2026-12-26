"""Workouts in het logboek: kolom `oefeningen`, per workout een titelregel met ingesprongen beschrijving eronder.
Oude invoer (alleen regels) is zo vanzelf een titel zonder beschrijving."""


def lezen(tekst):
    """[(titel, beschrijving), ...]"""
    out = []
    for regel in (tekst or "").splitlines():
        if not regel.strip():
            continue
        if regel.startswith("  ") and out:
            out[-1][1].append(regel.strip())
        else:
            out.append((regel.strip(), []))
    return [(titel, "\n".join(body)) for titel, body in out]


def regels(titel, beschrijving):
    """De opslagregels van één workout; leeg als er niets is ingevuld."""
    titel = " ".join((titel or "").split())
    body = ["  " + r.strip() for r in (beschrijving or "").splitlines() if r.strip()]
    return [titel or "Workout", *body] if titel or body else []
