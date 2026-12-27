shader_type spatial;
render_mode diffuse_burley,specular_schlick_ggx;
uniform sampler2D finish:source_color,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D slope_roughness:filter_linear_mipmap_anisotropic,repeat_enable;
uniform float detail=1.;uniform float wetness=-1.;uniform float weather=0.;uniform float night=0.;uniform int kind=17;
varying vec3 wp;
varying vec3 nw;
varying vec3 paint;
float h(vec2 p){return fract(sin(dot(p,vec2(119.4,203.7)))*43758.545);}
vec3 srgb_to_lin(vec3 c){return mix(c/12.92,pow((c+.055)/1.055,vec3(2.4)),step(vec3(.04045),c));}
void vertex(){
	wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;nw=normalize(MODEL_NORMAL_MATRIX*NORMAL);
	paint=OUTPUT_IS_SRGB?COLOR.rgb:srgb_to_lin(COLOR.rgb);
}
void fragment(){
	vec3 n=normalize(nw);bool zface=abs(n.z)>abs(n.x);bool top=abs(n.y)>.80;
	vec2 metres=top?wp.xz:vec2(zface?wp.x:wp.z,-wp.y);
	vec3 primary=texture(finish,metres*.5).rgb;vec3 data=texture(slope_roughness,metres*.5).rgb;
	vec3 tint=clamp(sqrt((paint+vec3(.035))/vec3(.41,.39,.35)),vec3(.74),vec3(1.05));
	vec3 base=primary*tint*.85;
	// Panel operations are in metres, not stretched with each slab/strip. At
	// far distance the grout is filtered with screen derivatives to avoid moire.
	float span=3.12;vec2 coord=vec2(metres.x,-metres.y);vec2 cell=floor((coord+vec2(.17,0.))/vec2(span,2.65));vec2 fractp=fract((coord+vec2(.17,0.))/vec2(span,2.65));
	vec2 edge=min(fractp,1.-fractp)*vec2(span,2.65);vec2 fw=max(fwidth(coord),vec2(.002));
	float joint=top?0.:max(1.-smoothstep(.006,.011+fw.x,edge.x),1.-smoothstep(.007,.013+fw.y,edge.y))*clamp(.042/max(fw.x,fw.y),.16,1.);
	float panel=top?1.:mix(.965,1.035,h(cell));
	float damp=top?0.:(1.-smoothstep(.08,.57,wp.y))*(.36+.19*sin(metres.x*1.41));
	float wet=wetness<0.?float(abs(weather-1.)<.5):clamp(wetness,0.,1.);
	float rain=wet*(top?1.:.23+.40*damp);
	ALBEDO=base*panel*(1.-joint*.35)*(1.-damp*.29)*(1.-rain*.18);
	ROUGHNESS=mix(data.b,.68,rain);METALLIC=0.;SPECULAR=.26;
	if(detail>.50){
		vec3 tu=top?vec3(1.,0.,0.):(zface?vec3(1.,0.,0.):vec3(0.,0.,1.));vec3 tv=top?vec3(0.,0.,1.):vec3(0.,-1.,0.);
		vec2 measured=(data.rg*2.-1.)*.87;vec3 tilted=normalize(n+tu*measured.x+tv*measured.y);
		NORMAL=normalize((VIEW_MATRIX*vec4(tilted,0.)).xyz);
	}
}
