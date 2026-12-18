# Klimdagboek voor iPhone (native)

Dit is geen webview. De app is SwiftUI voor **iOS 26** en praat alleen met de JSON-API op je eigen server (`/api/v1`). De website blijft werken zoals hij was; de app laadt die pagina's niet.

Knoppen gebruiken het officiële Liquid Glass van Apple: `buttonStyle(.glass)`, `buttonStyle(.glassProminent)` en `glassEffect`.

## Server

Zet deze branch op de server (Instellingen → bijwerken, branch `iphone_app_grok_v3`) en herstart. Daarna bestaat:

- `GET /api/v1/status` — live, zonder login
- `POST /api/v1/login` met `{"naam","wachtwoord"}` → `{"token"}`
- daarna `Authorization: Bearer <token>`

Agenda, sessies, trainingen, workouts, routines, fases, de AI-coach, wachtwoord en Boardsesh-sync zitten op dezelfde prefix. Beheer van de site (AI-sleutel, oefeningen-foto's, website-update) blijft op de website.

## Bouwen

De workflow **iPhone-app bouwen** draait bij een push naar `iphone_app_grok_v3` die `ios/` of `api.py` raakt. Download daarna `Klimdagboek.ipa` bij Releases: `iphone-grok-v3`, of `iphone-polished` voor de branch `iphone_app_polished`.

Een lopende sessie zet een Live Activity op het toegangsscherm: de timer loopt door en daaronder staat hoe de minuten over de blokken verdeeld zijn. Die verschijnt pas na het installeren van deze IPA.

De build is niet ondertekend. Installeer hem met Sideloader of AltServer. Er is Xcode 26 voor nodig (Liquid Glass bestaat niet in oudere SDK's). De app draait alleen op iOS 26.

De eerste keer vul je het adres van je server in, bijvoorbeeld `https://klimdagboek.nblocks.nl`, en je logt in met hetzelfde account als op de website.
