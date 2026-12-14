# Agent context en geschiedenis

## Projectcontext

- Klimdagboek is een Nederlandstalige Flask-app voor klimtrainingen, met SQLite voor accounts en trainingsgegevens.
- Adminrechten staan in `gebruikers.beheerder`; beheeracties moeten `admin_only()` gebruiken en POST-formulieren bevatten een CSRF-token.
- AI-sleutels en gedeelde AI-instellingen staan in het afgeschermde `ai.json` naast de database. Gebruik `ai.load()` en `ai.save()` om deze instellingen te beheren.
- De AI-coach gebruikt `ai.system_prompt()` voor de prompt en de geselecteerde onderzoeksbronnen. `onderzoek.py` bouwt de bronrichtlijnen.
- De beheerdersinstellingen staan in `templates/instellingen.html`; de onderzoeksbronnenpagina staat in `templates/onderzoek.html`.
- De updater werkt de branch `coach-en-workouts` bij via een root-beheerd helper-script. Serverpaden en servicegebruikers verschillen per installatie; zet geen servergeheimen of privégegevens in de repository.

## Taakgeschiedenis

1. AI-sleutels kunnen wissen zonder per ongeluk een bestaande sleutel leeg te overschrijven; admins kunnen AI-prompts, standaardprovider en bronnen beheren.
2. De accountterminal ondersteunt `lijst` en `beheerder NAAM`. Website-updates draaien zonder `sudo` in de app-container en gebruiken optionele Pterodactyl Client API-configuratie voor herstart.
3. AI-bronnen zijn veranderd van een vaste lijst naar eigen studies: admins voegen titel, HTTP(S)-link en optionele AI-samenvatting toe, kiezen welke studies de AI gebruikt en kunnen studies verwijderen.
4. Het studiebeheer in Instellingen is compacter gemaakt met een inklapbare lijst en een apart inklapbaar toevoegformulier.
5. De AI-chat heeft geen ChatGPT-kopieerknop, onderzoekslink of vooraf ingevulde vraagknoppen meer. De admin-updatepagina toont de commit en branch en laat een branch kiezen.

## Werkafspraken

- Behoud de Nederlandstalige gebruikersinterface.
- Valideer invoer op de server; vertrouw niet op alleen HTML-validatie.
- Sta voor studielinks alleen `http` en `https` toe en voorkom HTML/JavaScript-uitvoering vanuit gebruikersinvoer.
- De AI-provider krijgt de studietitel, link en eventuele samenvatting; ga er niet van uit dat de provider de link zelf kan openen.
- Draai bij wijzigingen minimaal Python-compilatie, JavaScript-syntaxiscontrole en gerichte Flask-tests voor admin- en bronbeheer.
- De Pterodactyl-update gebruikt `KD_PANEL_URL`, `KD_PANEL_SERVER_ID` en `KD_PANEL_API_TOKEN`; houd de token buiten Git en de database.
