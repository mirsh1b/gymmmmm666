shader_type spatial;
render_mode cull_disabled;
uniform vec4 fabric_color : source_color = vec4(0.1,0.14,0.18,1.0);
uniform bool footwear = false;
uniform bool accent = false;
uniform int pattern = 0;
varying vec3 rest_point;
void vertex() { rest_point = vec3(UV.x,UV.y,UV2.x); }
#include "res://assets/body/ankle_knit.gdshaderinc"

// The shared last uses millimetres. Trim and panel boundaries therefore
// do not swim across a moving shoe, regardless of skeleton pose or height.
float band(float distance_to_line, float radius, float aa) {
	return 1.0-smoothstep(radius-aa,radius+aa,abs(distance_to_line));
}
vec3 trainer(vec3 p, float elevation) {
	float x=abs(p.x), y=p.y, z=p.z;
	float aa=clamp(0.5*max(fwidth(z),fwidth(y)),0.3,2.4);
	vec3 upper=fabric_color.rgb;
	vec3 foam=pattern==4 ? vec3(0.15,0.17,0.13) : vec3(0.70,0.72,0.72);
	vec3 trim=pattern==5 ? vec3(0.85,0.54,0.15) : (accent ? vec3(0.76,0.77,0.74) : mix(upper,foam,0.22));
	vec3 rubber=mix(upper*0.13,vec3(0.013,0.017,0.022),0.72);
	float side=smoothstep(20.0,33.0,x);
	float toe=1.0-smoothstep(-173.0,-168.0,z-0.46*x);
	float counter=smoothstep(-1.0,2.0,z-0.42*(y-62.0));
	float tongue=band(x,21.0,aa)*smoothstep(-143.0,-133.0,z)*(1.0-smoothstep(-52.0,-46.0,z));
	vec3 knit=upper*(1.0-0.25*tongue);
	float textile=(1.0-smoothstep(0.4,1.0,aa))*sin(x*2.7+z*1.1)*sin(z*2.5-y*0.8);
	knit*=1.0+0.09*textile;
	vec3 c=mix(knit,upper*0.63,max(toe,counter));
	float quarter=side*band(z+94.0-0.8*y,15.0,aa)*(1.0-smoothstep(60.0,76.0,y));
	float accent_panel=side*band(z+96.0-0.8*y,6.0,aa)*(1.0-smoothstep(56.0,66.0,y));
	c=mix(c,upper*0.56,quarter);
	c=mix(c,trim,accent_panel*(pattern==3 ? 0.4 : 0.85));
	if (pattern==2) c=mix(c,trim,0.90*max(toe,counter));
	if (pattern==3) c=mix(c,upper*0.36,counter);
	float heel_tab=band(x,8.0,aa)*smoothstep(46.0,54.0,z)*smoothstep(65.0,70.0,y);
	c=mix(c,trim,heel_tab);
	c*=1.0-0.22*band(y-72.0,1.3,aa)*heel_tab;
	float opening=length(vec2(x/35.0,(z-4.0)/49.0));
	float collar=(1.0-smoothstep(0.99,1.08,opening))*smoothstep(49.0,58.0,elevation);
	c=mix(c,vec3(0.022,0.027,0.035),collar);
	c*=1.0-0.16*band(opening-1.11,0.026,0.03)*smoothstep(51.0,66.0,y);
	// A contrasting throat, five crossed lace pairs and eyelets.
	float throat=band(x-22.0,5.6,aa)*smoothstep(-142.0,-133.0,z)*(1.0-smoothstep(-57.0,-48.0,z));
	c=mix(c,upper*0.52,throat);
	float lace_region=smoothstep(-140.0,-134.0,z)*(1.0-smoothstep(-58.0,-51.0,z));
	float hole=length(vec2(x-21.0,mod(z+135.0,15.0)-7.5));
	c=mix(c,rubber,band(hole,2.9,aa)*lace_region*0.9);
	float cross_a=mod(z+135.0+p.x*0.34,15.0)-7.5;
	float cross_b=mod(z+135.0-p.x*0.34,15.0)-7.5;
	float lace=band(min(abs(cross_a),abs(cross_b)),1.65,aa)*band(x,21.5,aa)*lace_region;
	c=mix(c,mix(upper,foam,0.58),lace);
	float outsole=1.0-smoothstep(5.5-aa,5.5+aa,elevation);
	float grooves=band(mod(z+x*0.25,12.0)-6.0,1.4,aa);
	vec3 midsole=foam*(1.0-0.32*band(elevation-16.0,0.7,aa));
	midsole=mix(midsole,rubber*(1.0-0.46*grooves),outsole);
	return mix(midsole,c,smoothstep(20.0-aa,20.0+aa,elevation));
}
void fragment() {
	vec3 p = rest_point;
	vec3 c = fabric_color.rgb;
	if (footwear) {
		if (UV2.y<0.0) {
			c=trainer(p,-1.0-UV2.y);
		} else {
			// The original mesh contains a bare foot with separate toes.
			// Keep the skinned ankle, not the toes, under the closed shoe.
			if (p.y<0.062 || p.z < -0.084) discard;
			c=ankle_knit(p);
		}
	} else {
		float seam = 1.0-smoothstep(0.003,0.008,abs(abs(p.x)-0.115));
		c = mix(c,c*0.68,seam*0.35);
		float side = 1.0-smoothstep(0.010,0.016,abs(abs(p.x)-0.20));
		float hem = 1.0-smoothstep(0.008,0.018,abs(p.y-0.79));
		if (pattern==1) c = mix(c,vec3(0.76),side*0.85);
		if (pattern==2) c *= 0.91+0.09*sin(p.x*95.0+p.y*80.0)*sin(p.z*92.0-p.y*47.0);
		if (pattern==3) c = mix(c,vec3(0.20),max(side,hem)*0.78);
		if (pattern==4) c *= 0.89+0.11*sin(p.y*76.0+p.x*42.0);
		if (pattern==5) c = mix(c,vec3(0.61,0.42,0.17),side*0.9);
	}
	ALBEDO = c;
	bool upper=footwear && UV2.y<0.0;
	ROUGHNESS = upper ? 0.82 : 0.94;
	SPECULAR = upper ? 0.30 : 0.12;
}
