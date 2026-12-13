// Match both sides of the authored ankle seam in rest space. A short
// rib-knit cuff hides the original irregular material boundary, not the leg.
vec3 ankle_knit(vec3 p) {
	float rib=sin((abs(p.x)+p.z*0.71)*1500.0);
	float aa=1.0-smoothstep(0.001,0.004,fwidth(p.y));
	float welt=smoothstep(0.132,0.134,p.y)*(1.0-smoothstep(0.138,0.139,p.y));
	return vec3(0.023,0.028,0.036)*(1.0+0.12*rib*aa+0.5*welt);
}
