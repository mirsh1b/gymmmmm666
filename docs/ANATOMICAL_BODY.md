# Anatomical Body 1.6

MakeHuman CC0 mesh and the existing 44-bone rig remain intact. Z-Anatomy
(https://github.com/Z-Anatomy/Models-of-human-anatomy, CC BY-SA 4.0)
is a reference for superficial muscle regions, not imported geometry. All
region masks, motion-driven surface corrections and skin shaders are original.

Sixteen persistent visual channels supplement the six established workout
stats. They use clean earned workout dose, exercise and grip, plus small side
bias. Legacy saves migrate from their actual six growth channels. No reset
of strength, mass or existing records. Cosmetic body fat (9–28%) is not a
physiological body-composition simulation and does not change game balance.
Eight skin tones are selectable in the wardrobe and stable for NPC identities.
Skin uses procedural rest-space pigment variation, relief, pores, veins and
sweat. No photographic scan textures or separate simulated muscle meshes.

Elbow/knee angles and load produce bounded local vertex displacement (up to
26 mm); smooth region envelopes and pinned clothing edges limit seam issues.
Local pump is charged by actual workout load and decays with 65-second time
constant. Dynamic appearance is per material, no new CPU meshes every frame.
Old shape cache remains shared. Network protocol 10 adds a 25-number visual
profile packet to human motion and arena frames; NPC body data follows the
existing roster/checkpoints. Server update required; preserve online/data.
Native PC FPS and subjective visual quality require live Forward+ playtesting. Desktop visual quality is the priority; see ../AGENTS.md.

Tests: tools/anatomical_body_test.gd, tools/optimization_test.gd and actual
OpenGL renders tools/anatomical_body_render.gd. Source screenshots are available
in the Anatomical body regression workflow artifact.
