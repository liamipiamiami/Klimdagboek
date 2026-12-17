# Klimdagboek voor iPhone

Een kleine iPhone-app die je eigen website laadt (dezelfde Flask-site) en daarnaast **Live Activities** toont:
de sessietimer en de workout (set, rust) op het toegangsscherm en in het Dynamic Island.

## Hoe het werkt

- `App/` is een SwiftUI-app met een `WKWebView`. Het adres van je server vul je de eerste keer in de app in
  (of je zet het bij het bouwen vast, zie hieronder). Inloggen, camera, timers: alles werkt zoals in Safari.
- `Widgets/` is de widget-extensie met het uiterlijk van de Live Activity. De klok tikt iOS zelf door,
  er zijn geen pushberichten of Apple-server nodig.
- `static/native.js` in de website is de brug. Die kijkt naar de lopende sessie en workout en geeft die door aan de app.
  In een gewone browser doet het bestand niets.
- Tijdens een workout speelt de site een stil geluid (`static/stil.wav`), zodat de pagina doortelt als de
  telefoon op slot zit. De app heeft daarvoor de achtergrondmodus Audio.

## Bouwen (zonder Mac)

1. Zet op GitHub bij **Settings → Secrets and variables → Actions → Variables** een variabele `SERVER_URL`
   met het adres van je server, bijvoorbeeld `https://klim.example.nl`. Dit is optioneel: laat je het leeg,
   dan vraagt de app er bij de eerste start naar.
2. De workflow `iPhone-app bouwen` draait bij elke push naar `Iphone_app` of `main` die iets in `ios/` verandert,
   en je kunt hem handmatig starten via **Actions → iPhone-app bouwen → Run workflow**.
3. Download na afloop `Klimdagboek.ipa` via **Releases → Klimdagboek iPhone-app (laatste build)** (vaste link: `https://github.com/<jouw-naam>/Klimdagboek/releases/tag/iphone-latest`). Het zit ook als zip in het artifact **Klimdagboek-ipa** onderaan de run-pagina.

De build is **niet ondertekend**. Dat doe je bij het installeren.

## Installeren vanaf Linux

Onderteken en installeer `Klimdagboek.ipa` met je Apple-ID via **Sideloader** of **AltServer-Linux**
(de iPhone staat aan de computer, of op hetzelfde wifi bij AltServer).

- Met een gratis Apple-ID verloopt de app na 7 dagen. AltServer kan hem automatisch vernieuwen zolang de computer aanstaat.
- Met een Apple Developer-account (99 euro per jaar) duurt het een jaar en kan het via TestFlight.
- Zet daarna op de iPhone bij **Instellingen → Klimdagboek → Live Activiteiten** aan (staat standaard aan).

## Wat nog niet gecontroleerd is

Deze code is niet op een Mac of in Xcode getest. Als de build in GitHub Actions faalt, open dan de mislukte run
en kopieer de foutmelding bij de rode stap. Of Live Activities werken als de app met een gratis Apple-ID is
ondertekend, weet je pas na de eerste installatie.

## Aanpassen

- Bundel-ID's staan in `project.yml` (`com.klimdagboek.app` en `.widgets`). Sideloader past ze zo nodig aan.
- Het uiterlijk van de Live Activity staat in `Widgets/TimerLiveActivity.swift`.
- Welke gegevens de site doorgeeft staat in `static/native.js`.

## Liquid Glass

De website heeft eigen glas in `static/glas.css`. De workflow bouwt de app met Xcode 26 (`macos-26`), dus op een iPhone met iOS 26 gebruiken de eigen schermen van de app (adres invoeren, foutscherm) en de systeemmeldingen het echte Apple Liquid Glass. Op oudere iOS-versies zie je de gewone stijl. Dit stuk is niet in Xcode getest; faalt de build, kopieer dan de foutmelding uit de mislukte stap.
