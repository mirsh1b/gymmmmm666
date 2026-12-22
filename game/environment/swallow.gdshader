shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_disabled;
uniform float flock_gain = 1.0;
void vertex() {
	// Seconds are local visual time, not simulation packets. Each wing folds
	// slightly aft on upstroke. The spine, forked tail and wing roots stay put.
	float beat = TIME*25.0 + INSTANCE_CUSTOM.r*6.2831853;
	float glide = smoothstep(-0.2,0.65,sin(TIME*1.35+INSTANCE_CUSTOM.g*6.2831853));
	float spread = abs(VERTEX.x);
	float flex = UV.y * spread * flock_gain;
	VERTEX.y += (sin(beat)*0.58+0.07)*flex*(1.0-glide*0.87);
	VERTEX.z += max(0.0,cos(beat))*flex*0.12;
}
void fragment() {
	ALBEDO=COLOR.rgb;
	ROUGHNESS=0.93;
}
