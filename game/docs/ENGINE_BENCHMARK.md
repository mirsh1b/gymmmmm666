# Godot engine performance and graphics benchmark

The benchmark instantiates the real game scene (player, yard, equipment, weather and the resident crowd) rather than an empty synthetic scene. It uses 1920x1080, Forward+, a fixed 60 Hz physics rate, the Ultra preset, 60 warm-up frames and 180 measured frames per scene.

Scenes cover clear daylight, rain, snow and night lighting. The JSON report records average FPS, frame-time percentiles, 1% low, CPU process/physics time, draw calls, rendered primitives/objects and reported render memory. PNG captures are saved for visual review.

## Safe local run

The --benchmark flag prevents the resident roster from loading or writing its normal local checkpoint and prevents interrupted-fight recovery from saving over the player profile. The benchmark only reads the active player profile.

On Windows, run the full old/new comparison from the repository root:

    powershell -ExecutionPolicy Bypass -File ./game/tools/run_engine_comparison_local.ps1

The script downloads Godot 4.4.1 and 4.7.2, tries the same current source on both, falls back to the historical pre-migration snapshot if 4.4.1 cannot load the current source, and records process RAM plus NVIDIA GPU utilization, VRAM, temperature and power with nvidia-smi when available. It isolates APPDATA/LOCALAPPDATA in TEMP, writes comparison.md and a ZIP, and cannot overwrite the player's real save data.

## CI comparison

.github/workflows/engine-comparison.yml runs the old 4.4.1 and new 4.7.2 engines sequentially on the same hosted runner using Lavapipe software Vulkan. It first tries the current source on both engine versions. If the current source no longer runs on 4.4.1, it falls back to the pre-migration source snapshot at commit 638f6c919edbcc99eafbb5b7b338bd7cbcbf5262.

When that fallback is needed, the report explicitly labels the result as an end-to-end source-and-engine comparison rather than a pure engine A/B. Software-renderer measurements are useful for controlled CPU/renderer regression checks but do not represent the user's physical GPU performance.
