extends SceneTree
# The new optical channel is sampled on the source's actual skin triangle UVs.
# No pixel claim is made by this headless witness; native A/B is separate.
const Athlete=preload("res://athlete.gd")
const D7=preload("res://tools/d7_render_contract.gd")
const P=preload("res://anatomical_physique.gd")
const Atlas=preload("res://assets/cz_d7/D7_dermal_thickness.png")
const SkinShader=preload("res://assets/cz_d7/d7_skin.gdshader")
const Cosmetics=preload("res://cosmetic_catalog.gd")
var checks:=0
var failures:=0
func _initialize()->void:call_deferred("go")
func ck(ok:bool,reason:String)->void:
 checks+=1
 if not ok:
  failures+=1
  if failures<12:push_error(reason)
func at_uv(im:Image,uv:Vector2)->float:
 return im.get_pixel(clampi(int(uv.x*im.get_width()),0,im.get_width()-1),clampi(int(uv.y*im.get_height()),0,im.get_height()-1)).r
func go()->void:
 var a:=Athlete.new();root.add_child(a)
 var other:=Athlete.new();root.add_child(other)
 a.set_height_cm(190);var g:=P.zero6();g.fill(1.6);var m=a.anatomical_model;var profile:=P.clean({"fat":9.,"tone":2},g);m.set_physique(profile,g);a.walk(0.,0.,g);m.finish_pose_frame()
 var skin:MeshInstance3D=D7.skin(m);var mat:ShaderMaterial=skin.get_active_material(0);var peer:ShaderMaterial=D7.skin(other.anatomical_model).get_active_material(0)
 ck(m.d7_ready() and m.rig.get_bone_count()==44 and m.cz_d7_visual.render_rig.get_bone_count()==39 and skin.mesh.get_blend_shape_count()==71 and m.body.mesh==null,"Original production geometry contract")
 ck(mat.shader==SkinShader and mat!=peer and mat.get_shader_parameter("dermal_thickness_map")==Atlas and peer.get_shader_parameter("dermal_thickness_map")==Atlas,"Shared immutable map, private shader state")
 var before:=D7.vertices(m,true);var source:=skin.mesh
 var before_skin:=skin.skin;var packet:Array=m.physique_packet().duplicate(true)
 var image:=Atlas.get_image();if image.is_compressed():image.decompress()
 ck(image.get_size()==Vector2i(1024,1024),"Original 1K optical hint")
 var arrays:Array=source.surface_get_arrays(0);var uv:PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV]
 var ownership:=D7.owners(m);var finger_sum:=0.;var torso_sum:=0.;var finger_count:=0;var torso_count:=0;var calf_sum:=0.;var calf_count:=0;var max_value:=0.
 for i in uv.size():
  var sample:=at_uv(image,uv[i]);max_value=maxf(max_value,sample)
  var owner:=ownership[i]
  if owner.begins_with("Thumb_") or owner.begins_with("Index_") or owner.begins_with("Middle_") or owner.begins_with("Ring_") or owner.begins_with("Little_"):
   finger_sum+=sample;finger_count+=1
  elif owner in ["Chest","Spine","Pelvis"]:
   torso_sum+=sample;torso_count+=1
  elif owner.begins_with("Shin"):
   calf_sum+=sample;calf_count+=1
 var finger_mean:=finger_sum/maxi(1,finger_count);var torso_mean:=torso_sum/maxi(1,torso_count);var calf_mean:=calf_sum/maxi(1,calf_count)
 ck(finger_count>1000 and torso_count>1000 and calf_count>500 and finger_mean>.70 and torso_mean<.28 and calf_mean>torso_mean and calf_mean<.4 and max_value>.85,"Thin fingers distinguish from the thick torso; calf transmittance remains bounded")
 for quality in [0,1,2,3]:
  m.apply_skin_quality(quality,true)
  ck(int(mat.get_shader_parameter("detail_level"))==quality,"Quality toggle remains canonical")
  for item in Cosmetics.LONG_BOTTOMS:
   m.set_outfit([item,0,0,0])
   ck(bool(mat.get_shader_parameter("pants")),"Real long-bottom mask is bound")
 m.set_outfit([0,0,0,0]);m.apply_skin_quality(3,true)
 ck(not bool(mat.get_shader_parameter("pants")),"Bare skin recovered")
 ck(SkinShader.code.contains("#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS") and SkinShader.code.contains("float skin_only = (1.0-garment) * (detail_level >= 2 ? 1.0 : 0.0)") and SkinShader.code.contains("SSS_TRANSMITTANCE_COLOR") and SkinShader.code.contains("SSS_STRENGTH"),"Desktop-only scattering and no scattering on covered fabric")
 ck(SkinShader.code.contains("smoothstep(80.0,110.0,body_mass)") and SkinShader.code.contains("smoothstep(9.0,14.0,body_fat)") and SkinShader.code.contains("*definition") and SkinShader.code.contains("smoothstep(92.0,125.0,body_mass)*(1.0-garment)") and SkinShader.code.contains("skin_only > 0.0 ? texture(dermal_thickness_map,UV).r : 0.0"),"Vascular enhancement only on conditioned uncovered skin; skip dermal sampling on low quality/covered fabric")
 ck(before==D7.vertices(m,true) and skin.skin==before_skin and skin.mesh==source and m.physique_packet()==packet,"Optical edit is exact invariant for actual posed vertices, skeleton, morphology/packet")
 ck(SkinShader.code.contains("float dry_specular = mix(.34,.50,clamp(moisture,0.0,1.0))") and SkinShader.code.contains("detail_level >= 2 ? mix(dry_specular,.50,garment) : .50"),"Dry highlight uses canonical perspiration only; cloth and Low retain original specular")
 print("D7_DERMAL checks=",checks," errors=",failures," finger/torso/calf=",Vector3(finger_mean,torso_mean,calf_mean)," maximum=",max_value," exact_vertices=",before.size())
 a.queue_free();other.queue_free();await process_frame;quit(1 if failures else 0)
