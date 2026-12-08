# PC performance: preserve full quality

This integration keeps 30 residents, full-rate NPC mode, all geometry, materials, physics, shadows, gameplay, network protocol and saves. District broadphase/chunking comes from #38, merged with #39's arena and wardrobe fixes and #31's conversation work. No dynamic reduction of animation or texture quality was added.

## Exact reductions
- NPC names/specialties formatted only on existing metadata refreshes; arena/visibility state resolved once without toggling a hidden duplicate visible every frame.
- Skin/muscle shader updates retain all channels and the original cadence, uploading only changed values; forced refresh still uploads every channel.
- Footstep support history uses a two-bit mask instead of allocating a copy per NPC per frame; distance thresholds and audio events stay unchanged.
- Spatial collision candidates and camera/path bounds cached; chunked scenery enables frustum culling without changing instance transforms/materials.
- Route cache bounded and distance calculations shortened only when decision thresholds saturate.

## Verify on Windows
Use the same native Godot 4.4.1+ Forward+ renderer, resolution, quality, NPC full-rate, time/weather, and save for both main and this branch. Disable VSync and frame cap for measurement only; warm up shaders before sampling. Compare the workout park, a crowded arena, and walking between neighborhoods. F3 displays FPS, CPU process/physics times, draw calls, rendered primitives and video memory. CPU timings are not GPU timings; use Godot's profiler/visual profiler for stage attribution, and test at the same camera pose. Do not equate headless performance with native GPU FPS.

Regression: tools/park_test.gd, tools/optimization_test.gd, tools/npc_conversation_test.gd and the existing arena/online tests. No numerical FPS improvement is claimed without comparable native measurements.
