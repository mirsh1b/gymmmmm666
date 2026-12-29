"""Check actual exported Godot 4.7.2 PCK resource directory and exact notices."""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import struct

DOCS = (
    "assets/park_overhaul/SOURCES.md",
    "assets/park_overhaul/source_manifest.json",
    "assets/park_real/SOURCES.md",
    "assets/broadleaf/SOURCES.md",
    "assets/broadleaf/source_manifest.json",
    "assets/cz_d7/ATTRIBUTION.txt",
    "assets/cz_d7/groom/LICENSE.txt",
    "docs/ACCAD_LOCOMOTION.md",
)


def pck_directory(pack: bytes) -> dict[str, tuple[int, int, bytes, int]]:
    if len(pack) < 112 or pack[:4] != b"GDPC":
        raise ValueError("Not a standalone Godot PCK")
    _, version, major, minor, patch, flags, base, index = struct.unpack_from("<6IQQ", pack)
    if version != 4 or (major, minor, patch) != (4, 7, 2):
        raise ValueError(f"Unverified PCK format/engine: {version}, {major}.{minor}.{patch}")
    if flags != 2 or not (112 <= base <= index <= len(pack) - 4):
        raise ValueError(f"Unexpected PCK flags or directory bounds: {flags}, {base}, {index}")
    count = struct.unpack_from("<I", pack, index)[0]
    if not 0 < count <= 100_000:
        raise ValueError(f"Invalid file count {count}")
    pos = index + 4
    entries = {}
    for _ in range(count):
        if pos + 4 > len(pack):
            raise ValueError("Truncated path length")
        path_size = struct.unpack_from("<I", pack, pos)[0]
        pos += 4
        if not 0 < path_size <= 16_384 or pos + path_size + 36 > len(pack):
            raise ValueError("Truncated path/entry")
        path = pack[pos:pos + path_size].rstrip(b"\0").decode("utf-8").removeprefix("res://")
        pos += path_size
        offset, size, md5, file_flags = struct.unpack_from("<QQ16sI", pack, pos)
        pos += 36
        start = base + offset
        if path in entries or start < base or start + size > index:
            raise ValueError(f"Duplicate or out-of-range pack entry: {path}")
        entries[path] = (start, size, md5, file_flags)
    if pos != len(pack):
        raise ValueError(f"PCK directory not exhausted: {pos} vs {len(pack)}")
    return entries


def main() -> None:
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("pack", type=Path)
    p.add_argument("--root", type=Path, default=Path("."))
    p.add_argument("--readme", type=Path)
    args = p.parse_args()
    pack = args.pack.read_bytes()
    entries = pck_directory(pack)
    for name in DOCS:
        if name not in entries:
            raise ValueError(f"Exported PCK missing provenance: {name}")
        start, size, md5, flags = entries[name]
        data = pack[start:start + size]
        source = (args.root / name).read_bytes()
        if flags or hashlib.md5(data).digest() != md5 or data != source:
            raise ValueError(f"Exported provenance differs from exact source: {name}")
        print(f"PCK PROVENANCE {name} {size} bytes SHA256 {hashlib.sha256(data).hexdigest()}")
    manifest = json.loads((args.root / "assets/park_overhaul/source_manifest.json").read_text(encoding="utf-8"))
    for name, metadata in manifest["runtime_maps"].items():
        data = (args.root / "assets/park_overhaul" / name).read_bytes()
        if len(data) != metadata["bytes"] or hashlib.sha256(data).hexdigest() != metadata["sha256"]:
            raise ValueError(f"Source-map provenance mismatch: {name}")
        print(f"PARK SOURCE MAP {name} {len(data)} bytes SHA256 {metadata['sha256']}")
    if args.readme:
        actual = args.readme.read_bytes()
        source = (args.root / "docs/PC_EDITION.md").read_bytes()
        if actual != source or b"Patterned Brick Floor by Charlotte Baglioni" not in actual or b"Small Tree 02 by Rico Cilliers" not in actual:
            raise ValueError("Packaged README missing exact source/park CC0 attribution")
        print(f"RELEASE README {args.readme} SHA256 {hashlib.sha256(actual).hexdigest()}")
    print(f"PROVENANCE PACK GREEN {args.pack} {len(entries)} directory entries, {len(DOCS)} exact provenance documents")


if __name__ == "__main__":
    main()
