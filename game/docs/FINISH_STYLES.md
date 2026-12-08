# Finisher animation library

30 fictional ground sequences: six stance/entry/exit families times five recorded-as-data (authored, not motion capture) arm patterns. Variant zero retains the original choreography. The deterministic selector uses existing fight counters and a combat-only serial; it does not persist to a save. Each action holds one variant until it completes. Five original contact cues, damage, resource cost, duration and ground-use limit remain unchanged. The shared arm lookup is used by visual choreography, aim and swept contact detection. Arena spectators already receive final joint poses through the existing network packet, so no wire-format change is required. No new input or real-world combat instruction.

Tests: combat_animation_test samples every variant; combat_contact_test checks the corresponding arm and latch for each cue; combat_test checks the selector covers all thirty. A native visual review is still required.
