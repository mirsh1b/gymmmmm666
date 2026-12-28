shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D eye_atlas : source_color, filter_linear_mipmap_anisotropic;
uniform vec4 iris_tint : source_color;
uniform float eye_roughness = 1.0;
uniform float eye_specular = 0.5;

// Both opaque D7 eyeballs use this same atlas. Its pupil ends at ~.073;
// the dark limbal rim starts near .21 and sclera starts near .225.
vec3 resident_iris(vec3 base, vec3 tint, vec2 uv) {
	float radius = distance(uv, vec2(0.5));
	float iris = smoothstep(0.078, 0.090, radius) * (1.0 - smoothstep(0.195, 0.209, radius));
	const vec3 luma = vec3(0.2126, 0.7152, 0.0722);
	// Change pigment, not the radial fibre pattern or its light/dark contrast.
	vec3 dyed = tint * (dot(base, luma) / max(dot(tint, luma), 0.0001));
	return mix(base, dyed, 0.85 * iris);
}

void fragment() {
	vec3 base = texture(eye_atlas, UV).rgb;
	ALBEDO = resident_iris(base, iris_tint.rgb, UV);
	ROUGHNESS = eye_roughness;
	SPECULAR = eye_specular;
	METALLIC = 0.0;
}
