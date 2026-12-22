shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
varying vec3 eye_direction;
uniform vec4 iris_color : source_color=vec4(.34,.21,.11,1.);
uniform sampler2D eye_optics : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec4 eye_activity=vec4(0.); // binocular gaze XY; closure; strain/squint
uniform vec3 lid_skin=vec3(.44,.25,.18);
void vertex(){eye_direction=normalize(VERTEX);}
void fragment(){
	vec3 d=normalize(eye_direction);
	float facing=max(0.,-d.z);
	vec2 fixation=d.xy-eye_activity.xy*facing;
	float r=length(fixation);
	float front=smoothstep(.03,.42,facing);
	float iris=(1.-smoothstep(.404,.451,r))*front;
	float pupil=(1.-smoothstep(.119,.143,r))*front;
	// Source iris crypts, collarette, limbus and tiny scleral vessels all
	// rotate with fixation. Recolour the neutral iris without recolouring
	// sclera or synthesizing stamped radial spokes.
	vec2 optic_uv=.5+vec2(fixation.x,-fixation.y)*.5;
	vec3 optic=texture(eye_optics,optic_uv).rgb;
	float fibres=clamp(dot(optic,vec3(.2126,.7152,.0722))*4.3,.14,2.4);
	vec3 pigment=iris_color.rgb*fibres;
	pigment=mix(pigment,optic*.32,.10);
	float corner=smoothstep(.65,.97,abs(d.x));
	vec3 sclera=mix(optic*.98+vec3(.028,.026,.023),vec3(.41,.285,.255),corner*.48);
	float span=sqrt(max(0.,1.-d.x*d.x));
	float upper=(.57-eye_activity.w)*span+.04, lower=-.40*span+.018;
	float closed_line=lower+.20*span;
	upper=mix(upper,closed_line-.036,eye_activity.z);
	lower=mix(lower,closed_line+.026,eye_activity.z);
	float aperture=smoothstep(lower-.020,lower+.020,d.y)*(1.-smoothstep(upper-.020,upper+.020,d.y));
	float lash=1.-smoothstep(.010,.060,abs(d.y-upper));
	float crease=1.-smoothstep(.013,.060,abs(d.y-upper-.16));
	vec3 lid=lid_skin*vec3(.76,.67,.61)*(1.-.56*lash-.13*crease);
	float shadow=mix(.77,1.,smoothstep(.0,.24,upper-d.y));
	vec3 eye=mix(mix(sclera,pigment,iris),vec3(.006,.007,.008),pupil)*shadow;
	ALBEDO=mix(lid,eye,aperture);
	ROUGHNESS=mix(.73,.15+.105*(1.-iris),aperture);
	SPECULAR=mix(.19,.54,aperture);
	CLEARCOAT=.34*aperture;CLEARCOAT_ROUGHNESS=.14;
}
