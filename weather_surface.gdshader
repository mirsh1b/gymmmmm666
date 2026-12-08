shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform vec4 dry_color : source_color = vec4(0.3, 0.35, 0.3, 1.0);
uniform float pavement = 0.0;
uniform float weather = 0.0;
uniform float detail = 1.0;
varying vec3 world_pos;
float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}
float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0)), f.x), f.y);
}
void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 p = world_pos.xz;
	float broad = noise2(p * 1.9);
	float grit = mix(0.5, noise2(p * 48.0), detail);
	vec3 base = dry_color.rgb * (0.83 + 0.25 * broad + 0.16 * grit);
	float rough = mix(0.94, 0.83, pavement);
	float spec = 0.28;
	if (weather > 0.5 && weather < 1.5) {
		float pools = smoothstep(0.47, 0.68, noise2(p * 1.3));
		base *= mix(0.70, 0.43, pools * pavement);
		rough = mix(0.62, 0.16, pools * pavement);
		spec = mix(0.42, 0.74, pools * pavement);
	} else if (weather > 1.5) {
		float snow_cover = mix(0.92, smoothstep(0.22, 0.68, broad), pavement * 0.70);
		vec3 snow_color = vec3(0.87, 0.92, 0.97) * (0.92 + 0.08 * grit);
		base = mix(base, snow_color, snow_cover);
		rough = 0.88;
		spec = 0.30;
	}
	ALBEDO = base;
	ROUGHNESS = rough;
	SPECULAR = spec;
}
