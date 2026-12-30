extends SceneTree
const Athlete=preload("res://athlete.gd")
const D7=preload("res://tools/d7_render_contract.gd")
const Cat=preload("res://appearance_catalog.gd")
const Faces=preload("res://athlete_modules/d7_face_variants.gd")
var failures:=0
var checks:=0
func _initialize()->void:call_deferred("go")
func ck(ok:bool,reason:String)->void:
 checks+=1
 if not ok:failures+=1;push_error(reason)
func go()->void:
 var a:=Athlete.new();root.add_child(a)
 var b=a.anatomical_model;var g:Array=[1.6,1.6,1.6,1.6,1.6,1.6]
 a.set_height_cm(190);b.set_physique({"fat":9.,"tone":2},g);a.walk(0.,0.,g);b.finish_pose_frame();b.wait_tissue()
 var skin:MeshInstance3D=D7.skin(b);var source:ArrayMesh=skin.mesh;var neutral:=D7.vertices(b)
 var posed:=D7.vertices(b,true);var orig_arrays:Array=source.surface_get_arrays(0);var orig_shapes:Array=source.surface_get_blend_shape_arrays(0)
 print("LOOKS_SOURCE mode=",source.get_blend_shape_mode()," count=",source.get_blend_shape_count()," n=",neutral.size())
 ck(source.get_blend_shape_count()==71 and b.rig.get_bone_count()==44,"Original source and driver")
 var seen:Dictionary={}
 for style in range(1,Cat.FACE_NAMES.size()):
  b.set_player_look(style,mini(style,Cat.BEARD_NAMES.size()-1))
  ck(skin.mesh.get_blend_shape_count()==(74 if style<4 else 79) and skin.mesh!=source,"Actual optional face mesh")
  ck(b.cz_d7_visual.skin_material.get_shader_parameter("beard_style")==mini(style,Cat.BEARD_NAMES.size()-1),"Actual facial hair material")
  if skin.mesh==source:continue
  var arr:Array=skin.mesh.surface_get_arrays(0)
  for id in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_INDEX,Mesh.ARRAY_TEX_UV,Mesh.ARRAY_BONES,Mesh.ARRAY_WEIGHTS]:ck(arr[id]==orig_arrays[id],"Neutral base exact "+str(id))
  var shapes:Array=skin.mesh.surface_get_blend_shape_arrays(0)
  for i in 71:
   ck(shapes[i][Mesh.ARRAY_VERTEX]==orig_shapes[i][Mesh.ARRAY_VERTEX],"Original morph vertices exact "+str(i))
  var current:=D7.vertices(b);var pose:=D7.vertices(b,true);var count:=0;var max_delta:=0.;var body_ok:=true
  for i in neutral.size():
   var dx:=neutral[i].distance_to(current[i]);max_delta=maxf(max_delta,dx)
   if dx>1e-6:count+=1
   if orig_arrays[Mesh.ARRAY_VERTEX][i].y<1.549 or orig_arrays[Mesh.ARRAY_VERTEX][i].y>1.647:body_ok=body_ok and dx==0. and posed[i]==pose[i]
  seen[hash(current)]=true
  ck(body_ok and count>20 and max_delta>.002 and max_delta<.016,"Actual isolated lower face displacement")
  print("LOOKS_FACE style=",style," affected=",count," max_mm=",max_delta*1000.," unchanged_body=",body_ok)
  ck(skin.skin!=null and b.rig.get_bone_count()==44 and b.cz_d7_visual.render_rig.get_bone_count()==39,"Rig unchanged")
 ck(seen.size()==Cat.FACE_NAMES.size()-1,"Seven unique geometric identities")
 for beard in range(Cat.BEARD_NAMES.size()):
  b.set_player_look(1,beard);ck(int(b.cz_d7_visual.skin_material.get_shader_parameter("beard_style"))==beard,"All real beard surface selectors")
  var m=b.cz_d7_visual
  ck((is_instance_valid(m.addon_moustache) and m.addon_moustache.visible)==(beard in [2,4]),"Actual 3D moustache iff chosen")
  ck((is_instance_valid(m.addon_beard) and m.addon_beard.visible)==(beard==4),"Actual 3D beard iff chosen")
 b.set_player_look(0,0)
 ck(skin.mesh==source and D7.vertices(b)==neutral and D7.vertices(b,true)==posed,"Default restores exact source and pose")
 for style in range(Cat.STYLE_NAMES.size()):
  b.set_hairstyle(style)
  ck(b.hairstyle==style,"Stable hairstyle ID")
  if style>=11:
   ck(is_instance_valid(b.cz_d7_visual.addon_hair) and b.cz_d7_visual.addon_hair.visible and not b.cz_d7_visual.hair_nodes[0].visible and not b.cz_d7_visual.hair_nodes[1].visible,"Actual distinct fitted CC0 groom")
   var old_mesh:Mesh=b.cz_d7_visual.addon_hair.mesh
   b.set_outfit([0,0,1,0]);ck(not b.cz_d7_visual.addon_hair.visible,"Cap hides conflicting long groom")
   b.set_outfit([0,0,0,1]);ck(not b.cz_d7_visual.addon_hair.visible and b.cz_d7_visual.hair_nodes[1].visible,"Over-ear uses safe fitted taper")
   b.set_outfit([0,0,0,0]);ck(b.cz_d7_visual.addon_hair.visible and b.cz_d7_visual.addon_hair.mesh==old_mesh,"Genuine groom restored without changing saved choice")
  else:ck(b.cz_d7_visual.hair_nodes[0].visible==(style>1) and b.cz_d7_visual.hair_nodes[1].visible==(style>0),"Real source hair visibility")
 ck(Cat.choice("bad",4)==0 and Cat.choice(NAN,4)==0 and Cat.choice(1.5,4)==0,"Invalid optional save fields")
 print("LOOKS_END checks=",checks," errors=",failures)
 a.queue_free();await process_frame;quit(0 if failures==0 else 1)
