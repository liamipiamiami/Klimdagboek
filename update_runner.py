"""Werk de app-code bij uit een GitHub-branch en herstart via Pterodactyl."""
import io
import fcntl
import json
import os
import re
import shutil
import stat
import sys
import tempfile
import urllib.error
import urllib.parse
import urllib.request
import zipfile
from datetime import datetime, timezone
from pathlib import Path, PurePosixPath

REPOSITORY = "liamipiamiami/Klimdagboek"
ARCHIVE_LIMIT = 50 * 1024 * 1024
FILE_LIMIT = 10 * 1024 * 1024


def read_url(url, accept="application/vnd.github+json", headers=None, limit=ARCHIVE_LIMIT):
    request_headers = {"Accept": accept, "User-Agent": "Klimdagboek-updater"}
    request_headers.update(headers or {})
    req = urllib.request.Request(url, headers=request_headers)
    with urllib.request.urlopen(req, timeout=30) as response:
        body = response.read(limit + 1)
    if len(body) > limit:
        raise RuntimeError("Het updatebestand is groter dan toegestaan.")
    return body


def release_archive(branch):
    if not isinstance(branch, str) or not re.fullmatch(r"[A-Za-z0-9._/-]{1,100}", branch):
        raise ValueError("Ongeldige branchnaam.")
    branches = json.loads(read_url(
        f"https://api.github.com/repos/{REPOSITORY}/branches?per_page=100", limit=2 * 1024 * 1024))
    if not isinstance(branches, list):
        raise RuntimeError("GitHub gaf geen geldige branchlijst terug.")
    match = next((item for item in branches if item.get("name") == branch), None)
    if not match:
        raise ValueError(f"Branch '{branch}' bestaat niet in {REPOSITORY}.")
    commit = match.get("commit", {}).get("sha", "")
    if not re.fullmatch(r"[0-9a-f]{40}", commit):
        raise RuntimeError("GitHub gaf geen geldige commitversie terug.")
    archive = read_url(f"https://api.github.com/repos/{REPOSITORY}/zipball/{commit}",
                       accept="application/vnd.github+json")
    return commit, archive


def stage_files(archive, stage):
    staged = []
    seen = set()
    with zipfile.ZipFile(io.BytesIO(archive)) as bundle:
        for info in bundle.infolist():
            path = PurePosixPath(info.filename)
            if info.is_dir():
                continue
            if (path.is_absolute() or "\\" in info.filename or ".." in path.parts
                    or len(path.parts) < 2):
                raise RuntimeError("Het GitHub-archief bevat een ongeldig bestandspad.")
            mode = info.external_attr >> 16
            if stat.S_ISLNK(mode):
                raise RuntimeError("Het GitHub-archief bevat een symbolische link.")
            relative = PurePosixPath(*path.parts[1:])
            if len(relative.parts) == 1 and relative.suffix == ".py":
                pass
            elif (len(relative.parts) == 2 and relative.parts[0] == "templates"
                  and relative.suffix == ".html"):
                pass
            elif len(relative.parts) >= 2 and relative.parts[0] == "static":
                pass
            else:
                continue
            if relative in seen:
                raise RuntimeError(f"Het GitHub-archief bevat dubbel bestand {relative}.")
            seen.add(relative)
            if info.file_size > FILE_LIMIT:
                raise RuntimeError(f"Bestand {relative} is groter dan toegestaan.")
            destination = stage.joinpath(*relative.parts)
            destination.parent.mkdir(parents=True, exist_ok=True)
            with bundle.open(info) as source:
                content = source.read(FILE_LIMIT + 1)
            if len(content) > FILE_LIMIT:
                raise RuntimeError(f"Bestand {relative} is groter dan toegestaan.")
            destination.write_bytes(content)
            staged.append(relative)
            if len(staged) > 1000:
                raise RuntimeError("De branch bevat meer bestanden dan toegestaan.")
    if PurePosixPath("app.py") not in staged:
        raise RuntimeError("De gekozen branch bevat geen app.py.")
    if not staged:
        raise RuntimeError("De gekozen branch bevat geen app-bestanden.")
    return staged


def atomic_text(path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, temporary = tempfile.mkstemp(prefix=".update-", dir=path.parent)
    try:
        with os.fdopen(fd, "w") as output:
            output.write(value)
        os.replace(temporary, path)
    except Exception:
        try:
            os.unlink(temporary)
        except FileNotFoundError:
            pass
        raise


def panel_configuration():
    panel_url = os.environ.get("KD_PANEL_URL", "").rstrip("/")
    server_id = os.environ.get("KD_PANEL_SERVER_ID", "")
    token = os.environ.get("KD_PANEL_API_TOKEN", "")
    parsed = urllib.parse.urlsplit(panel_url)
    if parsed.scheme != "https" or not parsed.hostname:
        raise RuntimeError("KD_PANEL_URL moet het HTTPS-adres van het Pterodactyl-panel zijn.")
    if not re.fullmatch(r"[A-Za-z0-9-]{1,100}", server_id):
        raise RuntimeError("KD_PANEL_SERVER_ID ontbreekt of is ongeldig.")
    if not token or len(token) > 500 or not token.isascii() or not token.isprintable():
        raise RuntimeError("KD_PANEL_API_TOKEN ontbreekt of is ongeldig.")
    url = f"{panel_url}/api/client/servers/{urllib.parse.quote(server_id, safe='')}/power"
    return url, token


def restart_panel(configuration):
    url, token = configuration
    body = json.dumps({"signal": "restart"}).encode()
    req = urllib.request.Request(url, data=body, method="POST", headers={
        "Authorization": f"Bearer {token}",
        "Accept": "application/vnd.pterodactyl.v1+json",
        "Content-Type": "application/json",
    })
    with urllib.request.urlopen(req, timeout=20):
        pass


def verify_target(app_root, target):
    root = app_root.resolve()
    parent = target.parent.resolve()
    if target.is_symlink() or os.path.commonpath((str(root), str(parent))) != str(root):
        raise RuntimeError(f"Bijwerken van onveilig bestandspad {target.name} is niet toegestaan.")


def update(branch):
    panel = panel_configuration()
    app_root = Path(__file__).resolve().parent
    database_path = Path(os.environ.get("KD_DB", "klimdagboek.db"))
    if not database_path.is_absolute():
        database_path = app_root / database_path
    data_root = database_path.resolve().parent
    if not os.access(app_root, os.W_OK) or not os.access(data_root, os.W_OK):
        raise PermissionError("De app-gebruiker moet de app-map en datamap kunnen schrijven.")
    lock_path = data_root / ".website-update.lock"
    with lock_path.open("a") as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            raise RuntimeError("Er loopt al een website-update.")
        return _update_locked(branch, panel, app_root, data_root)


def _update_locked(branch, panel, app_root, data_root):
    commit, archive = release_archive(branch)
    timestamp = datetime.now(timezone.utc).strftime("%Y%m%d-%H%M%S-%f")
    backup = data_root / "backups" / f"website-{timestamp}"
    backup.mkdir(parents=True, exist_ok=False)
    with tempfile.TemporaryDirectory(prefix=".klimdagboek-update-", dir=app_root) as temporary:
        stage = Path(temporary)
        staged = stage_files(archive, stage)
        existing = []
        for relative in staged:
            target = app_root.joinpath(*relative.parts)
            verify_target(app_root, target)
            if target.is_file():
                existing.append(relative)
                saved = backup.joinpath(*relative.parts)
                saved.parent.mkdir(parents=True, exist_ok=True)
                shutil.copy2(target, saved)

        version_file = data_root / "versie"
        branch_file = data_root / "versie-branch"
        metadata = {}
        for path in (version_file, branch_file):
            try:
                metadata[path] = path.read_text()
            except FileNotFoundError:
                metadata[path] = None
        replaced = []
        try:
            for relative in staged:
                source = stage.joinpath(*relative.parts)
                target = app_root.joinpath(*relative.parts)
                verify_target(app_root, target)
                target.parent.mkdir(parents=True, exist_ok=True)
                temporary_target = target.with_name(target.name + ".update")
                shutil.copyfile(source, temporary_target)
                os.replace(temporary_target, target)
                replaced.append(relative)
            atomic_text(version_file, commit + "\n")
            atomic_text(branch_file, branch + "\n")
        except Exception:
            for relative in reversed(replaced):
                target = app_root.joinpath(*relative.parts)
                saved = backup.joinpath(*relative.parts)
                if saved.is_file():
                    shutil.copy2(saved, target)
                else:
                    target.unlink(missing_ok=True)
            for path, content in metadata.items():
                if content is None:
                    path.unlink(missing_ok=True)
                else:
                    atomic_text(path, content)
            raise

    print(f"Code bijgewerkt naar {branch} ({commit[:7]}). Backup: {backup}", flush=True)
    try:
        restart_panel(panel)
    except (OSError, ValueError, RuntimeError, urllib.error.URLError) as error:
        print(f"De code is bijgewerkt, maar herstarten via Pterodactyl is mislukt: {error}", flush=True)
        print("Herstart de server in het Pterodactyl-panel om de nieuwe versie te laden.", flush=True)
        return 1
    print("Pterodactyl heeft een herstart aangevraagd.", flush=True)
    return 0


def main(args):
    if len(args) != 1:
        print("Gebruik: update_runner.py BRANCH", file=sys.stderr)
        return 2
    try:
        return update(args[0])
    except (OSError, ValueError, RuntimeError, urllib.error.URLError,
            json.JSONDecodeError, zipfile.BadZipFile) as error:
        print(f"Update mislukt: {error}", file=sys.stderr, flush=True)
        return 1


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
