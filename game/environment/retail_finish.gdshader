shader_type spatial;
render_mode diffuse_burley,specular_schlick_ggx;
uniform sampler2D print_map:source_color,filter_linear_mipmap_anisotropic,repeat_disable;
uniform sampler2D oak_grain:source_color,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D oak_surface:filter_linear_mipmap_anisotropic,repeat_enable;
uniform int kind=13;uniform float detail=1.;uniform float weather=0.;uniform float wetness=0.;uniform float night=0.;
varying vec3 metres;
void vertex(){metres=VERTEX*vec3(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[1].xyz),length(MODEL_MATRIX[2].xyz));}
void fragment(){
	if(kind==15){
		vec2 uv=vec2(metres.x+metres.y,metres.z)*vec2(.90,.73);
		vec3 sample_col=texture(oak_grain,uv).rgb;vec3 pack=texture(oak_surface,uv).rgb;
		ALBEDO=sample_col;ROUGHNESS=clamp(pack.b,.40,.73);NORMAL_MAP=vec3(pack.rg,1.);NORMAL_MAP_DEPTH=.34;METALLIC=0.;SPECULAR=.42;
	}else if(kind==16){
		vec2 g=metres.zy/.066;vec2 q=fract(g)-.5;
		float dist=length(q);float aa=clamp(max(fwidth(g.x),fwidth(g.y)),.01,.18);
		float holes=1.-smoothstep(.119-aa,.129+aa,dist);
		ALBEDO=mix(vec3(.047,.054,.051),vec3(.012,.016,.015),holes);
		ROUGHNESS=mix(.63,.86,holes);METALLIC=.19;SPECULAR=.38;
	}else{
		vec3 ink=texture(print_map,UV).rgb;
		ALBEDO=ink;METALLIC=0.;float lid=1.-smoothstep(.035,.11,UV.y);
		ROUGHNESS=kind==13?mix(.46,.61,lid):.82;SPECULAR=kind==13?.40:.23;
	}
}
