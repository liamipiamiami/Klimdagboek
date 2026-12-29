# Agent context en geschiedenis

## Projectcontext

- Klimdagboek is een Nederlandstalige Flask-app voor klimtrainingen, met SQLite voor accounts en trainingsgegevens.
- Adminrechten staan in `gebruikers.beheerder`; beheeracties moeten `admin_only()` gebruiken en POST-formulieren bevatten een CSRF-token.
- AI-sleutels en gedeelde AI-instellingen staan in het afgeschermde `ai.json` naast de database. Gebruik `ai.load()` en `ai.save()` om deze instellingen te beheren.
- De AI-coach gebruikt `ai.system_prompt()` voor de prompt en de geselecteerde onderzoeksbronnen. `onderzoek.py` bouwt de bronrichtlijnen.
- De beheerdersinstellingen staan in `templates/instellingen.html`; de onderzoeksbronnenpagina staat in `templates/onderzoek.html`.
- De updater schrijft een verzoekbestand dat een root-beheerde systemd path-service oppakt. `update-request.py` valideert het verzoek, `update-latest.sh` haalt de gekozen GitHub-branch op, back-upt de code en database en herstart de app-service.

## Taakgeschiedenis

1. AI-sleutels kunnen wissen zonder per ongeluk een bestaande sleutel leeg te overschrijven; admins kunnen AI-prompts, standaardprovider en bronnen beheren.
2. De accountterminal ondersteunt `lijst` en `beheerder NAAM`. Website-updates worden verwerkt door een root-beheerde systemd path-service; de webapp hoeft niet te escaleren.
3. AI-bronnen zijn veranderd van een vaste lijst naar eigen studies: admins voegen titel, HTTP(S)-link en optionele AI-samenvatting toe, kiezen welke studies de AI gebruikt en kunnen studies verwijderen.
4. Het studiebeheer in Instellingen is compacter gemaakt met een inklapbare lijst en een apart inklapbaar toevoegformulier.
5. De AI-chat heeft geen ChatGPT-kopieerknop, onderzoekslink of vooraf ingevulde vraagknoppen meer. De admin-updatepagina toont de commit en branch en laat een branch kiezen.
6. Live workouts op `/workouts` (`workouts.py`, `static/workout.js`): schema's of eigen oefeningen, rust- en tijdtimer. Na elke set gaat de hele workout naar `/workouts/opslaan`, die één training per `live_id` bijwerkt. De logpagina is niet veranderd.
7. De AI-knop op de agenda is vervangen door een workoutknop; de profielknop opent een menu (Account, Instellingen, AI-coach). `/account` en `/instellingen` zijn aparte pagina's; instellingen hebben tabbladen voor de beheerder.
8. Workouts-pagina opgeschoond: apart bladerscherm met stretches vooraan, uit free-exercise-db (`bibliotheek.py`, publiek domein, geen sleutel, foto's van GitHub, wekelijks ververst). ymove is weer verwijderd (betaald). Timer met pauze, skip en piepjes op 3, 2, 1; geen vaste schema's.
9. Oefeningen bewaren per account (tabel `bewaard`, filter ★ Bewaard). Klimmen-filter opnieuw opgebouwd in `klimmen.py`: Beastmaker 1000/2000 edges, pockets en mono's (1 en 2 armen; maten van thehangboard.com), one arm pull-up en pinch block pick-up, met eigen pictogrammen `static/klim-*.svg`. `static/` mag geen submappen krijgen (de updater kopieert `static/*`).
10. Klimlijst opnieuw begonnen: pull-up, one arm pull-up en alle genummerde grepen van de Beastmaker 1000/2000 (2 en 1 arm) met een foto per greep (`static/klim-bm*.jpg`); ook de keuzelijst in het logformulier gebruikt deze lijst. Bewaard is geen filter meer in het toevoegscherm, maar staat direct op `/workouts`.
11. Bewaarde oefeningen zijn aanpasbaar (naam, soort, sets, reps/sec, kg, rust) via `/workouts/aanpassen`; `bewaard` heeft kolommen `basis` en `instellingen`. Na de rust start een getimede set vanzelf.
12. Timerscherm (tijd of rust): alleen de ring met daaronder terug, pauze/start en vooruit (bij reps alleen Set klaar en Workout afronden); "Workout afronden" verschijnt in pauze. 5 s voorbereiden alleen bij de eerste set van de workout.
13. Elke set kan eigen reps/tijd, kg en rust krijgen (`perSet` in plan en bewaard); bewaarde kaarten tonen alleen je eigen waarden. Thema is sinds 2026-12-29 Solar Dusk (alleen donker/licht, tokens in `static/thema.css`); slaap, agenda-uren en sessieverloop houden hun oude kleuren. De actuele afspraak staat in `claude context/CONTEXT.md`. Urenverdeling gebruikt sliders (0 = niet ingevuld).

14. Sessietimer (knop onderaan de agenda, `kd-sessie-<id>` in localStorage): stoppen bewaart de sessie als `kd-sessie-open-<id>` en opent `/vragenlijst` (templates/vragenlijst.html, static/vragen.js): één grote vraag per scherm, antwoorden gaan naar `/opslaan`. Losse live workouts binnen de sessie worden voorgevuld en bij opslaan samengevoegd (`samenvoegen`). Het trainingsformulier zelf heeft weer drie bladzijden. exercise-api is verwijderd; de keuzelijst komt uit free-exercise-db.

15. Sessietimer maakt bij de start een concept-training aan (`trainingen.concept=1`, routes `/sessie/bijwerken` en `/sessie/<id>/weg`, `kdSession` in app.js werkt elke minuut tijden bij op elke pagina); te vroeg stoppen, annuleren (paneel of vragenlijst Stop) verwijdert hem, de vragenlijst maakt hem af via het veld `concept`. Workouts-tab: alleen Bewaard (tik op een kaart start die workout direct, hamburgermenu rechts met Aanpassen en Verwijderen uit bewaard) en een kleine tekstknop Oefeningen toevoegen. Fases (`fases.py`; fase Power heet nu Volume, oude weken worden bij het opstarten omgezet; eigen namen per gebruiker in tabel `fasenamen`, in te stellen onder Instellingen → Uiterlijk, `fasen` in templates is via een context processor al met eigen namen). Branch `agenda_AI`: agenda is doorzichtig glas (`--h1..--h8` met alpha). Trainingsfases per week (`weekfases`, `fases.py`, pagina `/fases`, menu Fases): gekleurde ring per dag via `data-fase`. De AI-coach (alleen soort coach) krijgt `fases.PLANNER` in de prompt en kan op verzoek `[[SCHEMA]]{json}[[/SCHEMA]]` (fases per week) en `[[WORKOUTS]]{json}[[/WORKOUTS]]` (automatisch bewaard met eigen waarden) teruggeven; `fases.uit_antwoord` haalt de blokken uit het antwoord, `apply_ai_actions` in app.py valideert en slaat op. Bewaar-icoon is een pijl in een bakje (`icon('save')`, `SAVE_ICON` in workout.js).
16. Sessietimer: tik op de lopende timer opent een paneel met de urenblokken; een onderdeel afvinken is definitief en sluit het paneel (tijd sinds de vorige afvinking, `marks` in `kd-sessie-<id>`). Stoppen geeft `&blokken=key:min,...` mee aan `/vragenlijst`, waar de sliders zo voorgevuld zijn. Nieuw icoon (transparante grijze agenda met kleurvakjes), scrollbalk verborgen.
17. Agenda-kleuren: regels staan nu onder `#agenda .day.hN` (anders won `#agenda .day`); dag met training zonder tijd krijgt niveau 1. Sessiepaneel eenvoudiger (grepen, klok + `van – nu`-tijden die meelopen, onderdelen, stop) en sluit met naar beneden vegen. Urenverdeling: sliders stap 1, lopen over de sessietijd en kunnen samen niet meer dan de sessie zijn.
18. Plusknoppen (agenda-fab en urenverdeling) zijn glas; het sessiepaneel is een klein doorzichtig venster boven de timerknop (knoppen blijven bereikbaar).
19. Sessiepaneel: alleen de werktijd (`van – nu`) en de onderdelen, lager boven de timerknop; tik op de timerknop terwijl het paneel open is eindigt de sessie.
20. Gekozen onderdeel in het sessiepaneel wordt groen; het paneel blijft open.
21. Eindscherm van een workout: knoppen Nieuwe workout en Terug naar agenda (`/?maand=...`).
22. Fases in de agenda: weer een ring per dag (`data-fase`); vandaag: lichtblauw gloeiend getal en een gloeiende ring in de faseKleur. De AI-coach kan ook stretches en trainingen bewaren (prompt met stretchnamen uit de bibliotheek, hooguit 12 oefeningen).
23. Fasenpagina: een nieuwe fase maken met begin- en einddatum (alle weken in die periode, opgeslagen per maandag in `weekfases`), lijst van perioden met Verwijder. Getal van vandaag gloeit in de gewone tekstkleur.

## Werkafspraken

- Behoud de Nederlandstalige gebruikersinterface.
- Valideer invoer op de server; vertrouw niet op alleen HTML-validatie.
- Sta voor studielinks alleen `http` en `https` toe en voorkom HTML/JavaScript-uitvoering vanuit gebruikersinvoer.
- De AI-provider krijgt de studietitel, link en eventuele samenvatting; ga er niet van uit dat de provider de link zelf kan openen.
- Draai bij wijzigingen minimaal Python-compilatie, JavaScript-syntaxiscontrole en gerichte Flask-tests voor admin- en bronbeheer.
- Houd de webapp `NoNewPrivileges`-beperkt; trigger updates via het root-beheerde systemd path-unit en valideer het branchverzoek opnieuw in de root-laag.

23. Branch `agenda_AI`: de online oefeningenbibliotheek (free-exercise-db) is verwijderd: geen netwerk meer voor oefeningen en geen GitHub-foto's (CSP zonder `img-src` voor GitHub). `bibliotheek.py` kent alleen nog de klimoefeningen (`klimmen.py`), in de bladertab onder de kop Fingers; andere oefeningen en stretches maak je zelf aan ("Eigen oefening") of de AI-coach bewaart ze als eigen oefening. De workouts-tab heet Mijn oefeningen.

24. Branch `oefeningen_beheer`: de keuze tussen een en twee armen is weg (grepen heten nu `BM1000 #1 ...` zonder label; bij het opstarten krijgen bewaarde namen met label automatisch de nieuwe naam, `database.init`). De beheerder (Instellingen → Website) heeft een enkel formulier: kies "+ Nieuwe oefening" of een bestaande oefening (ook de ingebouwde klimoefeningen) en pas meteen naam, tekst en plaatje aan (route `save_exercise`; nieuwe oefeningen in `oefeningen_extra`, aanpassingen van ingebouwde in `oefening_aanpassingen` met de originele naam als sleutel; bij een andere naam gaan ieders bewaarde kaarten mee, `rename_saved`). Sets, reps en rust stelt de gebruiker zelf in bij Mijn oefeningen. Plaatjes worden opnieuw opgeslagen als JPEG in `oefening-fotos/` naast de database en via `/oefening-foto/<naam>` getoond. Eigen categorieën (`oefening_categorieen`, bijvoorbeeld Strength) geven de zoeklijst tabs; `bibliotheek.py` voegt alles samen.

- Onderdelen van oefeningen: Fingers is een gewoon onderdeel (`spier` 'klimmen'). Een beheerde oefening heeft `categorie` NULL (geen), 0 (Fingers) of een categorie-id; een ingebouwde oefening kan verplaatst worden via `oefening_aanpassingen.categorie` (NULL = standaard Fingers, 'overig' of 'c<id>').
- Workout-timer: laadbalk i.p.v. ring (groeit naar rechts tijdens een set, rood en terug naar links tijdens rust), daaronder de komende twee sets vervaagd en grijs (`upcoming()` in workout.js). Terug, pauze/start en vooruit staan in een vaste balk onderaan; "Workout annuleren" verschijnt alleen in pauze (bij reps altijd).

- Routines: een routine is een reeks oefeningen achter elkaar (`routines`-tabel; `gebruiker=0` is de gedeelde admincatalogus; `routines_bewaard` bewaart per gebruiker een snapshot van gedownloade routines; `sets` JSON is een lijst van `{naam, modus, sets, doel, kg, rust}`). De eerste beheerder ziet zijn bestaande routines automatisch in de catalogus; de routine-editor is alleen in Instellingen → Website → Routines beschikbaar voor beheerders. Gebruikers downloaden catalogusroutines vanuit Workouts; die blijven daarna in hun routineslijst staan en tikken start de routine. Routes `/routines/lijst`, `/routines/catalogus`, `/routines/mijn`, `/routines/<id>/download`, `/routines/opslaan` (veld `oefeningen`), `/routines/<id>/verwijder`. Oudere routines (een rij per set met eigen plaatje) worden bij het lezen omgezet. De terug/pauze/vooruit-knoppen van de workout-timer zijn een glazen capsule.
- Routine-uitbreidingen: een routine kan `{pauze:true, doel:sec}`-rijen bevatten (wordt in `startRoutine` `pauzeNa` op de oefening ervoor, vervangt de rust na de laatste set); oefeningen hebben een eigen `naam` en een `basis` (originele naam, voor het plaatje). Bij meer dan één oefening toont het timerscherm `Set <oefening>/<aantal oefeningen>`; de bolletjes tellen de sets van de huidige oefening.
- Eigen routines (Workouts → Routines) hebben hetzelfde hamburgermenu als Mijn oefeningen: Aanpassen en Verwijderen uit mijn routines. Dit werkt alleen op de eigen kopie in `routines_bewaard` (routes `/routines/mijn/opslaan` en `/routines/mijn/<id>/verwijder`); de gedeelde catalogus blijft ongemoeid en een verwijderde routine kan opnieuw gedownload worden. `routines.js` kiest de routes via `opts.onStart` (eigen lijst) en de lijst-callback `onChange` laadt de catalogus opnieuw. `verwijder_foto` kijkt ook naar `routines_bewaard`.

- iPhone-app (`ios/`, branch Iphone_app): SwiftUI-app met WKWebView die de site laadt, plus een widget-extensie voor Live Activities. Project wordt met XcodeGen gegenereerd (`ios/project.yml`) en gebouwd door `.github/workflows/iphone-app.yml` (macOS-runner, niet ondertekend). De brug is `static/native.js`: leest `kd-sessie-<id>` en `kd-live-<id>` uit localStorage en stuurt ze via `webkit.messageHandlers.kd` naar `LiveActivityManager`. Alleen actief in de app (`window.webkit` bestaat dan).
- Liquid Glass: `static/glas.css` (na style.css geladen in base.html) geeft alle knoppen (getint of helder glas) en pop-ups (sessiepaneel, profielmenu, keuzevenster) hetzelfde glazen uiterlijk. In de iPhone-app gebruikt `ios/App/RootView.swift` echt Liquid Glass (`GlasKnop`, `GlasVeld`) als de app met Xcode 26 voor iOS 26 is gebouwd, anders de gewone stijl (de workflow draait op `macos-26` met Xcode 26). Alerts/confirm van de site zijn native `UIAlertController` en worden op iOS 26 vanzelf glas.

## iPhone-app: native Liquid Glass-knoppen (branch iphone_app_experimental)
- `static/native.js` meldt de zichtbare knoppen (AI, Workouts, sessie, +) via de `kd`-brug (`kind:'ui'`) en zet `html.native`; `static/glas.css` verbergt dan de webknoppen (blijven klikbaar via JS).
- `ios/App/GlasBalk.swift` tekent ze native (`GlassEffectContainer` + `.glassEffect`, iOS 26; anders material). Tik -> `window.kdNativeTap(id)` klikt de webknop.

## Hybride app (branch iphone_app_hybride)
- De app toont de echte website (WKWebView) met native Liquid Glass alleen voor de knoppen: menubalk onderaan, timerknop bovenaan de agenda, sessiepaneel en profielmenu (zie ios/App/GlasBalk.swift + static/native.js). Geen aparte native schermen of API nodig.
- Bevat ook de fix dat een afgeronde sessie de lopende timersessie opneemt (absorb_concepts).

## Branch finished_app
- Actuele context voor deze branch staat in `claude context/CONTEXT.md`.
