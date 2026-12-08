# Ultimate Physique — PC visual development

Owner priority: native Forward+ and realistic body progression; see AGENTS.md.

## Current implementation
- Ultra player mesh: one shared indexed refinement pass with curved edge
  midpoints, normalized four-bone skin weights and unchanged original
  landmarks. The base mesh and current 44-bone rig remain intact. Dense
  preview meshes are cached with the source shape. Standard NPC meshes
  retain full gameplay and all 54 tissue simulations at their pose cadence.
- 54 independent reduced-order tissue bundles remain the physical source.
  Their surface fields are combined through a fat/fascia transfer function;
  added convex anatomical silhouettes for pecs, abs, serratus, delts,
  latissimus and arm muscles. The F4 anatomy diagnostic draws 54 actual
  separate ellipsoid muscle meshes on skeletal attachments; their dimensions
  use the same tissue states as the skin shader. This is not volumetric FEM
  or a collision-driven wrapping solver.
- Stable identity and height derive modest belly, abdominal spacing, chest
  breadth and fat-distribution differences, without a new save schema.
- Separate elbow/knee angle channels correct outer and inner joint contours.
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
