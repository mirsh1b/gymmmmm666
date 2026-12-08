# Combat presentation and physics polish

Existing action types, controls, damage curves, saves and wire packets are unchanged. NPC visual profiles use the stable 30-person roster, with bounded stance, guard and rhythm offsets; attack offsets fade during contact. Fatigue changes breathing and recovery posture. Recoil uses collision zone and actual local direction. NPC arena and gang combat reuse the existing hand contact constraints and persistent support loss checks; player checks retain their original integration. Grounded feet receive stronger motor support; loss of support needs six 120 Hz samples. Spectators vary reactions and skip some ordinary exchanges.

Regression additions in tools/combat_animation_test.gd check signatures, tired posture and zone-dependent reaction. Native visual review and Godot regression required before merging. No FPS claims.

## Follow-up audit

- Root movement uses a shared inertia integrator. Autonomous bouts project predicted positions together, leaving downed and finishing fighters fixed, and maintain per-hand contact partner indices in group fights. Preserve main's explicit overlap repair and spectator seat/lease fixes.
- Physical contacts use the actual scaled fist radius; mismatched snapshots fail safely. Group collisions resolve in swept time order with close trades preserved.
- Weighted center of mass uses all 15 particles. Passive bodies retain bounded incoming velocity and torque; mass-weighted links, passive collision constraints, floor friction and sleeping are exercised in all renderer modes. Desktop keeps extra solver passes.
- Existing combat contact and real-rig regression scripts now include stature, per-hand partner isolation, root spacing and inertia checks.
- Godot is not available in the editing container. Initial GitHub Actions runs failed before logs were available; actual rendering and regression results remain unverified.

Spectator gestures have eased entry/exit, individual timing and side preferences, and smooth hand transitions during event interruption. Spectator yaw follows the actual positions in the existing arena pose frames, rather than staring only at the ring center. Existing seat, route, speech and server lease behavior is retained.

Further revisions: contact momentum and torso response are consistent across player, arena and group bouts; a committed group action retains its target; root corrections no longer create velocity, and static obstacles are respected in the player pair solve. The visual signature uses stable tactical families with variation outside the actual strike contact window. A brief bounded corrective step is driven by support offset when staggered. Native review now has an optional short render mode.

Manual native verification (from project root, Godot 4.4.1+):

```powershell
godot --headless --editor --path . --import
godot --headless --path . --script res://tools/combat_contact_test.gd
godot --headless --path . --script res://tools/combat_animation_test.gd
godot --headless --path . --script res://tools/combat_contact_rig_test.gd
godot --headless --path . --script res://tools/combat_world_test.gd
godot --headless --path . --script res://tools/arena_test.gd
godot --path . --rendering-method forward_plus --script res://tools/boxing_review.gd -- --polish-only --output=boxing-polish-review
```

The review captures five personal styles, fresh versus exhausted posture, physical fall and recovery. No screenshots were produced in the editing container; actual engine checks remain pending.

The existing combat CI now includes a separate Forward+ Vulkan review job (12 PNGs with failure checks). The reference numerical calculation was also exercised independently of Godot: 10,000 random two-body cases, including 3,334 fixed-body cases, and 600 ten-body cases. No arena-boundary violations or increases in the squared-velocity sum were observed. One two-body case retained a 4.6 mm overlap at six passes, so the final solver allows up to ten passes with early exit. This is a mathematical reference, not a GDScript execution or a game benchmark.
