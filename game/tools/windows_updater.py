"""Windows update helper. Trust boundary: public releases of this repository over HTTPS."""
import argparse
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
import urllib.request
import zipfile

REPO = "mirsh1b/gymmmmm666"
API = f"https://api.github.com/repos/{REPO}/releases/latest"
TAG = re.compile(r"dvor-win-([1-9][0-9]*)-([a-f0-9]{40})$")
ARCHIVE = "DVOR-Windows-x64.zip"
MANIFEST = "update.json"
REQUIRED = {"Dvor.exe", "Dvor.pck", "DvorServer.exe", "DvorUpdater.exe", "version.txt", "build_number.txt"}
OPTIONAL = {"START_GAME.cmd", "SAFE_GAME.cmd", "Host.bat", "README.txt", "Запустить игру.bat"}
ALLOWED = REQUIRED | OPTIONAL
MAX_ZIP = 250 * 1024 * 1024
MAX_EXPANDED = 512 * 1024 * 1024


def request(url):
    return urllib.request.urlopen(urllib.request.Request(url, headers={
        "User-Agent": "DVOR-Windows-Updater/1", "Accept": "application/vnd.github+json"
    }), timeout=45)


def read_json(url):
    with request(url) as response:
        raw = response.read(2_000_001)
    if len(raw) > 2_000_000:
        raise ValueError("Oversized metadata")
    return json.loads(raw)


def asset_url(tag, name):
    return f"https://github.com/{REPO}/releases/download/{tag}/{name}"


def release_info(expected, current_build):
    release = read_json(API)
    tag = release.get("tag_name", "")
    match = TAG.fullmatch(tag)
    if not match or tag != expected or release.get("draft") or release.get("prerelease"):
        raise ValueError("Release changed or is not a stable DVOR release. Check again.")
    build = int(match[1])
    if build <= current_build:
        raise ValueError("Refusing to downgrade or reinstall current build")
    names = {a["name"]: a for a in release["assets"]}
    for name in (ARCHIVE, MANIFEST):
        if names[name]["browser_download_url"] != asset_url(tag, name):
            raise ValueError("Unexpected release asset URL")
    manifest = read_json(asset_url(tag, MANIFEST))
    if (manifest.get("tag") != tag or manifest.get("sha") != match[2]
            or manifest.get("build") != build or manifest.get("archive") != ARCHIVE
            or type(manifest.get("size")) is not int or not 0 < manifest["size"] <= MAX_ZIP
            or manifest["size"] != names[ARCHIVE]["size"]
            or not re.fullmatch(r"[a-f0-9]{64}", manifest.get("sha256", ""))):
        raise ValueError("Invalid release manifest")
    return manifest


def download(manifest, target):
    digest = hashlib.sha256()
    size = 0
    with request(asset_url(manifest["tag"], ARCHIVE)) as response, target.open("wb") as out:
        while True:
            chunk = response.read(1024 * 1024)
            if not chunk:
                break
            size += len(chunk)
            if size > manifest["size"]:
                raise ValueError("Archive exceeds expected size")
            digest.update(chunk)
            out.write(chunk)
            print(f"\rDownloading: {size * 100 // manifest['size']}%", end="", flush=True)
    print()
    if size != manifest["size"] or digest.hexdigest() != manifest["sha256"]:
        raise ValueError("Archive size or SHA-256 mismatch")


def stage_archive(archive, stage, manifest):
    with zipfile.ZipFile(archive) as z:
        entries = z.infolist()
        names = [entry.filename for entry in entries]
        if len(names) != len(set(names)) or not REQUIRED <= set(names) <= ALLOWED:
            raise ValueError("Missing or unexpected archive files")
        if sum(entry.file_size for entry in entries) > MAX_EXPANDED:
            raise ValueError("Expanded archive is too large")
        for entry in entries:
            if entry.is_dir() or stat.S_ISLNK(entry.external_attr >> 16):
                raise ValueError("Invalid archive entry")
            with z.open(entry) as source, (stage / entry.filename).open("xb") as dest:
                shutil.copyfileobj(source, dest)
    if ((stage / "version.txt").read_text().strip() != manifest["sha"]
            or (stage / "build_number.txt").read_text().strip() != str(manifest["build"])):
        raise ValueError("Archive version does not match release")
    for name in REQUIRED - {"version.txt", "build_number.txt"}:
        if (stage / name).stat().st_size == 0:
            raise ValueError("Empty required file")


def safe_target(path):
    if path.is_symlink():
        raise ValueError(f"Refusing symbolic link: {path.name}")
    if path.exists():
        info = path.stat()
        if not path.is_file() or getattr(info, "st_file_attributes", 0) & 0x400:
            raise ValueError(f"Refusing non-regular file: {path.name}")


def install(stage, root, backup):
    # Only game-distribution files are touched. Saves and unknown files are excluded.
    names = sorted(p.name for p in stage.iterdir())
    if not REQUIRED <= set(names) <= ALLOWED:
        raise ValueError("Unexpected staged files")
    for name in names:
        safe_target(root / name)
    moved, installed = [], []
    try:
        for name in names:
            target = root / name
            if target.exists():
                os.replace(target, backup / name)
                moved.append(name)
        for name in names:
            os.replace(stage / name, root / name)
            installed.append(name)
    except BaseException:
        for name in reversed(installed):
            (root / name).unlink(missing_ok=True)
        for name in reversed(moved):
            os.replace(backup / name, root / name)
        raise


def wait_game(pid):
    import ctypes
    from ctypes import wintypes
    kernel = ctypes.WinDLL("kernel32", use_last_error=True)
    kernel.OpenProcess.argtypes = [wintypes.DWORD, wintypes.BOOL, wintypes.DWORD]
    kernel.OpenProcess.restype = wintypes.HANDLE
    kernel.WaitForSingleObject.argtypes = [wintypes.HANDLE, wintypes.DWORD]
    kernel.WaitForSingleObject.restype = wintypes.DWORD
    kernel.CloseHandle.argtypes = [wintypes.HANDLE]
    handle = kernel.OpenProcess(0x00100000, False, pid)
    if not handle:
        if ctypes.get_last_error() == 87:  # already exited
            return
        raise OSError("Cannot wait for running game")
    try:
        if kernel.WaitForSingleObject(handle, 60000) != 0:
            raise TimeoutError("Close the game before updating")
    finally:
        kernel.CloseHandle(handle)


def launch(root):
    subprocess.Popen([str(root / "Dvor.exe")], cwd=str(root), close_fds=True)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--root", type=Path, required=True)
    parser.add_argument("--pid", type=int, required=True)
    parser.add_argument("--tag", required=True)
    args = parser.parse_args()
    root = args.root.resolve(strict=True)
    for name in ("Dvor.exe", "Dvor.pck", "version.txt", "build_number.txt"):
        safe_target(root / name)
        if not (root / name).is_file():
            raise ValueError("Invalid game directory")
    current = int((root / "build_number.txt").read_text().strip())
    # Lock is released even if the updater process terminates.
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
        # Keep recovery files on the same volume; preserve them on failed rollback.
        work = Path(tempfile.mkdtemp(prefix=".dvor-update-", dir=root))
        stage, backup = work / "stage", work / "backup"
        stage.mkdir()
        backup.mkdir()
        try:
            print("Checking verified DVOR release...", flush=True)
            manifest = release_info(args.tag, current)
            download(manifest, work / ARCHIVE)
            stage_archive(work / ARCHIVE, stage, manifest)
            print("Installing update...", flush=True)
            install(stage, root, backup)
        except Exception as exc:
            print(f"Update failed: {exc}. Recovery folder: {work}", flush=True)
            # If rollback itself failed, do not launch a partially installed game.
            if not any(backup.iterdir()):
                shutil.rmtree(work, ignore_errors=True)
                launch(root)
            import ctypes
            ctypes.windll.user32.MessageBoxW(0, f"Update failed: {exc}\nRecovery: {work}", "DVOR Update", 0x10)
            return 1
        shutil.rmtree(work, ignore_errors=True)
        print("Update complete.", flush=True)
        launch(root)
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except Exception as error:
        print(f"DVOR update could not start: {error}", flush=True)
        if os.name == "nt":
            import ctypes
            ctypes.windll.user32.MessageBoxW(0, str(error), "DVOR Update", 0x10)
        sys.exit(1)
