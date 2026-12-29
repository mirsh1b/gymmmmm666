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
float noise2(vec2 p) {
	vec2 i=floor(p),f=fract(p);
	f=f*f*(3.0-2.0*f);
	return mix(mix(hash21(i),hash21(i+vec2(1,0)),f.x),mix(hash21(i+vec2(0,1)),hash21(i+vec2(1,1)),f.x),f.y);
}
void vertex() {
	local_point=VERTEX;
	world_point=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
}
void fragment() {
	vec2 q=vec2(atan(local_point.z,local_point.x),local_point.y);
	float patch=noise2(q*vec2(8.0,13.0)+world_point.xz*0.11);
	float scratches=0.0;
	if (detail>0.0) { scratches=smoothstep(0.82,0.98,noise2(q*vec2(88.0,3.5)))*detail; }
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
	// The horizontal training rails are exposed to hands, not painted rods.
	// Keep their exact cylindrical geometry and the warm first-station alloy,
	// but read as brushed metal across the whole usable shaft. Directional
	// finish is a submillimetre detail filtered before it reaches subpixels.
	float metalness=mix(.04,.82,worn)*(1.-oxidation);
	float roughness=mix(.76,.30,worn)+oxidation*.09;
	if(grip_surface){
		float footprint=max(length(dFdx(local_point)),length(dFdy(local_point)));
		float fine=0.5;
		float fade=detail*(1.-smoothstep(.0008,.008,footprint));
		if(fade>0.){
			fine=mix(.5,noise2(vec2(q.x*51.,q.y*2.9)),fade);
		}
		float width_polish=1.-smoothstep(.12,.42,abs(along-.30));
		vec3 alloy=mix(paint.rgb,steel,.23);
		base=alloy*(.88+.20*patch+.085*(fine-.5));
		base=mix(base,steel*.68,oxidation*.20);
		metalness=.88-.06*oxidation;
		roughness=clamp(.42-.15*width_polish+.06*(fine-.5)+.055*patch,.27,.54);
	}
	ALBEDO=base;
	METALLIC=metalness;
	ROUGHNESS=roughness;
	float wet=wetness<0.?float(weather>.5 && weather<1.5):clamp(wetness,0.,1.);
	if(under_roof){wet=0.;}
	ROUGHNESS*=mix(1.,.69,wet);ALBEDO*=mix(1.,.86,wet);
	SPECULAR=0.42;
}
