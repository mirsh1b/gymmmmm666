# Physical Combat — implementation notes

## Current rig
The game already has a procedural full-body pose solver, a persistent active
15-particle ragdoll, swept anatomical fist contacts and individual NPC tactics.
Keep these as the simulation authority; external motion is a motor target, not
a replacement for hit detection, balance or damage. No external model is needed.

## Motion source
Open Motion Project by ACCAD / The Ohio State University:
https://accad.osu.edu/research/motion-lab/mocap-system-and-data
CC BY 3.0: https://creativecommons.org/licenses/by/3.0/
All 36 audited original clips are converted into bundled root-relative joint
tracks (assets/combat/accad_tracks.json, 25 samples per clip, 11 joints).
The converter uses BVH forward kinematics, normalizes by leg length, removes
horizontal root travel, aligns anatomical axes, and trims/remaps action phases.
Runtime uses a bounded residual layer alongside authored hit arcs, IK and active
ragdoll. Default gameplay selects jab/cross/hook, directional dodges, footwork,
guard and idle. Other clips are stored and tested but not new player attacks.
No runtime network dependency. Attribution accompanies the data. The automated
rig test samples all clips at three muscle-growth levels and checks reach.

## Arena synchronization
World sync 8 carries optional orientation channels (54 or 63 numbers, versus
legacy 30). Receivers interpolate poses rather than resimulate combat. Server
validates frame length and finite values and keeps arena ownership unchanged.
Update online/host.py and preserve online/data.

## Scope of current environment contacts
Ragdoll particles collide with the modeled ring ropes and corner posts. Entrances
stay open. Not a generic collision system for every decorative object in the map.
Only fighters have active motor physics; ordinary NPC simulation stays intact.
