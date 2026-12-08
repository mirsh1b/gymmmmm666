# Running motion reference
Active running motion: CMU Graphics Lab Motion Capture Database, subject 35 trial 17 (run/jog), 120 Hz. Source: https://mocap.cs.cmu.edu/search.php?subjectnumber=35&trinum=17 ; BVH conversion by Bruce Hahne, https://github.com/una-dinosauria/cmu-mocap/blob/master/data/035/35_17.bvh. The CMU dataset is free for all uses; the original data may not be resold.

Forward kinematics of the recorded Z-Y-X joint channels yields hips, shoulders, elbows, wrists, ankles and toes. Zero-based frames 79 (right contact), 124 (left contact), 163 (right contact); toe-off frames 102/146. Pelvic height is normalized to leg length and centered, lateral drift removed, body half-strides mirrored and averaged. The original arms retain separate timing. Swing positions are normalized between contact endpoints, shoe pitch retargeted to match sole IK at contact. Elbow angles and lateral arm clearance are adapted to the game's athletic proportions, not a verbatim copy. Playback cadence 0.70 s and 29% stance, gameplay speed unchanged.

Previous running reference: CMU 09_02, frames 35–125. Retained in Git history, no longer active.
