shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform vec3 tint_gain=vec3(1.);
varying vec3 scalp;
void vertex(){scalp=VERTEX-vec3(0.,1.694,-.048);}
void fragment(){
	// Continuous comb direction follows the crown. Rest-space strands are
	// filtered to their mean at game distance, not shimmering screen noise.
	float u=scalp.x+.30*scalp.z+.011*sin(scalp.y*47.+scalp.z*21.)+.0038*sin(scalp.z*66.-scalp.x*12.);
	float flow=u*1790.+1.1*sin(scalp.y*78.+scalp.z*48.);
	float line=mix(.5,.5+.5*sin(flow),1.-smoothstep(.75,3.8,fwidth(flow)));
	float fine=mix(.5,.5+.5*sin(flow*2.83+1.7*sin(u*180.)),1.-smoothstep(.62,2.7,fwidth(flow*2.83)));
	float clump=.5+.5*sin(u*246.+.63*sin(scalp.y*41.));
	vec3 baked=pow(max(COLOR.rgb,vec3(.001)),vec3(2.2));
	vec3 pigment=baked*tint_gain;
	ALBEDO=pigment*(.64+.47*line+.20*fine+.30*clump)+vec3(.003,.0022,.0014)*line;
	ROUGHNESS=.63+.15*(1.-line);SPECULAR=.22;
}
