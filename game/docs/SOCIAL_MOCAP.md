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

## Recorded conversation and argument

- talk_a: data/018/18_08.bvh, original frames 1200–1680, 241 processed frames.
- talk_b: data/019/19_08.bvh, original frames 1080–1560, 241 processed frames.
- argument: data/018/18_10.bvh, original frames 240–720, 241 processed frames.

The original trials are CMU paired conversation (18_08 and 19_08) and angry gestures (18_10). Four-second windows were selected for hand activity and low root displacement, then pinned in the reproducible importer. The local visual speech envelope follows existing replicated speech status. Gesture playback blends out at the loop seam and when listening. Floor contacts and NPC simulation are unchanged. Water prop alignment is procedural, not captured object tracking.

## Dialing and shoulder mobility

- phone: CMU data/079/79_37.bvh, original frames 90–310, 111 processed frames.
- warmup: CMU data/077/77_21.bvh, original frames 70–650, 291 processed frames.

The phone trial is dialing, not texting or a whole phone call: only the dialing section before raising the handset is used. Left-hand prop placement follows the captured holder; screen orientation toward the face and grip curl are procedural. The shoulder warmup is an excerpt from stretching, not a new exercise. Both actions preserve the existing timing, floor targets, network and NPC decisions. Short actions compress playback to fit; completed warmups fade into recovery. The sit phase supports brief interruptions without overlapping entry/exit ramps.
