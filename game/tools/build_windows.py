"""Build the current checkout into a self-contained Windows x64 game."""
from __future__ import annotations

import hashlib
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import urllib.request
import zipfile

ROOT = Path(__file__).resolve().parents[1]
CACHE = Path(os.environ["LOCALAPPDATA"]) / "DvorBuildCache"
GODOT = "4.7.2"
BASE = f"https://github.com/godotengine/godot-builds/releases/download/{GODOT}-stable"
OUT = ROOT / "pc-dist"

def download(url: str, dest: Path) -> None:
    if dest.is_file():
        return
    print("Downloading", url, flush=True)
    part = dest.with_suffix(dest.suffix + ".part")
    with urllib.request.urlopen(url, timeout=120) as response, part.open("wb") as stream:
        shutil.copyfileobj(response, stream)
    part.replace(dest)

def extract(url: str, name: str, destination: Path) -> None:
    archive = CACHE / name
    download(url, archive)
    try:
        with zipfile.ZipFile(archive) as source:
            source.extractall(destination)
    except zipfile.BadZipFile:
        archive.unlink(missing_ok=True)
        raise RuntimeError(f"Invalid download: {name}. Run again to retry.")

def run(args: list[str], cwd: Path = ROOT, log: Path | None = None, timeout: int = 900,
        env: dict | None = None) -> None:
    print("Running:", Path(args[0]).name, " ".join(args[1:4]), flush=True)
    if log is None:
        subprocess.run(args, cwd=cwd, check=True, timeout=timeout, env=env)
        return
    with log.open("w", encoding="utf-8") as stream:
        result = subprocess.run(args, cwd=cwd, stdout=stream, stderr=subprocess.STDOUT,
                                timeout=timeout, env=env)
    report = log.read_text(encoding="utf-8", errors="replace")
    if result.returncode or any(marker in report for marker in ("SCRIPT ERROR:", "Parse Error:", "ERROR:")):
        print(report[-8000:])
        raise RuntimeError(f"Validation failed. See {log}")

def tools() -> tuple[Path, Path]:
    folder = CACHE / f"godot-{GODOT}"
    engine = next(folder.rglob("*_console.exe"), None) if folder.is_dir() else None
    if not engine:
        extract(f"{BASE}/Godot_v{GODOT}-stable_win64.exe.zip", "godot-" + GODOT + ".zip", folder)
        engine = next(folder.rglob("*_console.exe"), None)
    if not engine:
        raise RuntimeError("Godot console executable not found")
    templates = Path(os.environ["APPDATA"]) / "Godot" / "export_templates" / f"{GODOT}.stable"
    template = templates / "windows_release_x86_64.exe"
    if not template.is_file():
        archive = CACHE / f"templates-{GODOT}.zip"
        download(f"{BASE}/Godot_v{GODOT}-stable_export_templates.tpz", archive)
        templates.mkdir(parents=True, exist_ok=True)
        with zipfile.ZipFile(archive) as source:
            for name in ("windows_release_x86_64.exe", "windows_release_x86_64_console.exe"):
                member = "templates/" + name
                if member in source.namelist():
                    with source.open(member) as src, (templates / name).open("wb") as dst:
                        shutil.copyfileobj(src, dst)
    if not template.is_file():
        raise RuntimeError("Godot export template not found")
    return engine, template

def build() -> None:
    if os.name != "nt" or sys.maxsize <= 2**32:
        raise RuntimeError("Run on 64-bit Windows with 64-bit Python.")
    CACHE.mkdir(parents=True, exist_ok=True)
    OUT.mkdir(exist_ok=True)
    (OUT / ".gdignore").touch()
    engine, _ = tools()
    # Content-derived revision works for identical source archives without Git.
    from launch_pc import revision
    sha = revision()
    print("Build revision:", sha, flush=True)
    if subprocess.run([sys.executable, "-m", "pip", "--version"], stdout=subprocess.DEVNULL).returncode:
        run([sys.executable, "-m", "ensurepip", "--upgrade"])
    run([sys.executable, "-m", "pip", "install", "--disable-pip-version-check",
         "-r", str(ROOT / "online" / "requirements.txt"), "pyinstaller>=6.10,<7", "certifi>=2025.1.31"])
    with tempfile.TemporaryDirectory(prefix="dvor-", dir=CACHE) as folder:
        work = Path(folder)
        stage = work / "package"
        stage.mkdir()
        run([sys.executable, "-m", "PyInstaller", "--noconfirm", "--clean",
             "--onefile", "--noconsole", "--name", "DvorServer", "--paths", str(ROOT / "online"),
             "--distpath", str(stage), "--workpath", str(work / "pyi"),
             "--specpath", str(work), str(ROOT / "online" / "embedded_host.py")], cwd=work)
        env = os.environ.copy()
        env["DVOR_TEST_HELPER"] = str(stage / "DvorServer.exe")
        run([sys.executable, "-m", "unittest", "-v", "test_windows_updater", "test_launcher"], cwd=ROOT / "tools", timeout=120)
        run([sys.executable, "-m", "PyInstaller", "--noconfirm", "--clean", "--onefile",
             "--console", "--collect-data", "certifi", "--name", "DvorUpdater", "--distpath", str(stage),
             "--workpath", str(work / "pyi-updater"), "--specpath", str(work),
             str(ROOT / "tools" / "windows_updater.py")], cwd=work)
        run([sys.executable, "-m", "PyInstaller", "--noconfirm", "--clean", "--onefile",
             "--noconsole", "--collect-data", "certifi", "--name", "DvorLauncher", "--distpath", str(stage),
             "--workpath", str(work / "pyi-launcher"), "--specpath", str(work),
             str(ROOT / "tools" / "launcher.py")], cwd=work)
        run([sys.executable, "-m", "unittest", "-v", "test_embedded_host", "test_native_mode", "test_arena"],
            cwd=ROOT / "online", env=env, timeout=240)
        version = ROOT / "desktop_version.txt"
        previous = version.read_bytes() if version.exists() else None
        try:
            version.write_text(sha + "\n", encoding="ascii")
            run([str(engine), "--headless", "--editor", "--path", str(ROOT), "--import"],
                log=OUT / "import.log", timeout=240)
            run([str(engine), "--headless", "--path", str(ROOT), "--export-release",
                 "Windows PC", str(stage / "Dvor.exe")], log=OUT / "export.log", timeout=240)
        finally:
            if previous is None:
                version.unlink(missing_ok=True)
            else:
                version.write_bytes(previous)
        for name in ("Dvor.exe", "Dvor.pck", "DvorServer.exe", "DvorUpdater.exe", "DvorLauncher.exe"):
            if not (stage / name).is_file() or not (stage / name).stat().st_size:
                raise RuntimeError(f"Missing output: {name}")
        # Godot may export a console wrapper too; it is not needed to play.
        for console in stage.glob("*.console.exe"):
            console.unlink()
        (stage / "version.txt").write_text(sha + "\n", encoding="ascii")
        (stage / "build_number.txt").write_text("0\n", encoding="ascii")
        shutil.copy2(ROOT.parent / "START_GAME.cmd", stage)
        shutil.copy2(ROOT.parent / "SAFE_GAME.cmd", stage)
        shutil.copy2(ROOT.parent / "Host.bat", stage)
        (stage / "online").mkdir(exist_ok=True)
        run([sys.executable, str(ROOT / "online" / "bundle_host.py"), str(stage / "online" / "host.py")])
        shutil.copy2(ROOT / "online" / "requirements.txt", stage / "online" / "requirements.txt")
        shutil.copy2(ROOT / "docs" / "PC_EDITION.md", stage / "README.md")
        run([str(stage / "DvorLauncher.exe"), "--self-test"], cwd=stage, timeout=30)
        run([str(stage / "Dvor.exe"), "--headless", "--quit-after", "90",
             "--log-file", str(OUT / "startup.log")], cwd=stage, timeout=60)
        log = OUT / "startup.log"
        if not log.is_file() or any(m in log.read_text(encoding="utf-8", errors="replace")
                                     for m in ("SCRIPT ERROR:", "Parse Error:", "ERROR:")):
            raise RuntimeError(f"Windows executable startup failed. See {log}")
        manifest = []
        for path in sorted(stage.iterdir()):
            if path.is_file():
                with path.open("rb") as stream:
                    manifest.append(hashlib.file_digest(stream, "sha256").hexdigest() + "  " + path.name)
        (stage / "SHA256SUMS.txt").write_text("\n".join(manifest) + "\n", encoding="ascii")
        # No final archive is published until all validations pass.
        archive = OUT / f"DVOR-Windows-x64-{sha[:12]}.zip"
        part = archive.with_suffix(".zip.part")
        with zipfile.ZipFile(part, "w", zipfile.ZIP_DEFLATED, compresslevel=6) as z:
            for path in sorted(stage.iterdir()):
                if path.is_file():
                    z.write(path, path.name)
        part.replace(archive)
        shutil.copytree(stage, OUT, dirs_exist_ok=True)
        print("SUCCESS:", archive, flush=True)
        print("Launch:", OUT / "Dvor.exe", flush=True)
        print("Development executables are unsigned; Windows trust policy still applies.", flush=True)

if __name__ == "__main__":
    try:
        build()
    except Exception as exc:
        print("BUILD FAILED:", exc, flush=True)
        sys.exit(1)
