shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
varying vec3 eye_direction;
uniform vec4 iris_color : source_color=vec4(0.34,0.21,0.11,1.0);
// x/y = conjugate gaze, z = eyelid closure, w = resting squint.
uniform vec4 eye_activity=vec4(0.0);
uniform vec3 lid_skin=vec3(0.44,0.25,0.18);
void vertex() { eye_direction=normalize(VERTEX); }
void fragment() {
	vec3 d=normalize(eye_direction);
	float facing=max(0.0,-d.z);
	vec2 fixation=d.xy-eye_activity.xy*facing;
	float r=length(fixation);
	float a=atan(fixation.y,fixation.x);
	float front=smoothstep(0.0,0.25,facing);
	float iris=(1.0-smoothstep(0.395,0.448,r))*front;
	float pupil=(1.0-smoothstep(0.137,0.164,r))*front;
	float limbus=smoothstep(0.33,0.44,r);
	float spoke=0.5+0.5*sin(a*37.0+1.9*sin(a*17.0)+r*19.0);
	float detail=0.5+0.5*sin(a*69.0-2.7*sin(a*11.0)+r*31.0);
	vec3 pigment=iris_color.rgb*mix(0.57,1.32,0.62*spoke+0.38*detail);
	pigment=mix(pigment,vec3(0.03,0.021,0.018),limbus*0.68);
	pigment*=1.0+0.13*(1.0-smoothstep(0.16,0.29,r));
	vec3 sclera=mix(vec3(0.29,0.18,0.16),vec3(0.52,0.44,0.38),smoothstep(0.14,0.87,facing));
	// The opening stays attached to the socket when the iris rotates.
	float span=sqrt(max(0.0,1.0-d.x*d.x));
	float upper=(0.50-eye_activity.w)*span+0.04;
	float lower=-0.34*span+0.025;
	float closed_line=lower+0.20*span;
	upper=mix(upper,closed_line-0.032,eye_activity.z);
	lower=mix(lower,closed_line+0.020,eye_activity.z);
	float aperture=smoothstep(lower-0.025,lower+0.025,d.y)*(1.0-smoothstep(upper-0.025,upper+0.025,d.y));
	float lash=1.0-smoothstep(0.015,0.083,abs(d.y-upper));
	float crease=1.0-smoothstep(0.018,0.075,abs(d.y-upper-0.19));
	vec3 lid=lid_skin*(1.0-0.42*lash-0.09*crease);
	float shadow=1.0-0.23*(1.0-smoothstep(0.0,0.23,upper-d.y));
	vec3 eye=mix(mix(sclera,pigment,iris),vec3(0.008,0.006,0.005),pupil)*shadow;
	ALBEDO=mix(lid,eye,aperture);
	ROUGHNESS=mix(0.65,0.19+0.09*(1.0-iris),aperture);
	SPECULAR=mix(0.27,0.48,aperture);
}
