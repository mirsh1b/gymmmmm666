# Hybrid locomotion / capture bank

Source: **The 100STYLE Dataset**, Ian Mason, Sebastian Starke and Taku Komura (2022), CC BY 4.0 https://creativecommons.org/licenses/by/4.0/ . Original https://www.ianxmason.com/100style/ ; https://zenodo.org/records/8127870 ; DOI 10.1145/3522618.

BVH mirror: https://github.com/tomcatmew/simple_motion_matching/tree/10938b4881b55c5801faded89e427407ddf14bce/data/100style . No third-party program code is included. 57 distinct captured cycles extracted from Neutral_FW.bvh, Neutral_TR1.bvh, Old_FW.bvh, Old_TR1.bvh, LimpLeft_FW.bvh, LimpLeft_TR1.bvh, LimpRight_FW.bvh, LimpRight_TR1.bvh. Each record stores the original source and zero-based frame range. The importer performs BVH Y-X-Z forward kinematics, converts cm to m, aligns to local travel heading, detects alternating forward foot extrema, rejects implausible stride duration and trajectory, phase-aligns left/right contact, bounds channels and removes endpoint drift. These are retargeted periodic clips, not untouched skeletal animations. Mild, cautious and asymmetric tracks are classified separately; asymmetric recordings are not intended for healthy NPC defaults. From the `game/` directory, run `node tools/build_motion_bank.mjs /path/to/data/100style` to regenerate the checked-in bank.

## Runtime

- 57 source cycles, 114 phase-indexed half-stride candidates. Shared precomputed pose/velocity/contact features; search at half-stride contacts, not at every rendered frame. Scoring considers trajectory pace, signed turn, acceleration, stance, current pose/velocity, style and recent reuse. Crossfade captured channels over 0.30 seconds at the same gait phase; leave the procedural world displacement, stance scheduling, shoe IK, reach limits and collision controller intact.
- The original eight selectable walking styles and five running styles are preserved, with separate context-appropriate healthy NPC styles, stable identity bias and fatigue-driven pose adaptation. Neutral recordings cannot select old/limp families unless the selected style explicitly allows them. Existing run capture remains the basis of running; new matching data is used for walking and walk/run transitions.
- Player and NPC fatigue affects visual breathing, posture, cadence, arm amplitude and clearance only; does not change speed, training balance or saves. The local player anticipates steering with a subtle head turn. NPC fatigue comes from existing replicated profile data. Other human player's fatigue is not transmitted by the unchanged protocol; clip choices are local presentation and can differ slightly across peers.
- No new physics skeleton or root motion; all 30 resident simulations stay active. No extra per-frame raycasts or asset downloads at runtime. Current yard ground and collision semantics are unchanged. Existing exercise and combat animation pipelines remain separate.

## Verification

From the repository root, run Godot 4.4.1+ headless: `godot --headless --path game --script res://tools/motion_matching_test.gd`; existing animation and walk-style tests remain in the CI workflow. Native Forward+ animation review is still required to judge visual quality on PC.

The importer additionally extracts 16 non-looping neutral starts and stops from Neutral_TR1.bvh by detecting low-speed local minima and checking measured speed change before/after. Each transition retains 17 sampled upper-body poses and original frame range. The runtime can overlay these bounded transition channels without replacing authoritative foot placement.

Each foot now also retains measured normalized forward travel during swing, in addition to shoe pitch, clearance and width. Travel is bounded and forced to the support endpoints; runtime uses it only away from toe-off/touchdown so the continuous world-space IK contact path remains intact.

The live matcher selects an independent non-looping start or stop by entry-speed and current upper-body pose, with a zero-at-ends sinusoidal blend envelope. Transition playback does not reset stride phase or move the root; turns still use the captured curved-trajectory stride search plus the existing turn-in-place IK. Swing travel blends only in the interior of a step. Everyday locomotion cadence is lengthened within a conservative anatomical reach bound; actual WASD/Shift speeds are unchanged. Total bank: 57 walking cycles, 114 phase-indexed half-strides, plus 16 independent transitions (130 candidates).

The shared contact descriptors are prewarmed on the scene thread before body-model worker jobs. Per-character style descriptors are cached until the selected style changes. Matching compares the candidate against the actual blended pose. NPCs use existing waypoints for a short visual heading lookahead (authority Vector3 or guest encoded array), without modifying navigation or serialization.

Independent verification (not a Godot test): `node game/tools/motion_bank_check.mjs` from repository root checks capture provenance, numeric bounds, contact seams and a reference implementation of the phase-constrained matcher for 30 NPC identities and all 8 selectable styles at 60 Hz and 15 Hz. It is included in animation CI.

Breathing frequency is integrated in its own continuous phase; changing fatigue cannot jump the current breath. Idle weight shifts and head motion are periodic across the existing replicated 60-second idle-clock wrap.
