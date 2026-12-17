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

De admin-updateknop schrijft een branchverzoek in de datamap. Een root-beheerde systemd path-service ziet het verzoek, valideert de branch, maakt een code- en databasebackup en herstart `klimdagboek`. Zo hoeft de webapp geen `sudo` uit te voeren en kan `NoNewPrivileges` aan blijven staan.

1. Plaats een root-beheerde Git-checkout op `/opt/klimdagboek-source`: `sudo git clone -b coach-en-workouts --single-branch https://github.com/liamipiamiami/Klimdagboek.git /opt/klimdagboek-source`.
2. Installeer de root-updaters:

   ```sh
   sudo install -o root -g root -m 755 /opt/klimdagboek-source/update-latest.sh /usr/local/sbin/klimdagboek-update
   sudo install -o root -g root -m 755 /opt/klimdagboek-source/update-request.py /usr/local/sbin/klimdagboek-update-request
   ```

3. Installeer en activeer de systemd path-service:

   ```sh
   sudo install -o root -g root -m 644 /opt/klimdagboek-source/systemd/klimdagboek-update.path /etc/systemd/system/
   sudo install -o root -g root -m 644 /opt/klimdagboek-source/systemd/klimdagboek-update.service /etc/systemd/system/
   sudo systemctl daemon-reload
   sudo systemctl enable --now klimdagboek-update.path
   sudo systemctl restart klimdagboek
   ```

De app toont de laatst geïnstalleerde commit en branch. De branchkeuze is vrij invulbaar; `main` en `coach-en-workouts` staan als suggesties klaar. Bij een fout bekijk je `sudo journalctl -u klimdagboek-update.service -n 50 --no-pager`. De voorbeeldunits gebruiken `/var/lib/klimdagboek` en `/opt/klimdagboek-source`; pas die paden aan als jouw installatie andere paden gebruikt. Handmatig bijwerken kan met `cd /opt/klimdagboek-source && sudo git fetch origin && sudo bash update.sh`.

## iPhone-app

Branch `iphone_app_grok_v2` voegt een JSON-API toe (`/api/v1`) en een native iOS 26-app met Liquid Glass. De app praat met de server, niet met de HTML-site. Zie [ios/README.md](ios/README.md).

