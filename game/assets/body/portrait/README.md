# Head material registration

This is an original material treatment of the existing athlete mesh; it is not a photo projection or an identity replacement. The body UV and UV2 channels already contain the original, undeformed XYZ in metres. The frontal portrait rectangle spans −92…+92 mm in X and 1.538…1.768 m in Y. It feathers onto the previous triplanar skin at the jaw and temples. The regional shader masks use the real 1.598 m lip opening and the 1.669 m eye centres. Slots, rig, appearance identities, animation state and network packets are unchanged.

- **face_pigment_ao.png**: linear relative RGB reflectance (0.5 = unchanged) and cavity/indirect occlusion A. There is no light direction, iris, eyebrow, open eye or hair painted on this map.
- **face_slope_rough.png**: anatomical XY height slopes in R/G, neutral 0.5, with independently authored T-zone/vermilion roughness in B. Both maps are shared by all athletes and mipmapped. Optional microrelief fades with the normal skin quality control.
- The eye material is dielectric with corneal clearcoat. Brows have individually swept shafts and consistent mirrored normals. The selectable hair uses directional fibres and small perimeter ribbons from its real open scalp edges. Small oral and canthus backings sit behind openings of the original head.
- Regenerate the maps offline with `python game/tools/generate_portrait_material.py` (NumPy, SciPy, Pillow). The game needs no Python dependency. The CI review renders the identical Godot scene and all 30 resident IDs on the two revisions before comparing any output.
