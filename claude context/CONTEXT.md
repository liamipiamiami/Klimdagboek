# Claude context: branch finished_app

Dit bestand bijwerken bij elke wijziging. Algemene projectgeschiedenis staat in `../AGENT_CONTEXT.md`.

## Uitgangspunt
- `finished_app` is gemaakt vanaf `main` (bevat PR #11, `iphone_app_hybride`).
- iPhone-app: WKWebView met de website, native Liquid Glass voor menubalk, timerknop en pop-ups.
- Standaardserver: https://klimdagboek.nblocks.nl (`ios/App/Config.swift`).

## Wensen van de eigenaar
1. Alle animaties weg.
2. Websitedata cachen zodat de app sneller laadt.
3. Glazen menubalk cleaner, zoals de iOS 26-tabbalk (donkere markering, lens bij vegen), met haptic feedback.
4. Context bijhouden in deze map.

## Gedaan (2026-12-23)
- Animaties: CSS-overgangen en keyframes verwijderd, `static/slide.js` weg, smooth scroll uit, SwiftUI-animaties en
  transitions weg, alerts zonder animatie. Onderaan `style.css` staat een vangnet: geen nieuwe animaties toevoegen.
  `data-slide`-attributen zijn blijven staan (`glas.css` selecteert erop).
- Cache (`app.py`, `headers`): bestanden met `?v=` een jaar, andere static een week, eigen foto's privé gecachet,
  pagina's blijven `no-store`. **Werkt pas als de server deze branch draait.**
- Menubalk: `ios/App/SysteemBalk.swift` is een echte `UITabBar`; haptics bij aanraken en vegen.
  De eigen SwiftUI-balk in `GlasBalk.swift` is verwijderd.
- Workflow bouwt ook `finished_app` en zet de IPA in release `iphone-finished`.

## Nog te controleren op een iPhone
- Uiterlijk en lens van de losse `UITabBar`, hoogte/afstand tot timerknop en sessieblad.
- Haptics (de rand van 21 pt in `SysteemBalk.voel` is een schatting).

## Gedaan (snelheid en menubalk)
- Menubalk wiebelde: de markering sprong na 0,4 s terug terwijl de nieuwe pagina nog laadde. `SysteemBalk` houdt nu
  het aangetikte tabblad vast (max 6 s), raakt de markering niet aan tijdens aanraken, en werkt alleen bij echte wijzigingen.
- Agenda-knop op de agenda scrolt naar vandaag in plaats van te herladen.
- Agendapagina rendert 13 maanden in plaats van 25.
- Niet op een iPhone of met Xcode getest.
