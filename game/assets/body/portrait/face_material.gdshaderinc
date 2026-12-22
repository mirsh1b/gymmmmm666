// The body's UV channels store neutral metres. The portrait uses one frontal
// atlas anchored to precisely those metres (not the displaced world position).
// Relative pigment keeps all eight complexions; slope/roughness/AO are linear.
uniform sampler2D face_pigment_ao : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D face_slope_rough : filter_linear_mipmap_anisotropic, repeat_disable;
vec2 portrait_uv(vec3 p) { return vec2(0.5+p.x/0.184,(1.768-p.y)/0.23); }
float portrait_weight(vec3 p) {
	return smoothstep(1.544,1.569,p.y)*(1.0-smoothstep(1.744,1.765,p.y))*
		(1.0-smoothstep(0.073,0.091,abs(p.x)))*(1.0-smoothstep(-0.102,-0.063,p.z));
}
