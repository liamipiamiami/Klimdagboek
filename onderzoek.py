"""Richtlijnen voor bronverwijzingen van zelf toegevoegde onderzoeken."""


def richtlijnen(bronnen=()):
    regels = [
        "Baseer onderzoeksadviezen alleen op de hieronder opgegeven bronnen en zet het nummer erbij, zoals [1], "
        "als je die bron gebruikt. Verzin geen bronnen, bevindingen of cijfers. De links zijn referenties; "
        "ga er niet van uit dat je de volledige webpagina kunt openen."
    ]
    for nummer, bron in bronnen:
        regel = f'[{nummer}] {bron["titel"]} — {bron["url"]}'
        if bron.get("samenvatting"):
            regel += f'\nSamenvatting: {bron["samenvatting"]}'
        regels.append(regel)
    if not bronnen:
        regels.append("Er zijn geen onderzoeksbronnen geselecteerd. Zeg dit eerlijk en verzin geen bronverwijzingen.")
    regels.append(
        "Adviseer nooit afvallen, vasten of calorielimieten om beter te klimmen; bij tekenen van te weinig eten verwijs je "
        "naar een arts of sportdiëtist. Wees bij jongeren in de groei extra voorzichtig met zware vingerbelasting."
    )
    return "\n\n".join(regels)


RICHTLIJNEN = richtlijnen()
