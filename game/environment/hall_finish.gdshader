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
	}else if(surface_kind==4){
		// Timber slats use metre-continuous longitudinal U and section V.
		// This replaces the old underside's zero-height projection.
		vec2 uv=UV*vec2(.62,1.35);
		vec3 n=texture(surface_map,uv).rgb;
		ALBEDO=texture(pigment,uv).rgb*vec3(.80,.73,.65)*mix(vec3(1.),finish_color.rgb,.24);
		ROUGHNESS=clamp(mix(.43,.69,n.b),.42,.70);
		NORMAL_MAP=vec3(n.rg,1.);NORMAL_MAP_DEPTH=.30;SPECULAR=.39;
	}else if(surface_kind==3){
		// Exactly two existing impact liners along the solid side walls. Coordinates
		// are metres. Keep the opaque masonry, windows and station contacts intact.
		vec2 wall=vec2(world_p.z+19.84, world_p.y-.02);
		// Continuous explicit gradients keep sheet-local grain variations and
		// seams stable at a grazing angle or a low render resolution.
		vec2 board=vec2(1.22,.61);
		vec2 footprint=max(fwidth(wall),vec2(.0001));
		vec2 tile=floor(wall/board);
		float phase=fract(sin(dot(tile,vec2(12.9898,78.233)))*43758.5453);
		vec2 uv=wall*vec2(.52,.91)+vec2(phase*.37,phase*.24);
		vec2 dx=dFdx(wall)*vec2(.52,.91),dy=dFdy(wall)*vec2(.52,.91);
		vec3 oak=textureGrad(pigment,uv,dx,dy).rgb;
		vec3 packed=textureGrad(surface_map,uv,dx,dy).rgb;
		float grain_lum=dot(oak,vec3(.2126,.7152,.0722));
		vec3 smoked_oak=mix(vec3(grain_lum),oak,.78)*vec3(.79,.74,.66);
		vec2 edge=(.5-abs(fract(wall/board)-.5))*board;
		// 3.2 mm dark joints: integrate the line footprint instead of widening it
		// to one whole screen pixel at every viewing distance.
		vec2 coverage=clamp((vec2(.0016)+.5*footprint-edge)/footprint,0.,1.)
			-clamp((.5*footprint-vec2(.0016)-edge)/footprint,0.,1.);
		float seam=max(coverage.x,coverage.y);
		float aa=max(footprint.y*.5,.00025);
		float rail=1.-smoothstep(.059-aa,.063+aa,abs(wall.y-1.04));
		float shoe=1.-smoothstep(.305-aa,.315+aa,wall.y);
		float rubber=max(rail,shoe);
		float wear=packed.b*.10;
		ALBEDO=mix(smoked_oak*(1.-.53*seam),finish_color.rgb*(.54+wear),rubber);
		ROUGHNESS=mix(mix(.43,.64,packed.b),.84,rubber);
		NORMAL_MAP=vec3(packed.rg,1.);NORMAL_MAP_DEPTH=mix(.26,.06,rubber);
		METALLIC=0.;SPECULAR=mix(.38,.25,rubber);
	}else{
		vec2 u=vec2(world_p.x+world_p.z,world_p.y);
		float grain=texture(surface_map,u*.55).b;
		ALBEDO=finish_color.rgb*(.85+.22*grain);ROUGHNESS=surface_kind==2?.59:.84;
		METALLIC=surface_kind==2?.36:0.;SPECULAR=surface_kind==2?.46:.25;
	}
}
