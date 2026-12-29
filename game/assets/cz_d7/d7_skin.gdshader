shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
// Exact licensed D7 UV/PBR maps. Original rest-space vascular and tissue masks
// are derived from the same D7 mesh; they remain attached through skinning.
uniform sampler2D skin_albedo_map : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D skin_normal_map : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D skin_roughness_map : filter_linear_mipmap_anisotropic;
uniform sampler2D vein_mask : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D beard_mask : filter_linear_mipmap_anisotropic, repeat_disable;
uniform int beard_style : hint_range(0,4) = 0;
uniform vec3 skin_filter = vec3(1.0);
uniform int detail_level : hint_range(0,3) = 2;
uniform bool veins_enabled = true;
uniform float pump : hint_range(0.0,1.0) = 0.0;
uniform float sweat : hint_range(0.0,1.0) = 0.0;
uniform float body_fat = 14.0;
uniform float body_mass = 50.0;
uniform float roughness_factor = 1.0;
uniform int roughness_channel = 1;
uniform float normal_strength = 1.0;
uniform bool pants = false;
uniform vec4 pants_color : source_color = vec4(.14,.16,.18,1.0);
uniform int pants_pattern = 0;
void fragment() {
    vec3 base = texture(skin_albedo_map,UV).rgb * skin_filter;
    vec4 mask = texture(vein_mask,UV);
    float garment = pants ? mask.b : 0.0;
    float conditioning = smoothstep(80.0,110.0,body_mass) * (1.0-smoothstep(8.0,20.0,body_fat));
    // Not available below 80 kg; no new gameplay statistics or free growth.
    float vein = ((detail_level >= 2 && veins_enabled) ? conditioning : 0.0) * mask.r;
    float flow = clamp(pump,0.0,1.0) * mask.g;
    ALBEDO = base * mix(vec3(1.0),vec3(1.065,0.925,0.945),flow*.60);
    ALBEDO *= mix(vec3(1.0),vec3(.69,.87,.91),vein*.60);
    float weave = 1.0 + .02*sin(UV.x*3760.0)*sin(UV.y*3220.0);
    vec3 fabric=pants_color.rgb*weave;
    if(pants_pattern==1) fabric=mix(fabric,fabric*1.35+vec3(.035),mask.a);
    if(pants_pattern==5) fabric=mix(fabric,vec3(.44,.28,.08),mask.a*.80);
    ALBEDO=mix(ALBEDO,fabric,garment);
    vec4 rough = texture(skin_roughness_map,UV);
    float rough_data = roughness_channel==0 ? rough.r : (roughness_channel==1 ? rough.g : (roughness_channel==2 ? rough.b : (roughness_channel==3 ? rough.a : dot(rough.rgb,vec3(.333333)))));
    // Subsurface bloodflow changes complexion, not the dry surface film.
    // Only canonical perspiration may reduce the authored dielectric roughness.
    float moisture = clamp(sweat,0.0,1.0) * mask.g;
    ROUGHNESS = clamp(rough_data*roughness_factor - moisture*.09, .18, 1.0);
    ROUGHNESS=mix(ROUGHNESS,pants_pattern==4?.64:.82,garment);
    // Fitted derivative hair coverage; default does not sample the map.
    if (beard_style == 1 || beard_style == 3) {
        vec4 b = texture(beard_mask,UV);
        float coverage = beard_style==1 ? b.r*.40 : (beard_style==3 ? max(b.g*.84,b.b*.76) : 0.0);
        // Shaved shadow plus individual stochastic follicles, not a filled mask.
        float follicle = smoothstep(.44,.82,b.a);
        float hair = clamp(coverage*(.12+.54*follicle),0.0,.62);
        ALBEDO = mix(ALBEDO,vec3(.035,.027,.022),hair);
        ROUGHNESS = mix(ROUGHNESS,.82,hair);
    }
    METALLIC = 0.0;
    SPECULAR = .5;
    if (detail_level > 0) {
        vec3 n = texture(skin_normal_map,UV).rgb;
        if (vein > 0.0) {
            vec2 texel=1.0/vec2(textureSize(vein_mask,0));
            vec2 gradient=vec2(texture(vein_mask,UV+vec2(texel.x,0.0)).r-texture(vein_mask,UV-vec2(texel.x,0.0)).r,
                texture(vein_mask,UV+vec2(0.0,texel.y)).r-texture(vein_mask,UV-vec2(0.0,texel.y)).r);
            n.xy = clamp(n.xy - gradient*conditioning*.13,vec2(0.0),vec2(1.0));
        }
        NORMAL_MAP = n;
        NORMAL_MAP_DEPTH = normal_strength * (detail_level==1 ? .55 : 1.0)*(1.0-garment*.85);
    }
}
