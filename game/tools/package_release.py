"""Publish the compatible updater ZIP, managed files and a complete manual portable game folder."""
import hashlib
import json
from pathlib import Path
import shutil
import sys
import zipfile

from windows_updater import ARCHIVE, MANIFEST, REQUIRED, ALLOWED, LEGACY_ALLOWED, TAG, MAX_ZIP, MAX_EXPANDED, asset_name


PORTABLE_ARCHIVE = "DVOR-Windows-x64-Portable.zip"


def write_portable(source: Path, assets_dir: Path, files: list[dict]) -> None:
    # Not part of update.json or the legacy package allowlist. Extra downloadable
    # release assets are ignored by legacy and incremental updaters alike.
    target = assets_dir / PORTABLE_ARCHIVE
    with zipfile.ZipFile(target, "w", zipfile.ZIP_DEFLATED, compresslevel=6) as archive:
        for item in files:
            archive.write(source / item["name"], item["name"])
    if not 0 < target.stat().st_size <= MAX_ZIP:
        raise ValueError("Invalid portable release archive size")
    # Verify the finished deliverable, not just its input folder or its directory listing.
    with zipfile.ZipFile(target) as archive:
        if set(archive.namelist()) != {item["name"] for item in files}:
            raise ValueError("Incomplete portable folder")
        for item in files:
            with archive.open(item["name"]) as entry:
                if hashlib.file_digest(entry, "sha256").hexdigest() != item["sha256"]:
                    raise ValueError("Portable file differs from release manifest: " + item["name"])
    with target.open("rb") as stream:
        checksum = hashlib.file_digest(stream, "sha256").hexdigest()
    (assets_dir / (PORTABLE_ARCHIVE + ".sha256")).write_text(
        f"{checksum}  {PORTABLE_ARCHIVE}\n", encoding="ascii")


def main():
    source, output = map(Path, sys.argv[1:3])
    tag = sys.argv[3]
    match = TAG.fullmatch(tag)
    if not match:
        raise ValueError("Invalid release tag")
    if (source / "version.txt").read_text(encoding="ascii").strip() != match[2]:
        raise ValueError("Export does not match release SHA")
    if (source / "build_number.txt").read_text(encoding="ascii").strip() != match[1]:
        raise ValueError("Export does not match release number")
    output.mkdir(parents=True, exist_ok=True)
    for name in REQUIRED:
        path = source / name
        if not path.is_file() or path.is_symlink() or not path.stat().st_size:
            raise ValueError(f"Missing release file: {name}")
    assets_dir = output / "assets"
    shutil.rmtree(assets_dir, ignore_errors=True)
    assets_dir.mkdir()
    files = []
    total = 0
    for name in sorted(ALLOWED):
        path = source / name
        if not path.is_file():
            continue
        if path.is_symlink():
            raise ValueError(f"Refusing symlink: {name}")
        size = path.stat().st_size
        if not 0 < size <= 250 * 1024 * 1024:
            raise ValueError(f"Invalid file size: {name}")
        with path.open("rb") as stream:
            digest = hashlib.file_digest(stream, "sha256").hexdigest()
        asset = asset_name(name)
        shutil.copy2(path, assets_dir / asset)
        files.append({"name": name, "asset": asset, "size": size, "sha256": digest})
        total += size
    if not REQUIRED <= {item["name"] for item in files} or total > MAX_EXPANDED:
        raise ValueError("Incomplete or oversized Windows package")
    write_portable(source, assets_dir, files)
    archive = output / ARCHIVE
    with zipfile.ZipFile(archive, "w", zipfile.ZIP_DEFLATED, compresslevel=6) as z:
        for name in sorted(LEGACY_ALLOWED):
            path = source / name
            if path.is_file():
                z.write(path, name)
    archive_size = archive.stat().st_size
    if not 0 < archive_size <= MAX_ZIP:
        raise ValueError("Invalid release archive size")
    with archive.open("rb") as stream:
        archive_hash = hashlib.file_digest(stream, "sha256").hexdigest()
    manifest = {
        "tag": tag, "sha": match[2], "build": int(match[1]), "archive": ARCHIVE,
        "size": archive_size, "sha256": archive_hash, "files": files,
    }
    (output / MANIFEST).write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(manifest))


if __name__ == "__main__":
    main()
