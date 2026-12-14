#!/usr/bin/python3
"""Root-owned systemd path-service that consumes an app update request."""
import fcntl
import os
import re
import stat
import subprocess
import sys
import tempfile
from pathlib import Path

DATA = Path(os.environ.get("DATA", "/var/lib/klimdagboek"))
REQUEST = DATA / "update-request"
STATUS = DATA / "update-status"
UPDATER = "/usr/local/sbin/klimdagboek-update"
LOCK = DATA / ".website-update-request.lock"


def set_status(message):
    fd, temporary = tempfile.mkstemp(prefix=".update-status-", dir=DATA)
    try:
        with os.fdopen(fd, "w") as status_file:
            status_file.write(message + "\n")
        os.chmod(temporary, 0o644)
        os.replace(temporary, STATUS)
    except Exception:
        try:
            os.unlink(temporary)
        except FileNotFoundError:
            pass
        raise


def read_request():
    flags = os.O_RDONLY | getattr(os, "O_NOFOLLOW", 0)
    try:
        fd = os.open(REQUEST, flags)
    except FileNotFoundError:
        return None
    with os.fdopen(fd, "rb") as request_file:
        if not stat.S_ISREG(os.fstat(request_file.fileno()).st_mode):
            raise ValueError("Het updateverzoek is geen normaal bestand.")
        raw = request_file.read(102)
    if len(raw) > 101 or not raw.endswith(b"\n") or raw.count(b"\n") != 1:
        raise ValueError("Het updateverzoek heeft een ongeldig formaat.")
    branch = raw[:-1].decode("ascii")
    if not re.fullmatch(r"[A-Za-z0-9._/-]{1,100}", branch):
        raise ValueError("Het updateverzoek bevat een ongeldige branchnaam.")
    os.unlink(REQUEST)
    return branch


def main():
    DATA.mkdir(parents=True, exist_ok=True)
    with LOCK.open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        try:
            branch = read_request()
        except (OSError, UnicodeDecodeError, ValueError) as error:
            set_status(f"Update mislukt: {error}")
            print(f"Updateverzoek geweigerd: {error}", file=sys.stderr)
            return 1
        if branch is None:
            return 0
        set_status(f"Update van branch {branch} wordt uitgevoerd.")
        try:
            result = subprocess.run([UPDATER, branch], check=False)
        except (OSError, ValueError) as error:
            set_status(f"Update mislukt: updater kon niet starten ({error}).")
            print(f"Updater starten mislukt: {error}", file=sys.stderr)
            return 1
        if result.returncode:
            set_status(f"Update mislukt (exitcode {result.returncode}). Bekijk journalctl -u klimdagboek-update.service.")
            return result.returncode
        try:
            version = (DATA / "versie").read_text().strip()[:7]
        except OSError:
            version = "onbekend"
        set_status(f"Update voltooid: {branch}, versie {version}.")
        return 0


if __name__ == "__main__":
    raise SystemExit(main())
