"""Create immutable Windows release archive and SHA-256 metadata after CI checks."""
import hashlib
import json
import os
from pathlib import Path
import sys
import zipfile

from windows_updater import ARCHIVE, MANIFEST, REQUIRED, ALLOWED, TAG, MAX_ZIP

def main():
    source, output = map(Path, sys.argv[1:3])
    tag = sys.argv[3]
    match = TAG.fullmatch(tag)
    if not match:
        raise ValueError("Invalid release tag")
    if (source / "version.txt").read_text().strip() != match[2]:
        raise ValueError("Export does not match release SHA")
    if (source / "build_number.txt").read_text().strip() != match[1]:
        raise ValueError("Export does not match release number")
    output.mkdir(parents=True, exist_ok=True)
    for name in REQUIRED:
        if not (source / name).is_file() or (source / name).stat().st_size == 0:
            raise ValueError(f"Missing release file: {name}")
    archive = output / ARCHIVE
    with zipfile.ZipFile(archive, "w", zipfile.ZIP_DEFLATED, compresslevel=6) as z:
        for name in sorted(ALLOWED):
            if (source / name).is_file():
                z.write(source / name, name)
    size = archive.stat().st_size
    if not 0 < size <= MAX_ZIP:
        raise ValueError("Invalid release archive size")
    with archive.open("rb") as f:
        digest = hashlib.file_digest(f, "sha256").hexdigest()
    manifest = {"tag":tag, "sha":match[2], "build":int(match[1]), "archive":ARCHIVE,
                "size":size, "sha256":digest}
    (output / MANIFEST).write_text(json.dumps(manifest, indent=2)+"\n", encoding="utf-8")
    print(json.dumps(manifest))

if __name__ == "__main__":
    main()
