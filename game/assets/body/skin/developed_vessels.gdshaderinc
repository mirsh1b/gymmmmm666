/* Two main superficial collecting paths rather than procedural noise.
   Neutral-space path coordinates follow the same rig and move with the skin.
   A fine raised warm ridge and a wider subsurface shadow share one axis. */
float vessel_bell(float z) { return exp(-z*z); }
vec2 developed_vessel(vec3 point,vec3 a,vec3 b,float turn_a,float turn_b,float fork,float calibre,float side) {
	vec3 axis=normalize(b-a);
	float t=dot(point-a,axis)/length(b-a);
	if(t<0.015 || t>0.988)return vec2(0.);
	vec3 r=point-a-(b-a)*t;
	float radius=length(r);
	if(radius<0.013 || radius>0.129)return vec2(0.);
	vec3 outside=normalize(cross(axis,vec3(0.,0.,-1.)));
	vec3 front=normalize(cross(outside,axis));
	float arc=atan(dot(r,outside),dot(r,front));
	float line=mix(turn_a,turn_b,smoothstep(0.06,0.95,t))+0.084*sin(7.*t+side*0.49)+0.029*sin(20.*t+side);
	float delta=(arc-line)*radius;
	float branch=delta-fork*(smoothstep(0.43,0.91,t)*radius);
	float taper=smoothstep(0.018,0.14,t)*(1.-smoothstep(0.82,0.98,t));
	float fork_end=smoothstep(0.39,0.54,t)*(1.-smoothstep(0.76,0.92,t));
	float width=calibre*mix(0.80,1.12,smoothstep(0.20,0.63,t));
	float crest=max(vessel_bell(delta/width),fork_end*0.72*vessel_bell(branch/(width*0.70)));
	float under=max(vessel_bell(delta/(width*1.72)),fork_end*0.72*vessel_bell(branch/(width*1.35)));
	return vec2(crest,under)*taper;
}
vec2 trained_vessels(vec3 src,vec4 ownership,float growth,float fat,float pump_local) {
	float development=smoothstep(0.26,1.13,growth);
	float lean=1.0-smoothstep(11.,23.,fat);
	if(development*lean<0.0001)return vec2(0.);
	vec3 q=vec3(abs(src.x),src.y,src.z);float side=src.x<0.?-1.:1.;
	vec2 path=vec2(0.);
	if(ownership.y>0.01 && q.x>0.168) {
		vec2 up=developed_vessel(q,vec3(0.1916,1.4251,-0.0218),vec3(0.3618,1.2300,-0.0196),0.94+side*0.14,0.33,0.66,0.0030,side);
		vec2 fore=developed_vessel(q,vec3(0.3618,1.2300,-0.0196),vec3(0.4971,1.1013,-0.2106),0.32,-0.29+side*0.1,-0.82,0.0026,-side);
		path=max(up,fore)*ownership.y;
	} else if (ownership.z+ownership.w>0.12 && q.y<0.895) {
		vec2 thigh=developed_vessel(q,vec3(0.1118,0.9503,0.0039),vec3(0.1553,0.5165,-0.0313),0.28,-0.73,-0.38,0.0028,side);
		vec2 shin=developed_vessel(q,vec3(0.1553,0.5165,-0.0313),vec3(0.1999,0.0736,-0.0193),-0.64,-1.03,0.42,0.0020,side);
		path=max(thigh*ownership.z,shin*ownership.w)*0.49;
	}
	return path*development*lean*(0.78+0.22*clamp(pump_local,0.,1.));
}
