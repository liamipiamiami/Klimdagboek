#!/bin/bash
set -euo pipefail
umask 022
APP=${APP:-/opt/klimdagboek}
DATA=${DATA:-/var/lib/klimdagboek}
BACKUP=${BACKUP:-/var/backups/klimdagboek}
TEST_URL=${TEST_URL:-http://127.0.0.1:3030/login}
BEGIN=acff9c9

# Configure this to the root-owned Git checkout used as the update source.
SOURCE=/opt/klimdagboek-source
BRANCH=${1:-coach-en-workouts}
if [ "$#" -gt 1 ] || [ "${#BRANCH}" -gt 100 ] || ! git check-ref-format --branch "$BRANCH" >/dev/null 2>&1; then
  echo "Gebruik: klimdagboek-update BRANCH"
  exit 2
fi
cd "$SOURCE"
if [ "$(stat -c '%u' "$SOURCE")" != 0 ] || find "$SOURCE" -xdev -perm /022 -print -quit | grep -q .; then
  echo "De broncheckout moet root-beheerd zijn en mag niet schrijfbaar zijn voor groep of anderen."
  exit 1
fi

exec 9>/var/lock/klimdagboek-update.lock
flock -n 9 || { echo "Er loopt al een website-update."; exit 1; }

if [ -n "$(git status --porcelain --untracked-files=all)" ]; then
  echo "De broncode bevat lokale wijzigingen; update afgebroken."
  exit 1
fi

git fetch origin "refs/heads/$BRANCH:refs/remotes/origin/$BRANCH"
git switch --detach "origin/$BRANCH"
if [ ! -f "$APP/app.py" ]; then
  echo "Geen website gevonden in $APP"
  exit 1
fi

# Weiger lokale wijzigingen in de live code; er wordt niets aangepast voordat de backup is gemaakt.
oud=$(cat "$DATA/versie" 2>/dev/null || echo "$BEGIN")
[[ "$oud" =~ ^[0-9a-f]{7,40}$ ]] || oud=$BEGIN
anders=()
while IFS= read -r file; do
  [ -f "$APP/$file" ] || continue
  if git cat-file -e "$oud:$file" 2>/dev/null && git show "$oud:$file" | cmp -s - "$APP/$file"; then
    continue
  fi
  cmp -s "$file" "$APP/$file" || anders+=("$file")
done < <(git ls-tree -r --name-only "$oud" 2>/dev/null | grep -E '^([^/]+\.py|templates/|static/)' || true)
if [ ${#anders[@]} -gt 0 ]; then
  echo "De live website bevat lokale codewijzigingen; update afgebroken:"
  printf '  %s\n' "${anders[@]}"
  exit 1
fi

nu=$(date +%Y%m%d-%H%M%S)-$$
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
    printf '%s\n' "$BRANCH" > "$DATA/versie-branch"
    echo "Klaar: website bijgewerkt naar $BRANCH. Backup: $BACKUP/code-$nu.tar.gz"
    exit 0
  fi
done

echo "De website start niet met de nieuwe code; de backup wordt teruggezet."
tar -xzf "$BACKUP/code-$nu.tar.gz" -C "$APP"
systemctl restart klimdagboek
echo "Stuur mij de uitvoer van: sudo journalctl -u klimdagboek -n 40 --no-pager"
exit 1
