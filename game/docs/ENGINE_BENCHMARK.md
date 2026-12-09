# Godot engine performance and graphics benchmark

The benchmark instantiates the real game scene (player, yard, equipment, weather and the resident crowd) rather than an empty synthetic scene. It uses 1920x1080, Forward+, a fixed 60 Hz physics rate, the Ultra preset, 60 warm-up frames and 180 measured frames per scene.

Scenes cover clear daylight, rain, snow and night lighting. The JSON report records average FPS, frame-time percentiles, 1% low, CPU process/physics time, draw calls, rendered primitives/objects and reported render memory. PNG captures are saved for visual review.

## Safe local run

The --benchmark flag prevents the resident roster from loading or writing its normal local checkpoint and prevents interrupted-fight recovery from saving over the player profile. The benchmark only reads the active player profile.

On Windows, run from the project directory with a Godot console executable:

    Godot_v4.7.2-stable_win64_console.exe --path . --rendering-method forward_plus --rendering-driver vulkan --audio-driver Dummy --script res://tools/engine_benchmark.gd -- --benchmark --output=C:/Temp/DvorEngineBenchmark

The output directory contains benchmark.json and one PNG per weather/time scene.

## CI comparison

.github/workflows/engine-comparison.yml runs the old 4.4.1 and new 4.7.2 engines sequentially on the same hosted runner using Lavapipe software Vulkan. It first tries the current source on both engine versions. If the current source no longer runs on 4.4.1, it falls back to the pre-migration source snapshot at commit 638f6c919edbcc99eafbb5b7b338bd7cbcbf5262.

When that fallback is needed, the report explicitly labels the result as an end-to-end source-and-engine comparison rather than a pure engine A/B. Software-renderer measurements are useful for controlled CPU/renderer regression checks but do not represent the user's physical GPU performance.
