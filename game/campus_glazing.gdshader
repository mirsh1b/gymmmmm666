shader_type spatial;
// A closed box is a simplified solid insulating slab. Shade its *one*
// visible entry face, not two transparent copies of the same slab.
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
// Only the six large public-building storefront/hall panes use transparency.
// Distant residential windows keep the cheaper opaque district material.
uniform float detail = 1.0;
uniform float weather = 0.0;
uniform float wetness : hint_range(-1.,1.) = -1.;
uniform float night = 0.0;
varying vec2 pane_m;
varying vec2 pane_origin;
float glass_hash(vec2 p){
	vec3 q=fract(vec3(p.xyx)*.1031);
	q+=dot(q,q.yzx+33.33);
	return fract((q.x+q.y)*q.z);
}
void vertex(){
	// True metre coordinates across each pane, including the rotated shop
	// fronts. Rain never runs diagonally across a facade's world transform.
	pane_m=VERTEX.xy*vec2(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[1].xyz));
	pane_origin=MODEL_MATRIX[3].xz;
}
void fragment(){
	float cosine=clamp(dot(normalize(NORMAL),normalize(VIEW)),0.0,1.0);
	// A lossless air/glass interface with n≈1.50 reflects 4% on-axis.
	// Use a single shaded slab with Beer-Lambert absorption; suppress the
	// stylized horizontal bands that previously obscured the interior.
	float fresnel=.04+.96*pow(1.-cosine,5.);
	float damp=wetness<0.?float(abs(weather-1.)<.5):clamp(wetness,0.,1.);
	float optical_depth=mix(.090,.116,damp); // dimensionless attenuation of the whole slab
	float transmission=(1.-fresnel)*exp(-optical_depth/max(.12,cosine));
	float rain_detail=0.;
	if(damp>.001 && detail>.4){
		vec2 uv=pane_m*vec2(34.,3.7);
		vec2 cell=floor(uv);
		vec2 f=fract(uv);
		float column=glass_hash(cell+pane_origin*.173);
		float yshift=.42+.16*glass_hash(cell+pane_origin*.21+vec2(17.,8.));
		float distance_x=abs(f.x-(.18+.64*column));
		float width=.030+.040*column;
		float aa=max(fwidth(uv.x),.006);
		float stripe=1.-smoothstep(max(0.,width-aa),width+aa,distance_x);
		float taper=1.-smoothstep(.16+.12*column,.27+.14*column,abs(f.y-yshift));
		float resolve=(1.-smoothstep(.08,.30,aa))*detail;
		rain_detail=stripe*taper*resolve*damp*smoothstep(.22,.80,glass_hash(cell+vec2(42.,7.)));
	}
	ALBEDO=mix(vec3(.50,.68,.71),vec3(.76,.84,.88),fresnel*.74);
	METALLIC=0.;
	SPECULAR=.50;
	ROUGHNESS=mix(mix(.135,.095,damp),.065,rain_detail);
	ALPHA=clamp(1.-transmission+.042*rain_detail+.008*night,0.,1.);
}
