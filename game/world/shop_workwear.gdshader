shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
uniform vec4 cotton : source_color;
uniform vec4 trim : source_color;
uniform bool apron=false;
varying vec3 rest_p;
void vertex(){
	// All anatomical mesh levels carry bind-space metres in their UV channels.
	// Keep seams attached to the rig; no rigid mannequin shells on animated people.
	rest_p=vec3(UV.x,UV.y,UV2.x);
	VERTEX+=NORMAL*.011;
}
void fragment(){
	vec3 p=rest_p;
	float x=abs(p.x);
	float front=1.-smoothstep(-.05,.015,p.z);
	float sleeve=smoothstep(.18,.25,x);
	float lower=mix(.955,1.24,sleeve);
	float neck=1.555-.090*(1.-smoothstep(.055,.122,x))*front;
	bool shirt=p.y>=lower && p.y<=neck && x<.37;
	float apron_width=mix(.118,.184,1.-smoothstep(1.02,1.32,p.y));
	bool bib=apron && p.y>.76 && p.y<1.38 && x<apron_width && front>.45;
	bool strap=apron && p.y>=1.36 && p.y<neck && abs(x-.100)<.012 && front>.45;
	if(!(shirt || bib || strap)){discard;}
	float weave=clamp(1.-max(fwidth(p.x),fwidth(p.y))*320.,0.,1.)*.023;
	vec3 dye=(bib || strap)?trim.rgb:cotton.rgb;
	float stitch=1.-smoothstep(.002,.006,abs(p.y-lower-.016));
	float collar=1.-smoothstep(.004,.016,abs(neck-p.y));
	float pocket=(1.-smoothstep(.001,.005,abs(p.y-1.11)))*(1.-smoothstep(.074,.080,x));
	ALBEDO=dye*(.95+weave*sin(p.y*780.)*sin(p.x*590.))+
		(apron?vec3(.016)*pocket:trim.rgb*.45*max(stitch,collar));
	ROUGHNESS=.88;
	SPECULAR=.15;
}
