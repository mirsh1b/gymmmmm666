shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
// Exact licensed D7 UV/PBR maps. Original rest-space vascular and tissue masks
// are derived from the same D7 mesh; they remain attached through skinning.
uniform sampler2D skin_albedo_map : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D skin_normal_map : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D skin_roughness_map : filter_linear_mipmap_anisotropic;
uniform sampler2D vein_mask : filter_linear_mipmap_anisotropic, repeat_disable;
// Licensed CC0 detail assets are packed as data: RG tangent XY, centered B
// microroughness and centered A luminance. They retain the D7 base atlas.
uniform sampler2D body_microdetail : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D face_microdetail : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D microdetail_regions : filter_linear_mipmap_anisotropic, repeat_disable;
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
// Reoriented normal mapping: preserve authored D7 silhouette normals and
// existing vascular gradients, superimpose only independent microfacets.
vec3 decode_tangent_normal(vec2 enc) {
    vec2 xy = enc*2.0-1.0;
    xy *= min(1.0, .999/max(length(xy),.0001));
    return vec3(xy,sqrt(max(1.0-dot(xy,xy),.0001)));
}
vec3 micro_reorient(vec3 base_normal,vec3 detail_normal) {
    vec3 t=base_normal+vec3(0.0,0.0,1.0);
    vec3 u=detail_normal*vec3(-1.0,-1.0,1.0);
    return normalize(t*dot(t,u)/max(t.z,.001)-u);
}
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
    float micro_weight=0.0;
    vec2 micro_normal=vec2(0.0);
    float skin_specular=.50;
    #if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
    // Actual D7 UV density: body median .50-.56 UV/m, head .83 UV/m.
    // The downloaded body source is a .12m tile (archive license), so a
    // body repeat of 15.5 and face repeat of 10 stay in a believable range.
    // No new skin tint, vein colour, texture sample on Low or covered fabric.
    float uncovered = 1.0-garment;
    if (detail_level >= 2 && uncovered > .001) {
        vec2 region=texture(microdetail_regions,UV).rg;
        float face=clamp(region.r,0.0,1.0);
        micro_weight=uncovered*region.g*(detail_level==2 ? .72 : 1.0);
        vec4 b=vec4(.5);
        vec4 f=vec4(.5);
        if (face<.999) b=texture(body_microdetail,UV*15.5);
        if (face>.001) f=texture(face_microdetail,UV*10.0);
        vec4 micro=mix(b,f,face);
        // TextureCan's source normal is stronger; calibrated independent
        // factors keep its microfacets comparable to the gentler body map.
        micro_normal=mix((b.rg*2.0-1.0)*2.1,(f.rg*2.0-1.0)*.62,face);
        float coarse_tone=0.0;
        if (detail_level>=3) {
            // A second physically larger pigment band, not enlarged pores.
            if (face<.999) coarse_tone+=(texture(body_microdetail,UV*4.7).a-.5)*(1.0-face);
            if (face>.001) coarse_tone+=(texture(face_microdetail,UV*3.1).a-.5)*face;
        }
        ALBEDO *= 1.0 + micro_weight*clamp((micro.a-.5)*.24+coarse_tone*.13,-.10,.10);
        // Both external material roughness maps average about .39. Their
        // absolute values would make D7 waxier; use centered variation only.
        // Dry roughness rises modestly while canonical moisture preserves
        // the prior wet response. Cloth and low quality remain exact.
        float dry_response=(1.0-moisture)*micro_weight;
        ROUGHNESS=clamp(ROUGHNESS+dry_response*(.067+(micro.b-.5)*.25),.18,1.0);
        skin_specular=.50-.10*dry_response;
    }
    #endif
    ROUGHNESS=mix(ROUGHNESS,pants_pattern==4?.64:.82,garment);
    METALLIC = 0.0;
    SPECULAR = skin_specular;
    if (detail_level > 0) {
        vec3 n = texture(skin_normal_map,UV).rgb;
        if (vein > 0.0) {
            vec2 texel=1.0/vec2(textureSize(vein_mask,0));
            vec2 gradient=vec2(texture(vein_mask,UV+vec2(texel.x,0.0)).r-texture(vein_mask,UV-vec2(texel.x,0.0)).r,
                texture(vein_mask,UV+vec2(0.0,texel.y)).r-texture(vein_mask,UV-vec2(0.0,texel.y)).r);
            n.xy = clamp(n.xy - gradient*conditioning*.13,vec2(0.0),vec2(1.0));
        }
        if (micro_weight>0.0) {
            vec3 authored=decode_tangent_normal(n.xy);
            vec3 detail=normalize(vec3(micro_normal*micro_weight,1.0));
            n=micro_reorient(authored,detail)*.5+.5;
        }
        NORMAL_MAP = n;
        NORMAL_MAP_DEPTH = normal_strength * (detail_level==1 ? .55 : 1.0)*(1.0-garment*.85);
    }
}
