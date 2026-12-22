float bell(float x, float center, float width) {
	float q = (x-center)/width;
	return exp(-q*q);
}

float stripe(float distance_to_line, float width) {
	float aa = min(width*1.4,max(fwidth(distance_to_line),0.0007));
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
	float main_path = phase+0.16*sin(t*8.5)+0.055*sin(t*19.0);
	float fork = main_path+0.54*max(t-0.42,0.0);
	float branch_mask = smoothstep(0.42,0.56,t)*(1.0-smoothstep(0.78,0.92,t));
	float core = stripe(angle-main_path,0.045)+branch_strength*branch_mask*stripe(angle-fork,0.028);
	float halo = stripe(angle-main_path+0.043,0.025)+branch_strength*branch_mask*stripe(angle-fork+0.034,0.019);
	return vec2(core,halo)*envelope*smoothstep(0.018,0.030,length(radial));
}

// Rest-space muscle valleys follow the original anatomical surface.
// Height gradients perturb the actual view-space normal, so relief responds
// to changing lights and animation. No UV tangent basis is required.
float muscle_valleys(vec3 p) {
	float x = abs(p.x);
	float y = p.y;
	float z = p.z;
	float trunk = (1.0-smoothstep(0.19,0.28,x))*muscle_owner.x;
	float front = 1.0-smoothstep(-0.075,-0.025,z);
	float rear = smoothstep(0.015,0.075,z);
	float ab = smoothstep(0.985,1.025,y)*(1.0-smoothstep(1.195,1.235,y))*trunk;
	float mid = bell(x,0.0,0.011)*ab;
	float blocks = (bell(y,1.065+0.09*x,0.009)+bell(y,1.129+0.10*x,0.010)+bell(y,1.191+0.08*x,0.010))*bell(x,0.051,0.044)*ab;
	float edge = bell(x,0.113+0.11*(y-1.10),0.014)*ab;
	float oblique_y = y+0.65*(x-0.10);
	float oblique = (bell(oblique_y,1.08,0.008)+bell(oblique_y,1.14,0.009)+bell(oblique_y,1.20,0.009))*bell(x,0.133,0.032)*ab;
	float pec_bottom = bell(y,1.252+0.19*x,0.012)*bell(x,0.092,0.097)*trunk;
	float pec_center = bell(x,0.0,0.012)*smoothstep(1.26,1.29,y)*(1.0-smoothstep(1.40,1.43,y))*trunk;
	float delt = bell(y,1.405-0.39*(x-0.18),0.013)*bell(x,0.225,0.047)*muscle_owner.y;
	float spine = bell(x,0.0,0.012)*smoothstep(1.00,1.10,y)*(1.0-smoothstep(1.43,1.48,y));
	float lat = bell(x,0.09+0.32*(y-1.08),0.017)*smoothstep(1.05,1.17,y)*(1.0-smoothstep(1.38,1.46,y));
	float scapula = bell(y,1.31+0.40*x,0.015)*bell(x,0.105,0.075);
	float arm_gate = smoothstep(0.215,0.27,x)*(1.0-smoothstep(0.36,0.40,x))*muscle_owner.y;
	float biceps = bell(z,-0.038-0.21*(x-0.27),0.012)*arm_gate*bell(y,1.32,0.093);
	float triceps = bell(z,0.025+0.16*(x-0.28),0.014)*arm_gate*bell(y,1.31,0.095);
	float thigh_gate = smoothstep(0.53,0.61,y)*(1.0-smoothstep(0.82,0.89,y));
	float quad = bell(x,0.151-0.10*(y-0.60),0.014)*thigh_gate*(1.0-smoothstep(-0.045,0.0,z));
	float calf = bell(x,0.178,0.014)*bell(y,0.36,0.13)*rear;
	return clamp(front*(core_definition.x*(mid*0.68+blocks*0.80+edge*0.45)+core_definition.y*oblique*0.45+pec_bottom*0.82+pec_center*0.65)+delt*0.64+rear*(spine*0.65+lat*0.66+scapula*0.48)+biceps*0.55+triceps*0.42+quad*0.55+calf*0.42,0.0,1.0);
}

// Soft irregular marks in anatomical rest coordinates, so they follow the
// skinned face in every pose. Separate localised bruise and dried-blood masks.
vec4 face_masks(vec3 p) {
	float front=1.0-smoothstep(-0.035,0.012,p.z);
	float head=smoothstep(1.54,1.60,p.y)*(1.0-smoothstep(1.80,1.83,p.y));
	float wobble=0.005*sin(p.y*160.0+p.x*97.0);
	float left=bell(p.x+wobble,-0.047,0.049)*bell(p.y,1.68,0.064);
	float right=bell(p.x+wobble,0.047,0.049)*bell(p.y,1.68,0.064);
	float nose=bell(p.x+wobble,0.0,0.026)*bell(p.y,1.657,0.039);
	float lips=bell(p.x+wobble,0.0,0.042)*bell(p.y,1.595,0.029);
	return vec4(left,right,nose,lips)*front*head;
}
// Skin maps use the original rest surface rather than the nonstandard
// UVs as a conventional tangent basis. Blend three projections by the
// rest triangle normal, independent of character rotation and skinning.
vec3 skin_projection_weights(vec3 p) {
	vec3 axis=abs(cross(dFdx(p),dFdy(p)));
	vec3 w=pow(axis/max(max(axis.x,axis.y),max(axis.z,0.00000001)),vec3(3.0));
	return (w+vec3(0.000001))/max(dot(w+vec3(0.000001),vec3(1.0)),0.000001);
}
vec3 skin_sample(sampler2D map,vec3 p,vec3 w,float tile) {
	return texture(map,p.zy*tile+vec2(0.37,0.71)).rgb*w.x
		+texture(map,p.xz*tile+vec2(0.18,0.42)).rgb*w.y
		+texture(map,p.xy*tile).rgb*w.z;
}
vec2 skin_normal_slope(vec3 encoded) {
	vec3 n=encoded*2.0-1.0;
	return -n.xy/max(n.z,0.35);
}
// Chain rule projects the sampled tangent-space normal into screen-space
// height derivatives. No mesh tangents needed, and no seam on a bent arm.
vec2 skin_micro_derivatives(vec3 p,vec3 w,float tile) {
	vec2 sx=skin_normal_slope(texture(skin_normal_map,p.zy*tile+vec2(0.37,0.71)).rgb);
	vec2 sy=skin_normal_slope(texture(skin_normal_map,p.xz*tile+vec2(0.18,0.42)).rgb);
	vec2 sz=skin_normal_slope(texture(skin_normal_map,p.xy*tile).rgb);
	vec3 dpdx=dFdx(p), dpdy=dFdy(p);
	return vec2(dot(sx,dpdx.zy)*w.x+dot(sy,dpdx.xz)*w.y+dot(sz,dpdx.xy)*w.z,
		dot(sx,dpdy.zy)*w.x+dot(sy,dpdy.xz)*w.y+dot(sz,dpdy.xy)*w.z);
}
