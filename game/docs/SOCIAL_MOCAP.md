# Captured NPC recovery / social movements

The data used in this project was obtained from mocap.cs.cmu.edu.
The database was created with funding from NSF EIA-0196217.

Source: https://mocap.cs.cmu.edu/ and https://mocap.cs.cmu.edu/faqs.php. BVH conversion by Bruce Hahn, mirror https://github.com/una-dinosauria/cmu-mocap/tree/09a07f54f3bbb58797325f009282d0b2048a2871. CMU permits use in products and redistribution, but not resale of the motion data itself.

| Action | Original trial | Frame range (zero-based) |
| --- | --- | --- |
| water | data/079/79_38.bvh | 85–525 |
| stretch | data/141/141_13.bvh | 35–275 |
| sit | data/143/143_18.bvh | 65–370 |

The importer performs forward kinematics in BVH channel order, excludes the initial T-pose, normalizes by leg length, aligns the actor's initial anatomical right, low-pass filters marker noise and samples the original full-body bone directions at approximately 60 Hz. Finger rotations are not captured and are excluded. The runtime retargets these directions to the existing skeleton, with contact-aware IK: floor and seat positions are still gameplay-owned, so this is not literal root-motion playback. A short crossfade preserves continuity with locomotion. No runtime download.

Regenerate: from game/, node tools/build_social_capture.mjs /path/to/cmu-mocap. Test: godot --headless --path game --script res://tools/social_mocap_test.gd from root. Native visual review is required. No claim of motion capture for unrelated exercises or new recorded punches.

## Exercise capture: pull-up

CMU trial 01_12 (playground climb/pull-up/dangle) frames 500–650–760. Source https://github.com/una-dinosauria/cmu-mocap/blob/09a07f54f3bbb58797325f009282d0b2048a2871/data/001/01_12.bvh. Measured pelvis rise relative to both hands: 0.497 m. The descent is separately recorded and incomplete; phase-normalized playback is a contact-constrained adaptation, not a strict exercise recorded in its entirety. Shoulder height, exact palms, gameplay progress and strength remain owned by the original solver. Captured torso, neck, thighs, shins and elbow directions are blended with angular limits, fading to zero at dead hang and lockout. Near-limit effort allows a larger blend. No fabricated recorded bench, dips or push-up motion. Regenerate via tools/build_pullup_capture.mjs.
