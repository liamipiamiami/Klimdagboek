"""Onderzoek waar de coach op steunt; dezelfde lijst staat op de pagina /onderzoek."""

BRONNEN = [
    {"titel": "Effects of climbing- and resistance-training on climbing-specific performance",
     "wie": "Stien e.a., Biology of Sport, 2023",
     "url": "https://pmc.ncbi.nlm.nih.gov/articles/PMC9806751/",
     "kern": "Kracht- en vingertraining verbeterde klimgerichte tests meer dan alleen klimmen, ook vingerkracht en uithouding.",
     "beperking": "5 studies, 110 klimmers, kort (4 tot 10 weken), vooral mannen."},
    {"titel": "Training composition and finger injuries in sport climbing",
     "wie": "Schöffl e.a., Frontiers in Sports and Active Living, 2026",
     "url": "https://pmc.ncbi.nlm.nih.gov/articles/PMC13793008/",
     "kern": "Ongeveer twee derde van de vingerblessures kwam door langdurige overbelasting; boulderen kwam vaker voor dan touwklimmen. Campusboard hing samen met meer lumbricaalscheuren.",
     "beperking": "Alleen geblesseerde klimmers, dus geen oorzaak en gevolg."},
    {"titel": "Epidemiology of Musculoskeletal Injuries Among Climbers",
     "wie": "Zieliński e.a., J Funct Morphol Kinesiol, 2025",
     "url": "https://pmc.ncbi.nlm.nih.gov/articles/PMC12821603/",
     "kern": "Bij volwassenen zijn overbelastingsblessures (vingers, schouders) vaak de grootste groep; bij jongeren komen stressletsels rond de groeischijf voor.",
     "beperking": "Slechts 7 studies, die het niet allemaal eens zijn."},
    {"titel": "How much is too much? IOC consensus statement on load in sport and risk of injury",
     "wie": "Soligard e.a., British Journal of Sports Medicine, 2016",
     "url": "https://pubmed.ncbi.nlm.nih.gov/27535989/",
     "kern": "Slecht gedoseerde belasting, zoals snelle veranderingen, is een belangrijk blessurerisico. Houd belasting en welzijn bij.",
     "beperking": "Consensus over sport in het algemeen, niet specifiek klimmen."},
    {"titel": "Sleep and the athlete: narrative review and 2021 expert consensus recommendations",
     "wie": "Walsh e.a., British Journal of Sports Medicine, 2021",
     "url": "https://researchonline.ljmu.ac.uk/id/eprint/16297/",
     "kern": "Stem slaapbehoefte af op de persoon in plaats van iedereen dezelfde 7 tot 9 uur voor te schrijven.",
     "beperking": "Overzicht en expertmening, niet specifiek klimmen."},
    {"titel": "ISSN position stand: caffeine and exercise performance",
     "wie": "Guest e.a., J Int Soc Sports Nutr, 2021",
     "url": "https://pmc.ncbi.nlm.nih.gov/articles/PMC7777221/",
     "kern": "3 tot 6 mg per kg, ongeveer een uur vooraf, kan prestaties verbeteren. Hoge doses geven veel bijwerkingen; cafeïne kan slaap en onrust verergeren.",
     "beperking": "Niet specifiek klimmen; de reactie verschilt per persoon."},
]

def richtlijnen(geselecteerd=None):
    """Maak de AI-richtlijnen met stabiele bronnummering."""
    geselecteerd = set(range(1, len(BRONNEN) + 1) if geselecteerd is None else geselecteerd)
    bronnen = [f'[{n}] {b["wie"]}: {b["kern"]} Beperking: {b["beperking"]}'
               for n, b in enumerate(BRONNEN, 1) if n in geselecteerd]
    return (
        "Baseer je adviezen op onderstaand onderzoek en zet het nummer erachter, zoals [2], alleen als je er echt op steunt. "
        "Verzin geen andere bronnen of cijfers en zeg het als iets praktijkervaring is in plaats van onderzoek.\n"
        + ("\n".join(bronnen) if bronnen else "Er zijn geen onderzoeksbronnen geselecteerd.")
        + "\nAdviseer nooit afvallen, vasten of calorielimieten om beter te klimmen; bij tekenen van te weinig eten verwijs je "
          "naar een arts of sportdiëtist. Wees bij jongeren in de groei extra voorzichtig met zware vingerbelasting."
    )


RICHTLIJNEN = richtlijnen()
