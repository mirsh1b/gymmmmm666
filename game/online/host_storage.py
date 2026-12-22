"""Crash-safe JSON storage and comparison of saved profiles."""
from __future__ import annotations
import json
import os
from pathlib import Path

from host_protocol import valid_save


def atomic_json(path: Path, data: object) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_suffix(path.suffix + ".tmp")
    with tmp.open("w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, allow_nan=False, separators=(",", ":"))
        f.flush()
        os.fsync(f.fileno())
    os.replace(tmp, path)


def load_json(path: Path, default: object) -> object:
    if not path.exists():
        return default
    return json.loads(path.read_text(encoding="utf-8"))


def read_profile(path: Path) -> dict | None:
    # A backup is only used when the primary is present but corrupt.
    # A deliberate deletion must never resurrect a profile.
    if not path.exists():
        return None
    try:
        data=load_json(path,None)
        if valid_save(data):
            return data
    except (OSError,ValueError):
        pass
    backup=load_json(path.with_suffix(".json.bak"),None)
    if not valid_save(backup):
        raise ValueError(f"Corrupt save: {path.name}")
    return backup


def write_profile(path: Path, data: dict) -> None:
    # Keep one verified previous revision, including league experience.
    if path.exists():
        try:
            previous=load_json(path,None)
        except (OSError,ValueError):
            previous=None
        if valid_save(previous):
            # Replay of a committed save must preserve the last distinct backup.
            if previous == data:
                return
            atomic_json(path.with_suffix(".json.bak"),previous)
    atomic_json(path,data)


def same_profile(a: dict | None, b: dict | None) -> bool:
    if not isinstance(a,dict) or not isinstance(b,dict):
        return a is b
    left=dict(a)
    right=dict(b)
    left.pop("saved_at",None)
    return left==right
