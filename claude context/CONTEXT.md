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

## Branch fitbit_support (vanaf finished_app, 2026-12-25)
Wens eigenaar: timer uit het ontwerp "KlimAgenda" (kleuren van de app, niet van het ontwerp), Fitbit Air via Google
Health; menubalk Vandaag (links) / Agenda / Gezondheid (rechts); oefeningenpagina voorlopig geschrapt.
Deze branch hoort hier dezelfde werkafspraak te houden: dit bestand bij elke wijziging bijwerken.

### Gedaan
- `/vandaag` (`templates/vandaag.html`, `static/vandaag.js`): sessietimer, hartslaggrafiek, onderdelen loggen, stoppen,
  slaap van vandaag, boulders, voeding. `/` zonder parameters stuurt hierheen.
- De oude timer (knop op de agenda, native timerknop) en de twee zwevende knoppen op de agenda zijn weg. Een training
  los toevoegen: tik op een dag. Opslag en vragenlijst (`kd-sessie-<id>`, `/sessie/bijwerken`) zijn ongewijzigd.
- `/workouts` en de routines bestaan nog, maar staan niet meer in de menubalk.
- `/gezondheid` (7/30/90 dagen): herstel, trainingsbelasting, boulders per graad.
- Google Health (`google_health.py`, `/gezondheid/koppelen`): OAuth + PKCE, alleen lezen; rusthartslag, HRV en slaap in
  `gezondheid_dag`. Tokens in `google-health-<id>.json` naast de database. Verbinden moet in Safari (niet in de app).
- Live hartslag: `ios/App/HartslagManager.swift` (Bluetooth 0x180D), brug `kind: 'hartslag'` en `window.kdHartslag`.
  De gestippelde lijn is het gemiddelde van de sessie. Metingen blijven alleen in het geheugen van de app.
- Workflow bouwt `fitbit_support` naar release `iphone-fitbit`.
- Tests: `tests/test_gezondheid.py`.

### Nog te doen / niet getest
- Niet getest op een iPhone, met een echte Fitbit Air of met een echt Google-account.
- Server moet op deze branch staan en de beheerder moet client-ID en secret invullen.
- Google-app in teststand: verbinding verloopt waarschijnlijk elke 7 dagen.

## Afwerking Vandaag (2026-12-26, branch fitbit_support)
Wensen eigenaar: app veel gepolijster; vragenlijst weg; alles invulbaar op de timerpagina; betere hartslaggrafiek;
slaap automatisch per dag (behalve zonder data). Dit bestand bij elke wijziging bijwerken.
- `/vragenlijst`, `vragenlijst.html` en `vragen.js` zijn verwijderd (beschrijvingen hierboven zijn verouderd).
- `templates/velden.html`: gedeeld trainingsformulier (agenda en Vandaag). Vandaag slaat vanzelf op via `/vandaag/opslaan`.
- Stop sessie: `/sessie/<id>/klaar` legt tijden en onderdelen vast en voegt losse workouts samen.
- Slaap: `google_health.fill_sleep` overschrijft slaaptijden van trainingen met de meting; zonder meting handmatig.
  `gezondheid_dag` heeft nu `slaap_van`/`slaap_tot`.
- Grafiek: vloeiende lijn met vlak, assen, gemiddelde en huidig punt. Stijlen onderaan `style.css` (app-kleuren).
- Niet getest op een iPhone, met een echte Fitbit Air of Google-account.

## Opschonen (2026-12-26, branch fitbit_support)
Wens eigenaar: geen eigen liquid glass, schaduwen of kleurverlopen op de website (alleen het native iOS-glas);
niet opnieuw toevoegen. Dit bestand bij elke wijziging bijwerken.
- `glas.css` bevat alleen nog vlakke stijlen en de `html.native`-regels; `style.css` zonder blur, glow en verlopen.
- Timerkaart op Vandaag volgt het ontwerp (alleen de timer/hartslag); fasenbalk onder de grafiek is weg.
- Logboek op Vandaag heeft tabbladen: Klimmen, Slaap & eten, Gevoel.
- Gezondheid: nieuwe slaapkaart, trainingsbelasting als lijst, hoogste graad bovenaan.
- Slaapscore is een eigen schatting (`sleep_score` in `app.py`): de Google Health API geeft die van Fitbit niet.
- Vanaf 2026-12-29 gelden schaduwen wél weer, in plaats van randen. Zie "Thema Solar Dusk".
  Duur 50, diep+REM 25, efficiëntie 25.
- Niet getest op een iPhone.

## Timer, grafieken en Data-knop (2026-12-26, branch fitbit_support)
Wensen eigenaar: timerkaart alleen de timer; (ont)koppelen van de band bij Account naast Google Health; slaapverdeling zoals
Apple Gezondheid met hartslag erover; Gezondheid met Gemiddeld (grafieken) en Vandaag (alle data); grote Data-knop op elke
pagina; Log onderdeel als meerkeuze, keuzes in instellingen; sessieverloop met onderdelen, hartslag en zones.
- `grafieken.py`: server-side SVG (hypnogram, sessie, staven). Live sessiegrafiek in `static/vandaag.js`.
- `static/band.js` op Account: hartslagband koppelen/ontkoppelen (alleen in de app).
- `/data` (`invoer.py`, `templates/data.html`): AI verdeelt vrije tekst over de training van vandaag en vult tekst aan.
- Tabel `voorkeuren` (onderdelen, max_hr); Instellingen → Uiterlijk → Training. Zones: 50/60/70/80/90% van max (standaard 190).
- Nieuwe kolommen: `gezondheid_dag.stages/hr`, `trainingen.tijdlijn/hr`. Google Health `heart-rate` en slaapfasen,
  hartslag voor de laatste 7 dagen. `HartslagManager` stuurt 120 vakken (nieuwe app-build nodig).
- Niet getest op een iPhone, met een echte Fitbit Air, Google-account of AI-sleutel.

## Data-knop, Live Activity (2026-12-26, branch fitbit_support)
Wensen eigenaar: sessieverloop pas NA de afgeronde sessie; "Verstreken tijd" weg; Data-knop als vierkante Liquid Glass-knop
met berichticoon in de hoek die uitrekt tot tekstvak, Enter verstuurt met haptics; live hartslag en onderdelen loggen in
de Live Activity.
- Vandaag heeft geen live hartslaggrafiek meer; `session_chart` geeft niets voor een concept-sessie.
- `ios/App/DataKnop.swift` (native glas); in de browser een vlakke versie (geen eigen glas op de website). Beide gaan via
  `window.kdData` (app.js) naar `/data`, dat bij `Accept: application/json` JSON teruggeeft.
- Live Activity: hartslag (hooguit elke 5 s) en logknoppen (`ios/Shared/LogOnderdeelIntent.swift`, iOS 17+). Tikken komen in
  een wachtrij (UserDefaults `merken`) en gaan via `window.kdMerken` (native.js) naar `kd-sessie-<id>`.
- Niet op een iPhone getest.

## AI-knop rechts in het midden (2026-12-26, branch fitbit_support)
Wens eigenaar: AI-knop (Data-knop) netjes rechts in het midden, vierkanter, in de themakleur uit Instellingen.
- Oorzaak van "midden op het scherm": de `ZStack` in `DataKnop.swift` vulde het scherm niet. Nu een frame over het hele scherm.
- Dicht rechts midden; open onderaan als tekstvak. Hoekradius 8. Zelfde gedrag in de browser (`style.css`).
- `native.js` stuurt `--accent` mee in het `ui`-bericht; `WebView.swift` zet `DataStand.kleur`.
- Server moet bijgewerkt zijn én de nieuwe app-build geïnstalleerd.

## Live Activity met hartslaggrafiek (2026-12-26, branch fitbit_support)
Wens eigenaar: live activiteit echt clean: hartslaggrafiek, daaronder de lopende tijd, daaronder in kleuren de tijd per onderdeel.
- `TimerLiveActivity.swift`: `SessieInhoud` (`HartGrafiek`, klok, `Verdeling`), ook in het uitgeklapte Dynamic Island.
- De gekleurde vakjes zijn tegelijk de logknoppen (iOS 17+), zodat loggen vanaf het vergrendelscherm blijft werken.
- `HartslagManager.verloop(vanaf:)` geeft 40 gemiddelden; `ContentState.verloop` wordt hooguit elke 5 s bijgewerkt.
  Metingen staan alleen in het geheugen: na herstart van de app begint de grafiek opnieuw.
- Hoogte is krap (max. 160 pt): niets toevoegen zonder iets weg te halen.
- Niet op een iPhone getest.

## Knop boven de menubalk, rest naar notities (2026-12-26, branch fitbit_support)
Wensen eigenaar: AI-knop rechts net boven de menubalk (vervangt "rechts in het midden" hierboven); alles wat de AI niet
kan verdelen komt bij de sessienotities.
- `DataKnop.swift` en `.data-knop` in `style.css` staan weer onderaan rechts.
- `invoer.py`: de prompt vraagt niets weg te gooien; onbekende velden en ongeldige waarden gaan naar `notities`, en bij
  een onbruikbaar antwoord het hele bericht. Bij een fout van de AI-dienst zelf wordt niets opgeslagen.
- Tests: `tests/test_invoer.py`. Server bijwerken en nieuwe app-build installeren.

## Knop boven Gezondheid, rustigere Live Activity (2026-12-26, branch fitbit_support)
Wensen eigenaar: AI-knop uitgelijnd met Gezondheid en iets hoger; Live Activity toont onderaan alleen gedane onderdelen,
met een plus om te loggen; niet gelogde tijd grijs (zonder tekst erbij); hele Live Activity transparanter.
- `DataKnop.bovenGezondheid` rekent de plek uit (capsulerand 21 pt op iOS 26 is een schatting, zie `SysteemBalk`).
- `ContentState.kiezen`: de plus (`_plus`) opent de keuzes, een keuze logt en sluit. Balk: grijs = niet gelogd,
  bijgewerkt bij hartslag of een log (zonder band staat hij dus stil tussen logs).
- Achtergrond zwart 0,35. Het Dynamic Island is altijd zwart. Niet op een iPhone getest.

## Workouts als titel + beschrijving (2026-12-26, branch fitbit_support)
Wens eigenaar: "Workout toevoegen" geeft een titel en tekst; de lijst toont alleen titels, tik = beschrijving eronder; AI ook.
- `workoutnotities.py`: in kolom `oefeningen` een titelregel met ingesprongen beschrijving (geen migratie; oude regels = titels).
- `velden.html` (Vandaag en agenda) en Gezondheid → Vandaag gebruiken `details.wk`. Op de agenda slaat de gewone
  opslaanknop van het formulier op; op Vandaag gaat het vanzelf.
- De oude oefeningenkiezer (sets/reps) is alleen nog zichtbaar bij trainingen die al sets hebben.
- `invoer.py` vraagt de AI om `workouts: [{titel, tekst}]`.

## Logknop, één sessie per dag, dagpagina (2026-12-26, branch fitbit_support)
Wensen eigenaar: logknop met vierkant tekstballon-icoon; bij omhoog scrollen breed met "LOG DATA", bij omlaag compact;
openen vanuit breed blijft vloeiend; geen meerdere sessies per dag; dag in de agenda = bijna de Vandaag-pagina zonder timer
met slaapverdeling en sessieverloop van die dag; hartslaglijn in beide uit te zetten.
- `log-breed` op `<html>` (app.js) stuurt de breedte; native via `breed` in het `ui`-bericht naar `DataKnop.swift`.
- Eén sessie per dag: `day_row`/`session_done` in app.py. Live workouts komen in de rij van die dag; elke set heeft `w`
  (live_id van de workout, of "dag") zodat workouts elkaar niet overschrijven. Na een afgeronde sessie geen Start-knop.
  Oude dubbele rijen zijn niet verwijderd: de dagpagina toont de nieuwste, na verwijderen de vorige.
- `/?dag=` en `/vandaag` gebruiken `day_page` + `vandaag.html` (`vandaag`-vlag); het oude sessieblad in index.html is weg.
  `/vandaag/opslaan` krijgt `dag` mee. Op andere dagen is de logknop verborgen, want `/data` schrijft altijd naar vandaag.
- Hartslag aan/uit: `[data-hr]` in vandaag.html, onthouden in localStorage (`kd-hr-slaap`, `kd-hr-sessie`).
- Getest met unittests en Chromium; de iOS-code is niet gebouwd of op een iPhone getest.

## Agenda-titel, zones, uitklapknop (2026-12-26, branch fitbit_support)
Wensen eigenaar: titel "Agenda"; sessieverloop met zonelijnen en onderaan de trainingsfasen; "Log onderdeel" klapt omlaag
(geen Liquid Glass-menu), knop wordt grijs om te annuleren; geen loggen in de Live Activity, wel duur per onderdeel en iets
hoger; slaap- en sessieverdeling groter met een slider. Dit bestand bij elke wijziging bijwerken.
- `#paneel` is vervangen door `#onderdelen` in de sessiekaart (`vandaag.html`, `app.js`, `native.js`).
- `grafieken.py` zet `data-graf` op de SVG; `vandaag.js` maakt de schuif (tijd, fase/onderdeel, hartslag).
- Live Activity alleen lezen (ongeveer 160 pt, het maximum). `LogOnderdeelIntent` en de wachtrij staan er nog, ongebruikt.
- iOS-code niet gebouwd; nieuwe app-build en bijgewerkte server nodig.

## Herstelscore, strengere slaapscore, live grafiek, haptics (2026-12-26, branch fitbit_support)
Wensen eigenaar: slaapscore strenger (als Garmin; 100 pas met gekalibreerde goede HRV, minimaal 8 u, 4,5 u diep+REM samen
en meer factoren); "Klaar om te starten" en "Bouldersessie" weg; herstelscore boven de timer (slaap, zware training, HRV
van de laatste dagen, op basis van Garmin); live hartslaggrafiek in de timerkaart; schuifbalken zonder kleurvulling;
fasenbalk onder de hartslag; meer haptics; IPA als het kan. Dit bestand bij elke wijziging bijwerken.
- `scores.py` (nieuw) vervangt `sleep_score`. Kalibratie: 19 nachten met HRV binnen 60 dagen, tot dan hooguit 90.
  Slaap: duur 35, diep+REM 30, HRV 15, efficiëntie 10, rusthartslag 5, vaste bedtijd 5.
- Herstelscore (alleen Vandaag): slaap vannacht 25, 3 nachten 15, HRV 7 dagen 20, rusthartslag 10, trainingsbelasting 30.
  Eigen schatting naar Garmins trainingsgereedheid, niet hun formule.
- `vandaag.js`: live grafiek uit `window.kdHartslag`; `grafieken.py`: hogere fasenbalk die meeloopt met de schuif.
- Haptics: `native.js` (`window.kdHaptic`, `kind: 'haptic'`) en `Haptiek` in `WebView.swift` (nieuwe app-build nodig).
- IPA kan niet op Linux gebouwd worden: de workflow zet hem in release `iphone-fitbit`.
- Tests: `tests/test_scores.py`. Niet op een iPhone getest.

## Agenda-profielknop, herstelbalk, grafieken met de vinger (2026-12-26, branch fitbit_support)
Wensen eigenaar: profielknop op de agenda boven de Agenda-balk; herstelscore alleen een balk, tik = extra info;
slaapverdeling en sessieverloop zoals Revolut (vinger op de grafiek, info erboven); onder het sessieverloop een balk met de
fasen in verschillende kleuren, uit de urenverdeling. Dit bestand bij elke wijziging bijwerken.
- `body:has(.agendatitel) .account` ligt boven de titelbalk en op één lijn met de titel.
- Herstelscore is een `details.herstelkaart`. Kleurklassen heten `niveau-*` (`.top` botste met de paginakop).
- `static/grafiek.js` (nieuw, op Vandaag, dagpagina en Gezondheid) vervangt de schuifbalk: pointer-events op de SVG,
  `.graf-uit` erboven, punt op de hartslaglijn; loslaten toont weer het gemiddelde (sessie) of de slaapduur.
- Fasenbalk komt uit `blokken` (`grafieken._fasen`). Alleen als de live `tijdlijn` daarmee klopt (2 min speling) worden de
  echte tijden en de hartslag per fase gebruikt; anders staan de fasen achter elkaar, met een melding eronder.
  Ook zonder band verschijnt de balk. Een fase heeft een vaste kleur.
- Na aanpassen van de urenverdeling verandert de balk pas na herladen.
- Alleen website: server bijwerken is genoeg, geen nieuwe app-build nodig.
- Tests: `tests/test_grafieken.py`. Getest met unittests en Chromium, niet op een iPhone.

## Geen zoom, eigen kalibratie, Gezondheid met eigen periode (2026-12-26, branch fitbit_support)
Wensen eigenaar: niet kunnen zoomen of kopiëren; herstelscore op basis van jezelf met 30 dagen kalibratie; hartslag als
schakelaar (links/rechts) onder de slaapverdeling en weg bij sessieverloop; pagina staat stil tijdens het wijzen in een
grafiek; Gezondheid eerst Vandaag, dan gemiddelden, ook tussen twee datums; simpele hartslag in de timer (grafiek links,
getal rechts, anders dan de Live Activity); "terug naar vandaag" vierkant zoals de logknop, links boven Vandaag.
Dit bestand bij elke wijziging bijwerken.
- Zoom/kopiëren: viewport + `app.js` + onderaan `style.css`. Uitzondering: `.text code` (adres bij Google Health koppelen).
- `scores.py`: `KALIBRATIE = 30` (nachten met HRV én dagen sinds de eerste training, minstens 4 sessies). Trainingszwaarte
  is relatief: t.o.v. je mediane sessie van de laatste 60 dagen. Tijdens kalibratie telt training niet mee, score
  hooguit 90 en "voorlopig". Geldt ook voor de HRV-basislijn van de slaapscore.
- Grafieken met `data-graf`: `touch-action:none`, dus scrollen kan niet door op de grafiek te beginnen (bewust).
- Gezondheid: `?van=&tot=` (server begrenst op vandaag en hooguit een jaar) naast 7/30/90 dagen.
- `#to-today`: positie in de app spiegelt `DataKnop.swift` (waarden staan ook in `style.css`); samen aanpassen.
- Alleen website: server bijwerken is genoeg. Getest met unittests en Chromium, niet op een iPhone.

## Slaapscore vandaag en knop "VRAAG COACH" (2026-12-26, branch fitbit_support)
Wensen eigenaar: slaapscore van vandaag onder de slaap; op Agenda en Gezondheid is de logknop dezelfde knop met
"VRAAG COACH" die naar de coachpagina gaat. Dit bestand bij elke wijziging bijwerken.
- Score staat in de tegel Slaap op Vandaag (ook dagpagina) en Gezondheid → Vandaag.
- `.data-knop[data-coach]` (base.html) op endpoints `index` en `health_page`; app krijgt `coach` in het `ui`-bericht
  (`native.js`, `WebView.swift`, `DataKnop.swift`). **Nieuwe app-build nodig**; iOS-code niet gebouwd op Linux.

 
## Slaapscore, herstelweergave en hartslagzones (2026-12-26, branch fitbit_support)
Wensen eigenaar: slaapscore direct onder slaapfasen/hartslagoverlay als balk met uitleg; Vandaag en Gezondheid dezelfde kop/tegels/toggle voor herstel vannacht; herstelgemiddelden zonder Google Health-syncstatus of efficiëntie; herstelknoppen zonder afgebroken tekst; sessieverloop met vier vaste hartslagzones.
- `scores.py`: `slaapscore_uitleg` geeft de zes factoren en doelen achter de geschatte slaapscore.
- `templates/slaapscore.html` is gedeeld door Vandaag en Gezondheid; scorebalk + uitklapbare factoruitleg staat direct onder de slaapverdeling.
- Beide pagina's tonen nu dezelfde kop "Herstel vannacht", slaap/rusthartslag/HRV-tegels, slaapfasen en hartslag-schakelaar.
- Gezondheid → Gemiddelden toont geen Google Health-bijwerkstatus en geen efficiëntie-tegel; alleen gemiddelde slaapscore.
- Sessieverloop gebruikt drempels Licht 30 (blauw), Gemiddeld 98 (groen), Energiek 120 (geel), Piek 147 bpm (rood); stippellijnen en meetstippen zijn overeenkomstig gekleurd. Stippen worden kleiner bij hogere zones; legenda verduidelijkt dat kleur/stippen de gemiddelde hartslag aangeven.
- Herstel-/sessieknoppen mogen tekst afbreken op woordgrenzen en passen binnen hun kolom.
- Niet op iPhone getest; tests/build nog uitvoeren.

- Nacontrole: Google Health-link blijft beschikbaar in Gezondheid, maar de automatische bijgewerkt-tijd is verwijderd. Zone-label f-string compatibel gemaakt met Python 3.10/3.11.

 
## Sessieverloop zonekleuren en Gemiddeld-herstel (2026-12-26, branch fitbit_support)
Wens eigenaar: hartslaglijn zelf volgt zonekleur (blauw onder 98 bpm, groen 98–119, geel 120–146, rood vanaf 147); losse meetpunten verwijderen; grafiek groter; zonelegenda verticaal onder de grafiek zonder uitlegzin. Bij Gezondheid → Gemiddeld dezelfde herstelopbouw als Herstel vannacht, maar gemiddelden voor de gekozen datums; slaapverdeling als losse horizontale lijnen in dezelfde vormtaal.
- `grafieken.py`: sessiehartslag wordt per lijnsegment ingekleurd op basis van het gemiddelde van de twee metingen; geen losse stippen. Grafiekhoogte is vergroot.
- `templates/sessiegrafiek.html`: vier zone-uitleggen onder elkaar, geen beschrijvende uitlegzin.
- `templates/gezondheid.html`: Gemiddeld toont dezelfde drie tegels (slaap, rusthartslag, HRV) en gemiddelde slaapscore; slaapfasen per rij met gekleurde horizontale voortgangslijn. De waarden volgen de geselecteerde periode.
- `static/style.css`: zonekleur per lijnsegment, grotere lijn, verticale legenda en fase-lijnen.
- Niet op iPhone getest; tests/build nog uitvoeren.


## Gezondheid: procentuele veranderingen en slaapoverlay (2026-12-26, branch fitbit_support)
Wens eigenaar: onder de slaap-, rusthartslag- en HRV-tegels het percentage stijging/daling tonen met groen/rood; slaapfasen iets donkerder/terughoudender tonen wanneer de hartslagoverlay aan staat.
- `app.py`: procentuele verandering toegevoegd. Bij Herstel vannacht vergelijkt de laatste nacht met de voorafgaande 30 dagen; bij Herstel gemiddeld vergelijkt de gekozen periode met de direct voorafgaande periode van gelijke lengte.
- Richting van de kleuren: meer slaap en hogere HRV groen; minder slaap en lagere HRV rood; lagere rusthartslag groen en hogere rusthartslag rood. Geen vergelijkingsdata = streepje.
- `templates/gezondheid.html`: percentages direct onder de drie hersteltegels geplaatst.
- `static/style.css`: groen/rood voor trendpercentages; slaapfasen in de slaapgrafiek worden gedimd zodra de hartslag-schakelaar aan staat.
- Niet getest op iPhone; tests/build nog uitvoeren.

- Nacontrole: als er nog geen nachtmeting bestaat, wordt de trendberekening overgeslagen (lege tegels geven een streepje; geen foutmelding).

 
## Timerstijl en percentages op Vandaag (2026-12-26, branch fitbit_support)
Wens eigenaar: alle Liquid Glass-vormgeving van de uitklapbediening Log onderdeel bij de timer verwijderen en de bediening dezelfde vlakke stijl geven als de rest van de app; op Vandaag de procentuele afwijking van slaap, rusthartslag en HRV tonen ten opzichte van het gemiddelde van de voorafgaande 30 dagen.
- static/native.js: de sessie-onderdelenlijst wordt niet meer als native Liquid Glass-pop-up aangeboden; alleen het profielmenu blijft native. De timerlijst blijft inline in de pagina.
- templates/vandaag.html + static/style.css: de knop en de onderdelenrijen gebruiken vlakke velden, subtiele randen en dezelfde hoekradius als overige bediening.
- app.py: day_page berekent per dag de baseline over de 30 voorafgaande kalenderdagen (de huidige nacht telt niet mee) en geeft de delta's door.
- Vandaag toont onder Slaap, Rusthartslag en HRV de procentuele stijging/daling; ontbrekende meting of baseline geeft een streepje. Kleurregels zijn gelijk aan Gezondheid: meer slaap/hogere HRV groen, lagere rusthartslag groen; omgekeerd rood.
- Niet getest op iPhone; tests/build nog uitvoeren.

 
## Coach-/logdataknop alleen op Vandaag, agenda en Gezondheid (2026-12-26, branch fitbit_support)
Wens eigenaar: de Vraag Coach / Log Data-knop uitsluitend tonen op Vandaag, de agenda en Gezondheid.
- `templates/base.html`: de globale knop wordt alleen gerenderd voor endpoints `today_page`, `index` (agendaweergave zonder dagdetail) en `health_page`. De knop krijgt op deze drie schermen de Coach-actie en is op alle andere pagina's volledig afwezig.
- Dagdetailweergaven via een datumparameter op de agenda vallen buiten de agendaweergave en tonen de knop niet.


## AI-invoerknop uitsluitend op AI-pagina (2026-12-26, branch fitbit_support)
Wens eigenaar: de knop alleen op de AI-pagina; breedte gelijk aan de menubalk; tikken opent direct invoer voor de AI; oude tekstbalk en verzendpijl verwijderen; IPA opnieuw bouwen.
- `templates/base.html`: de zwevende knop wordt alleen aangemaakt op endpoint `coach` (`/ai`) als er een AI-provider beschikbaar is. Hij staat nergens meer op Vandaag, Agenda of Gezondheid.
- `templates/ai.html`: de oude zichtbare composer met tekstbalk en pijl is verwijderd. De verborgen `#question` blijft als intern veld voor de bestaande chatcode.
- `static/app.js`: `window.kdCoachVraag(tekst)` stuurt tekst via dezelfde bestaande `/ai/vraag`-chatfunctie, inclusief gesprekshistorie, gekozen modus en provider.
- `static/native.js`: native knop wordt alleen op `/ai` geactiveerd; AI-pagina-status gaat expliciet naar de app.
- `ios/App/DataKnop.swift` en `ios/App/WebView.swift`: op de AI-pagina vult de knop de breedte van de menubalk (maximaal 420 pt, 24 pt marge), opent een native invoerveld en verstuurt naar de AI-chat. Andere pagina's krijgen deze knop niet.
- Browserweergave gebruikt dezelfde brede knop boven de menubalk; het verborgen invoerveld neemt geen breedte in als de knop dicht is. Tik opent het invoerveld, Enter of de knop verstuurt naar dezelfde AI-chat. De oude AI-composer is verwijderd.
- De bestaande chatfunctie accepteert nu ook tekst rechtstreeks vanuit het native invoerveld; de verborgen verzendknop blokkeert die route niet.
- De push van `ios/App/**` triggert `.github/workflows/iphone-app.yml`; die bouwt de IPA en vervangt het bestand in release `iphone-fitbit`. Buildresultaat moet nog worden gecontroleerd; geen Xcode-build lokaal beschikbaar.


## Log Data-knop terug op Vandaag, agenda en Gezondheid; AI-laadstatus hersteld (2026-12-26, branch fitbit_support)
Wens eigenaar: AI voorlopig niet gebruiken; Log Data-knop alleen op Vandaag, agenda en Gezondheid terugzetten. Ook de oneindige melding "Verwerken…" bij AI-vragen oplossen.
- `templates/base.html`: knop wordt gerenderd voor `today_page`, `health_page` en de agendaweergave `index` zonder dagdetailparameter. Geen knop op AI of andere pagina's; geen AI-provider vereist.
- `static/native.js`: native knop wordt zichtbaar zodra de pagina een `.data-knop` bevat; geen AI-only selector meer. Live workout, modaal en profielmenu blijven de bestaande uitzonderingen.
- `ios/App/DataKnop.swift`: de native melding "Verwerken…" verschijnt alleen voor de gewone Log Data-actie, niet voor AI-chat. De AI-chat gebruikt zijn eigen laadstatus in het chatvenster; de oude native melding kon blijven staan omdat er geen native data-callback na de AI-response wordt verstuurd.
- `static/app.js`: laadklasse en verzendknop worden nu in `finally` opgeruimd, zodat de AI-chat ook na fouten opnieuw gebruikt kan worden.
- IPA-build wordt door de bestaande workflow gestart omdat `ios/App/**` is aangepast; buildresultaat nog controleren.


## Fix Internal Server Error op Vandaag (2026-12-27, branch fitbit_support)
Fout: KeyError `slaap_min` in `recovery` bij openen van `/vandaag` (en dagdetail) als er nog geen gezondheidsrij voor die dag bestaat.
Oorzaak: `day_page` zette altijd `night["slaap"] = …` op het dict van `night_of`. Een lege `{}` werd daardoor truthy (`{"slaap": None}`), waarna `recovery([night] …)` `r["slaap_min"]` opvroeg terwijl die sleutel ontbrak.
Fix in `app.py`: vóór de mutatie `has_night = bool(night)` vastleggen; `recovery` krijgt alleen een night-dict als er echt een DB-rij was. Lege nacht → lege lijst → streepjes in de tegels, geen 500.

## Timer bewaren, fasen slepen, onderdeel onkiezen (2026-12-27, branch fitbit_support)
Wensen eigenaar: app aan houden op de achtergrond, maar niets doen als dat niet zonder constant geluid kan; timer blijft
aan na wegswipen en opnieuw openen; fasen in het sessieverloop verslepen; gekozen onderdeel bij de timer kunnen onkiezen.
Dit bestand bij elke wijziging bijwerken.
- Achtergrond: bewust niets veranderd. `bluetooth-central` staat al aan (wakker bij hartslagdata van de band); zonder
  band pauzeert iOS de app. De timer rekent vanaf de starttijd en loopt dus wel goed door.
- Timer: stand (start, marks, v) staat ook in `trainingen.timer`; `/vandaag` geeft hem mee als `data-run` en `app.js`
  zet hem terug in localStorage als die kwijt is of achterloopt. Geannuleerd: `kd-sessie-weg-<id>`. De lopende timer
  is daardoor ook op andere apparaten van hetzelfde account zichtbaar. Hartslagmetingen van vóór het wegswipen zijn
  wel kwijt (staan alleen in het geheugen van de app).
- Onkiezen: `×` achter een gekozen onderdeel. Mark krijgt sleutel `null` (tijd telt niet mee); was het de laatste, dan
  wordt de tijd weer te verdelen. Code die `marks` leest moet `null` overslaan.
- Slepen: fasenregels onder het sessieverloop (Vandaag en dagpagina, niet Gezondheid). `/sessie/<id>/volgorde` bewaart
  `trainingen.volgorde`; `tijdlijn` blijft ongewijzigd. Hartslag per fase volgt de nieuwe plek. Een fase die meerdere
  keren gelogd is komt na slepen als één blok achter elkaar.
- Alleen website en server: bijwerken is genoeg, geen nieuwe app-build nodig.
- Getest met unittests en Chromium (herstel, onkiezen, annuleren, slepen), niet op een iPhone.
  `test_gezondheid.test_pages` faalde al vóór deze wijziging (verwacht oude tekst "Score <strong>").

## Sessie- en slaapdetail, verdwijnende kop (2026-12-28, branch fitbit_support)
Wensen eigenaar: compacte sessiekaart (hartslag, fasen, kleuruitleg; niet te slepen) die een detailpagina opent met
tijdverdeling, duur, energie, gem./max hartslag en tijd per zone; knoppen in Liquid Glass-stijl (terug, potlood, verwijderen
met waarschuwing); faselimiet volgt de sessieduur; grijze "Refresh data" zonder slaapgegevens; titel verdwijnt bij omlaag
scrollen op Vandaag, Agenda en Gezondheid (menubalk en coachknop blijven); slaapkaart met score, fasen, hartslag- en
HRV-overlay (beide uit te zetten) en rusteloosheid, tik = uitleg en tijd per fase. Dit vervangt voor deze knoppen en de
bovenrand de eerdere afspraak "geen eigen glas/blur op de website". Nog steeds geen animaties.
- Nieuw: `/sessie/<id>` (+ `?bewerk=1`, POST `/fasen`), `/slaap/<dag>`, POST `/gezondheid/verversen`; `sessie.html`,
  `slaap.html`, `slaapkaart.html`, `zonelegenda.html`, `static/sessie.js`. `slaapscore.html` en slepen in de kaart zijn weg
  (volgorde nu met pijlen in bewerkmodus).
- Google Health: extra scope `activity_and_fitness` (energie) en HRV-metingen; kolommen `trainingen.kcal`,
  `gezondheid_dag.hrv_reeks`. **Beheerder moet de scope in Google Cloud toevoegen; daarna opnieuw verbinden.** Alleen de
  laatste 7 dagen worden aangevuld.
- Rusteloosheid is een eigen indeling uit de wakkere fasen (<8% rustig, <15% matig).
- De schermafbeelding van de knoppen is niet ontvangen; indeling is terug links, potlood en verwijderen rechts.
- Niet op een iPhone of met een echt Google-account getest.

- Nacontrole (2026-12-28): knop "Opnieuw verbinden" op `/gezondheid/koppelen`, zodat een nieuwe scope toegestaan kan
  worden zonder te ontkoppelen (ontkoppelen wist de gegevens).

## HRV, extra Google Health-gegevens, herstelbalk, swipen, rustiger uiterlijk (2026-12-28, branch fitbit_support)
Wensen eigenaar: HRV bij sessie en slaap; alle extra Google Health-gegevens op de slaap- en sessiepagina; herstelscore
alleen tekst boven een balk (uitleg na tik); fasevolgorde bewerken door te swipen; Vandaag en Gezondheid mooier
(Figma-project als inspiratie); titel en profielfoto alleen bovenaan de pagina. Dit bestand bij elke wijziging bijwerken.
- Nieuwe kolommen: `gezondheid_dag.extra`, `trainingen.hrv_reeks`, `trainingen.extra` (JSON).
- Slaap: inslaaptijd, wakker-momenten, uit bed, HRV diepe slaap/entropie, hartslag non-REM, SpO2, ademhaling (ook per
  fase), huidtemperatuur. Sessie: HRV, stappen, actieve zoneminuten, door Fitbit herkende activiteit. Geen nieuwe scopes.
  Alles is optioneel: ontbreekt iets, dan valt de regel weg. Sessiegegevens alleen voor de laatste 7 dagen.
- Fitbit meet HRV vooral in de slaap; zonder HRV tijdens de sessie toont de app de nacht ervoor.
- Fix: verversen wiste `hr`/`hrv_reeks` van nachten ouder dan 7 dagen; die blijven nu bewaard.
- `sessie.js`: pijlen vervangen door swipen op de fasenaam. `.account` scrollt mee (behalve op de agenda, waar hij bij de
  vaste kalenderkop hoort); `kop-weg` is verwijderd.
- **Figma niet kunnen openen** (geblokkeerd voor automatische toegang): het uiterlijk is een eigen voorstel (randloze
  kaarten, drie cijfers in één strook). Schermafbeeldingen nodig om het ontwerp te volgen.
- Alleen website en server, geen nieuwe app-build. Getest met unittests (`test_gezondheid.test_pages` faalde al eerder)
  en Chromium met voorbeelddata; niet op een iPhone of met een echt Google-account.

## HRV in de uitlezing van de slaapgrafiek (2026-12-28, branch fitbit_support)
Wens eigenaar: bij ingedrukt houden van de slaapgrafiek de HRV tonen, boven de BPM. Dit bestand bij elke wijziging bijwerken.
- `grafieken.hypnogram` geeft de HRV-reeks mee in `data-graf`; `grafiek.js` toont hem in `.graf-hrv`. Geen meting binnen
  10 min = "–"; HRV-schakelaar uit = niets. Alleen op `/slaap/<dag>` (de compacte kaart is niet aanraakbaar).
- HRV-reeksen zijn er alleen voor nachten die in de laatste 7 dagen zijn opgehaald.

## Sessieverloop opgeschoond (2026-12-28, branch fitbit_support)
Wensen eigenaar: bij sessieverloop geen tekst na Licht, Gemiddeld, Energiek, Piek; geen HRV-informatie daar; een
horizontale streep tussen de fasen en de hartslagzones. Dit bestand bij elke wijziging bijwerken.
- `zonelegenda.html` en de lijnlabels in `grafieken.sessie` tonen alleen de zonenaam.
- HRV-regel en HRV-lijn zijn uit de compacte kaart (`.verloopkaart`). De detailpagina `/sessie/<id>` houdt zijn
  HRV-blok en HRV-schakelaar.

## Zonelegenda compacter (2026-12-28, branch fitbit_support)
Wens eigenaar: Energiek en Piek rechts naast Licht en Gemiddeld, ook op de sessiepagina. Dit bestand bij elke wijziging bijwerken.
- `.zonelegenda` is een raster van twee kolommen (onderaan `style.css`); vervangt de eerdere verticale lijst.
  Geldt voor de sessieverloopkaart en `/sessie/<id>`.

## Getrainde tijd in het sessieverloop (2026-12-28, branch fitbit_support)
Wens eigenaar: in de sessieverloopkaart tonen hoeveel uur er getraind is. Dit bestand bij elke wijziging bijwerken.
- `session_chart` geeft `getraind` (start–eindtijd, anders `duur_min`, anders de som van de fasen) als "1 u 30";
  `sessiegrafiek.html` toont het bovenaan de kaart. De detailpagina had al "Sessieduur".

## Vandaag alleen sessie en slaap, Gezondheid als dashboard, kale agenda (2026-12-28, branch fitbit_support)
Wensen eigenaar: op Vandaag alleen de sessiekaart (boven) en de slaapkaart; slaapkaart met slaapuren linksboven, score
rechtsboven, geen pijltje; Gezondheid geïnspireerd op een dashboardvoorbeeld (pil-tabs, meter, 2×2 tegels); agenda
zonder titel en profielknop. Dit bestand bij elke wijziging bijwerken.
- `vandaag.html`: `kaal` = endpoint `today_page`. Na een afgeronde sessie staat het sessieverloop op de plek van de timer.
  Vandaag via de agenda (`/?dag=`) houdt ook de tegels.
- `vandaag.js` werkt ook zonder logboekformulier (live hartslag blijft).
- `gezondheid.html`: tabs Vandaag / Gemiddeld / Training (radio + `:has`, geen JS). Herstelscore verhuisd van Vandaag naar
  de meter hier. Tegels met lijn van 14 dagen (`sparkline` in `app.py`). Vlakke kleuren, bewust geen verlopen of glas.
- Agenda: profielmenu alleen nog via Vandaag en Gezondheid.
- Alleen website en server, geen nieuwe app-build. Niet visueel of op een iPhone getest; `test_gezondheid.test_pages`
  faalde al eerder (oude tekst "Score <strong>").

## Logboek terug op Vandaag (2026-12-28, branch fitbit_support)
Wens eigenaar: Vandaag toont sessiekaart, slaapkaart en daaronder toch het logboek. Dit bestand bij elke wijziging bijwerken.

## Sessiepagina: volgorde en sessieduur (2026-12-28, branch fitbit_support)
Wensen eigenaar: op `/sessie/<id>` tijdverdeling en tijd per hartslagzone direct onder de grafiek; sessieduur boven de grafiek.
Dit bestand bij elke wijziging bijwerken.
- Volgorde: sessieduur + grafiek, tijdverdeling, zones, Gegevens (energie, hartslag), HRV.
- Fix: de CSP (`default-src 'self'`) blokkeert `style=""`. Daardoor waren de tegelkleuren en lijntjes op Gezondheid en de
  balken van de gemiddelde slaapverdeling onzichtbaar. Gebruik klassen of SVG-attributen, geen inline stijlen.

## Slaapkaart zonder HRV/rusteloosheid, gemiddelde hartslag bij de sessie (2026-12-28, branch fitbit_support)
Wensen eigenaar: HRV en rusteloosheid uit de slaapkaart; gemiddelde BPM rechtsboven bij de sessie. Dit bestand bij elke
wijziging bijwerken.
- `slaapkaart.html`: geen HRV-regel, HRV-lijn, HRV-schakelaar of rusteloosheid meer (`/slaap/<dag>` houdt alles).
- `session_chart` geeft `gem`; staat rechtsboven op de sessiekaart en op `/sessie/<id>`. Zonder meting blijft het weg.

## Agendadagen in de indeling van Vandaag, herstelbalk terug (2026-12-28, branch fitbit_support)
Wensen eigenaar: een dag uit de agenda heeft dezelfde indeling als Vandaag; alleen het tabblad Vandaag heeft de
herstelbalk. Dit bestand bij elke wijziging bijwerken.
- `vandaag.html`: elke dag = sessie (timer of verloop), slaapkaart, logboek. `tabblad` (endpoint `today_page`) voegt de
  herstelbalk toe. De tegels "Herstel die nacht" en de kop Sessieverloop zijn weg; vervangt `kaal` van eerder.
- De herstelmeter op Gezondheid blijft ook staan.

## Slaappagina: tijd per fase onder de grafiek (2026-12-28, branch fitbit_support)
Wens eigenaar: op `/slaap/<dag>` (alle dagen) staat "Tijd per fase" direct onder de grafiek. Dit bestand bij elke
wijziging bijwerken.
- Volgorde: grafiek, tijd per fase, waarom deze score, metingen in je slaap.

## HRV-schakelaar terug op de slaapkaart (2026-12-28, branch fitbit_support)
Wens eigenaar: overal waar de slaapkaart staat weer een HRV-schakelaar. Dit bestand bij elke wijziging bijwerken.
- `slaapkaart.html`: schakelaar en HRV-lijn terug; de HRV-regel en rusteloosheid blijven weg.
- Alleen zichtbaar bij nachten met een HRV-reeks (opgehaald in de laatste 7 dagen).

## Thema Solar Dusk (2026-12-29, branch fitbit_support)
Wens eigenaar: het hele themasysteem vervangen door Solar Dusk (zoals de ontwerpfoto's). Dit bestand bij elke wijziging bijwerken.
De grafiekafspraak hieronder is aangepast op dezelfde dag: slaap, agenda-uren en sessieverloop doen niet meer mee met het thema. Zie de volgende paragraaf.
- Cookie `thema` is alleen nog `donker` of `licht` (`MODI` in `app.py`). Grijs, accent (paars/blauw/oranje/groen) en agenda-kleur (vuur/paars) zijn weg. Een oude cookie met `licht` als eerste deel blijft licht, al het andere wordt donker.
- Instellingen → Uiterlijk → Thema: alleen Donker en Licht, als een schakelaar van twee knoppen (geen lege kleurbolletjes). `base.html` zet `data-mode`, geen `data-accent` of `data-agenda`.
- Tokens, lettertypen en schaduwen staan alleen in `static/thema.css` (na `style.css` en `glas.css`). Toekomstige themakleuren horen daar. De app-namen blijven: `--accent` is de primaire oranje knopkleur (shadcn `--primary`), `--field` is het gedempte vlak (shadcn `--muted`), `--muted` blijft de gedempte tekst (`--muted-foreground`), `--accent-vlak` is het teal/zand accentvlak. Radius 0.3rem.
- Lettertypen lokaal in `static/` (`oxanium.woff2`, `merriweather.woff2`, `fira-code.woff2`), want de CSP laat geen externe fonts toe. Tekst is Oxanium, code Fira Code. Niet in een submap: de geïnstalleerde updater doet `cp static/*` en stopt met exitcode 1 zodra `static/` een map bevat. De scripts in de repo kopiëren nu wel submappen, maar `/usr/local/sbin/klimdagboek-update` is een losse kopie en wordt niet vanzelf vervangen.
- Kaarten hebben geen rand meer: `--edge` is transparant en `.kaartje`, `.group`, de menubalk en de agenda-dagen krijgen `box-shadow`. Dit vervangt de wens van 2026-12-26 om geen schaduwen te gebruiken. De gekleurde faserings om een agendadag blijft staan (dat is data, geen omlijning).
- Niet op een iPhone getest. Server bijwerken is genoeg voor de website; de native logknop leest `--accent` en wordt dus oranje zonder nieuwe kleurenlogica, wel pas na een geladen pagina.

## Grafieken los van het thema, sessiekop (2026-12-29, branch fitbit_support)
Wensen eigenaar: Uiterlijk repareren; slaap, agenda en sessieverloop weer in de oude kleuren (die volgen het thema niet); een themabestand; schaduwen in plaats van omlijningen; grafieken zoals de fotokaart (donkere kaart, groot getal, vloeiende lijn, vervagend vlak, stippels); op de sessiepagina bovenaan alleen de tijd, en bij slepen de extra info op die plek, zoals bij slaap. Dit bestand bij elke wijziging bijwerken.
- `static/thema.css` is het enige themabestand. `style.css` houdt de vaste datakleuren: agenda `--h1`–`--h8` geel naar rood; slaapfasen `.s-AWAKE` #ff8a65, `.s-REM` #5ac8fa, `.s-LIGHT` #2f7bff, `.s-DEEP` #5e5ce6; sessiehartslag zones z0 gedempt, z1 #2f7bff, z2 #20a66a, z3 #e6c229, z4 #e34b4b, plus het roze vlak #ff6b81 en HRV #4fd1c5. Fasebalken `.b0`–`.b6` en de faserings zijn ook weer de oude kleuren.
- Gezondheidstegels volgen het thema wél: oranje lijn `--chart-1`, vervagend vlak (`#thema-vul`), stille gestippelde gemiddelde, rond stippeltjesraster. Het getal staat links, de grafiek rechts, zoals de foto. De foto is groen; dat is alleen de stijl, de themakleur blijft Solar Dusk-oranje.
- Sessieverloop: stippeltjes alleen achter de hartslag, vloeiende lijn (`kromme` in `grafieken.py`) in de zonekleur, roze vlak eronder. De zonehulplijnen liggen boven het vlak. De slaapgrafiek houdt een lijn zonder vlak, anders verdwijnen de fasen.
- `/sessie/<id>`: geen vaste kop met duur én gemiddelde bpm meer. `grafiek.js` zet erboven alleen de duur; tijdens slepen komt daar bpm of fasenaam, met de klok eronder, net als op de slaappagina. De compacte kaart op Vandaag blijft een link en is niet te slepen.
- `test_gezondheid.test_pages` faalde al eerder (oude tekst "Score <strong>"). Niet op een iPhone getest.

## Agenda-gloed, schone logboekknoppen, grafiekkaarten en Revolut-achtige scrub (2026-12-29, branch fitbit_support)
Wensen eigenaar: duidelijke gloed bij de agenda; logboekknoppen cleaner (geen scherpe randen); grafiek van de kaart onder de tekst; dezelfde gloed bij HRV- en hartslaggrafieken van slaap; bij vinger op de grafiek een deel lichter met gloed (zoals Revolut), niet alleen een punt. Dit bestand bij elke wijziging bijwerken.
- Agenda: in `thema.css` duidelijke gloed **alleen** op de dag van vandaag (andere dagen hebben alleen een lichte schaduw + eventuele faserings).
- Logboek: `.logtabs button` krijgt `border-radius:999px` en een zachte schaduw op de actieve knop, zodat de randen bij de rest van de vibe passen.
- Gezondheidskaarten (bento): grafiek staat nu onder de tekst (flex-column, geen absolute rechts). Gloed via `drop-shadow` op de lijn van `.c-hart` en `.c-hrv`.
- Slaap-HR en HRV-lijnen in `.graf` krijgen een permanente zachte gloed.
- Interactie in `grafiek.js`: naast het punt een grotere gloedcirkel (`.punt-gloed`) met blur; de verticale cursor is lichter. Dit geeft het Revolut-achtige gevoel van een verlichte plek met gloed.
- Alleen website: server bijwerken is genoeg. Niet op een iPhone getest.

## Light mode: Elegant Luxury (2026-12-29, branch fitbit_support)
Wens eigenaar: light mode wordt [Elegant Luxury](https://21st.dev/@serafimcloud/themes/elegant-luxury) (21st/@serafimcloud); slaap- en sessiegrafiekkleuren niet verstoren, net als eerder.
- `static/thema.css`: alleen `:root[data-mode=licht]` omgezet naar Elegant Luxury-tokens (primary #9b2c2c, background #faf7f5, secondary #fdf2d6, muted/field #f0ebe8, border #f5e8d2, radius 0.375rem, chart-1–5 in rode/amber tinten).
- Dark mode blijft Solar Dusk-oranje.
- Vaste datakleuren in `style.css` (slaapfasen, sessiehartslag zones, agenda h1–h8, HRV) ongewijzigd.
- Server bijwerken is genoeg. Niet op een iPhone getest.

## Dark mode ook Elegant Luxury (2026-12-29, branch fitbit_support)
Wens eigenaar: donkere thema ook Elegant Luxury (zelfde 21st-link).
- `static/thema.css` `:root` (dark): primary #b91c1c, secondary #92400e, field/muted #1f1c1a, chart in rood/amber; radius 0.375rem.
- Light was al Elegant Luxury. Slaap/sessie/agenda-datakleuren in style.css ongewijzigd.
- Server bijwerken is genoeg.

## Slaap HR/HRV in sessiestijl (2026-12-29, branch fitbit_support)
Wens eigenaar: dezelfde grafiekstijl als het sessieverloop op de slaap-HR- en HRV-lijnen.
- `grafieken._hr`: onder elke vloeiende lijn een vervagend vlak (`hr-vlak` / `hrv-vlak`, zelfde gradients als sessie: `#oud-hr` / `#oud-hrv`).
- Geldt voor slaap (hypnogram) én de HRV-lijn op de sessiegrafiek (die `_hr` deelt).
- `style.css`: HRV-lijn stroke 2.4 + round caps, gelijk aan de sessie-hartslaglijn.
- Server bijwerken is genoeg.

## Twee scrub-punten HR + HRV, geen gloed (2026-12-29, branch fitbit_support)
Wens eigenaar: bij hartslag én HRV aan twee puntjes op de grafiek; gloed van de puntjes weg (ook sessieverloop).
- `grafiek.js`: apart `.punt` (HR, roze) en `.punt-hrv` (teal); geen `punt-gloed` meer.
- `grafieken.py`: `schaal_hrv` in data voor slaap en sessie; sessie krijgt ook `hrv` in `data-graf`.
- `style.css`: punten zonder drop-shadow/blur; HRV-punt teal.
- Server bijwerken is genoeg.

## Account in menubalk, AI+Onderzoek samen, compacte balk (2026-12-29, branch fitbit_support)
Wensen eigenaar: Account-knop in de menubalk → instellingen; op instellingen ook Account, AI-coach en Fases; AI en Onderzoek samengevoegd; bij omlaag scrollen menubalk kleiner zonder tekst (Revolut), omhoog weer groot — native Liquid Glass (IPA).
- Menubalk (web `nav.html` + `native.js`): vierde knop Account → `/instellingen`; actief op instellingen/account/fases.
- Instellingen-tabs: Uiterlijk, Account (link), AI-coach (beheerder, inclusief onderzoek), Fases (link), Website (beheerder). AI- en Onderzoek-panelen zijn één paneel.
- Scroll: `native.js` zet `balk-compact` en stuurt `{kind:'scroll',compact}` naar de app; browser-webbalk krimpt mee.
- iOS: `WebView` handelt scroll af; `NativeBalk.compact`; `SysteemBalk` verbergt labels bij compact + `person.crop.circle`-iconen; `GlasBalk` schaalt de balk (0.92) met animatie.
- Nieuwe IPA nodig voor native gedrag; website-deel werkt na server-update.

## Instellingen: één pagina met Account/Fases (2026-12-29, branch fitbit_support)
Wens eigenaar: Account eerste tab; alles op dezelfde pagina (geen aparte account/fases-pagina's); continuïteit bij tab-wissels.
- Tabs op `/instellingen`: **Account** (eerste, standaard), Uiterlijk, AI-coach, Fases, Website — alleen `button[data-tab]`, inhoud via panelen.
- `account_pane.html` / `fases_pane.html` opgenomen in instellingen; `/account` en GET `/fases` redirecten naar `?tab=…`.
- POST fases blijft op `/fases` maar redirect terug naar instellingen tab fases.
- `app.js`: tab-wissel zonder herladen, `history.replaceState` voor `?tab=`; default `account`.
- Profielmenu: alleen Instellingen + AI-coach (geen aparte Account/Fases-links).
- Avatar/wachtwoord-redirects naar `settings_page(tab=account)`.

## Profiel weg, native topknoppen, geen balk-animatie, compacte periode (2026-12-29)
- Profielknop (`.pmenu`) verwijderd van Vandaag/Gezondheid; CSS verbergt hem overal.
- Sessie/slaap: `.glasbalk`-knoppen als native Liquid Glass (`top` in ui-bericht, `NativeBalk.top`, `GlasBalk.topbalk`); webknoppen in native verborgen.
- Verklein-animatie van de menubalk bij scrollen verwijderd.
- Gezondheid Gemiddeld + Training: compacte periodechips, **tijdsbalk** (1–90 dagen) en compacte datumrij; training heeft dezelfde periodekeuze (`#training`).
- Nieuwe IPA nodig voor native topknoppen.

## Gezondheid periode: alleen van–tot, default 30 dagen (2026-12-29)
Op Gemiddeld en Training alleen datum van–tot; chips en tijdsbalk weg. Server default blijft 30 dagen.

## Native topknoppen verborgen, actieve tab accent, Log Data op settings, scroll-titel (2026-12-29)
- Web `.glasbalk` volledig verborgen in native (visibility/opacity/pointer-events).
- Actieve menubalk-tab gebruikt primaire accentkleur (web `.webbalk a.on` + native `UITabBar.tintColor` = DataStand.kleur).
- Log Data-knop ook op Instellingen (`settings_page`).
- Bij omlaag scrollen verschijnt pagina-titel seamless vast bovenaan (`.scroll-titel` + IntersectionObserver); verdwijnt weer omhoog.

## Native topknoppen: sneller + uitlijning scroll-titel (2026-12-29)
- MutationObserver negeert `titel-vast`-only class-wijzigingen (geen ui-herberekening bij scroll).
- Top-tikken: verse DOM-query + `location.href` voor links; MouseEvent voor buttons.
- GlasBalk Spacer `allowsHitTesting(false)` zodat midden van het scherm niet blokkeert.
- Topbalk-hoogte 48 pt, gelijk aan `.scroll-titel`-band; knoppen uitgelijnd met titel.


## Thema PostHog + native Liquid Glass knoppen (2027-01-01, branch fitbit_support)
Wens eigenaar: alle knoppen liquid glass (native, alleen IPA), met name timerknoppen en terug-naar-dag knop op agenda; thema PostHog (sage #d3dac6, amber #cd8407, RoundHog-achtig) met light/dark switching.
- `static/thema.css`: PostHog-kleuren voor light (exact canvas/ink/primary) en dark variant (sage-donker). Font system-ui als benadering voor RoundHog. Radius 8px, primary knoppen zwart op amber.
- `static/style.css`: hoofdknoppen volgen primary-foreground (zwart) en 8px radius, 47px hoogte.
- Native Liquid Glass voor timer (#sessie, #sessie-log, #sessie-stop) en .naar-dag: `native.js` stuurt posities mee in ui-bericht; web-knoppen worden opacity 0; `GlasKnoppenOverlay` in RootView tekent glassEffect-knoppen eroverheen en triggert de klik via kdNativeTap.
- Alleen actief als window.kdApp (html.native). Geen eigen CSS-glas.
- Dit bestand bijgewerkt.


- theme-color meta en native achtergrond aangepast naar sage #d3dac6 / #1e241e.


- Buildfout opgelost: type-casting in WebView.swift voor glas-knoppen (e5b245a). Nieuwe IPA-build getriggerd.


- GlasKnoppenOverlay herschreven (eigen GlasKnopVorm) om Swift-compiler crash te omzeilen (0a14b19). Nieuwe build getriggerd.


- Naamconflict opgelost: GlasKnop hernoemd naar NativeGlasKnop (e90db83). Nieuwe build getriggerd.


- Build geslaagd (e90db83). IPA bijgewerkt op release iphone-fitbit (2027-01-01 20:51 UTC).


- WebView-achtergrond naar sage (#1e241e).
- DataStand.kleur standaard PostHog amber (#cd8407) i.p.v. paars.
- GlasKnoppenOverlay: minimumgrootte 120x48, y-clamp zodat knoppen niet onder de menubalk verdwijnen.


- WebView: isOpaque=true + injected CSS die body/cards/titels forceert op sage + licht tekst (tegen zwart scherm).


## Wit/zwart scherm opgelost, glazen knoppen opnieuw, OLED (2027-01-01, branch fitbit_support)
Wens eigenaar: Liquid Glass-menustijlen werkend krijgen en dark mode OLED. Dit bestand bij elke wijziging bijwerken.
- Oorzaak leeg scherm: `native.js` riep in `ui()` steeds `classList.add('native-glas')` aan; dat triggert de eigen
  MutationObserver, eindeloos. Nooit in de observer-route een attribuut zetten zonder eerst te controleren.
- `GlasKnoppenOverlay` (SwiftUI over het scherm) is vervangen door `GlasKnoppen`: UIButtons met `.glass()` /
  `.prominentGlass()` in `web.scrollView`, plek in paginacoördinaten. Scrollt mee; geen y-klem of minimummaat meer.
- CSS-injectie uit `WebView.swift` verwijderd.
- Donker = #000. `ui`-bericht stuurt `donker`; de app kiest daarmee kleurenschema, statusbalk en achtergrond.
  Menubalk en popups volgen dat schema (niet meer altijd donker/wit).
- Server bijwerken (lost het lege scherm op) én nieuwe IPA installeren. Niet op een iPhone getest.
- Vaste titel bij scrollen werkte niet (`rootMargin` met `calc(env())` is ongeldig); nu de gemeten hoogte in px.
- IPA-build van 9a8b953 geslaagd (release `iphone-fitbit`).

## Glazen schakelaars en terugknop, creamy light mode (2027-01-01, branch fitbit_support)
Wens eigenaar: hartslag- en HRV-schakelaars en de terugknop bij de agenda in Liquid Glass; light mode "creamy";
HRV-tekst bij de timerknop weg. Dit bestand bij elke wijziging bijwerken.
- `.hr-schakel input` wordt in de app een native `UISwitch`; `#to-today` een vierkante glazen knop (vast op het scherm,
  `vast: true`). Knoppen worden nu per id hergebruikt in `GlasKnoppen`. Web-element en actie lopen via `data-glas`.
- Light mode: roomwit (#f8f1e3, kaarten #fffaf0) in `thema.css`, `base.html`, `WebView.swift`, `RootView.swift`.
- `HRV vannacht` uit de sessiekaart op Vandaag.
- Server bijwerken én nieuwe IPA installeren. Niet op een iPhone getest.

## Sessie meteen "klaar" zonder grafiek (2027-01-01, branch fitbit_support)
Melding eigenaar: na "Start sessie" meteen "De sessie van vandaag is klaar", zonder grafiek en niet te verwijderen.
Dit bestand bij elke wijziging bijwerken.
- `session_done` vraagt nu begin- én eindtijd. Alleen een begintijd (automatisch opgeslagen uit het logboek) telde als
  klaar, waarna Start de sessie niet meer aanmaakte. Of dit de oorzaak bij de eigenaar was, is niet bevestigd.
- Klaar zonder fasen en hartslag: de kaart op Vandaag toont de tijden en "Sessie verwijderen" (`terug=vandaag`).
- Alleen server, geen nieuwe IPA. Unittests `test_gezondheid.test_pages` en
  `test_routines.test_fase_van_12_tot_20_januari` faalden al vóór deze wijziging.

## Revamp Vandaag en Gezondheid (2027-01-01, branch fitbit_support)
Wens eigenaar (vervangt "geen animaties" voor deze schermen): Start-knop bovenaan, tijd en hartslag schuiven eronder uit,
fasen altijd zichtbaar, gelogde fase schuift omhoog met fasebalk onder de hartslag. Gezondheid als één pagina: Vannacht
(sterrenhemel), Belasting (lijf half buiten beeld, rode spieren), Vandaag (herstel), zijmenu. Liquid Glass doet de eigenaar
later zelf. Dit bestand bij elke wijziging bijwerken.
- `static/revamp.css`, `static/gezondheid.js` (nieuw); `muscle_load`/`week_load` in `app.py`. Spierbelasting is een schatting op naam van onderdelen.
- Native glas voor de sessieknoppen staat uit (`native.js`). De figuur is een eenvoudige eigen SVG.
