# Ultimate Physique — PC visual development

Owner priority: native Forward+ and realistic body progression; see AGENTS.md.

## Current implementation
- Ultra player mesh: two shared indexed refinement passes with curved edge
  midpoints, normalized four-bone skin weights and unchanged original
  landmarks. Nearby NPCs use one pass and the closest use two; distant NPCs
  return to the shared source mesh. The 44-bone rig remains intact. Dense
  preview meshes are cached with each source shape. All NPCs retain full
  gameplay and all 54 tissue simulations at their existing pose cadence.
- 54 independent reduced-order tissue bundles remain the physical source.
  Their surface fields are combined through a fat/fascia transfer function;
  the Forward+ skin silhouette now separates clavicular/sternal pecs,
  abdominal blocks and semilunaris, serratus digitations, scapular/teres/lat
  back planes, three deltoid heads, biceps/triceps heads, forearm flexors,
  quadriceps/hamstrings and split calf bellies. Local activation adds a
  restrained belly contraction and insertion relief rather than a global
  inflated look. The F4 anatomy diagnostic draws 54 actual separate
  ellipsoid muscle meshes on skeletal attachments; their dimensions use
  the same tissue states as the skin shader. This is not volumetric FEM or
  a collision-driven wrapping solver.
- Stable identity and height derive modest belly, abdominal spacing, chest
  breadth, fat-distribution, muscle fullness and insertion differences,
  without a new save schema or network/save fields.
- Separate elbow/knee angle channels correct outer and inner joint contours.
  Heavyweight arm bellies taper earlier into the elbow, while a restrained
  fascial transfer avoids stacking the 100 kg morph and heavyweight sculpt.
  Skin strain drives creases and muscle striation, local fat suppresses
  fine contours and vein visibility.
- 4096² shared procedural packed height/roughness/pigment microtexture
  (no photographic scans, not a full body UV atlas or 8K scan).
- Forward+ skin SSS and sweat clearcoat, fallback opaque shading on
  Compatibility. Veins remain surface curves, not a fluid simulation.
- Original MakeHuman CC0 mesh. All new code/texture generation is original.

## Remaining
Validate actual Forward+ screenshots and performance on the owner's PC.
Full collision-driven skin/fascia wrapping and genuine scanned high-resolution
PBR skin atlas remain future refinements. F4 opens the isolated virtual mirror studio with six poses, a tension slider,
rotation and zoom, and a per-profile local PNG/JSON photo diary. This is not a
physical world mirror or cloud photo synchronization. Studio posing does not
change the live avatar's progress, stamina, or saved appearance.
