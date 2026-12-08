shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform int kind = 0; // 0 generic, 1 foliage, 2 bark, 3 facade, 4 glass, 5 ground, 6 wood
uniform float detail = 1.0;
uniform float weather = 0.0;
varying vec3 world_pos;
varying vec3 local_pos;
float hash21(vec2 p) {
	vec3 q=fract(vec3(p.xyx)*0.1031);
	q+=dot(q,q.yzx+33.33);
	return fract((q.x+q.y)*q.z);
}
float noise2(vec2 p) {
	vec2 i=floor(p), f=fract(p);
	f=f*f*(3.0-2.0*f);
	return mix(mix(hash21(i),hash21(i+vec2(1.0,0.0)),f.x),mix(hash21(i+vec2(0.0,1.0)),hash21(i+vec2(1.0)),f.x),f.y);
}
void vertex() {
	local_pos=VERTEX;
	if (kind==1) {
		float v=sin(VERTEX.x*17.0+VERTEX.y*8.0)*sin(VERTEX.z*15.0-VERTEX.y*9.0);
		VERTEX*=1.0+v*0.095*detail;
	}
	world_pos=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
}
void fragment() {
	vec3 base=COLOR.rgb;
	float rough=0.87;
	float spec=0.25;
	vec2 p=world_pos.xz;
	float variation=0.5;
	if (detail>0.0) {
		variation=noise2(p*2.4+world_pos.y*vec2(0.7,1.1));
	}
	if (kind==1) {
		float crown=clamp(local_pos.y+0.50,0.0,1.0);
		float leaves=0.5;
		if (detail>0.0) {
			leaves=noise2(p*13.0+world_pos.y*vec2(8.7,3.8));
		}
		base*=0.72+0.30*crown+0.23*leaves;
		base=mix(base,base*vec3(1.12,1.06,0.78),crown*0.28);
		rough=0.92;
		if (weather>1.5) {
			base=mix(base,vec3(0.82,0.88,0.94),smoothstep(0.58,0.98,crown)*0.82);
		}
	} else if (kind==2) {
		float bark=0.5;
		if (detail>0.0) {
			bark=noise2(p*17.0+world_pos.y*vec2(0.34,0.55));
		}
		base*=0.77+0.36*bark;
	} else if (kind==3) {
		vec2 uv=vec2(world_pos.x+world_pos.z,world_pos.y);
		float panels=abs(fract(uv.y/2.65)-0.5);
		float joint=smoothstep(0.482,0.499,panels);
		base*=0.90+0.20*variation-joint*0.12;
		rough=0.83;
	} else if (kind==4) {
		float gradient=clamp(local_pos.y+0.5,0.0,1.0);
		base*=0.72+gradient*0.45;
		base=mix(base,vec3(0.48,0.62,0.72),gradient*0.22);
		rough=0.22;
		spec=0.60;
	} else if (kind==5) {
		base*=0.88+0.22*variation;
		rough=0.86;
		if (weather>0.5 && weather<1.5) {
			base*=0.69;
			rough=0.48;
			spec=0.45;
		} else if (weather>1.5) {
			base=mix(base,vec3(0.84,0.89,0.94),0.72);
		}
	} else if (kind==6) {
		float grain=0.5;
		if (detail>0.0) {
			grain=noise2(vec2(world_pos.x*0.9,world_pos.z*32.0+world_pos.y*29.0));
		}
		base*=0.82+0.33*grain;
		rough=0.75;
	} else {
		base*=0.94+0.12*variation;
	}
	ALBEDO=base;
	ROUGHNESS=rough;
	SPECULAR=spec;
}
