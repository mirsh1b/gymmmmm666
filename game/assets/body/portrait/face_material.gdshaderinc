// The body's UV channels store neutral metres. The portrait uses one frontal
// atlas anchored to precisely those metres (not the displaced world position).
// Relative pigment keeps all eight complexions; slope/roughness/AO are linear.
uniform sampler2D face_pigment_ao : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D face_slope_rough : filter_linear_mipmap_anisotropic, repeat_disable;
vec2 portrait_uv(vec3 p) { return vec2(0.5+p.x/0.184,(1.768-p.y)/0.23); }
float portrait_weight(vec3 p) {
	return smoothstep(1.544,1.569,p.y)*(1.0-smoothstep(1.744,1.765,p.y))*
		(1.0-smoothstep(0.073,0.091,abs(p.x)))*(1.0-smoothstep(-0.102,-0.063,p.z));
}

// Actual source OBJ corner UVs are baked offline, preserving the original
// physical XYZ, growth ownership and bone data in the runtime mesh.
uniform sampler2D face_source_pigment : filter_linear_mipmap_anisotropic, repeat_disable;
vec3 restored_portrait(vec3 p){
	float v=(clamp((1.768-p.y)/.230,0.,1.)*559.+.5)/560.;
	float f=(clamp(.5+p.x/.184,0.,1.)*447.+.5)/1152.;
	float side=(clamp((p.z+.190)/.275,0.,1.)*351.+.5+(p.x<0.?448.:800.))/1152.;
	vec3 a=texture(face_source_pigment,vec2(f,v)).rgb;
	vec3 b=texture(face_source_pigment,vec2(side,v)).rgb;
	float blend=smoothstep(.046,.075,abs(p.x))*smoothstep(-.156,-.099,p.z);
	return mix(a,b,blend)*2.;
}
float restored_portrait_weight(vec3 p){
	return smoothstep(1.544,1.568,p.y)*(1.-smoothstep(1.750,1.768,p.y))*
		(1.-smoothstep(.007,.062,p.z));
}
float aperture_surface(vec3 p){
	// The separate cornea owns the standing highlight. Do not light the
	// tiny skin rims around the openings like mirrors on grazing normals.
	float x=abs(p.x);
	float orbit=1.-smoothstep(.82,1.35,length((vec2(x,p.y)-vec2(.031,1.668))/vec2(.026,.010)));
	float mouth=1.-smoothstep(.80,1.38,length(vec2(x,p.y-1.598)/vec2(.034,.009)));
	float nostril=1.-smoothstep(.70,1.40,length((vec2(x,p.y)-vec2(.012,1.628))/vec2(.007,.005)));
	float bridge_side=(1.-smoothstep(.72,1.35,length((vec2(x,p.y)-vec2(.013,1.654))/vec2(.008,.021))))*.82;
	return max(max(orbit,mouth),max(nostril,bridge_side))*(1.-smoothstep(-.089,-.045,p.z));
}
