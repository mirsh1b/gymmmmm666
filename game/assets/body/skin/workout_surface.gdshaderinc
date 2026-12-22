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
	// Subsurface blood shifts hue relative to the person's own reflectance;
	// no white highlights or opaque red applied over darker skin.
	float heat=smoothstep(0.02,0.92,local_pump);
	float systemic=damp*(0.12*forehead+0.08*shoulders);
	return base*mix(vec3(1.0),vec3(1.115,0.86,0.805),min(0.91,0.76*heat+systemic));
}

// Perspiration starts in patches over the sternum, upper back and forehead.
// Surface moisture has a progressively wider distribution than muscle pump.
float workout_film(vec3 p, vec4 owner, float damp, float forehead, float shoulder) {
	float chest=owner.x*smoothstep(1.00,1.22,p.y)*(1.0-smoothstep(1.41,1.53,p.y));
	float sternum=chest*(1.0-smoothstep(0.035,0.155,abs(p.x)));
	float leg=clamp(owner.z+owner.w,0.0,1.0);
	float sweat_zone=clamp(0.09+0.39*chest+0.29*sternum+0.38*forehead+0.32*shoulder+0.19*owner.y+0.06*leg,0.0,1.0);
	float patches=0.5+0.25*sin(p.y*40.0+sin(p.x*25.0)+p.z*16.0)+0.25*sin(p.x*48.0-p.z*36.0+p.y*17.0);
	float onset=0.56-0.44*sweat_zone-0.10*patches;
	return smoothstep(onset,1.0,damp)*(0.18+0.73*sweat_zone)*(0.75+0.25*patches);
}

// The pore map provides fine slopes, but a real epidermis also retains
// low-frequency pigmentation in the shadow between specular highlights.
// Rest-space jittered openings are attenuated before they are subpixel; a
// lump-free, non-repeating distribution is preferable to a uniform speckle.
vec2 epidermal_openings(vec3 p) {
	// Intersect a jittered 3D field with the skin instead of projecting a
	// sheet onto it. An oblique shoulder, flank or forearm cannot stretch
	// an individual opening into a long dark scratch.
	vec3 uv=p*202.0;
	vec3 cell=floor(uv);
	vec3 h=fract(cell*vec3(0.11369,0.13787,0.12143));
	h+=dot(h,h.yzx+19.19);
	vec3 r=fract((h.xxy+h.yzz)*h.zyx);
	vec3 q=(fract(uv)-(0.23+0.54*r))*vec3(1.0,0.88,1.0);
	float px=max(max(length(dFdx(uv)),length(dFdy(uv))),0.008);
	float near_view=1.0-smoothstep(0.31,0.92,px);
	float density=smoothstep(0.18,0.70,fract(r.x*11.37+r.z*4.29));
	float rr=mix(0.085,0.185,r.y);
	float d=length(q);
	float pore=(1.0-smoothstep(max(rr-0.30*px,0.0),rr+0.55*px,d))*density;
	float soft=exp2(-dot(q,q)*17.0)*density;
	return vec2(pore,soft)*near_view;
}

// Irregular, stationary beads. All jitter stays inside its cell and the
// sampled footprint removes unresolved pinpricks at gameplay distance.
float workout_droplet(vec3 p, float film) {
	vec2 uv=vec2(p.x+0.57*p.z, p.y-0.14*p.z)*137.0;
	vec2 id=floor(uv);
	vec3 h=fract(vec3(id.xyx)*vec3(0.1031,0.1030,0.0973));
	h+=dot(h,h.yzx+33.33);
	vec3 r=fract((h.xxy+h.yzz)*h.zyx);
	vec2 c=(fract(uv)-(0.24+0.52*r.xy))*vec2(1.0,0.74+0.21*r.y);
	float radius=mix(0.065,0.19,r.z*r.z);
	float px=max(length(fwidth(uv)),0.012);
	float hit=1.0-smoothstep(max(0.0,radius-0.45*px),radius+0.45*px,length(c));
	return hit*smoothstep(0.12,0.65,film)*(1.0-smoothstep(0.28,0.86,px))*smoothstep(0.30,0.74,r.x);
}
