#!/usr/bin/env python3
from __future__ import annotations

import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageStat

root = Path(sys.argv[1] if len(sys.argv) > 1 else "benchmark-output")
current_path = root / "current-4.7.2" / "benchmark.json"
same_source_path = root / "current-4.4.1" / "benchmark.json"
historical_path = root / "legacy-4.4.1" / "benchmark.json"
report_path = root / "comparison.md"
json_path = root / "comparison.json"

def read_json(path: Path):
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError):
        return None

current = read_json(current_path)
same_source = read_json(same_source_path)
historical = read_json(historical_path)
baseline = same_source or historical
baseline_label = "Godot 4.4.1, same current source" if same_source else "Godot 4.4.1, historical pre-migration source"
direct = same_source is not None

lines = ["# Godot engine comparison", ""]
lines.append("Measurement: 1920x1080, Forward+, Vulkan, software Vulkan adapter (Lavapipe), 60 Hz physics, Ultra preset; same GitHub runner and benchmark scene.")
lines.append("")
if not current:
    lines += ["**The Godot 4.7.2 benchmark did not produce benchmark.json.** Check current-4.7.2/run.log and import.log in the artifact."]
    report_path.write_text("\n".join(lines), encoding="utf-8")
    json_path.write_text(json.dumps({"current_available": False}, indent=2), encoding="utf-8")
    raise SystemExit(1)

lines.append(f"Current engine: **{current.get('engine', 'unknown')}** · adapter: **{current.get('adapter_name', 'unknown')}** · CPU: **{current.get('cpu', 'unknown')}**.")
lines.append("")
if baseline:
    lines.append(f"Baseline: **{baseline_label}**.")
    if not direct:
        lines.append("**Important:** current source did not run on 4.4.1, so the historical project snapshot is used. This is an end-to-end before/after comparison, not a pure engine-only A/B test.")
    lines.append("")
    lines.append("| Scene | Avg FPS old -> new | FPS delta | 1% low old -> new | P95 ms old -> new | P95 delta | RAM MB old -> new | VRAM MB old -> new | Draw calls old -> new |")
    lines.append("|---|---:|---:|---:|---:|---:|---:|---:|---:|")
    comparisons = {}
    common = sorted(set(baseline.get("scenarios", {})) & set(current.get("scenarios", {})))
    for scene in common:
        old = baseline["scenarios"][scene]
        new = current["scenarios"][scene]
        old_fps = float(old.get("fps_avg", 0))
        new_fps = float(new.get("fps_avg", 0))
        old_p95 = float(old.get("frame_ms_p95", 0))
        new_p95 = float(new.get("frame_ms_p95", 0))
        fps_delta = (new_fps / old_fps - 1.0) * 100.0 if old_fps > 0 else 0.0
        p95_delta = (new_p95 / old_p95 - 1.0) * 100.0 if old_p95 > 0 else 0.0
        lines.append(
            f"| {scene} | {old_fps:.1f} -> {new_fps:.1f} | {fps_delta:+.1f}% | "
            f"{float(old.get('fps_1_percent_low',0)):.1f} -> {float(new.get('fps_1_percent_low',0)):.1f} | "
            f"{old_p95:.2f} -> {new_p95:.2f} ms | {p95_delta:+.1f}% | "
            f"{float(old.get('system_memory_mb_avg',0)):.0f} -> {float(new.get('system_memory_mb_avg',0)):.0f} | "
            f"{float(old.get('video_memory_mb_avg',0)):.0f} -> {float(new.get('video_memory_mb_avg',0)):.0f} | "
            f"{float(old.get('draw_calls_avg',0)):.0f} -> {float(new.get('draw_calls_avg',0)):.0f} |"
        )
        comparisons[scene] = {
            "old_fps_avg": old_fps,
            "new_fps_avg": new_fps,
            "fps_delta_percent": fps_delta,
            "old_fps_1_percent_low": float(old.get("fps_1_percent_low",0)),
            "new_fps_1_percent_low": float(new.get("fps_1_percent_low",0)),
            "old_frame_ms_p95": old_p95,
            "new_frame_ms_p95": new_p95,
            "frame_ms_p95_delta_percent": p95_delta,
            "old_draw_calls_avg": float(old.get("draw_calls_avg",0)),
            "new_draw_calls_avg": float(new.get("draw_calls_avg",0)),
            "old_video_memory_mb_avg": float(old.get("video_memory_mb_avg",0)),
            "new_video_memory_mb_avg": float(new.get("video_memory_mb_avg",0)),
            "old_system_memory_mb_avg": float(old.get("system_memory_mb_avg",0)),
            "new_system_memory_mb_avg": float(new.get("system_memory_mb_avg",0)),
        }
    lines.append("")
else:
    comparisons = {}
    lines.append("No usable 4.4.1 benchmark was produced. Check the old-engine import and benchmark logs.")
    lines.append("")

visuals = {}
if baseline:
    for scene in sorted(set(baseline.get("scenarios", {})) & set(current.get("scenarios", {}))):
        old_dir = "current-4.4.1" if direct else "legacy-4.4.1"
        old_image_path = root / old_dir / f"{scene}.png"
        new_image_path = root / "current-4.7.2" / f"{scene}.png"
        if not old_image_path.exists() or not new_image_path.exists():
            continue
        old_image = Image.open(old_image_path).convert("RGB")
        new_image = Image.open(new_image_path).convert("RGB")
        if old_image.size != new_image.size:
            new_image = new_image.resize(old_image.size)
        difference = ImageChops.difference(old_image, new_image)
        mae = sum(ImageStat.Stat(difference).mean) / 3.0
        pixels = np.asarray(difference, dtype=np.uint8)
        changed = float(np.any(pixels > 16, axis=2).mean() * 100.0)
        visuals[scene] = {"mean_absolute_rgb_difference": mae, "pixels_changed_over_16_percent": changed}
        canvas = Image.new("RGB", (old_image.width * 2, old_image.height + 34), (22, 27, 34))
        canvas.paste(old_image, (0, 34))
        canvas.paste(new_image, (old_image.width, 34))
        draw = ImageDraw.Draw(canvas)
        draw.text((10, 9), f"4.4.1 - {scene}", fill=(235, 239, 244))
        draw.text((old_image.width + 10, 9), f"4.7.2 - {scene}", fill=(235, 239, 244))
        canvas.save(root / f"visual-{scene}-side-by-side.png")

lines += [
    "## Interpretation",
    "",
    "- Frametime and 1% low are the key smoothness indicators; lower P95 frametime and higher 1% low are better.",
    "- Draw calls, primitives, resident count and memory help explain changes in rendering cost.",
    "- Image difference detects changes, not quality; use the side-by-side screenshots for visual judgement.",
    "- GitHub-hosted software Vulkan results are useful for controlled CPU/renderer regression checks, but they do not represent RTX 3070 GPU performance.",
    "- Godot does not expose a portable per-frame GPU timestamp through this benchmark; adapter and total frame time are reported instead.",
    "",
]
if current:
    lines.append(f"Current 4.7.2 sample: {current.get('sample_frames', 0)} frames per scene after {current.get('warmup_frames', 0)} warm-up frames; {current.get('resident_actors', 0)} resident actors.")
if baseline:
    lines.append(f"Baseline 4.4.1 sample: {baseline.get('sample_frames', 0)} frames per scene after {baseline.get('warmup_frames', 0)} warm-up frames; {baseline.get('resident_actors', 0)} resident actors.")

report_path.write_text("\n".join(lines), encoding="utf-8")
json_path.write_text(json.dumps({
    "direct_same_source_comparison": direct,
    "baseline_label": baseline_label if baseline else None,
    "current_engine": current.get("engine") if current else None,
    "baseline_engine": baseline.get("engine") if baseline else None,
    "scenarios": comparisons,
    "visual_differences": visuals,
}, indent=2), encoding="utf-8")
print("\n".join(lines))

if not baseline or len(comparisons) != 4 or len(visuals) != 4:
    raise SystemExit('Incomplete engine comparison: expected four paired scenarios and screenshots')
