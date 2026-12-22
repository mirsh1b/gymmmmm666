shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform vec4 brow_tint : source_color=vec4(0.24,0.17,0.12,1.);
void fragment(){
	vec2 q=UV;
	// Hairs emerge down near the brow head and sweep toward the tail.
	float s=q.x*51.-q.y*(1.9+3.1*q.x)+.31*sin(q.x*31.+q.y*.65);
	float filt=1.-smoothstep(.20,.90,fwidth(s));
	float shaft=mix(.53,.5+.5*cos(s*6.283),filt);
	float edge=smoothstep(.01,.19,q.y)*(1.-smoothstep(.75,1.,q.y));
	float ends=smoothstep(.01,.12,q.x)*(1.-smoothstep(.77,1.,q.x));
	float coverage=clamp(.17+.52*edge+.27*shaft,0.,1.)*(.44+.56*ends);
	ALBEDO=brow_tint.rgb*(.65+.65*shaft);
	ROUGHNESS=.88;SPECULAR=.13;
	ALPHA=coverage;
}
