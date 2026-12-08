# District v1 — район «Двор»

Playable X -38..38, Z -32..60 (76 × 92 m, 6992 m² versus 26.2 × 23.2 m). North is negative Z. The old courtyard and all six station IDs are preserved. The second row is inside the open-front Iron gym; the two bench racks and NPC training routes remain unchanged.

![District layout](district_plan.svg)

## Integration contract

`yard.park.zone_at(global_position)` returns a stable ID (workout, gym, north_square, peace_park, boxing, central_square, west_gang, east_gang, arena, street).
`yard.park.zone_kind(global_position)` returns safe, sport, gang, neutral. Pure coordinate lookup; no combat state or faction scripts are changed. See `District.ANCHORS` for spawn/event markers (these are not actual NPC spawns). Safe zone enforcement and ring matches belong to the combat developer. Boxing bags and extra dumbbells are scenery, not new exercises. Existing NPCs remain in their current training court; their AStar grid is intentionally unchanged. New NPCs should use a separate district routing grid.

Both clients and the Python host must use the new build; old hosts reject district coordinates. Run `godot --headless --path . --script res://tools/park_test.gd` and `cd online && python -m unittest test_host`. Walk the rings and gym in normal graphics for camera inspection. Gym and boxing hall intentionally open-roof for orbit camera.

## Active district population (30 total)

All 30 use the same authoritative training, fatigue, recovery, records, progression, pathfinding, dialogue and challenge system. Five original athletes migrate without changing earned stats; 25 named residents have distinct roles, factions, home/rest locations and appearances. Their daily movement and training decisions are simulated even across the map. All 30 use complete character models, with distant pose drawing sampled at 20 Hz only (movement and gameplay continue at full simulation rate). Online world sync 4 carries all 30 profiles, states and checkpoints; host and guest must update. The previous clock-driven ambient implementation is replaced. No autonomous gang combat or dedicated boxing training progression is introduced by this map patch; combat developer can use the same real profiles. Native PC performance needs real profiling; all 30 remain simulated. See ../AGENTS.md for desktop priorities.

Merged with the social NPC implementation: all 30 remain present on the district map, including during social breaks, and have goals, relationships, speech and invitations. Legacy away checkpoints are restored as visible rest states.

## Living district

Residents keep individual deterministic activity choices, walking pace, training attempt quotas and leisure cycles. Civil residents walk and socialize more; coaches observe real sets, boxers practice shadowboxing, gang residents patrol, and sport residents retain their genuine strength-based routines. A conversation begins only after both people meet, proceeds in alternating speech turns and records each acquaintance. Brief reactions to nearby players do not award stats or manufacture relationships. All decisions remain on the existing authoritative simulation, including handoff/checkpoint; movement uses bounded local avoidance over the cached obstacle-aware path. Shadowboxing and social actions never award invented exercise records. Requires world sync 6 and an updated server.

## Zone-specific routines

Floor exercises use reserved positions only in the workout yard or gym; non-athlete residents spend most of their time in their own areas and periodically travel to sports facilities for a real set, then return. Park/plaza visitors use actual benches, walk and talk; gang residents patrol their own district; boxers shadowbox in the club and coaches observe; the arena resident watches the ring without inventing match results. Existing invalid floor plans are migrated without deleting earned progress. World sync 9 expands stable seat IDs and persists training-trip cooldowns.
