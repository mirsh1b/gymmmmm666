"""Incremental, SHA-256 verified updater for published DVOR Windows releases."""
import argparse
import concurrent.futures
import ctypes
import hashlib
import http.client
import json
import os
from pathlib import Path
import re
import shutil
import ssl
from functools import lru_cache
import stat
import subprocess
import sys
import tempfile
import threading
import time
from urllib.parse import quote
import urllib.request

try:
    import certifi
except ImportError:
    certifi = None  # Source-only tools may run without packaging dependencies.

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


@lru_cache(maxsize=1)
def tls_context():
    """Trust Windows/system roots plus the packaged public CA bundle.

    A fresh Windows installation may lack a public root that GitHub needs.
    Never disable certificate validation or hostname checks.
    """
    context = ssl.create_default_context()
    if certifi is not None:
        context.load_verify_locations(cafile=certifi.where())
    return context


def request(url, headers=None):
    request_headers = {
        "User-Agent": "DVOR-Windows-Updater/3",
        "Accept": "application/vnd.github+json",
    }
    if headers:
        request_headers.update(headers)
    return urllib.request.urlopen(urllib.request.Request(url, headers=request_headers),
                                  timeout=45, context=tls_context())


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


def release_info(expected, current_build, release_payload=None):
    # Reuse the already fetched release response in the launcher; one API round-trip is enough.
    release = release_payload if release_payload is not None else read_json(API)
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


def download_file(tag, item, target, progress=None, retries=3):
    """Download to a resumable .part file, verify it, then atomically expose the result."""
    target = Path(target)
    part = target.with_name(target.name + ".part")
    target.parent.mkdir(parents=True, exist_ok=True)
    if target.is_symlink() or part.is_symlink():
        raise ValueError(f"Refusing symbolic link: {target.name}")
    attempts = max(1, int(retries))
    last_error = None

    for attempt in range(attempts):
        offset = part.stat().st_size if part.is_file() else 0
        if offset > item["size"]:
            part.unlink(missing_ok=True)
            offset = 0
        if offset == item["size"] and offset:
            if file_hash(part) == item["sha256"]:
                os.replace(part, target)
                if progress:
                    progress(offset)
                return
            part.unlink(missing_ok=True)
            offset = 0

        headers = {"Range": f"bytes={offset}-"} if offset else None
        try:
            with request(asset_url(tag, item["asset"]), headers=headers) as response:
                status = getattr(response, "status", getattr(response, "code", 200))
                if offset:
                    response_headers = getattr(response, "headers", {})
                    content_range = response_headers.get("Content-Range", "") if response_headers else ""
                    if status != 206 or not content_range.startswith(f"bytes {offset}-"):
                        # Some mirrors ignore Range. Restart cleanly rather than append a full body.
                        part.unlink(missing_ok=True)
                        if progress:
                            progress(0)
                        continue
                elif status == 206:
                    raise ValueError(f"Unexpected partial response for {item['name']}")

                size = offset
                if progress:
                    progress(size)
                with part.open("ab" if offset else "wb") as out:
                    while True:
                        chunk = response.read(1024 * 1024)
                        if not chunk:
                            break
                        size += len(chunk)
                        if size > item["size"]:
                            raise ValueError(f"Download exceeds expected size: {item['name']}")
                        out.write(chunk)
                        if progress:
                            progress(size)
                        _write_progress(f"\rDownloading {item['name']}: {size * 100 // item['size']}%")

            if size != item["size"] or file_hash(part) != item["sha256"]:
                part.unlink(missing_ok=True)
                if progress:
                    progress(0)
                raise ValueError(f"Size or SHA-256 mismatch: {item['name']}")
            os.replace(part, target)
            if progress:
                progress(size)
            _write_progress("\n")
            return
        except (OSError, TimeoutError, ValueError, http.client.HTTPException) as exc:
            last_error = exc
            if isinstance(exc, ValueError) and "Download exceeds expected size" in str(exc):
                part.unlink(missing_ok=True)
                if progress:
                    progress(0)
            if attempt + 1 < attempts:
                time.sleep(min(2 ** attempt, 4))

    raise RuntimeError(f"Download failed after {attempts} attempts for {item['name']}: {last_error}") from last_error


class _DownloadProgress:
    def __init__(self, items, callback):
        self.sizes = {item["name"]: item["size"] for item in items}
        self.current = {name: 0 for name in self.sizes}
        self.callback = callback
        self.started = time.monotonic()
        self.lock = threading.Lock()

    def update(self, name, downloaded):
        if not self.callback:
            return
        with self.lock:
            self.current[name] = max(0, min(self.sizes[name], int(downloaded)))
            total = sum(self.sizes.values())
            complete = sum(self.current[key] >= self.sizes[key] for key in self.sizes)
            received = sum(self.current.values())
            elapsed = max(0.001, time.monotonic() - self.started)
            self.callback({
                "current_file": name,
                "downloaded_bytes": received,
                "total_bytes": total,
                "percent": min(100, int(received * 100 / max(1, total))),
                "speed_bytes_sec": int(received / elapsed),
                "completed_files": complete,
                "total_files": len(self.sizes),
            })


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


def stage_files(manifest, root, stage, progress_callback=None, max_workers=4):
    changed_items = []
    for item in manifest["files"]:
        name = item["name"]
        target = root / name
        safe_target(target, root)
        if not local_matches(target, item):
            changed_items.append(item)

    if changed_items:
        required_bytes = sum(item["size"] for item in changed_items)
        reserve_bytes = max(16 * 1024 * 1024, min(128 * 1024 * 1024, required_bytes // 20))
        free_bytes = shutil.disk_usage(root).free
        if free_bytes < required_bytes + reserve_bytes:
            required = required_bytes + reserve_bytes
            raise OSError(
                f"Not enough free disk space: need {required} bytes "
                f"(including safety margin), have {free_bytes} bytes.")

        tracker = _DownloadProgress(changed_items, progress_callback)

        def download_one(item):
            name = item["name"]
            staged = stage / name
            safe_target(staged, stage)
            download_file(
                manifest["tag"], item, staged,
                progress=lambda amount: tracker.update(name, amount))
            if not local_matches(staged, item):
                raise ValueError(f"Staged file failed verification: {name}")
            return name

        worker_count = max(1, min(8, int(max_workers), len(changed_items)))
        with concurrent.futures.ThreadPoolExecutor(max_workers=worker_count) as pool:
            futures = [pool.submit(download_one, item) for item in changed_items]
            # Resolve every future so a failed worker is surfaced before installation.
            for future in futures:
                future.result()

    changed = [item["name"] for item in changed_items]
    for name, expected in (("version.txt", manifest["sha"]), ("build_number.txt", str(manifest["build"]))):
        candidate = stage / name if (stage / name).is_file() else root / name
        if not candidate.is_file() or candidate.read_text(encoding="ascii").strip() != expected:
            raise ValueError(f"Version metadata mismatch: {name}")
    return changed


def _write_transaction(path, payload):
    temporary = path.with_suffix(path.suffix + ".tmp")
    temporary.write_text(json.dumps(payload, ensure_ascii=False, indent=2), encoding="utf-8")
    temporary.replace(path)


def install(stage, root, backup):
    names = sorted(p.relative_to(stage).as_posix() for p in stage.rglob("*") if p.is_file())
    if not names or not set(names) <= ALLOWED:
        raise ValueError("Unexpected or empty staged update")
    entries = []
    for name in names:
        safe_target(stage / name, stage)
        target = root / name
        safe_target(target, root)
        entries.append({"name": name, "had_original": target.exists()})
    transaction = stage.parent / "transaction.json"
    journal = {"version": 1, "state": "installing", "entries": entries}
    _write_transaction(transaction, journal)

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
        journal["state"] = "committed"
        _write_transaction(transaction, journal)
    except BaseException:
        for name in reversed(installed):
            (root / name).unlink(missing_ok=True)
        for name in reversed(moved):
            target = root / name
            target.parent.mkdir(parents=True, exist_ok=True)
            os.replace(backup / name, target)
        journal["state"] = "rolled_back"
        _write_transaction(transaction, journal)
        raise


def recover_interrupted_updates(root):
    """Recover or discard abandoned updater work only while no updater owns the lock."""
    root = Path(root).resolve()
    if not root.is_dir():
        return []
    lock_path = root / ".dvor-update.lock"
    safe_target(lock_path)
    recovered = []
    with lock_path.open("a+b") as lock:
        lock.seek(0)
        if lock.read(1) == b"":
            lock.write(b"0")
            lock.flush()
        lock.seek(0)
        try:
            if os.name == "nt":
                import msvcrt
                msvcrt.locking(lock.fileno(), msvcrt.LK_NBLCK, 1)
            else:
                import fcntl
                fcntl.flock(lock.fileno(), fcntl.LOCK_EX | fcntl.LOCK_NB)
        except OSError:
            return []

        try:
            for work in sorted(root.glob(".dvor-update-*")):
                if work.is_symlink():
                    raise ValueError(f"Refusing updater recovery symlink: {work.name}")
                if not work.is_dir():
                    continue
                transaction = work / "transaction.json"
                if transaction.is_symlink():
                    raise ValueError(f"Refusing updater journal symlink: {work.name}")
                if transaction.is_file():
                    payload = json.loads(transaction.read_text(encoding="utf-8"))
                    if payload.get("version") != 1 or payload.get("state") not in {"installing", "committed", "rolled_back"}:
                        raise ValueError(f"Invalid interrupted update journal: {work.name}")
                    entries = payload.get("entries")
                    if not isinstance(entries, list):
                        raise ValueError(f"Invalid interrupted update entries: {work.name}")
                    if payload["state"] == "installing":
                        backup = work / "backup"
                        seen = set()
                        for entry in reversed(entries):
                            if not isinstance(entry, dict):
                                raise ValueError("Invalid update journal entry")
                            name = entry.get("name")
                            had_original = entry.get("had_original")
                            if not isinstance(name, str) or name not in ALLOWED or name in seen or type(had_original) is not bool:
                                raise ValueError("Unsafe update journal entry")
                            seen.add(name)
                            target = root / name
                            safe_target(target, root)
                            saved = backup / name
                            if had_original:
                                if saved.exists():
                                    safe_target(saved, work)
                                    target.unlink(missing_ok=True)
                                    target.parent.mkdir(parents=True, exist_ok=True)
                                    os.replace(saved, target)
                            else:
                                target.unlink(missing_ok=True)
                shutil.rmtree(work)
                recovered.append(work.name)
        finally:
            try:
                if os.name == "nt":
                    import msvcrt
                    lock.seek(0)
                    msvcrt.locking(lock.fileno(), msvcrt.LK_UNLCK, 1)
                else:
                    import fcntl
                    fcntl.flock(lock.fileno(), fcntl.LOCK_UN)
            except OSError:
                pass
    return recovered


def validate_game_directory(root: Path, install: bool = False):
    """Validate an existing game root, or allow an empty root for first install."""
    for name in ("Dvor.exe", "Dvor.pck"):
        target = root / name
        safe_target(target, root)
        if not install and not target.is_file():
            raise ValueError("Invalid game directory")


def process_is_running(pid):
    """Return whether a parent process still exists; access-denied is treated as running."""
    if not pid:
        return False
    from ctypes import wintypes
    kernel = ctypes.WinDLL("kernel32", use_last_error=True)
    kernel.OpenProcess.argtypes = [wintypes.DWORD, wintypes.BOOL, wintypes.DWORD]
    kernel.OpenProcess.restype = wintypes.HANDLE
    kernel.WaitForSingleObject.argtypes = [wintypes.HANDLE, wintypes.DWORD]
    kernel.WaitForSingleObject.restype = wintypes.DWORD
    kernel.CloseHandle.argtypes = [wintypes.HANDLE]
    handle = kernel.OpenProcess(0x00100000, False, pid)
    if not handle:
        return ctypes.get_last_error() != 87
    try:
        return kernel.WaitForSingleObject(handle, 0) == 0x00000102
    finally:
        kernel.CloseHandle(handle)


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


def write_update_status(root, status, tag="", detail="", **extra):
    payload = {"status": status, "tag": tag, "detail": detail,
               "updated_at_utc": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())}
    payload.update(extra)
    target = root / "launcher-update-status.json"
    temporary = target.with_suffix(".json.tmp")
    try:
        temporary.write_text(json.dumps(payload, ensure_ascii=False, indent=2), encoding="utf-8")
        temporary.replace(target)
    except OSError as error:
        print(f"Warning: could not persist launcher update status: {error}", flush=True)


def launch(root):
    # Never start the game as a fallback for a failed launcher update.
    executable = root / "DvorLauncher.exe"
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
        work = Path(tempfile.mkdtemp(prefix=".dvor-update-", dir=root))
        stage, backup = work / "stage", work / "backup"
        stage.mkdir()
        backup.mkdir()
        try:
            detail = "Preparing first installation" if args.install else "Checking release manifest and file hashes"
            write_update_status(root, "started", args.tag, detail, percent=0,
                                downloaded_bytes=0, total_bytes=0, speed_bytes_sec=0)
            print("Preparing verified DVOR package...", flush=True)
            manifest = release_info(args.tag, current)
            changed = stage_files(
                manifest, root, stage,
                progress_callback=lambda state: write_update_status(
                    root, "downloading", args.tag, "Downloading and verifying files", **state),
                max_workers=4)
            if changed:
                write_update_status(root, "ready_to_install", args.tag,
                                    "All changed files passed SHA-256 verification.",
                                    percent=100, downloaded_bytes=sum(
                                        item["size"] for item in manifest["files"] if item["name"] in changed),
                                    total_bytes=sum(
                                        item["size"] for item in manifest["files"] if item["name"] in changed),
                                    speed_bytes_sec=0, changed_files=changed)
                print("All changed files verified. Waiting for launcher to close...", flush=True)
                wait_game(args.pid)
                write_update_status(root, "installing", args.tag, "Replacing verified files.")
                install(stage, root, backup)
            else:
                write_update_status(root, "ready_to_install", args.tag, "Files already match this release.",
                                    percent=100, downloaded_bytes=0, total_bytes=0, speed_bytes_sec=0)
                wait_game(args.pid)
        except Exception as exc:
            print(f"Update failed: {exc}. Recovery folder: {work}", flush=True)
            transaction_path = work / "transaction.json"
            pending_recovery = False
            recovery_detail = ""
            if transaction_path.is_file() and not transaction_path.is_symlink():
                try:
                    pending_recovery = json.loads(transaction_path.read_text(encoding="utf-8")).get("state") == "installing"
                except (OSError, ValueError):
                    pending_recovery = True
            backup_has_files = any(path.is_file() for path in backup.rglob("*"))
            parent_alive = process_is_running(args.pid)

            if pending_recovery:
                # The in-process rollback could not finish. Release the lock and run
                # the same journal recovery used at launcher startup before retrying.
                lock.seek(0)
                msvcrt.locking(lock.fileno(), msvcrt.LK_UNLCK, 1)
                try:
                    recover_interrupted_updates(root)
                except Exception as recovery_error:
                    recovery_detail = f"; automatic recovery also failed: {recovery_error}"
                    print(recovery_detail, flush=True)
            elif not backup_has_files:
                shutil.rmtree(work, ignore_errors=True)

            status_detail = f"{exc}{recovery_detail}; recovery={work}"
            write_update_status(root, "failed", args.tag, status_detail)
            if not parent_alive:
                launch(root)
            ctypes.windll.user32.MessageBoxW(0, f"Update failed: {exc}{recovery_detail}\nRecovery: {work}", "DVOR Update", 0x10)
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
