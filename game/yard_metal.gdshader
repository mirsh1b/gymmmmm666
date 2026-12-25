shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform vec4 paint : source_color=vec4(0.3,0.4,0.5,1.0);
uniform bool grip_surface=false;
uniform float detail=1.0;
uniform bool under_roof=false;
uniform float wetness=-1.;
uniform float weather=0.0;
varying vec3 local_point;
varying vec3 world_point;
float hash21(vec2 p) {
	vec3 q=fract(vec3(p.xyx)*0.1031);
	q+=dot(q,q.yzx+33.33);
	return fract((q.x+q.y)*q.z);
}
// A closed cylindrical material has no UV cut at the back. Wrap lattice
// addresses, not just the input: a non-periodic function of atan jumps at ±PI.
float tube_noise(vec2 p,float around) {
	vec2 cell=floor(p),f=fract(p); f=f*f*(3.0-2.0*f);
	vec2 a=vec2(mod(cell.x,around),cell.y);
	vec2 b=vec2(mod(cell.x+1.0,around),cell.y);
	return mix(mix(hash21(a),hash21(b),f.x),mix(hash21(a+vec2(0.,1.)),hash21(b+vec2(0.,1.)),f.x),f.y);
}
void vertex() {
	local_point=VERTEX;
	world_point=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
}
void fragment() {
	float radius=max(length(local_point.xz),.001);
	float turn=atan(local_point.z,local_point.x)/6.28318530718+.5;
	vec2 where=world_point.xz*.11;
	float patch=tube_noise(vec2(turn*50.,local_point.y*13.)+where,50.);
	float scratches=0.;
	if (detail>0.) {
		// Sub-millimetre hairlines disappear below one screen pixel. Use a
		// Cartesian footprint so the atan seam cannot corrupt the derivative.
		float footprint=length(fwidth(local_point.xz))/radius;
		float fade=1.-smoothstep(.004,.016,footprint);
		float hair=tube_noise(vec2(turn*552.,local_point.y*3.5)+where,552.);
		scratches=mix(.025,smoothstep(.82,.98,hair),fade)*detail;
	}
	float chips=smoothstep(0.68,0.88,patch)*detail;
	// Grip polishing concentrates at the two natural hand lanes rather than the full tube.
	float along=abs(local_point.y);
	float lane=1.-smoothstep(.135,.235,abs(along-.30));
	float worn=grip_surface?clamp(.10+lane*(.37+.20*patch)+chips*.28+scratches*.21,0.,1.):clamp(chips*.39+scratches*.15,0.,1.);
	float oxidation=chips*(1.-worn)*(grip_surface?.10:.44);
	oxidation*=.58+.42*(1.-smoothstep(.10,.82,world_point.y));
	vec3 steel=vec3(0.49,0.51,0.52);
	vec3 base=mix(paint.rgb*(0.90+0.18*patch),steel,worn);
	base=mix(base,vec3(0.28,0.15,0.07),oxidation);
	ALBEDO=base;
	METALLIC=mix(.04,.82,worn)*(1.-oxidation);
	ROUGHNESS=mix(.76,.30,worn)+oxidation*.09;
	float wet=wetness<0.?float(weather>.5 && weather<1.5):clamp(wetness,0.,1.);
	if(under_roof){wet=0.;}
	ROUGHNESS*=mix(1.,.69,wet);ALBEDO*=mix(1.,.86,wet);
	SPECULAR=0.42;
}
