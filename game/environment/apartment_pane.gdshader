shader_type spatial;
render_mode diffuse_burley,specular_schlick_ggx;
uniform float detail=1.;uniform float wetness=-1.;uniform float weather=0.;uniform float night=0.;uniform int kind=18;
varying vec2 pane;varying vec3 eye_in_wall;varying vec3 center;varying vec3 sizes;varying float flat_face;
float rnd(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.545);}
void vertex(){
	center=MODEL_MATRIX[3].xyz;vec3 world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	vec3 d=CAMERA_POSITION_WORLD-world;
	eye_in_wall=vec3(dot(d,normalize(MODEL_MATRIX[0].xyz)),dot(d,normalize(MODEL_MATRIX[1].xyz)),dot(d,normalize(MODEL_MATRIX[2].xyz)));
	pane=VERTEX.xy;sizes=vec3(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[1].xyz),length(MODEL_MATRIX[2].xyz));flat_face=abs(NORMAL.z);
}
void fragment(){
	float id=rnd(floor(center.xz*2.)+vec2(0.,floor(center.y/.85)));vec3 v=normalize(eye_in_wall);
	vec3 dir=vec3(-v.xy,-max(abs(v.z),.03));vec2 entry=pane*sizes.xy;
	float depth=1.70+.53*id;
	float tz=-depth/dir.z;vec2 edge=(vec2(sign(dir.x)*1.28,sign(dir.y)*1.35)-entry)/(dir.xy+vec2(.0001));float t=min(tz,min(edge.x,edge.y));vec3 hit=vec3(entry,0.)+dir*t;
	vec3 wall=mix(vec3(.082,.083,.073),vec3(.195,.146,.094),id);
	vec3 interior=wall;float shade=.63+.37*clamp((hit.y+1.35)/2.70,0.,1.);
	if(t<tz-.002){interior*=edge.y<edge.x?(dir.y>0.?1.13:.56):.76;}
	else{
		float door=(1.-smoothstep(.41,.46,abs(hit.x-(id-.5)*.8)))*(1.-smoothstep(.42,.48,hit.y));
		interior=mix(interior,vec3(.035,.037,.036),door*.72);
	}
	interior*=shade;
	// The curtain is 8 cm behind the visible glass. The real 42 cm exterior
	// masonry returns, mullions and sill are separate existing geometry.
	vec2 fabric=(entry+dir.xy*(-.08/dir.z))/sizes.xy+vec2(.5);
	float left=.055+.21*rnd(center.xz+floor(center.y));float right=.035+.17*id;
	float curtain=max(1.-smoothstep(left-.012,left+.012,fabric.x),smoothstep(1.-right-.012,1.-right+.012,fabric.x));
	if(id>.73){float drop=.16+id*.20;curtain=max(curtain,smoothstep(1.-drop-.009,1.-drop+.009,fabric.y));}
	float fold=.78+.15*cos(fabric.x*104.+id*13.)+.07*cos(fabric.x*47.);
	vec3 linen=mix(vec3(.27,.29,.26),vec3(.43,.39,.30),id)*fold;
	interior=mix(interior,linen,curtain*.87);
	float fres=pow(1.-abs(v.z),4.);vec3 glass=mix(interior,vec3(.21,.30,.34),.22+.56*fres);
	if(flat_face<.7)glass=vec3(.085,.105,.108);
	float wet=wetness<0.?float(abs(weather-1.)<.5):clamp(wetness,0.,1.);
	ALBEDO=glass;METALLIC=.20;ROUGHNESS=mix(.22+.055*id,.16,wet);SPECULAR=.56;
	float lit=step(.51,id)*smoothstep(.25,.91,night);EMISSION=vec3(.72,.39,.16)*lit*(.20+.50*curtain);
}
