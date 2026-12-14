"""Dagelijkse kopie van de database; bewaart de laatste 30."""
import glob, os, sqlite3
from datetime import date

src = os.environ.get("KD_DB", "/var/lib/klimdagboek/klimdagboek.db")
folder = os.path.join(os.path.dirname(src), "backups")
os.makedirs(folder, exist_ok=True)
with sqlite3.connect(src) as a, sqlite3.connect(os.path.join(folder, f"{date.today()}.db")) as b:
    a.backup(b)
for old in sorted(glob.glob(os.path.join(folder, "*.db")))[:-30]:
    os.remove(old)
