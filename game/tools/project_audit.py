"""Static resource checks and isolated, exhaustive Godot regression runner."""
from __future__ import annotations

import argparse
import ast
from collections import Counter
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import time
import uuid
from urllib.parse import quote

ROOT = Path(__file__).resolve().parents[1]
GODOT_EXTENSIONS = {".gd", ".gdshader", ".gdshaderinc", ".tscn", ".tres", ".godot"}
SKIP = {".git", ".godot", ".venv", "__pycache__", "data", "builds", "build", "dist", "pc-dist", "web-dist", "ready-dist", "windows-dist"}
REFERENCE = re.compile(r'''(?:\b(?:preload|load)\s*\(\s*|\bextends\s+|\bpath\s*=\s*|\b(?:run/main_scene|theme/custom)\s*=\s*|#include\s+)["']res://([^"'\n]+)["']''')
FUNCTION = re.compile(r"^(?:static\s+)?func\s+(\w+)\s*\(", re.M)
CONFLICT = re.compile(r"^(?:<<<<<<< |>>>>>>> |=======$)", re.M)
ERROR = re.compile(r"SCRIPT ERROR:|Parse Error:|SHADER ERROR|\bERROR:")
ANIMATION = re.compile(r"^(smoke|animation|exercise_motion|walk_style|combat|pc_combat|arena|npc_life|npc_conversation|muscle_tissue|anatomical_body|genetics|optimization|performance|d7_parallel_dip)")


# Inert source remains available at its historical paths for old branch references.
# The ordinary two-player mode and exercise-fall ragdoll are current, not retired.
RETIRED_SPORT_SCOPE=frozenset((
    'arena_bout.gd',
    'arena_director.gd',
    'arena_relationships.gd',
    'arena_wire.gd',
    'combat_ai.gd',
    'combat_animation.gd',
    'combat_audio.gd',
    'combat_camera.gd',
    'combat_contact.gd',
    'combat_fighter.gd',
    'combat_fx.gd',
    'combat_hud.gd',
    'combat_knockout.gd',
    'combat_league.gd',
    'combat_league_menu.gd',
    'combat_mocap.gd',
    'combat_personalities.gd',
    'combat_session.gd',
    'finish_styles.gd',
    'gang_battle.gd',
    'gang_system.gd',
    'npc_conflict.gd',
    'party_controller.gd',
    'tools/arena_test.gd',
    'tools/boxing_review.gd',
    'tools/combat_ai_test.gd',
    'tools/combat_animation_review.gd',
    'tools/combat_animation_test.gd',
    'tools/combat_contact_rig_test.gd',
    'tools/combat_contact_test.gd',
    'tools/combat_fx_test.gd',
    'tools/combat_league_test.gd',
    'tools/combat_mocap_test.gd',
    'tools/combat_test.gd',
    'tools/combat_world_test.gd',
    'tools/finisher_review.gd',
    'tools/gang_test.gd',
    'tools/party_coop_test.gd',
    'tools/party_test.gd',
))
def validate_release_scope(root):
    import fnmatch
    presets=(root/"export_presets.cfg").read_text(encoding="utf-8")
    sets=[entry.split(",") for entry in re.findall(r'^exclude_filter="([^"]*)"',presets,re.M)]
    violations=[]
    for path in RETIRED_SPORT_SCOPE:
        if not (root/path).exists():continue
        if not sets or not all(any(fnmatch.fnmatchcase(path, glob) for glob in group) for group in sets):
            violations.append("retired path not excluded by every game export: "+path)
    if "combat_ragdoll.gd" in RETIRED_SPORT_SCOPE or "tools/pc_combat_test.gd" in RETIRED_SPORT_SCOPE:
        violations.append("workout falls must remain in the release and its tests")
    return violations

def sources(root: Path):
    for folder, dirs, names in os.walk(root):
        dirs[:] = sorted(d for d in dirs if d not in SKIP and not d.startswith("data_"))
        for name in sorted(names):
            path = Path(folder) / name
            if path.suffix in GODOT_EXTENSIONS or path.suffix == ".py":
                yield path


def audit(root: Path) -> tuple[list[str], int]:
    errors = validate_release_scope(root)
    count = 0
    for path in sources(root):
        count += 1
        rel = path.relative_to(root).as_posix()
        try:
            source = path.read_text(encoding="utf-8-sig")
        except (OSError, UnicodeError) as exc:
            errors.append(f"{rel}: {exc}")
            continue
        if path.suffix == ".py":
            try:
                ast.parse(source, filename=rel)
            except SyntaxError as exc:
                errors.append(f"{rel}:{exc.lineno}: {exc.msg}")
            continue
        if CONFLICT.search(source):
            errors.append(f"{rel}: unresolved conflict marker")
        if path.suffix == ".gd":
            seen = set()
            for match in FUNCTION.finditer(source):
                name = match[1]
                if name in seen:
                    errors.append(f"{rel}: duplicate top-level function {name}")
                seen.add(name)
        for match in REFERENCE.finditer(source):
            name = match[1]
            # Dynamic format strings cannot be resolved statically.
            if "%" in name or "{" in name:
                continue
            if not (root / name).is_file():
                line = source.count("\n", 0, match.start()) + 1
                errors.append(f"{rel}:{line}: missing res://{name}")
    if not (root / "project.godot").is_file():
        errors.append("project.godot is missing")
    workflows = root.parent / ".github" / "workflows"
    for path in sorted(workflows.glob("*.yml")):
        text = path.read_text(encoding="utf-8-sig")
        for match in re.finditer(r"res://(tools/[A-Za-z0-9_]+\.gd)", text):
            if not (root / match[1]).is_file():
                errors.append(f"{path.name}: missing res://{match[1]}")
    return errors, count


def run_logged(command: list[str], cwd: Path, log: Path, timeout: int, env=None, engine=False) -> bool:
    print(f"RUN {log.stem}", flush=True)
    with log.open("w", encoding="utf-8") as output:
        try:
            result = subprocess.run(command, cwd=cwd, env=env, stdout=output, stderr=subprocess.STDOUT, timeout=timeout)
            success = result.returncode == 0
        except (OSError, subprocess.TimeoutExpired) as exc:
            output.write(f"\nAUDIT FAILURE: {exc}\n")
            success = False
    if engine and ERROR.search(log.read_text(encoding="utf-8", errors="replace")):
        success = False
    print(f"{'PASS' if success else 'FAIL'} {log.stem}: {log}", flush=True)
    return success


def parse_log_names(scripts: list[str]) -> dict[str, str]:
    """Keep old unique labels, but do not merge two distinct source paths."""
    legacy = {path: "parse_" + path.replace("/", "_").removesuffix(".gd") for path in scripts}
    if len(legacy) != len(scripts):
        raise ValueError("duplicate parse script path")
    counts = Counter(legacy.values())
    # Reserve every previous label, including names a different path could
    # otherwise accidentally reuse. Build from the complete list before sharding.
    used = set(legacy.values())
    result = {}
    for path in sorted(legacy):
        label = legacy[path]
        if counts[label] > 1:
            encoded = "parse_path_" + quote(path.removesuffix(".gd"), safe="")
            label = encoded
            ordinal = 2
            while label in used:
                label = f"{encoded}__{ordinal}"
                ordinal += 1
            used.add(label)
        result[path] = label
    if len(set(result.values())) != len(result):
        raise ValueError("non-unique parse log labels")
    return result


def isolated_project(root: Path, destination: Path) -> None:
    def ignore(_folder, names):
        return [n for n in names if n in SKIP or n.startswith("data_") or n.endswith((".exe", ".pck", ".log", ".tmp", ".pyc"))]
    shutil.copytree(root, destination, ignore=ignore)
    config = destination / "project.godot"
    text = config.read_text(encoding="utf-8-sig")
    unique = "DvorAudit_" + uuid.uuid4().hex
    text = re.sub(r"^config/name=.*$", f'config/name="{unique}"', text, flags=re.M)
    text = re.sub(r"^config/(?:use_custom_user_dir|custom_user_dir_name)=.*\n?", "", text, flags=re.M)
    text = text.replace("[application]", f'[application]\nconfig/use_custom_user_dir=true\nconfig/custom_user_dir_name="{unique}"', 1)
    config.write_text(text, encoding="utf-8")


def test_invocation(name, base, env, sandbox, logs):
    """Keep actual test assertions enabled with their required private fixtures."""
    test_env = dict(env)
    test_args = []
    test_base = list(base)
    if name == "posing_stage_test":
        test_env["XDG_DATA_HOME"] = str(sandbox / "pose4" / "data")
    if name == "d7_grip_anatomy_test":
        test_args = ["--", str(logs / "d7_grip_anatomy.json"), "after"]
    if name == "nutrition_campaign_test":
        test_args = ["--", "--candidate"]
    if name in ("d7_parallel_dip_contract", "d7_parallel_dip_route_test"):
        test_args = ["--", str(logs / (name + ".json")), "after"]
    if name == "equipment_exit_space_test":
        private = sandbox / "DvorExitAudit-core"
        data = private / "data"
        cache = private / "cache"
        data.mkdir(parents=True, exist_ok=True)
        cache.mkdir(parents=True, exist_ok=True)
        test_env.update(XDG_DATA_HOME=str(data), XDG_CACHE_HOME=str(cache),
                        APPDATA=str(data), LOCALAPPDATA=str(cache))
    if name in ("club_standards_scene_test", "club_standards_trained_test"):
        test_base += ["--fixed-fps", "60"]
    return test_base, test_env, test_args


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, default=ROOT)
    parser.add_argument("--logs", type=Path, default=None)
    parser.add_argument("--godot", help="Godot 4.7.2+ console executable or PATH command")
    parser.add_argument("--network", action="store_true", help="Also execute the native server unit/integration suite (requires aiohttp)")
    parser.add_argument("--animation-only", action="store_true")
    parser.add_argument("--shard", type=int, default=0)
    parser.add_argument("--shards", type=int, default=1)
    parser.add_argument("--timeout", type=int, default=180)
    args = parser.parse_args(argv)
    if not 0 <= args.shard < args.shards or args.timeout < 1:
        parser.error("invalid shard or timeout")
    root = args.root.resolve()
    logs = (args.logs or Path(tempfile.mkdtemp(prefix="dvor-audit-logs-"))).resolve()
    logs.mkdir(parents=True, exist_ok=True)
    start = time.monotonic()
    results = {}
    errors, count = audit(root)
    (logs / "static.log").write_text(f"Scanned {count} source files\n" + "\n".join(errors) + "\n", encoding="utf-8")
    results["static"] = not errors
    print(f"Static: {count} files, {len(errors)} errors", flush=True)
    for error in errors:
        print(error, flush=True)
    if args.network:
        results["network"] = run_logged([sys.executable, "-m", "unittest", "-v", "test_host", "test_arena", "test_conversation", "test_native_mode", "test_embedded_host", "test_high_pull_state", "test_meet_clock"], root / "online", logs / "network.log", max(300, args.timeout))
    if args.godot:
        engine = shutil.which(args.godot) or str(Path(args.godot).resolve())
        with tempfile.TemporaryDirectory(prefix="dvor-audit-project-") as temp:
            sandbox = Path(temp)
            project = sandbox / "project"
            isolated_project(root, project)
            env = dict(os.environ, XDG_DATA_HOME=str(sandbox / "data"), XDG_CONFIG_HOME=str(sandbox / "config"))
            base = [engine, "--headless", "--path", str(project)]
            results["import"] = run_logged(base + ["--editor", "--import"], project, logs / "import.log", max(240, args.timeout), env, engine=True)
            if results["import"]:
                scripts = sorted(p.relative_to(project).as_posix() for p in sources(project) if p.suffix == ".gd" and not p.name.endswith("_test.gd") and p.relative_to(project).as_posix() not in RETIRED_SPORT_SCOPE)
                tests = sorted({p.relative_to(project).as_posix() for p in (project / "tools").glob("*_test.gd") if p.relative_to(project).as_posix() not in RETIRED_SPORT_SCOPE} | {"tools/d7_parallel_dip_contract.gd"})
                if args.animation_only:
                    scripts = []
                    tests = [p for p in tests if ANIMATION.match(Path(p).stem)]
                if not tests:
                    results["discover_tests"] = False
                names = parse_log_names(scripts)
                for script in scripts[args.shard::args.shards]:
                    name = names[script]
                    results[name] = run_logged(base + ["--check-only", "--script", "res://" + script], project, logs / (name + ".log"), args.timeout, env, engine=True)
                for script in tests[args.shard::args.shards]:
                    name = Path(script).stem
                    # Parameterized tests must run their actual candidate assertions, not exit
                    # for missing fixture arguments or use a real player's data directory.
                    test_base, test_env, test_args = test_invocation(name, base, env, sandbox, logs)
                    results[name] = run_logged(test_base + ["--script", "res://" + script] + test_args, project, logs / (name + ".log"), args.timeout, test_env, engine=True)
                if args.shard == 0 and not args.animation_only:
                    results["boot"] = run_logged(base + ["--quit-after", "90"], project, logs / "boot.log", args.timeout, env, engine=True)
    failed = [name for name, passed in results.items() if not passed]
    summary = {"source_files": count, "elapsed_seconds": round(time.monotonic() - start, 2), "shard": args.shard, "shards": args.shards, "godot_requested": bool(args.godot), "network_requested": args.network, "results": results, "failed": failed}
    (logs / "summary.json").write_text(json.dumps(summary, indent=2), encoding="utf-8")
    print(f"Passed {len(results)-len(failed)}/{len(results)}; logs: {logs}", flush=True)
    return int(bool(failed))


if __name__ == "__main__":
    raise SystemExit(main())
