shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
// Public storefront/hall facades and the six rear clerestories use transparency.
// Distant residential windows keep the cheaper opaque district material.
uniform float detail = 1.0;
uniform float weather = 0.0;
uniform float wetness : hint_range(-1.,1.) = -1.;
uniform float night = 0.0;
varying vec3 world_pos;
void vertex(){world_pos=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
void fragment(){
	float grazing=pow(1.-clamp(abs(dot(normalize(NORMAL),normalize(VIEW))),0.,1.),2.);
	float band=smoothstep(.72,.93,sin(world_pos.y*1.1+(world_pos.x+world_pos.z)*.26)*.5+.5);
	float streak=0.;
	float damp=wetness<0.?float(abs(weather-1.)<.5):wetness;
	if(damp>0. && detail>.4){
		streak=.045*damp*smoothstep(.94,1.,sin((world_pos.x+world_pos.z)*29.+sin(world_pos.y*1.6)));
	}
	ALBEDO=mix(vec3(.24,.43,.45),vec3(.69,.78,.72),band*.27+grazing*.42);
	ROUGHNESS=mix(.21,.14,damp);SPECULAR=.38;
	ALPHA=clamp(.15+.40*grazing+.045*band+streak+night*.035,.12,.65);
}
