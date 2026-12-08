shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

// Detail stays attached to the original anatomical surface during skinning.
// UV/UV2 are custom rest-space coordinates and local growth, not world space.
uniform bool pants = false;
uniform vec4 pants_color : source_color = vec4(0.1,0.1,0.1,1.0);
varying vec3 rest_point;
varying float local_growth;

void vertex() {
	rest_point = vec3(UV.x, UV.y, UV2.x);
	local_growth = UV2.y;
}

float bell(float x, float center, float width) {
	float q = (x-center)/width;
	return exp(-q*q);
}

float stripe(float distance_to_line, float width) {
	float aa = max(fwidth(distance_to_line), 0.0007);
	return 1.0-smoothstep(width-aa, width+aa, abs(distance_to_line));
}

// Angular veins on a bone-aligned cylinder, tapered before the joints.
// The mask is evaluated on actual skin pixels, not separate tubes.
vec2 limb_veins(vec3 p, vec3 a, vec3 b, float phase, float branch_strength) {
	vec3 axis = normalize(b-a);
	float t = dot(p-a,b-a)/max(dot(b-a,b-a),0.00001);
	vec3 radial = p-a-axis*dot(p-a,axis);
	vec3 front = normalize(vec3(0.0,0.0,-1.0)-axis*dot(axis,vec3(0.0,0.0,-1.0)));
	vec3 tangent = normalize(cross(axis,front));
	float angle = atan(dot(radial,tangent),dot(radial,front));
	float envelope = smoothstep(0.04,0.17,t)*(1.0-smoothstep(0.83,0.98,t));
	float main_path = phase+0.12*sin(t*9.0)+0.045*sin(t*21.0);
	float fork = main_path+0.54*max(t-0.42,0.0);
	float branch_mask = smoothstep(0.42,0.56,t)*(1.0-smoothstep(0.78,0.92,t));
	float core = stripe(angle-main_path,0.033)+branch_strength*branch_mask*stripe(angle-fork,0.024);
	float halo = stripe(angle-main_path+0.043,0.025)+branch_strength*branch_mask*stripe(angle-fork+0.034,0.019);
	return vec2(core,halo)*envelope*smoothstep(0.018,0.030,length(radial));
}

void fragment() {
	vec3 p = rest_point;
	float x = abs(p.x);
	float y = p.y;
	float z = p.z;
	float maturity = smoothstep(0.13,0.94,local_growth);
	float defined = smoothstep(0.10,0.80,local_growth);
	float front = 1.0-smoothstep(-0.075,-0.025,z);
	float abdominal = smoothstep(0.985,1.025,y)*(1.0-smoothstep(1.19,1.225,y));
	float center = bell(x,0.0,0.013)*abdominal;
	float segments = bell(y,1.066,0.010)+bell(y,1.131,0.010)+bell(y,1.192,0.011);
	float sixpack = bell(x,0.048,0.043)*segments*abdominal;
	float side_relief = bell(x,0.116,0.035)*abdominal;
	float oblique_y = y+0.62*(x-0.10);
	float oblique_lines = (bell(oblique_y,1.084,0.009)+bell(oblique_y,1.146,0.009)+bell(oblique_y,1.208,0.009))*side_relief;
	float pec = bell(y,1.245+0.15*x,0.013)*bell(x,0.084,0.085);
	float crease = clamp((center*0.095+sixpack*0.12+oblique_lines*0.09+pec*0.07)*front*defined,0.0,0.18);
	// Coordinates are from the neutral MakeHuman skeleton; using absolute X
	// mirrors the path while retaining natural differences from surface shape.
	vec3 q = vec3(x,y,z);
	vec2 upper = limb_veins(q,vec3(0.1916,1.4251,-0.0218),vec3(0.3618,1.2300,-0.0196),0.13,0.56);
	vec2 lower = limb_veins(q,vec3(0.3618,1.2300,-0.0196),vec3(0.4971,1.1013,-0.2106),-0.18,0.72);
	float arm_gate = smoothstep(0.20,0.29,x);
	vec2 veins = (upper+lower)*arm_gate*maturity;
	// Very subtle secondary vein toward the shoulder/clavicle, only late.
	float shoulder_path = 1.398-0.36*(x-0.12)+0.008*sin(x*46.0);
	float clavicle_vein = stripe(y-shoulder_path,0.0014)*smoothstep(0.12,0.16,x)*(1.0-smoothstep(0.22,0.26,x))*front*maturity*maturity;
	float vein_core = clamp(veins.x+clavicle_vein*0.32,0.0,1.0);
	float vein_highlight = clamp(veins.y,0.0,1.0);
	vec3 skin = COLOR.rgb*(1.0-crease);
	// Warm skin remains dominant: veins are muted and do not look painted blue.
	skin = mix(skin,skin*vec3(0.72,0.87,0.85),vein_core*0.46);
	skin += vec3(0.025,0.018,0.010)*vein_highlight;
	ALBEDO = skin;
	ROUGHNESS = clamp(0.73-0.08*maturity-0.035*vein_core,0.55,0.85);
	SPECULAR = 0.24;
	if (pants && y < 0.80 && y > 0.085) {
		float seam = 1.0-smoothstep(0.003,0.010,abs(x-0.155));
		ALBEDO = pants_color.rgb * (1.0-0.13*seam);
		ROUGHNESS = 0.94;
		SPECULAR = 0.12;
	}
}
