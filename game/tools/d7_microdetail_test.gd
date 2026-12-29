extends SceneTree
# Original source rig, physiology and geometry must be unchanged. Actual
# imported channels, UV-weighted region selectors and optical math are
# tested independently; pixel authenticity is a separate native A/B.
const A=preload("res://athlete.gd")
const D=preload("res://tools/d7_render_contract.gd")
const P=preload("res://anatomical_physique.gd")
const SkinShader=preload("res://assets/cz_d7/d7_skin.gdshader")
const BodyMap=preload("res://assets/cz_d7/D7_body_microdetail.webp")
const FaceMap=preload("res://assets/cz_d7/D7_face_microdetail.webp")
const Regions=preload("res://assets/cz_d7/D7_microdetail_regions.png")
const Cosmetics=preload("res://cosmetic_catalog.gd")
var checks:=0
var bad:=0
func _initialize()->void:call_deferred("go")
func ck(ok:bool,reason:String)->void:
 checks+=1
 if not ok:
  bad+=1
  if bad<16:push_error(reason)
func at_uv(im:Image,uv:Vector2)->Color:
 return im.get_pixel(clampi(int(uv.x*im.get_width()),0,im.get_width()-1),clampi(int(uv.y*im.get_height()),0,im.get_height()-1))
func map_stats(texture:Texture2D,source_name:String)->Vector4:
 var im:=texture.get_image()
 if im.is_compressed():im.decompress()
 ck(im.get_size()==Vector2i(512,512) and im.has_mipmaps(),source_name+" actual 512² mipmapped data texture")
 var sum:=Vector4.ZERO;var sq:=Vector4.ZERO;var count:=0
 for y in range(0,512,3):
  for x in range(0,512,3):
   var c:=im.get_pixel(x,y);var p:=Vector4(c.r,c.g,c.b,c.a);sum+=p;sq+=p*p;count+=1
 var mean:=sum/count;var variance:Vector4=(sq/count-mean*mean).max(Vector4.ZERO)
 var std:=Vector4(sqrt(variance.x),sqrt(variance.y),sqrt(variance.z),sqrt(variance.w))
 ck(absf(mean.x-.5)<.016 and absf(mean.y-.5)<.016 and absf(mean.z-.5)<.016 and absf(mean.w-.5)<.016,"Centred linear channels; no foreign pigment or absolute roughness copied")
 ck(std.x>.007 and std.y>.007 and std.z>.012 and std.w>.012,"Real independent normal, roughness and monochrome variation sampled")
 print("D7_MICRO_MAP ",source_name," mean=",mean," std=",std)
 return std
func decode(enc:Vector2)->Vector3:
 var xy:=enc*2.-Vector2.ONE;xy*=minf(1.,.999/maxf(xy.length(),.0001))
 return Vector3(xy.x,xy.y,sqrt(maxf(1.-xy.length_squared(),.0001)))
func orient(b:Vector3,d:Vector3)->Vector3:
 var t:=b+Vector3(0,0,1);var u:=d*Vector3(-1,-1,1)
 return (t*t.dot(u)/maxf(t.z,.001)-u).normalized()
func go()->void:
 var a:=A.new();var peer:=A.new();root.add_child(a);root.add_child(peer)
 a.set_height_cm(190);var g:=P.zero6();g.fill(1.6);var m=a.anatomical_model
 var groups:Array=[];groups.resize(16);groups.fill(1.6);m.set_physique({"fat":9.,"tone":2,"groups":groups},g);a.walk(0.,0.,g);m.finish_pose_frame();m.wait_tissue()
 var skin:MeshInstance3D=D.skin(m);var mat:ShaderMaterial=skin.get_active_material(0);var other:ShaderMaterial=D.skin(peer.anatomical_model).get_active_material(0)
 ck(m.d7_ready() and m.rig.get_bone_count()==44 and m.cz_d7_visual.render_rig.get_bone_count()==39 and skin.mesh.get_blend_shape_count()==71 and m.body.mesh==null,"Original production D7 geometry/rig channels unchanged")
 ck(mat.shader==SkinShader and mat!=other and mat.get_shader_parameter("body_microdetail")==BodyMap and mat.get_shader_parameter("face_microdetail")==FaceMap and mat.get_shader_parameter("microdetail_regions")==Regions,"Actual body/face/mask assets bound; separate per-actor shader state")
 ck(other.get_shader_parameter("body_microdetail")==BodyMap and other.get_shader_parameter("face_microdetail")==FaceMap,"Shared immutable detail maps for all actors")
 var body_std:=map_stats(BodyMap,"LivePBR body");var face_std:=map_stats(FaceMap,"TextureCan face")
 ck(face_std.x>body_std.x*3. and face_std.y>body_std.y*3.,"Source face detail needs a weaker amplitude than body")
 var reg:=Regions.get_image();if reg.is_compressed():reg.decompress()
 var uv:PackedVector2Array=skin.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
 var owners:=D.owners(m);var face_sum:=0.;var body_sum:=0.;var limb_sum:=0.;var digit_sum:=0.;var finger_count:=0;var face_count:=0;var body_count:=0;var limb_count:=0
 for i in uv.size():
  var c:=at_uv(reg,uv[i]);var owner:=owners[i]
  if owner=="Head":face_sum+=c.r;face_count+=1
  elif owner in ["Chest","Spine","Pelvis"]:body_sum+=c.r;body_count+=1
  elif owner.begins_with("Thigh") or owner.begins_with("Shin"):limb_sum+=c.g;limb_count+=1
  elif "_" in owner:digit_sum+=c.g;finger_count+=1
 var values:=Vector4(face_sum/maxi(1,face_count),body_sum/maxi(1,body_count),limb_sum/maxi(1,limb_count),digit_sum/maxi(1,finger_count))
 ck(values.x>.85 and values.y<.10 and values.z>.92 and values.w<.65,"Actual face selector and soft fingertip/leg protection measured on real source UVs")
 for uvn in [Vector2(.5,.5),Vector2(.72,.36),Vector2(.22,.62),Vector2(.6,.58)]:
  var n:=decode(uvn)
  ck(n.distance_to(orient(n,Vector3.BACK))<.00001,"Neutral detail reconstructs original authored normal")
  for d in [Vector2(.02,-.05),Vector2(-.12,.08),Vector2(.10,.10)]:
   var detailed:=orient(n,Vector3(d.x,d.y,1.).normalized())
   ck(absf(detailed.length()-1.)<.000001 and detailed.dot(n)>.96,"Bounded normalized reoriented detail")
 var packet:Array=m.physique_packet().duplicate(true);var before:=D.vertices(m,true);var orig_mesh:=skin.mesh;var orig_skin:=skin.skin
 for quality in [0,1,2,3]:
  m.apply_skin_quality(quality,true)
  ck(int(mat.get_shader_parameter("detail_level"))==quality,"Real canonical detail level")
  for item in Cosmetics.LONG_BOTTOMS:
   m.set_outfit([item,0,0,0]);ck(bool(mat.get_shader_parameter("pants")),"Real cloth UV mask remains available")
 m.set_outfit([0,0,0,0]);m.apply_skin_quality(3,true)
 ck(before==D.vertices(m,true) and skin.skin==orig_skin and skin.mesh==orig_mesh and m.physique_packet()==packet,"Optical edit is exact invariant for actual posed vertices, skeleton, morphology/packet")
 var code:=SkinShader.code
 ck(code.contains("#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS") and code.contains("if (detail_level >= 2 && uncovered > .001)") and code.contains("micro_weight=uncovered*region.g*"),"New data sampling/response only high desktop, bare-skin mask")
 ck(code.contains("float dry_response=(1.0-moisture)*micro_weight") and code.contains("rough_data*roughness_factor - moisture*.09") and code.contains("skin_specular=.50-.10*dry_response"),"Canonical wet response, modest dry microvariation and original Low/fabric response")
 ck(code.contains("micro_reorient(authored,detail)") and code.contains("gradient*conditioning*.13") and code.contains("skin_filter"),"Preserved authored normals, vein source and complexion")
 print("D7_MICRO checks=",checks," errors=",bad," face/head body/leg/digits selector=",values," exact_vertices=",before.size())
 a.queue_free();peer.queue_free();await process_frame;quit(1 if bad else 0)
