"""Compare stock and experimental CPU workers on the same native Godot build.

Run on the PC with an actual GPU, not a headless renderer.
python game/tools/benchmark_workers.py --godot C:/Godot/Godot_console.exe
"""
from __future__ import annotations

import argparse
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile


def run_logged(command: list[str], env: dict[str, str], log: Path, timeout: int) -> None:
    print("RUN", log, flush=True)
    with log.open("w", encoding="utf-8") as output:
        subprocess.run(command, env=env, stdout=output, stderr=subprocess.STDOUT,
                       timeout=timeout, check=True)
    content = log.read_text(encoding="utf-8", errors="replace")
    if any(token in content for token in ("SCRIPT ERROR:", "Parse Error:", "SHADER ERROR", "ERROR:")):
        raise RuntimeError(f"Engine reported errors: {log}")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", required=True, help="Native Godot console executable")
    parser.add_argument("--project", type=Path, default=Path(__file__).resolve().parents[1])
    parser.add_argument("--output", type=Path)
    args = parser.parse_args()
    engine = shutil.which(args.godot) or str(Path(args.godot).resolve())
    project = args.project.resolve()
    out = (args.output or Path(tempfile.mkdtemp(prefix="dvor-worker-benchmark-"))).resolve()
    out.mkdir(parents=True, exist_ok=True)
    if not (project / "project.godot").is_file():
        parser.error("project.godot not found")

    with tempfile.TemporaryDirectory(prefix="dvor-benchmark-profile-") as temp:
        sandbox = Path(temp)
        def isolated_environment(name: str) -> dict[str, str]:
            root = sandbox / name
            paths = {key: root / folder for key, folder in {
                "APPDATA": "roaming", "LOCALAPPDATA": "local",
                "XDG_DATA_HOME": "data", "XDG_CONFIG_HOME": "config",
            }.items()}
            for path in paths.values():
                path.mkdir(parents=True, exist_ok=True)
            return dict(os.environ, **{key: str(path) for key, path in paths.items()})

        base = [engine, "--path", str(project)]
        run_logged(base + ["--headless", "--editor", "--import"],
                   isolated_environment("import"), out / "import.log", 300)
        reports = {}
        for label, flags in (("default", []), ("experimental", ["--experimental-workers"])):
            result = out / label
            result.mkdir(exist_ok=False)
            run_logged(base + ["--rendering-method", "forward_plus", "--rendering-driver", "vulkan",
                               "--audio-driver", "Dummy", "--script", "res://tools/engine_benchmark.gd",
                               "--", "--benchmark", "--benchmark-workers", f"--output={result}"] + flags,
                       isolated_environment(label), result / "run.log", 900)
            report = json.loads((result / "benchmark.json").read_text(encoding="utf-8"))
            if report["resident_actors"] != 30 or report["renderer"] != "forward_plus":
                raise RuntimeError(f"Invalid full-quality benchmark: {label}")
            reports[label] = report

    a, b = reports["default"], reports["experimental"]
    for field in ("engine", "renderer", "adapter_name", "resolution", "physics_hz",
                  "quality_preset", "resident_actors", "benchmark_seed"):
        if a[field] != b[field]:
            raise RuntimeError(f"Benchmark settings differ: {field}")
    summary = {}
    for scenario, baseline in a["scenarios"].items():
        worker = b["scenarios"][scenario]
        row = {
            "default_fps": baseline["fps_avg"],
            "experimental_fps": worker["fps_avg"],
            "fps_change_percent": 100.0 * (worker["fps_avg"] / baseline["fps_avg"] - 1.0),
            "default_p95_ms": baseline["frame_ms_p95"],
            "experimental_p95_ms": worker["frame_ms_p95"],
            "default_1pct_low_estimate": baseline["fps_1_percent_low"],
            "experimental_1pct_low_estimate": worker["fps_1_percent_low"],
            "default_cpu_ms": baseline["cpu_process_ms_avg"],
            "experimental_cpu_ms": worker["cpu_process_ms_avg"],
            "default_draw_calls": baseline["draw_calls_avg"],
            "experimental_draw_calls": worker["draw_calls_avg"],
        }
        summary[scenario] = row
        print(f"{scenario}: FPS {row['default_fps']:.1f} -> {row['experimental_fps']:.1f}, "
              f"p95 {row['default_p95_ms']:.2f} -> {row['experimental_p95_ms']:.2f} ms")
    (out / "comparison.json").write_text(json.dumps(summary, indent=2), encoding="utf-8")
    print(f"Reports and screenshots: {out}")
    print("Live simulation runs at real frame cadence; repeat runs to assess variance. "
          "Do not interpret screenshots as pixel-identical deterministic animation frames.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
