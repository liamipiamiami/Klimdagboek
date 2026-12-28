"""Databaseschema, ook gebruikt door het accountscript. Oude gegevens gaan naar het eerste account."""
import datetime, json, os, re, sqlite3

KOLOMMEN = (("start_tijd", "TEXT"), ("eind_tijd", "TEXT"), ("slaap_van", "TEXT"), ("slaap_tot", "TEXT"),
            ("blokken", "TEXT"), ("cafeine", "INTEGER"), ("eten_voor", "TEXT"), ("eten_na", "TEXT"),
            ("plezier", "REAL"), ("boulders", "TEXT"), ("gewicht", "REAL"), ("gebruiker", "INTEGER"), ("supplementen", "TEXT"),
            ("sets", "TEXT"), ("live_id", "TEXT"), ("concept", "INTEGER"), ("routine", "TEXT"),
            ("timer", "TEXT"), ("volgorde", "TEXT"))


def _columns(conn, table):
    return {r[1] for r in conn.execute(f"PRAGMA table_info({table})")}


def init(db_path):
    conn = sqlite3.connect(db_path, timeout=10)
    conn.execute("PRAGMA journal_mode=WAL")
    with conn:
        conn.execute("""CREATE TABLE IF NOT EXISTS trainingen (
            id INTEGER PRIMARY KEY AUTOINCREMENT, datum TEXT NOT NULL, type TEXT NOT NULL,
            duur_min INTEGER, intensiteit INTEGER, niveau TEXT, oefeningen TEXT, gevoel INTEGER,
            slaap_uren REAL, pijn TEXT, notities TEXT,
            aangemaakt TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
            gewijzigd TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP)""")
        have = _columns(conn, "trainingen")
        for column, kind in KOLOMMEN:
            if column not in have:
                conn.execute(f"ALTER TABLE trainingen ADD COLUMN {column} {kind}")
        conn.execute("CREATE INDEX IF NOT EXISTS idx_gebruiker ON trainingen(gebruiker, datum)")
        conn.execute("CREATE UNIQUE INDEX IF NOT EXISTS idx_live ON trainingen(gebruiker, live_id)")
        conn.execute("""CREATE TABLE IF NOT EXISTS gebruikers (
            id INTEGER PRIMARY KEY AUTOINCREMENT, naam TEXT NOT NULL UNIQUE COLLATE NOCASE,
            wachtwoord TEXT NOT NULL, beheerder INTEGER NOT NULL DEFAULT 0)""")

        conn.execute("""CREATE TABLE IF NOT EXISTS bewaard (
            gebruiker INTEGER NOT NULL, naam TEXT NOT NULL,
            tijd TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP, PRIMARY KEY (gebruiker, naam))""")
        have = _columns(conn, "bewaard")
        for column in ("basis", "instellingen"):  # aangepaste oefening: oorspronkelijke naam en eigen waarden
            if column not in have:
                conn.execute(f"ALTER TABLE bewaard ADD COLUMN {column} TEXT")

        conn.execute("""CREATE TABLE IF NOT EXISTS weekfases (
            gebruiker INTEGER NOT NULL, week TEXT NOT NULL, fase TEXT NOT NULL,
            PRIMARY KEY (gebruiker, week))""")
        conn.execute("UPDATE weekfases SET fase='volume' WHERE fase='power'")  # fase Power heet nu Volume
        # fases per dag: bij de eerste keer worden de bestaande weken omgezet naar zeven dagen
        nieuw = conn.execute("SELECT 1 FROM sqlite_master WHERE type='table' AND name='dagfases'").fetchone() is None
        conn.execute("""CREATE TABLE IF NOT EXISTS dagfases (
            gebruiker INTEGER NOT NULL, dag TEXT NOT NULL, fase TEXT NOT NULL,
            PRIMARY KEY (gebruiker, dag))""")
        if nieuw:
            for gebruiker, week, fase in conn.execute("SELECT gebruiker, week, fase FROM weekfases").fetchall():
                try:
                    maandag = datetime.date.fromisoformat(week)
                except ValueError:
                    continue
                conn.executemany("INSERT OR IGNORE INTO dagfases (gebruiker, dag, fase) VALUES (?,?,?)",
                                 [(gebruiker, (maandag + datetime.timedelta(days=i)).isoformat(), fase) for i in range(7)])
        conn.execute("""CREATE TABLE IF NOT EXISTS oefening_categorieen (
            id INTEGER PRIMARY KEY AUTOINCREMENT, naam TEXT NOT NULL UNIQUE COLLATE NOCASE)""")
        conn.execute("""CREATE TABLE IF NOT EXISTS oefeningen_extra (
            id INTEGER PRIMARY KEY AUTOINCREMENT, naam TEXT NOT NULL UNIQUE COLLATE NOCASE, categorie INTEGER,
            info TEXT, uitleg TEXT, foto TEXT, modus TEXT NOT NULL DEFAULT 'reps', sets INTEGER NOT NULL DEFAULT 3,
            doel INTEGER NOT NULL DEFAULT 8, rust INTEGER NOT NULL DEFAULT 90, stretch INTEGER NOT NULL DEFAULT 0)""")
        # Routines onder gebruiker 0 vormen de gedeelde lijst die beheerders beheren.
        conn.execute("""CREATE TABLE IF NOT EXISTS routines (
            id INTEGER PRIMARY KEY AUTOINCREMENT, gebruiker INTEGER NOT NULL, naam TEXT NOT NULL COLLATE NOCASE,
            modus TEXT NOT NULL DEFAULT 'reps', sets TEXT NOT NULL, UNIQUE (gebruiker, naam))""")
        admin = conn.execute("SELECT id FROM gebruikers WHERE beheerder=1 ORDER BY id LIMIT 1").fetchone()
        if admin:
            conn.execute("UPDATE OR IGNORE routines SET gebruiker=0 WHERE gebruiker=?", (admin[0],))
        conn.execute("""CREATE TABLE IF NOT EXISTS routines_bewaard (
            id INTEGER PRIMARY KEY AUTOINCREMENT, gebruiker INTEGER NOT NULL, bron_id INTEGER NOT NULL,
            naam TEXT NOT NULL COLLATE NOCASE, modus TEXT NOT NULL DEFAULT 'reps', sets TEXT NOT NULL,
            UNIQUE (gebruiker, bron_id))""")
        conn.execute("""CREATE TABLE IF NOT EXISTS oefening_fotos (naam TEXT PRIMARY KEY, foto TEXT NOT NULL)""")
        # wat de beheerder aan een ingebouwde oefening veranderde: naam, tekst en plaatje (naam = de originele naam)
        conn.execute("""CREATE TABLE IF NOT EXISTS oefening_aanpassingen (
            naam TEXT PRIMARY KEY, nieuwe_naam TEXT, tekst TEXT, foto TEXT)""")
        if "categorie" not in _columns(conn, "oefening_aanpassingen"):  # NULL = standaard (Fingers), 'overig' of 'c<id>'
            conn.execute("ALTER TABLE oefening_aanpassingen ADD COLUMN categorie TEXT")
        conn.execute("INSERT OR IGNORE INTO oefening_aanpassingen (naam, foto) SELECT naam, foto FROM oefening_fotos")
        conn.execute("DELETE FROM oefening_fotos")
        # de keuze tussen een en twee armen bestaat niet meer: bewaarde grepen krijgen de naam zonder dat label
        arm_label = re.compile(r" · (2 armen|1 arm)$")
        for rij in conn.execute("SELECT rowid, gebruiker, naam, basis FROM bewaard").fetchall():
            nieuw = arm_label.sub("", rij[2])
            if nieuw == rij[2]:
                continue
            if conn.execute("SELECT 1 FROM bewaard WHERE gebruiker=? AND naam=?", (rij[1], nieuw)).fetchone():
                conn.execute("DELETE FROM bewaard WHERE rowid=?", (rij[0],))
            else:
                conn.execute("UPDATE bewaard SET naam=?, basis=? WHERE rowid=?", (nieuw, arm_label.sub("", rij[3] or rij[2]), rij[0]))
        conn.execute("""CREATE TABLE IF NOT EXISTS fasenamen (
            gebruiker INTEGER NOT NULL, fase TEXT NOT NULL, naam TEXT NOT NULL,
            PRIMARY KEY (gebruiker, fase))""")

        conn.execute("""CREATE TABLE IF NOT EXISTS gezondheid_dag (
            gebruiker INTEGER NOT NULL, dag TEXT NOT NULL, rust_hr INTEGER, hrv REAL, slaap_min INTEGER,
            bed_min INTEGER, licht INTEGER, diep INTEGER, rem INTEGER, PRIMARY KEY (gebruiker, dag))""")
        conn.execute("""CREATE TABLE IF NOT EXISTS gezondheid_sync (
            gebruiker INTEGER PRIMARY KEY, tijd REAL, fout TEXT)""")
        for column in ("slaap_van", "slaap_tot"):
            if column not in _columns(conn, "gezondheid_dag"):
                conn.execute(f"ALTER TABLE gezondheid_dag ADD COLUMN {column} TEXT")

        for table, columns in (("gezondheid_dag", ("stages", "hr", "hrv_reeks", "extra")), ("trainingen", ("tijdlijn", "hr", "kcal", "hrv_reeks", "extra"))):
            for column in columns:
                if column not in _columns(conn, table):
                    conn.execute(f"ALTER TABLE {table} ADD COLUMN {column} TEXT")
        conn.execute("CREATE TABLE IF NOT EXISTS voorkeuren (gebruiker INTEGER PRIMARY KEY, onderdelen TEXT, max_hr INTEGER)")

        old = _columns(conn, "boardsesh_ticks")
        if old and "gebruiker" not in old:
            conn.execute("ALTER TABLE boardsesh_ticks RENAME TO ticks_oud")
            conn.execute("DROP TABLE IF EXISTS boardsesh_sync")
        conn.execute("""CREATE TABLE IF NOT EXISTS boardsesh_ticks (
            gebruiker INTEGER NOT NULL, id TEXT NOT NULL, datum TEXT NOT NULL, data TEXT NOT NULL,
            PRIMARY KEY (gebruiker, id))""")
        conn.execute("""CREATE TABLE IF NOT EXISTS boardsesh_sync (
            gebruiker INTEGER PRIMARY KEY, cursor TEXT, tijd REAL, fout TEXT)""")
        if old and "gebruiker" not in old:
            conn.execute("INSERT INTO boardsesh_ticks SELECT 0, id, datum, data FROM ticks_oud")
            conn.execute("DROP TABLE ticks_oud")
    conn.close()


def claim(db_path, user_id):
    """Alles van voor de accounts (en de oude Boardsesh-koppeling) aan dit account geven."""
    conn = sqlite3.connect(db_path, timeout=10)
    with conn:
        conn.execute("UPDATE trainingen SET gebruiker=? WHERE gebruiker IS NULL", (user_id,))
        conn.execute("UPDATE boardsesh_ticks SET gebruiker=? WHERE gebruiker=0", (user_id,))
    conn.close()
    folder = os.path.dirname(os.path.abspath(db_path))
    shared = os.path.join(folder, "boardsesh.json")
    try:
        with open(shared) as f:
            data = json.load(f)
    except (OSError, ValueError):
        return
    tokens = {k: data.pop(k) for k in ("access", "refresh") if k in data}
    if tokens:
        for path, content in ((os.path.join(folder, f"boardsesh-{user_id}.json"), tokens), (shared, data)):
            with os.fdopen(os.open(path, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600), "w") as f:
                json.dump(content, f)
