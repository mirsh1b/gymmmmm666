# Combat presentation and physics polish

Existing action types, controls, damage curves, saves and wire packets are unchanged. NPC visual profiles use the stable 30-person roster, with bounded stance, guard and rhythm offsets; attack offsets fade during contact. Fatigue changes breathing and recovery posture. Recoil uses collision zone and actual local direction. NPC arena and gang combat reuse the existing hand contact constraints and persistent support loss checks; player checks retain their original integration. Grounded feet receive stronger motor support; loss of support needs six 120 Hz samples. Spectators vary reactions and skip some ordinary exchanges.

Regression additions in tools/combat_animation_test.gd check signatures, tired posture and zone-dependent reaction. Native visual review and Godot regression required before merging. No FPS claims.
