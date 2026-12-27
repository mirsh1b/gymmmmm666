shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Outdoor painted steel receives this park's weather; six existing colours stay instance tints.
uniform int kind = 11;
uniform float detail = 1.;
uniform float weather = 0.;
uniform float wetness = -1.;
uniform float night = 0.;
varying vec3 local_p;
varying vec3 extents;
varying float leaf_seed;
float hash2(vec2 a) {
	vec3 v=fract(a.xyx*vec3(.1031,.1027,.0973));
	v+=dot(v,v.yzx+33.33);
	return fract((v.x+v.y)*v.z);
}
float noise2(vec2 p) {
	vec2 i=floor(p),f=fract(p); f=f*f*(3.-2.*f);
	return mix(mix(hash2(i),hash2(i+vec2(1.,0.)),f.x),mix(hash2(i+vec2(0.,1.)),hash2(i+vec2(1.,1.)),f.x),f.y);
}
void vertex() {
	local_p=VERTEX;
	extents=vec3(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[1].xyz),length(MODEL_MATRIX[2].xyz));
	leaf_seed=hash2(MODEL_MATRIX[3].xz);
}
void fragment() {
	vec2 m=(local_p.xy+vec2(.5))*extents.xy;
	float foot=max(length(dFdx(m)),length(dFdy(m)));
	float close=(1.-smoothstep(.012,.065,foot))*detail;
	float damp=wetness<0.?float(abs(weather-1.)<.5):clamp(wetness,0.,1.);
	vec2 uv=m+leaf_seed*vec2(7.7,2.1);
	float streak=noise2(uv*vec2(6.6,.65));
	float band=1.-smoothstep(.08,.38,m.y);
	float edge=min(min(m.x,extents.x-m.x),min(m.y,extents.y-m.y));
	float chip=0.;
	if(close>0.){
		float speck=noise2(uv*53.);
		float edge_wear=1.-smoothstep(.003,.018,edge);
		chip=close*smoothstep(.58,.78,speck)*(edge_wear*.52+band*.22*smoothstep(.52,.78,streak));
	}
	float oxide=band*smoothstep(.39,.76,streak);
	vec3 paint=COLOR.rgb*(.94+.08*streak);
	paint=mix(paint,paint*.57+vec3(.040,.012,.005),oxide*.47);
	vec3 exposed=vec3(.34,.32,.28);
	ALBEDO=mix(paint,exposed,chip)*mix(1.,.88,damp);
	METALLIC=.82*chip; // intact enamel is a dielectric, not chrome
	ROUGHNESS=mix(mix(.51,.68,oxide),mix(.30,.42,oxide),damp);
	SPECULAR=.46;
}
