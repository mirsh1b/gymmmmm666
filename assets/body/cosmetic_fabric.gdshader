shader_type spatial;
render_mode cull_disabled;
uniform vec4 fabric_color : source_color = vec4(0.1,0.14,0.18,1.0);
uniform bool footwear = false;
uniform bool accent = false;
uniform int pattern = 0;
varying vec3 rest_point;
void vertex() { rest_point = vec3(UV.x,UV.y,UV2.x); }
void fragment() {
	vec3 p = rest_point;
	vec3 c = fabric_color.rgb;
	if (footwear) {
		float sole = 1.0-smoothstep(0.035,0.045,p.y);
		c = mix(c,vec3(0.78),sole);
		float stripe = (1.0-smoothstep(0.004,0.009,abs(p.z+0.07+0.5*p.y)))*(accent ? 1.0 : 0.0);
		c = mix(c,vec3(0.8),stripe*(1.0-sole)*(pattern==0 ? 1.0 : 0.42));
		float panel = smoothstep(0.004,0.012,abs(p.z+0.035))*smoothstep(0.042,0.065,p.y);
		if (pattern==2) c = mix(c,vec3(0.82),panel*0.73);
		if (pattern==3) c = mix(c,c*0.55,step(-0.075,p.z)*0.82);
		if (pattern==4) c = mix(c,vec3(0.16,0.17,0.14),sole*0.85);
		if (pattern==5) c = mix(c,vec3(0.68,0.45,0.18),stripe*(1.0-sole));
	} else {
		float seam = 1.0-smoothstep(0.003,0.008,abs(abs(p.x)-0.115));
		c = mix(c,c*0.68,seam*0.35);
		float side = 1.0-smoothstep(0.010,0.016,abs(abs(p.x)-0.20));
		float hem = 1.0-smoothstep(0.008,0.018,abs(p.y-0.79));
		if (pattern==1) c = mix(c,vec3(0.76),side*0.85);
		if (pattern==2) c *= 0.91+0.09*sin(p.x*95.0+p.y*80.0)*sin(p.z*92.0-p.y*47.0);
		if (pattern==3) c = mix(c,vec3(0.20),max(side,hem)*0.78);
		if (pattern==4) c *= 0.89+0.11*sin(p.y*76.0+p.x*42.0);
		if (pattern==5) c = mix(c,vec3(0.61,0.42,0.17),side*0.9);
	}
	ALBEDO = c;
	ROUGHNESS = footwear ? 0.82 : 0.94;
}
