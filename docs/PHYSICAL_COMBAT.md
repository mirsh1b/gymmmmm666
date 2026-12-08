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
The offline audit selects up to 36 boxing/defence/footwork files from the
original Male 2 BVH archive and records source hashes and hierarchy. Imported
motion must be attributed and modifications described. The audit is not a
claim that the source has been imported into gameplay.

Next: map source joint landmarks to our procedural hip, shoulder, head, elbow,
wrist, knee and ankle targets; normalize height, remove locomotion root travel,
align forward axis, trim strike and recovery sections, preserve contact phase,
fit target rig lengths, and preview at min/mid/max muscle growth. Only vetted
clips should replace animation motor tracks. Runtime must not contact source sites.

## Arena synchronization
World sync 8 carries optional orientation channels (54 or 63 numbers, versus
legacy 30). Receivers interpolate poses rather than resimulate combat. Server
validates frame length and finite values and keeps arena ownership unchanged.
Update online/host.py and preserve online/data.

## Scope of current environment contacts
Ragdoll particles collide with the modeled ring ropes and corner posts. Entrances
stay open. Not a generic collision system for every decorative object in the map.
Only fighters have active motor physics; ordinary NPC simulation stays intact.
