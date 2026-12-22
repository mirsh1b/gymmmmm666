// A small, filtered family of real-scale marks. Call only on near paved surfaces.
// Positions and orientation vary by world cell. No decals, transparent meshes or draw calls.
float wear_hash(vec2 x) {
	vec3 v=fract(vec3(x.xyx)*vec3(.1031,.1030,.0973));
	v+=dot(v,v.yzx+33.33);return fract((v.x+v.y)*v.z);
}
vec2 wear_rotate(vec2 v,float a){float c=cos(a),s=sin(a);return vec2(c*v.x+s*v.y,-s*v.x+c*v.y);}
float worn_sole(vec2 q,float aa) {
	// Two worn contact patches separated by the unloaded arch. Measurements are metres.
	float heel=length((q-vec2(0.,-.076))/vec2(.040,.049));
	float toe=length((q-vec2(.006,.060))/vec2(.051,.078));
	float body=1.-smoothstep(.76-aa,1.+aa,min(heel,toe));
	float tread=.6+.4*smoothstep(-.4,.6,sin(q.y*305.+abs(q.x)*125.));
	return body*tread;
}
void surface_traces(inout vec3 c,inout float rough,inout float height,vec2 p,float edge_m,float px,float detail_amount,bool rubber) {
	float fade=detail_amount*(1.-smoothstep(.009,.037,px));
	if(fade<=.001){return;}
	vec2 cell=floor(p/.95);
	float id=wear_hash(cell);
	// Exclude the perimeter of each cell; a print cannot be cut in half by its neighbour.
	vec2 center=(vec2(.22)+vec2(wear_hash(cell+5.1),wear_hash(cell+37.8))*.56);
	vec2 local=(fract(p/.95)-center)*.95;
	if(id>.78) {
		vec2 sole=wear_rotate(local,wear_hash(cell+19.5)*6.28318);
		float scuff=worn_sole(sole,min(.37,px*19.))*fade;
		c*=1.-scuff*(rubber?.27:.16);
		rough=mix(rough,rubber?.76:.84,scuff*.72);
		height-=.00025*scuff;
	}
	if(!rubber) {
		float rim=1.-smoothstep(.035,.31,edge_m);
		float dirt=rim*(.25+.75*wear_hash(cell+17.))*fade;
		c=mix(c,c*vec3(.76,.67,.55),dirt*.58);
		if(id<.32 && rim>.02) {
			vec2 leaf=wear_rotate(local,wear_hash(cell+7.)*6.28318);
			float len=.053+.034*id;
			float w=max(0.,1.-abs(leaf.y)/len)*(.017+.009*id);
			float leaf_coverage=(1.-smoothstep(-px,px,abs(leaf.x)-w))*step(abs(leaf.y),len)*rim*fade;
			vec3 leaf_tone=mix(vec3(.104,.064,.023),vec3(.19,.117,.045),id*2.9);
			c=mix(c,leaf_tone,leaf_coverage*.88);
			rough=mix(rough,.88,leaf_coverage);height+=.0012*leaf_coverage;
		}
	}
}
