shader_type spatial;
render_mode cull_disabled;
uniform vec4 fabric_color : source_color = vec4(0.1,0.14,0.18,1.0);
uniform bool footwear = false;
uniform bool accent = false;
varying vec3 rest_point;
void vertex() { rest_point = vec3(UV.x,UV.y,UV2.x); }
void fragment() {
	vec3 p = rest_point;
	vec3 c = fabric_color.rgb;
	if (footwear) {
		float sole = 1.0-smoothstep(0.035,0.045,p.y);
		c = mix(c,vec3(0.78),sole);
		float stripe = (1.0-smoothstep(0.004,0.009,abs(p.z+0.07+0.5*p.y)))*(accent ? 1.0 : 0.0);
		c = mix(c,vec3(0.8),stripe*(1.0-sole));
	} else {
		float seam = 1.0-smoothstep(0.003,0.008,abs(abs(p.x)-0.115));
		c = mix(c,c*0.68,seam*0.35);
	}
	ALBEDO = c;
	ROUGHNESS = footwear ? 0.82 : 0.94;
}
