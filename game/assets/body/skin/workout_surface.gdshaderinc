// Existing six simulation channels plus an identity phase and fatigue; no
// new textures, loops or state uploads per frame just to animate the breath.
uniform bool workout_regional = false;
uniform vec4 workout_upper = vec4(0.0); // back, chest, shoulders, phase
uniform vec4 workout_lower = vec4(0.0); // flexors, extensors, core/legs, fatigue
varying float trained_region;

float regional_workout_pump(vec4 m0, vec4 m1, vec4 m2, vec4 m3) {
	// Same group ownership as Physique.SOURCE; m0..m3 already exclude nearby
	// bones. A curl can't redden the calf even if their growth is identical.
	float regional = (m0.y + m0.z) * workout_upper.x + m0.x * workout_upper.y;
	regional += (m2.y + m2.z) * workout_upper.z;
	regional += (m2.w + m3.x + m3.w) * workout_lower.x;
	regional += (m3.y + m3.z) * workout_lower.y;
	regional += (m0.w + dot(m1, vec4(1.0)) + m2.x) * workout_lower.z;
	return clamp(regional, 0.0, 1.0);
}

float workout_breath(float t, float fatigue) {
	// Both clocks are continuous: a new network fatigue sample changes depth
	// and cadence smoothly rather than jumping the absolute breath phase.
	float phase = t * 1.52 + workout_upper.w;
	float effort = smoothstep(0.15, 0.90, fatigue);
	float quiet = 0.5 + 0.5 * sin(phase);
	float heavy = 0.5 + 0.5 * sin(2.0 * phase + 0.35);
	return mix(0.0016 * quiet, 0.0065 * heavy, effort);
}

float workout_tremor(float t, float tension, float y, float side) {
	// Fatigue alone at rest does not shake the body. Loaded, tired muscle
	// ripples locally (< 1 mm); contacts and skeleton never move.
	float effort = smoothstep(0.55, 0.97, workout_lower.w) * smoothstep(0.09, 0.72, tension);
	if (effort <= 0.0) { return 0.0; }
	float phase = workout_upper.w + y * 22.0 + side * 0.9;
	return effort * (0.00055 * sin(45.0*t+phase) + 0.00028 * sin(69.0*t-phase));
}

vec3 workout_bloodflow(vec3 base, float local_pump, float damp, float forehead, float shoulders) {
	// Regional post-set flush remains after contraction and follows pump
	// decay. The smaller systemic heat signal requires actual perspiration.
	float warmth = clamp(0.54*local_pump + damp*(0.15*forehead+0.09*shoulders), 0.0, 0.72);
	return mix(base, base * vec3(1.13, 0.88, 0.85), warmth);
}
