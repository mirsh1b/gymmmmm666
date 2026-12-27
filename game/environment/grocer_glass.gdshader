shader_type spatial;
render_mode diffuse_burley,specular_schlick_ggx;
uniform float detail=1.0;uniform float weather=0.;uniform float wetness=0.;uniform float night=0.;
void fragment(){
	float edge=pow(1.-clamp(abs(dot(normalize(NORMAL),normalize(VIEW))),0.,1.),3.);
	ALBEDO=vec3(.62,.75,.73);ALPHA=.095+.27*edge;SPECULAR=.43;ROUGHNESS=.17;
}
