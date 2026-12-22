"""Launch a native Godot checkout on Windows without requiring a CI artifact."""
from __future__ import annotations

import hashlib
import os
from pathlib import Path
import shutil
import subprocess
import sys
import venv

ROOT = Path(__file__).resolve().parents[1]
CACHE = ROOT / ".godot"
RUNTIME_SUFFIXES = {".gd", ".gdshader", ".gdshaderinc", ".tscn", ".tres", ".json", ".svg", ".png", ".jpg", ".jpeg", ".webp", ".glb", ".gltf", ".ogg", ".wav", ".ttf", ".otf"}

# User data, developer tooling and build outputs must not change the co-op identity.
_NON_RUNTIME_DIRS = {"tools", "tests", "docs", "online", "build", "builds", "dist",
                     "pc-dist", "ready-dist", "web-dist", "windows-dist", "__pycache__", "data"}


def revision() -> str:
    online = ROOT / "online"
    files = [ROOT / "project.godot", online / "host.py", online / "embedded_host.py",
             online / "requirements.txt", *online.glob("host_*.py")]
    # Path-filter before descent: never scan a Godot import cache, venv or save tree.
    for directory, children, names in os.walk(ROOT):
        parent = Path(directory)
        children[:] = [name for name in children if not name.startswith((".", "data_"))
                       and name not in _NON_RUNTIME_DIRS
                       and not (parent / name / ".gdignore").exists()]
        for name in names:
            path = parent / name
            if not name.startswith(".") and path.suffix.lower() in RUNTIME_SUFFIXES:
                files.append(path)
    digest = hashlib.sha1()
    for path in sorted(set(files), key=lambda p: p.relative_to(ROOT).as_posix()):
        digest.update(path.relative_to(ROOT).as_posix().encode("utf-8") + b"\0")
        content = path.read_bytes()
        if path.suffix.lower() in {".gd", ".gdshader", ".gdshaderinc", ".tscn", ".tres", ".json", ".svg", ".py", ".txt", ".godot"}:
            content = content.replace(b"\r\n", b"\n")
        digest.update(hashlib.sha256(content).digest())
    return digest.hexdigest()

def console_engine(path: str) -> str:
    engine = Path(path).resolve()
    sibling = engine.with_name(engine.stem + "_console" + engine.suffix)
    if os.name == "nt" and not engine.stem.lower().endswith("_console") and sibling.is_file():
        return str(sibling)
    return str(engine)

def godot() -> str | None:
    configured = os.environ.get("GODOT_EXE", "").strip('"')
    if configured and Path(configured).is_file():
        return console_engine(configured)
    for name in ("godot4", "godot", "Godot_v4.4.1-stable_win64_console.exe", "Godot_v4.4.1-stable_win64.exe"):
        found = shutil.which(name)
        if found:
            return console_engine(found)
    for folder in (ROOT, ROOT / "tools", ROOT.parent, Path.home() / "Downloads"):
        for pattern in ("Godot_v4*_win64_console.exe", "Godot_v4*_win64.exe", "Godot.exe"):
            matches = sorted(folder.glob(pattern), reverse=True)
            if matches:
                return console_engine(str(matches[0]))
    return None

def host_python() -> str | None:
    # Prefer the existing interpreter, then a project-local isolated environment.
    probe = [sys.executable, "-c", "import aiohttp"]
    if subprocess.run(probe, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL).returncode == 0:
        return sys.executable
    location = CACHE / "coop-venv"
    exe = location / ("Scripts/python.exe" if os.name == "nt" else "bin/python")
    if not exe.is_file():
        venv.EnvBuilder(with_pip=True).create(location)
    if subprocess.run([str(exe), "-c", "import aiohttp"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL).returncode:
        print("Installing co-op server dependency (first launch only)...", flush=True)
        if subprocess.run([str(exe), "-m", "pip", "install", "-r", str(ROOT / "online" / "requirements.txt")]).returncode:
            return None
    return str(exe)

def main() -> int:
    engine = godot()
    if not engine:
        print("Godot 4.4.1 not found. Put Godot_v4.4.1-stable_win64.exe next to START_GAME.cmd")
        print("or set GODOT_EXE to the full path of the executable.")
        return 1
    env = os.environ.copy()
    env["DVOR_BUILD_SHA"] = revision()
    env.pop("DVOR_SOURCE_PYTHON", None)
    print("Source co-op revision:", env["DVOR_BUILD_SHA"], flush=True)
    CACHE.mkdir(exist_ok=True)
    try:
        python = host_python()
        if python:
            env["DVOR_SOURCE_PYTHON"] = python
        else:
            print("Server dependency unavailable. Guest / offline mode is still available.")
    except (OSError, subprocess.SubprocessError) as exc:
        print("Server setup failed:", exc, "- guest / offline mode is still available.")
    # The moved project has its own res:// root. Include the engine and
    # absolute project path in the import cache key.
    version = subprocess.run([engine, "--version"], capture_output=True, text=True, errors="replace", timeout=15)
    if version.returncode or not version.stdout.strip().startswith("4."):
        print("Godot 4.4.1 or newer is required. Check GODOT_EXE.")
        return 1
    try:
        version_parts = version.stdout.strip().split(".")
        engine_version = (int(version_parts[0]), int(version_parts[1]), int(version_parts[2]) if len(version_parts)>2 and version_parts[2].isdigit() else 0)
    except (ValueError, IndexError):
        print("Cannot identify Godot version:", version.stdout)
        return 1
    if engine_version < (4, 4, 1):
        print("Godot 4.4.1 or newer is required. Found:", version.stdout.strip())
        return 1
    stamp = CACHE / "dvor-launch-import.txt"
    import_key = "\n".join((env["DVOR_BUILD_SHA"], str(ROOT), version.stdout.strip(), "startup-check-v1"))
    if not stamp.is_file() or stamp.read_text(encoding="utf-8") != import_key:
        print("Importing game assets and checking scripts...", flush=True)
        log = CACHE / "dvor-import.log"
        with log.open("w", encoding="utf-8") as output:
            result = subprocess.run([engine, "--headless", "--editor", "--path", str(ROOT), "--import"],
                                    env=env, cwd=ROOT, stdout=output, stderr=subprocess.STDOUT, timeout=300)
        report = log.read_text(encoding="utf-8", errors="replace")
        if result.returncode or "SCRIPT ERROR:" in report or "Parse Error:" in report:
            print("Godot import failed. See", log)
            lines = report.splitlines()
            first = next((i for i, line in enumerate(lines) if "SCRIPT ERROR:" in line or "Parse Error:" in line), 0)
            print("\n".join(lines[max(0, first - 2):first + 16]))
            return 1
        # A successful editor import does not necessarily compile every script.
        # Check the reported dependency first, then the actual startup graph.
        for script in ("res://online_client.gd", "res://startup.gd"):
            checked = subprocess.run([engine, "--headless", "--path", str(ROOT), "--script", script, "--check-only"],
                                     env=env, cwd=ROOT, capture_output=True, text=True, errors="replace", timeout=120)
            diagnostics = checked.stdout + checked.stderr
            if checked.returncode or "SCRIPT ERROR:" in diagnostics or "Parse Error:" in diagnostics:
                print("Script check failed:", script, flush=True)
                print(diagnostics)
                with log.open("a", encoding="utf-8") as output:
                    output.write("\n" + diagnostics)
                return 1
        stamp.write_text(import_key, encoding="utf-8")
    print("Starting DVOR...", flush=True)
    return subprocess.call([engine, "--path", str(ROOT), "--log-file", str(CACHE / "dvor-game.log")], env=env, cwd=ROOT)

if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except (OSError, subprocess.SubprocessError) as exc:
        print("Launcher error:", exc)
        raise SystemExit(1)
