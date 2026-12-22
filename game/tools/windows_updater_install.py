"""Package layout, safe installation, rollback journals and recovery."""
import json
import os
from pathlib import Path
import shutil

REQUIRED = {"Dvor.exe", "Dvor.pck", "DvorServer.exe", "DvorUpdater.exe", "DvorLauncher.exe", "version.txt", "build_number.txt"}
OPTIONAL = {"START_GAME.cmd", "SAFE_GAME.cmd", "Host.bat", "README.txt", "README.md", "Запустить игру.bat"}
NESTED_OPTIONAL = {"online/host.py", "online/requirements.txt"}
# Keep the full ZIP readable by the updater shipped before DvorLauncher existed.
# The new launcher is distributed as a separately verified per-file asset.
LEGACY_ALLOWED = (REQUIRED - {"DvorLauncher.exe"}) | (OPTIONAL - {"README.md"})
ALLOWED = REQUIRED | OPTIONAL | NESTED_OPTIONAL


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
