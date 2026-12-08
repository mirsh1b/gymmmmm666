# Atmosphere polish

- Spatial NPC equipment cues use existing mount and repetition snapshots; breath continues into recovery. Each pooled emitter restores its spatial settings when reused. All cues are presentation-only.
- Resting NPCs blend into individualized stationary recovery poses, with a temporary forward lean, breathing and weight shifts. No changes to activity decisions, movement or training.
- Wardrobe zoom and framing ease rather than jump; long-distance relocation and immediate obstacle retraction remain intentional.
- Skin uses anatomical roughness variation and distance-filtered sweat droplets; existing Forward+ SSS is preserved with a small depth variation.
- Camera/audio/settings shortcuts collapse under H by default; wallet and gameplay controls remain available. No key changes except optional H toggle.

Regression: tools/visual_audio_test.gd covers repeated snapshot deduplication, recovery breathing and wardrobe easing. Full Godot and native visual/audio review required before merge. No save or protocol changes.
