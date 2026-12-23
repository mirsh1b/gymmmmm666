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
	float stage=(1.-smoothstep(5.,12.5,fat))*development;
	vec2 path=vec2(0.);
	if(ownership.y>0.01 && q.x>0.168) {
		vec2 up=developed_vessel(q,vec3(0.1916,1.4251,-0.0218),vec3(0.3618,1.2300,-0.0196),0.94+side*0.14,0.33,0.66,0.0030,side);
		vec2 fore=developed_vessel(q,vec3(0.3618,1.2300,-0.0196),vec3(0.4971,1.1013,-0.2106),0.32,-0.29+side*0.1,-0.82,0.0026,-side);
		path=max(up,fore);
		if(stage>0.001){
			vec2 basilic=developed_vessel(q,vec3(0.1916,1.4251,-0.0218),vec3(0.3618,1.2300,-0.0196),-0.88,-0.48+0.11*side,-0.38,0.0024,side);
			vec2 radial=developed_vessel(q,vec3(0.3618,1.2300,-0.0196),vec3(0.4971,1.1013,-0.2106),-.54,-1.03+0.10*side,.49,.0026,side);
			// The dorsal/radial forearm turns toward the camera when the
			// neutral runner lowers a pronated arm. Keep a distinct route
			// (not a third parallel painted line on the hidden inner face).
			vec2 antebrachial=developed_vessel(q,vec3(0.3618,1.2300,-0.0196),vec3(0.4971,1.1013,-0.2106),1.31+side*.08,1.06+side*.10,.54,.0030,side);
			path=max(path,max(antebrachial,max(basilic,radial))*.90*stage);
		}
		path*=ownership.y;
	} else if (ownership.z+ownership.w>0.12 && q.y<0.895) {
		vec2 thigh=developed_vessel(q,vec3(0.1118,0.9503,0.0039),vec3(0.1553,0.5165,-0.0313),0.28,-0.73,-0.38,0.0028,side);
		vec2 shin=developed_vessel(q,vec3(0.1553,0.5165,-0.0313),vec3(0.1999,0.0736,-0.0193),-0.64,-1.03,0.42,0.0020,side);
		path=max(thigh*ownership.z,shin*ownership.w)*(.49+.38*stage);
	} else if(ownership.x>.25 && stage>.01 && src.z<-.018 && q.y>1.023 && q.y<1.43) {
		float x=q.x,y=q.y;
		float ax=0.105+0.20*(y-1.08)+0.006*sin(23.*y+side*.62);
		float gate=smoothstep(1.025,1.07,y)*(1.-smoothstep(1.18,1.27,y));
		float core=gate*vessel_bell((x-ax)/.0020);
		float upper=0.22+0.21*(x-.12)+.016*sin(x*17.+side*.44);
		float pecgate=smoothstep(.058,.096,x)*(1.-smoothstep(.147,.173,x));
		float v=pecgate*vessel_bell((y-1.112-upper)/.0019);
		path=vec2(max(core,.70*v),max(core,.70*v))*.60*stage*ownership.x;
	}
	return path*development*lean*(1.+.90*stage)*(0.78+0.22*clamp(pump_local,0.,1.));
}
