# District v1 — район «Двор»

Playable X -38..38, Z -32..60 (76 × 92 m, 6992 m² versus 26.2 × 23.2 m). North is negative Z. The old courtyard and all six station IDs are preserved. The second row is inside the open-front Iron gym; the two bench racks and NPC training routes remain unchanged.

![District layout](district_plan.svg)

## Integration contract

`yard.park.zone_at(global_position)` returns a stable ID (workout, gym, north_square, peace_park, boxing, central_square, west_gang, east_gang, arena, street).
`yard.park.zone_kind(global_position)` returns safe, sport, gang, neutral. Pure coordinate lookup; no combat state or faction scripts are changed. See `District.ANCHORS` for spawn/event markers (these are not actual NPC spawns). Safe zone enforcement and ring matches belong to the combat developer. Boxing bags and extra dumbbells are scenery, not new exercises. Existing NPCs remain in their current training court; their AStar grid is intentionally unchanged. New NPCs should use a separate district routing grid.

Both clients and the Python host must use the new build; old hosts reject district coordinates. Run `godot --headless --path . --script res://tools/park_test.gd` and `cd online && python -m unittest test_host`. Walk the rings and gym in normal graphics for camera inspection. Gym and boxing hall intentionally open-roof for orbit camera.
