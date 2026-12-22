"""Numerical character release gate. Never reads or writes real player slots, and never claims GPU validation."""
from __future__ import annotations

import argparse
import json
import os
from pathlib import Path
import shutil
import sys
import tempfile

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))
from project_audit import isolated_project, run_logged

MATRIX = "tools/character_qa/motion_matrix.gd"
CORE = [MATRIX, "tools/exercise_motion_test.gd", "tools/anatomical_body_test.gd",
        "tools/wardrobe_test.gd", "tools/save_slots_test.gd", "tools/npc_faces_test.gd", "tools/startup_test.gd"]
FEATURE = ["tools/exercise_variants_test.gd", "tools/exercise_variant_scoring_test.gd",
           "tools/face_performance_test.gd", "tools/workout_surface_test.gd", "tools/physique_presentation_integration_test.gd"]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--project", type=Path, default=HERE.parents[1], help="Candidate Godot game/ tree (read-only)")
    parser.add_argument("--logs", type=Path, required=True, help="New log directory, outside the project")
    parser.add_argument("--godot", default="godot")
    parser.add_argument("--only-matrix", action="store_true", help="Run the 34 x 2 motion/appearance gate only")
    parser.add_argument("--timeout", type=int, default=500, help="Per script, in seconds")
    args = parser.parse_args()
    root, logs = args.project.resolve(), args.logs.resolve()
    if not (root/"project.godot").is_file() or logs.is_relative_to(root) or root.is_relative_to(logs):
        parser.error("Choose a candidate game/ and independent logs directory")
    if logs.exists() and any(logs.iterdir()):
        parser.error("Choose an empty/new logs directory")
    engine = shutil.which(args.godot)
    if not engine:
        parser.error("Godot executable not found")
    logs.mkdir(parents=True, exist_ok=True)
    results, omitted = {}, []
    with tempfile.TemporaryDirectory(prefix="dvor-character-gate-") as tmp:
        tmp = Path(tmp)
        stage = tmp/"project"
        isolated_project(root, stage)
        script = stage/MATRIX
        script.parent.mkdir(exist_ok=True, parents=True)
        shutil.copyfile(HERE/"motion_matrix.gd", script)
        env = os.environ.copy()
        for key in ["HOME", "USERPROFILE", "APPDATA", "LOCALAPPDATA", "XDG_DATA_HOME", "XDG_CACHE_HOME", "XDG_CONFIG_HOME"]:
            home = tmp/"sandbox"/key
            home.mkdir(parents=True, exist_ok=True)
            env[key] = str(home)
        env["GODOT_SILENCE_ROOT_WARNING"] = "1"
        base = [engine, "--headless", "--path", str(stage)]
        results["import"] = run_logged(base+["--editor","--import"], stage, logs/"import.log", args.timeout, env, engine=True)
        if results["import"]:
            cases = [MATRIX] if args.only_matrix else list(CORE)+[k for k in FEATURE if (stage/k).is_file()]
            omitted = [] if args.only_matrix else [k for k in FEATURE if not (stage/k).is_file()]
            for rel in cases:
                name = Path(rel).stem
                results[name] = run_logged(base+["--script","res://"+rel], stage, logs/(name+".log"),
                                           args.timeout, env, engine=True)
    report = {"numerical_only": True, "windows_pixels_verified": False, "cases":results, "missing_optional_features":omitted}
    (logs/"summary.json").write_text(json.dumps(report,indent=2)+"\n", encoding="utf-8")
    print(json.dumps(report),flush=True)
    return 0 if all(results.values()) else 1


if __name__ == "__main__":
    raise SystemExit(main())
