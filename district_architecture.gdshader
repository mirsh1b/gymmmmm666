shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform int surface_kind=0;
uniform float wetness=0.0;
uniform float night=0.0;
varying vec3 world_pos;
varying vec3 world_normal;
varying vec3 center;
varying vec3 local_pos;
float hash2(vec2 p) {
	return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);
}
float noise2(vec2 p) {
	vec2 i=floor(p), f=fract(p);
	f=f*f*(3.0-2.0*f);
	return mix(mix(hash2(i),hash2(i+vec2(1,0)),f.x),mix(hash2(i+vec2(0,1)),hash2(i+vec2(1,1)),f.x),f.y);
}
void vertex() {
	local_pos=VERTEX;
	world_pos=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	world_normal=normalize(MODEL_NORMAL_MATRIX*NORMAL);
	center=(MODEL_MATRIX*vec4(0,0,0,1)).xyz;
}
void fragment() {
	vec3 base=COLOR.rgb;
	vec3 n=abs(normalize(world_normal));
	vec2 uv=n.y>0.6?world_pos.xz:vec2(n.x>n.z?world_pos.z:world_pos.x,world_pos.y);
	float footprint=max(length(dFdx(uv)),length(dFdy(uv)));
	float fine=1.0-smoothstep(0.012,0.07,footprint);
	float mottling=noise2(uv*2.7);
	float grain=mix(0.5,noise2(uv*62.0),fine);
	float rough=0.88;
	float relief=(grain-0.5)*0.0015;
	float metal=0.0;
	if(surface_kind==1) {
		// Staggered brick courses with separate mortar and individual fired colors.
		vec2 brick=uv/vec2(0.27,0.085);
		brick.x+=mod(floor(brick.y),2.0)*0.5;
		vec2 edge=min(fract(brick),1.0-fract(brick));
		float mortar=1.0-smoothstep(0.035,0.08+footprint*4.0,min(edge.x,edge.y));
		base*=0.81+0.29*hash2(floor(brick))+0.15*grain;
		base=mix(base,vec3(0.24,0.23,0.20),mortar);
		relief-=mortar*0.004;
	} else if(surface_kind==2) {
		// Painted metal, chipped edges and rust.
		float rust=smoothstep(0.62,0.84,noise2(uv*5.2)+0.13*grain);
		base=mix(base*(0.88+0.22*mottling),vec3(0.24,0.10,0.043),rust*0.65);
		metal=mix(0.62,0.06,rust);
		rough=mix(0.42,0.92,rust);
	} else if(surface_kind==3) {
		float lit=step(0.49,hash2(center.xz+center.y*vec2(11.9,6.1)));
		float curtain=smoothstep(0.15,0.8,abs(local_pos.x)*2.0);
		base=mix(base,base*0.48,curtain*0.55);
		rough=0.16;
		EMISSION=vec3(1.0,0.63,0.28)*night*lit*(0.45+curtain*0.2);
		relief=0.0;
	} else if(surface_kind==4) {
		rough=0.24;
		EMISSION=base*night*2.3;
		relief=0.0;
	} else if(surface_kind==6) {
		// Polished dark wall panels, reflected by the native environment.
		metal=0.76;
		rough=0.16;
		relief=0.0;
	} else if(surface_kind==5) {
		// Rubber upholstery and vinyl with small pebbled grain.
		base*=0.85+0.30*grain;
		rough=0.69;
	} else {
		base*=0.78+0.28*mottling+0.16*grain;
		float grime=smoothstep(0.58,0.83,noise2(uv*vec2(3.0,0.35)));
		base*=1.0-0.21*grime;
	}
	if(surface_kind!=3 && surface_kind!=4 && surface_kind!=5 && surface_kind!=6) {
		base*=mix(1.0,0.76,wetness*0.75);
		rough=mix(rough,0.46,wetness*0.6);
	}
	if(surface_kind!=3 && surface_kind!=4) {
		vec3 nn=normalize(NORMAL);
		vec3 r1=cross(dFdy(VERTEX),nn);
		vec3 r2=cross(nn,dFdx(VERTEX));
		float det=dot(dFdx(VERTEX),r1);
		vec3 grad=(r1*dFdx(relief)+r2*dFdy(relief))/((det<0.0?-1.0:1.0)*max(abs(det),0.00000001));
		NORMAL=normalize(nn-grad*min(1.0,0.26/max(length(grad),0.0001)));
	}
	ALBEDO=base;
	ROUGHNESS=rough;
	METALLIC=metal;
}
