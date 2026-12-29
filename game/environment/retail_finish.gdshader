shader_type spatial;
render_mode diffuse_burley,specular_schlick_ggx;
uniform sampler2D print_map:source_color,filter_linear_mipmap_anisotropic,repeat_disable;
uniform sampler2D oak_grain:source_color,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D oak_surface:filter_linear_mipmap_anisotropic,repeat_enable;
uniform int kind=13;uniform float detail=1.;uniform float weather=0.;uniform float wetness=0.;uniform float night=0.;
varying vec3 metres;
varying float oak_end;
varying vec3 oak_u_view;
varying vec3 oak_v_view;
void vertex(){
	metres=VERTEX*vec3(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[1].xyz),length(MODEL_MATRIX[2].xyz));
	oak_end=kind==15?abs(NORMAL.z):0.;
	// The seven existing oak boxes use local metres. End-face UVs need
	// physical +X and -Y GL normal directions, not the BoxMesh atlas axes.
	oak_u_view=vec3(0.);oak_v_view=vec3(0.);
	if(oak_end>.5){
		oak_u_view=normalize((VIEW_MATRIX*vec4(MODEL_MATRIX[0].xyz,0.)).xyz);
		oak_v_view=-normalize((VIEW_MATRIX*vec4(MODEL_MATRIX[1].xyz,0.)).xyz);
	}
}
void fragment(){
	if(kind==15){
		// On both Z faces the old second coordinate was constant (the entire
		// end sampled a single texture row). Keep the four other faces exact.
		vec2 chart=oak_end>.5?metres.xy:vec2(metres.x+metres.y,metres.z);
		vec2 uv=chart*vec2(.90,.73);
		vec3 sample_col=texture(oak_grain,uv).rgb;vec3 pack=texture(oak_surface,uv).rgb;
		ALBEDO=sample_col;ROUGHNESS=clamp(pack.b,.40,.73);
		vec2 normal_xy=pack.rg;
		if(oak_end>.5){
			// Project the photographed GL tangent normal into the actual
			// mesh tangent frame. The handedness of the opposite face is
			// handled by BINORMAL, while the chart spans the same metres.
			vec2 slope=pack.rg*2.-1.;
			vec3 in_view=normalize(oak_u_view)*slope.x+normalize(oak_v_view)*slope.y;
			normal_xy=vec2(dot(in_view,normalize(TANGENT)),dot(in_view,normalize(BINORMAL)))*.5+.5;
		}
		NORMAL_MAP=vec3(normal_xy,1.);NORMAL_MAP_DEPTH=.34;METALLIC=0.;SPECULAR=.42;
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
