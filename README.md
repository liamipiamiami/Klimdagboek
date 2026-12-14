# Klimdagboek
een opensource klimdagboek website die je kan self hosten. je kan het linken aan je boardsesh account

## Accounts beheren

Er is geen registratiepagina. De eerste accountbeheerder wordt automatisch admin. Daarna kun je accounts bekijken en een bestaand account admin maken:

```sh
python3 accounts.py lijst
python3 accounts.py beheerder GEBRUIKERSNAAM
```

Gebruik `KD_DB=/pad/naar/klimdagboek.db` als de database niet op de standaardlocatie staat. Voer deze commando's uit met dezelfde account en database-instellingen als de website.

## Eigen AI-onderzoeken

Een admin kan in **Instellingen → Eigen onderzoeken** onderzoeken toevoegen met een titel en `http`- of `https`-link, optioneel aangevuld met een samenvatting voor de AI. Kies bij de AI-instellingen welke toegevoegde onderzoeken de coach mag gebruiken; studies kunnen daar ook worden verwijderd. De AI-provider kan links mogelijk niet zelf openen, dus voeg relevante bevindingen toe als samenvatting.

## Website bijwerken vanuit Instellingen

In Pterodactyl kan `sudo` vanuit de app-container geblokkeerd zijn. De updateknop werkt daarom zonder `sudo`: de app haalt bestanden van de gekozen GitHub-branch op, maakt een codebackup en vraagt het Pterodactyl-panel om de server te herstarten.

Stel deze omgevingsvariabelen in bij de serverconfiguratie in Pterodactyl:

- `KD_PANEL_URL`: HTTPS-adres van het panel, bijvoorbeeld `https://panel.example.com`.
- `KD_PANEL_SERVER_ID`: server identifier zoals die in het panel staat.
- `KD_PANEL_API_TOKEN`: Client API-token met toestemming om deze server te herstarten. Bewaar dit alleen als servervariabele; commit of deel het token niet.

De app moet als eigen procesgebruiker de geïnstalleerde app-map en map met de database kunnen schrijven. In Instellingen toont de app de huidige commitversie en branch. Vul bijwerken een bestaande GitHub-branch in; `main` en `coach-en-workouts` staan als suggesties klaar. Bijwerken bewaart een codebackup in `backups/` naast de database. Als het panel de herstart niet accepteert, blijft de nieuwe code staan en moet de server handmatig vanuit Pterodactyl worden herstart.

Voor handmatig bijwerken via een terminal kun je `git pull --ff-only origin coach-en-workouts` uitvoeren en daarna `sudo bash update.sh`.
