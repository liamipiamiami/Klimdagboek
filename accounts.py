"""Accounts beheren op de server (er is bewust geen registratiepagina)."""
import glob, os, re, sqlite3, sys
from getpass import getpass
from werkzeug.security import generate_password_hash

import database

DB = os.environ.get("KD_DB", "/var/lib/klimdagboek/klimdagboek.db")
USAGE = ("Gebruik: klimdagboek-account  nieuw NAAM | wachtwoord NAAM | lijst | "
         "beheerder NAAM | verwijder NAAM")


def ask_password():
    first = getpass("Wachtwoord (min. 10 tekens): ")
    if len(first) < 10:
        sys.exit("Te kort.")
    if first != getpass("Nogmaals: "):
        sys.exit("Niet gelijk.")
    return generate_password_hash(first)


def main(args):
    os.umask(0o077)
    database.init(DB)
    conn = sqlite3.connect(DB, timeout=10)
    command, name = (args + ["", ""])[:2]
    if command == "lijst":
        for row in conn.execute("SELECT naam, beheerder FROM gebruikers ORDER BY id"):
            print(row[0], "(beheerder)" if row[1] else "")
        return
    if command not in ("nieuw", "wachtwoord", "verwijder", "zorg", "beheerder") or not re.fullmatch(r"[A-Za-z0-9_.-]{2,30}", name):
        sys.exit(USAGE)
    found = conn.execute("SELECT id FROM gebruikers WHERE naam=?", (name,)).fetchone()

    if command == "beheerder":
        if not found:
            sys.exit("Dat account bestaat niet.")
        with conn:
            conn.execute("UPDATE gebruikers SET beheerder=1 WHERE id=?", (found[0],))
        return print(f"Account {name} is nu beheerder.")

    if command in ("nieuw", "zorg"):
        if found:
            if command == "zorg":
                return print(f"Account {name} bestaat al.")
            sys.exit("Die naam bestaat al.")
        hashed = args[2] if command == "zorg" else ask_password()
        first = not conn.execute("SELECT 1 FROM gebruikers").fetchone()
        with conn:
            user_id = conn.execute("INSERT INTO gebruikers (naam, wachtwoord, beheerder) VALUES (?,?,?)",
                                   (name, hashed, int(first))).lastrowid
        if first:
            database.claim(DB, user_id)
        return print(f"Account {name} gemaakt.")

    if not found:
        sys.exit("Dat account bestaat niet.")
    user_id = found[0]
    if command == "wachtwoord":
        with conn:
            conn.execute("UPDATE gebruikers SET wachtwoord=? WHERE id=?", (ask_password(), user_id))
        return print("Wachtwoord aangepast.")
    if input(f"Alle gegevens van {name} wissen? Typ de naam ter bevestiging: ").strip().lower() != name.lower():
        sys.exit("Afgebroken.")
    with conn:
        for table in ("trainingen", "boardsesh_ticks", "boardsesh_sync", "bewaard", "routines", "routines_bewaard"):
            conn.execute(f"DELETE FROM {table} WHERE gebruiker=?", (user_id,))
        conn.execute("DELETE FROM gebruikers WHERE id=?", (user_id,))
    folder = os.path.dirname(os.path.abspath(DB))
    for path in glob.glob(os.path.join(folder, f"boardsesh-{user_id}.json")) + \
            glob.glob(os.path.join(folder, "avatars", f"{user_id}.jpg")):
        os.remove(path)
    print("Account verwijderd.")


if __name__ == "__main__":
    main(sys.argv[1:])
