# CPU performance and workers

The default desktop build uses background NPC checkpoint I/O on machines with
at least four logical CPUs. There is only one outstanding write. Periodic
callbacks never wait for an unfinished disk task; they retry using fresh
state. Explicit saves and teardown still synchronize. Use
`--single-thread-save` to diagnose disk-worker issues.

The existing experimental CPU worker paths (pose solver, muscle tissue,
morph/subdivision, and AI) remain opt-in with `--experimental-workers`.
Their numeric inputs are detached from scene nodes and the scene tree,
Skeleton3D, GPU resources and shader updates stay on the main thread.
Individual `--single-thread-pose`, `--single-thread-tissue`,
`--single-thread-geometry`, and `--single-thread-ai` flags isolate issues.
Enabling every worker blindly can increase contention and frame latency.

On a Windows PC with the native Godot console executable, run:

```powershell
python game/tools/benchmark_workers.py --godot "C:/Godot/Godot_console.exe"
```

The runner compares the same engine, project, GPU, 1920x1080 Forward+, Ultra,
full NPC poses and 120 Hz physics in both modes with all 30 residents.
VSync is disabled. Save/config paths are isolated. It records clear day,
rain, snow, and night, screenshots, FPS, p95/p99 frame times, CPU time and
draw calls. Repeat runs on the target machine before choosing a default
worker policy. Live simulation is not pixel-deterministic across different
frame rates, even with a fixed RNG seed.

Regression coverage:
- station_collision_optimization_test: old vs optimized collision results
- npc_ai_workers_test: original vs packed serial/threaded avoidance
- physique_subdivision_test: unchanged geometry and bounded topology reuse
- optimization_test: morph parity and disk checkpoint integrity

No quality setting, physics tick, animation rate, NPC count, or save/network
format is downgraded by the optimization patch.
