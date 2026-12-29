# ACCAD male locomotion retarget

Additional real human movement source: Advanced Computing Center for the Arts
and Design (ACCAD), The Ohio State University, Motion Capture Lab.
Source and license: https://accad.ohio-state.edu/research/motion-lab/mocap-system-and-data
Creative Commons Attribution 3.0 Unported: https://creativecommons.org/licenses/by/3.0/

From the Male1 and Male2 BVH archives (SHA-256 respectively
1cd26aeac2ee7f20e3c0fe5082e633201bb136a714ae8f684a4f34c4421f4627 and
f30dc56f8557d4b9f1bd6b8b0c4218c076471de0a9c1a20f3bc4a8b776cc14b1).
Four files and exact zero-based contact frames/hashes are identified in
`accad_locomotion.gd`; `tools/build_accad_locomotion.py` reproduces the bank
with Python, NumPy and SciPy. It converts source joint world positions to
body-relative pelvis, spine and independent left/right arm parameters;
phase-normalizes and closes the cycle. No raw BVH archives or external mesh
are packaged. Source motion is adapted for D7; not literal root-motion
playback. The existing 100STYLE/CMU sources, height-dependent reach, styles,
fatigue, gameplay speed, turning, foot anchoring and apparatus animations
remain active. Raw performer angles are bounded for the different D7 body
shape, and the added capture weight fades at rest/directional movement.
