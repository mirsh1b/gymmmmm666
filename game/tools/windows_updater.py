"""Incremental, SHA-256 verified updater for published DVOR Windows releases."""
import argparse
import ctypes
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import stat
import subprocess
import sys
import tempfile
from urllib.parse import quote
import urllib.request

REPO = "mirsh1b/gymmmmm666"
API = f"https://api.github.com/repos/{REPO}/releases/latest"
TAG = re.compile(r"dvor-win-([1-9][0-9]*)-([a-f0-9]{40})$")
ARCHIVE = "DVOR-Windows-x64.zip"
MANIFEST = "update.json"
REQUIRED = {"Dvor.exe", "Dvor.pck", "DvorServer.exe", "DvorUpdater.exe", "DvorLauncher.exe", "version.txt", "build_number.txt"}
OPTIONAL = {"START_GAME.cmd", "SAFE_GAME.cmd", "Host.bat", "README.txt", "README.md", "Запустить игру.bat"}
NESTED_OPTIONAL = {"online/host.py", "online/requirements.txt"}
# Keep the full ZIP readable by the updater shipped before DvorLauncher existed.
# The new launcher is distributed as a separately verified per-file asset.
LEGACY_ALLOWED = (REQUIRED - {"DvorLauncher.exe"}) | (OPTIONAL - {"README.md"})
ALLOWED = REQUIRED | OPTIONAL | NESTED_OPTIONAL
MAX_ZIP = 250 * 1024 * 1024
MAX_FILE = 250 * 1024 * 1024
MAX_EXPANDED = 512 * 1024 * 1024


def request(url):
    return urllib.request.urlopen(urllib.request.Request(url, headers={
        "User-Agent": "DVOR-Windows-Updater/2", "Accept": "application/vnd.github+json"
    }), timeout=45)


def read_json(url):
    with request(url) as response:
        raw = response.read(2_000_001)
    if len(raw) > 2_000_000:
        raise ValueError("Oversized metadata")
    return json.loads(raw)


def asset_name(name):
    # GitHub can normalize non-ASCII release asset names; keep the manifest URL deterministic.
    if name == "Запустить игру.bat":
        return "start_game_ru.bat"
    return name.replace("/", "__")


def asset_url(tag, name):
    return f"https://github.com/{REPO}/releases/download/{quote(tag, safe='')}/{quote(name, safe='')}"


def validate_file_manifest(manifest, assets):
    files = manifest.get("files")
    if not isinstance(files, list) or not files:
        raise ValueError("Release does not contain a per-file update manifest")
    names = set()
    total = 0
    for item in files:
        if not isinstance(item, dict):
            raise ValueError("Invalid file entry")
        name, size, digest = item.get("name"), item.get("size"), item.get("sha256")
        if not isinstance(name, str) or name not in ALLOWED or name in names:
            raise ValueError("Unexpected or duplicate managed file")
        if type(size) is not int or not 0 < size <= MAX_FILE:
            raise ValueError(f"Invalid file size: {name}")
        if not isinstance(digest, str) or not re.fullmatch(r"[a-f0-9]{64}", digest):
            raise ValueError(f"Invalid file hash: {name}")
        asset = asset_name(name)
        if item.get("asset") != asset:
            raise ValueError(f"Unexpected asset name: {name}")
        asset_info = assets.get(asset)
        if not asset_info or asset_info.get("browser_download_url") != asset_url(manifest["tag"], asset):
            raise ValueError(f"Missing or unexpected file asset: {name}")
        if asset_info.get("size") != size:
            raise ValueError(f"File asset size mismatch: {name}")
        names.add(name)
        total += size
    if not REQUIRED <= names or total > MAX_EXPANDED:
        raise ValueError("Incomplete or oversized managed file set")


def release_info(expected, current_build):
    release = read_json(API)
    tag = release.get("tag_name", "")
    match = TAG.fullmatch(tag)
    if not match or tag != expected or release.get("draft") or release.get("prerelease"):
        raise ValueError("Release changed or is not a stable DVOR release. Check again.")
    build = int(match[1])
    if build < current_build:
        raise ValueError("Refusing to downgrade the installed game")
    assets = {a["name"]: a for a in release.get("assets", []) if isinstance(a, dict) and "name" in a}
    for name in (ARCHIVE, MANIFEST):
        if name not in assets or assets[name].get("browser_download_url") != asset_url(tag, name):
            raise ValueError(f"Missing or unexpected release asset: {name}")
    manifest = read_json(asset_url(tag, MANIFEST))
    if (manifest.get("tag") != tag or manifest.get("sha") != match[2]
            or manifest.get("build") != build or manifest.get("archive") != ARCHIVE
            or type(manifest.get("size")) is not int or not 0 < manifest["size"] <= MAX_ZIP
            or manifest["size"] != assets[ARCHIVE].get("size")
            or not isinstance(manifest.get("sha256"), str)
            or not re.fullmatch(r"[a-f0-9]{64}", manifest["sha256"])):
        raise ValueError("Invalid legacy-compatible release manifest")
    validate_file_manifest(manifest, assets)
    return manifest


def file_hash(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def local_matches(path, item):
    if not path.is_file() or path.is_symlink():
        return False
    info = path.stat()
    return info.st_size == item["size"] and file_hash(path) == item["sha256"]


def _write_progress(value):
    """Best-effort console progress; GUI launchers may have no stdout."""
    stream = getattr(sys, "stdout", None)
    if stream is None:
        return
    try:
        stream.write(value)
        stream.flush()
    except (AttributeError, OSError, UnicodeError, ValueError):
        pass


def download_file(tag, item, target):
    digest = hashlib.sha256()
    size = 0
    target.parent.mkdir(parents=True, exist_ok=True)
    with request(asset_url(tag, item["asset"])) as response, target.open("xb") as out:
        while True:
            chunk = response.read(1024 * 1024)
            if not chunk:
                break
            size += len(chunk)
            if size > item["size"]:
                raise ValueError(f"Download exceeds expected size: {item['name']}")
            digest.update(chunk)
            out.write(chunk)
            _write_progress(f"\rDownloading {item['name']}: {size * 100 // item['size']}%")
    _write_progress("\n")
    if size != item["size"] or digest.hexdigest() != item["sha256"]:
        raise ValueError(f"Size or SHA-256 mismatch: {item['name']}")


def safe_target(path, root=None):
    if path.is_symlink():
        raise ValueError(f"Refusing symbolic link: {path.name}")
    if root is not None:
        for parent in path.parents:
            if parent == root:
                break
            if parent.is_symlink() or (parent.exists() and not parent.is_dir()):
                raise ValueError(f"Refusing unsafe parent directory: {parent}")
    if path.exists():
        info = path.stat()
        if not path.is_file() or getattr(info, "st_file_attributes", 0) & 0x400:
            raise ValueError(f"Refusing non-regular file: {path.name}")


def stage_files(manifest, root, stage):
    changed = []
    for item in manifest["files"]:
        name = item["name"]
        target = root / name
        safe_target(target, root)
        if local_matches(target, item):
            continue
        staged = stage / name
        download_file(manifest["tag"], item, staged)
        if not local_matches(staged, item):
            raise ValueError(f"Staged file failed verification: {name}")
        changed.append(name)
    for name, expected in (("version.txt", manifest["sha"]), ("build_number.txt", str(manifest["build"]))):
        candidate = stage / name if (stage / name).is_file() else root / name
        if not candidate.is_file() or candidate.read_text(encoding="ascii").strip() != expected:
            raise ValueError(f"Version metadata mismatch: {name}")
    return changed


def install(stage, root, backup):
    names = sorted(p.relative_to(stage).as_posix() for p in stage.rglob("*") if p.is_file())
    if not names or not set(names) <= ALLOWED:
        raise ValueError("Unexpected or empty staged update")
    for name in names:
        safe_target(root / name, root)
    moved, installed = [], []
    try:
        for name in names:
            target = root / name
            target.parent.mkdir(parents=True, exist_ok=True)
            if target.exists():
                backup_target = backup / name
                backup_target.parent.mkdir(parents=True, exist_ok=True)
                os.replace(target, backup_target)
                moved.append(name)
        for name in names:
            target = root / name
            target.parent.mkdir(parents=True, exist_ok=True)
            os.replace(stage / name, target)
            installed.append(name)
    except BaseException:
        for name in reversed(installed):
            (root / name).unlink(missing_ok=True)
        for name in reversed(moved):
            target = root / name
            target.parent.mkdir(parents=True, exist_ok=True)
            os.replace(backup / name, target)
        raise


def validate_game_directory(root: Path, install: bool = False):
    """Validate an existing game root, or allow an empty root for first install."""
    for name in ("Dvor.exe", "Dvor.pck"):
        target = root / name
        safe_target(target, root)
        if not install and not target.is_file():
            raise ValueError("Invalid game directory")


def wait_game(pid):
    from ctypes import wintypes
    kernel = ctypes.WinDLL("kernel32", use_last_error=True)
    kernel.OpenProcess.argtypes = [wintypes.DWORD, wintypes.BOOL, wintypes.DWORD]
    kernel.OpenProcess.restype = wintypes.HANDLE
    kernel.WaitForSingleObject.argtypes = [wintypes.HANDLE, wintypes.DWORD]
    kernel.WaitForSingleObject.restype = wintypes.DWORD
    kernel.CloseHandle.argtypes = [wintypes.HANDLE]
    handle = kernel.OpenProcess(0x00100000, False, pid)
    if not handle:
        if ctypes.get_last_error() == 87:
            return
        raise OSError("Cannot wait for running game")
    try:
        if kernel.WaitForSingleObject(handle, 60000) != 0:
            raise TimeoutError("Close the game before updating")
    finally:
        kernel.CloseHandle(handle)


def write_update_status(root, status, tag="", detail=""):
    payload = {"status": status, "tag": tag, "detail": detail,
               "updated_at_utc": __import__("time").strftime("%Y-%m-%dT%H:%M:%SZ", __import__("time").gmtime())}
    target = root / "launcher-update-status.json"
    temporary = target.with_suffix(".json.tmp")
    try:
        temporary.write_text(json.dumps(payload, ensure_ascii=False, indent=2), encoding="utf-8")
        temporary.replace(target)
    except OSError as error:
        print(f"Warning: could not persist launcher update status: {error}", flush=True)


def launch(root):
    launcher = root / "DvorLauncher.exe"
    executable = launcher if launcher.is_file() else root / "Dvor.exe"
    if not executable.is_file():
        return False
    try:
        subprocess.Popen([str(executable)], cwd=str(root), close_fds=True)
        return True
    except OSError:
        return False


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--root", type=Path, required=True)
    parser.add_argument("--pid", type=int, required=True)
    parser.add_argument("--tag", required=True)
    parser.add_argument("--install", action="store_true",
                        help="Install the verified game package into an empty directory.")
    args = parser.parse_args()
    root = args.root.resolve(strict=True)
    validate_game_directory(root, install=args.install)
    build_path = root / "build_number.txt"
    safe_target(build_path)
    try:
        current = int(build_path.read_text(encoding="ascii").strip())
        if current < 0:
            current = 0
    except (OSError, ValueError):
        current = 0
    import msvcrt
    lock_path = root / ".dvor-update.lock"
    safe_target(lock_path)
    with lock_path.open("a+b") as lock:
        lock.seek(0)
        if lock.read(1) == b"":
            lock.write(b"0")
            lock.flush()
        lock.seek(0)
        msvcrt.locking(lock.fileno(), msvcrt.LK_NBLCK, 1)
        wait_game(args.pid)
        work = Path(tempfile.mkdtemp(prefix=".dvor-update-", dir=root))
        stage, backup = work / "stage", work / "backup"
        stage.mkdir()
        backup.mkdir()
        try:
            detail = "Preparing first installation" if args.install else "Checking release manifest and file hashes"
            write_update_status(root, "started", args.tag, detail)
            print("Installing verified DVOR game package..." if args.install else "Checking verified DVOR files...", flush=True)
            manifest = release_info(args.tag, current)
            changed = stage_files(manifest, root, stage)
            if changed:
                print("Installing changed files: " + ", ".join(changed), flush=True)
                install(stage, root, backup)
            else:
                print("All managed files already match this release.", flush=True)
        except Exception as exc:
            print(f"Update failed: {exc}. Recovery folder: {work}", flush=True)
            write_update_status(root, "failed", args.tag, f"{exc}; recovery={work}")
            if not any(path.is_file() for path in backup.rglob("*")):
                shutil.rmtree(work, ignore_errors=True)
                launch(root)
            ctypes.windll.user32.MessageBoxW(0, f"Update failed: {exc}\nRecovery: {work}", "DVOR Update", 0x10)
            return 1
        shutil.rmtree(work, ignore_errors=True)
        print("Update complete.", flush=True)
        write_update_status(root, "success", args.tag, "All changed files passed SHA-256 verification and were installed.")
        if not launch(root):
            detail = "Files installed, but the game launcher could not be started."
            write_update_status(root, "failed", args.tag, detail)
            ctypes.windll.user32.MessageBoxW(0, detail, "DVOR Update", 0x10)
            return 1
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except Exception as error:
        print(f"DVOR update could not start: {error}", flush=True)
        if os.name == "nt":
            ctypes.windll.user32.MessageBoxW(0, str(error), "DVOR Update", 0x10)
        sys.exit(1)
