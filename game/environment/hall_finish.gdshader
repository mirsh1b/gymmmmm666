shader_type spatial;
render_mode diffuse_burley,specular_schlick_ggx;
uniform sampler2D pigment:source_color,repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D surface_map:repeat_enable,filter_linear_mipmap_anisotropic;
uniform int surface_kind=0;
uniform vec4 finish_color:source_color=vec4(.13,.15,.15,1.);
varying vec3 world_p;
varying vec3 local_p;
void vertex(){world_p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;local_p=VERTEX;}
void fragment(){
	if(surface_kind==0){
		vec2 uv=UV*4.;vec3 n=texture(surface_map,uv).rgb;
		ALBEDO=texture(pigment,uv).rgb;ROUGHNESS=clamp(mix(.37,.63,n.b),.36,.66);
		NORMAL_MAP=vec3(n.rg,1.);NORMAL_MAP_DEPTH=.36;SPECULAR=.43;
	}else if(surface_kind==1){
		vec2 uv=vec2(world_p.x+world_p.z*.30,world_p.y)*vec2(.47,.67);
		vec3 n=texture(surface_map,uv).rgb;
		ALBEDO=texture(pigment,uv).rgb*vec3(.69,.61,.53);
		ROUGHNESS=mix(.42,.70,n.b);NORMAL_MAP=vec3(n.rg,1.);NORMAL_MAP_DEPTH=.34;SPECULAR=.39;
	}else{
		vec2 u=vec2(world_p.x+world_p.z,world_p.y);
		float grain=texture(surface_map,u*.55).b;
		ALBEDO=finish_color.rgb*(.85+.22*grain);ROUGHNESS=surface_kind==2?.59:.84;
		METALLIC=surface_kind==2?.36:0.;SPECULAR=surface_kind==2?.46:.25;
	}
}
