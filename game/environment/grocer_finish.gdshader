shader_type spatial;
render_mode diffuse_burley,specular_schlick_ggx;
uniform sampler2D printed:source_color,repeat_enable,filter_linear_mipmap_anisotropic;
uniform int item=0;
uniform float detail=1.0;uniform float weather=0.0;uniform float wetness=0.;uniform float night=0.;
void fragment(){
	// Round stock gets both sides of the wrap; box meshes expose one full face per side.
	vec3 ink=texture(printed,vec2(UV.x*(item>=2?.5:1.),UV.y)).rgb;
	if(item==0){
		float paper=smoothstep(.15,.16,UV.y)*(1.-smoothstep(.75,.76,UV.y));
		float cap=1.-smoothstep(.077,.081,UV.y);
		vec3 pet=mix(vec3(.12,.29,.31),vec3(.034,.12,.15),cap);
		ALBEDO=mix(pet,ink,paper);ROUGHNESS=mix(mix(.17,.55,cap),.59,paper);SPECULAR=.49;
	}else if(item==1){
		float rim=1.-smoothstep(.061,.070,min(UV.y,1.-UV.y));
		ALBEDO=mix(ink,vec3(.34,.36,.33),rim);METALLIC=rim*.88;ROUGHNESS=mix(.61,.30,rim);SPECULAR=.45;
	}else{
		ALBEDO=ink;ROUGHNESS=item==2?.59:.77;SPECULAR=item==2?.33:.24;
	}
}
