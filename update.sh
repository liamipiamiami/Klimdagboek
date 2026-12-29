#!/bin/bash
# Zet de code uit deze map op de server. Gebruik:  git pull && sudo bash update.sh
# Database, sleutels en venv blijven staan. Gaat het mis, dan komt de oude code terug.
set -euo pipefail
umask 022
APP=${APP:-/opt/klimdagboek}
DATA=${DATA:-/var/lib/klimdagboek}
BACKUP=${BACKUP:-/var/backups/klimdagboek}
TEST_URL=${TEST_URL:-http://127.0.0.1:3030/login}
BEGIN=acff9c9   # de code zoals die eerst op de server stond
SRC=$(cd "$(dirname "$0")" && pwd)
cd "$SRC"
[ -f "$APP/app.py" ] || { echo "Geen website gevonden in $APP"; exit 1; }

# is er op de server zelf iets aangepast dat nu verloren zou gaan?
oud=$(cat "$DATA/versie" 2>/dev/null || echo "$BEGIN")
anders=()
while IFS= read -r f; do
  [ -f "$APP/$f" ] || continue
  git show "$oud:$f" | cmp -s - "$APP/$f" || cmp -s "$f" "$APP/$f" || anders+=("$f")
done < <(git ls-tree -r --name-only "$oud" | grep -E '^([^/]+\.py|templates/|static/)')
if [ ${#anders[@]} -gt 0 ] && [ "${1:-}" != "--toch" ]; then
  echo "Deze bestanden zijn op de server zelf aangepast en zouden worden overschreven:"
  printf '  %s\n' "${anders[@]}"
  echo "Er is niets veranderd. Toch doorgaan (er wordt eerst een kopie gemaakt): sudo bash update.sh --toch"
  exit 1
fi

# kopie van code en database
nu=$(date +%Y%m%d-%H%M%S)
mkdir -p "$BACKUP"; chmod 700 "$BACKUP"
tar -czf "$BACKUP/code-$nu.tar.gz" -C "$APP" --exclude=./venv .
if [ -f "$DATA/klimdagboek.db" ]; then
  python3 - "$DATA/klimdagboek.db" "$BACKUP/db-$nu.db" <<'PY'
import sqlite3, sys
bron, doel = sqlite3.connect(sys.argv[1]), sqlite3.connect(sys.argv[2])
bron.backup(doel)
doel.close(); bron.close()
PY
fi

mkdir -p "$APP/templates" "$APP/static"
cp ./*.py "$APP/"
cp templates/*.html "$APP/templates/"
find static -type f -exec cp --parents {} "$APP/" \;
systemctl restart klimdagboek

for _ in $(seq 20); do
  sleep 1
  if curl -fsS -o /dev/null "$TEST_URL"; then
    git rev-parse HEAD > "$DATA/versie"
    echo "Klaar: de website is bijgewerkt. Kopie van de oude versie: $BACKUP/code-$nu.tar.gz"
    exit 0
  fi
done
echo "De website start niet met de nieuwe code; de oude wordt teruggezet."
tar -xzf "$BACKUP/code-$nu.tar.gz" -C "$APP"
systemctl restart klimdagboek
echo "Stuur mij de uitvoer van: sudo journalctl -u klimdagboek -n 40 --no-pager"
exit 1
