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

De admin-updateknop installeert de nieuwste commit van de GitHub-branch `coach-en-workouts`. Omdat de update ook bestanden onder `/opt` vervangt en de service herstart, vereist dit een aparte, root-beheerde updater; de webapp voert geen vrije shellopdrachten uit.

1. Plaats de Git-checkout van deze repository op de server, bijvoorbeeld `/opt/klimdagboek-source`, en zorg dat deze root-beheerd is.
2. Bewerk `update-latest.sh` zodat `SOURCE` naar die checkout wijst (deze moet een aparte map zijn, niet dezelfde als `APP`). Controleer ook de `APP`- en `DATA`-paden in `update.sh`.
3. Installeer de updater als root-beheerd script: `sudo install -o root -g root -m 755 update-latest.sh /usr/local/sbin/klimdagboek-update`.
4. Geef de webservice-account uitsluitend toestemming om dit vaste script als root uit te voeren. Maak bijvoorbeeld met `sudo visudo -f /etc/sudoers.d/klimdagboek-update` een regel met `www-data ALL=(root) NOPASSWD: /usr/local/sbin/klimdagboek-update` (vervang `www-data` door de service-account van jouw installatie).

De app gebruikt standaard `/usr/local/sbin/klimdagboek-update`; een andere absolute locatie kan met `KD_UPDATE_HELPER` worden ingesteld. De updater stopt als de broncheckout lokale wijzigingen bevat, haalt daarna de nieuwste `coach-en-workouts` op en gebruikt `update.sh` inclusief de bestaande backup- en herstelstappen.
