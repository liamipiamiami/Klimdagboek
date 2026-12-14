#!/bin/bash
set -euo pipefail
umask 022

# Configure this to the root-owned Git checkout used as the update source.
SOURCE=/opt/klimdagboek-source
BRANCH=coach-en-workouts
cd "$SOURCE"

exec 9>/var/lock/klimdagboek-update.lock
flock -n 9 || { echo "Er loopt al een website-update."; exit 1; }

if [ -n "$(git status --porcelain --untracked-files=all)" ]; then
  echo "De broncode bevat lokale wijzigingen; update afgebroken."
  exit 1
fi

git fetch origin "$BRANCH"
git switch --detach "origin/$BRANCH"
exec bash "$SOURCE/update.sh"
