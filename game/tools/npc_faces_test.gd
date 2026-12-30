extends SceneTree
const Athlete=preload("res://athlete.gd")
const Faces=preload("res://npc_faces.gd")
const Crowd=preload("res://npc_crowd.gd")
const Phys=preload("res://anatomical_physique.gd")
const D7=preload("res://tools/d7_render_contract.gd")
const Face=preload("res://athlete_modules/d7_face_variants.gd")
var failures:=0
func _initialize()->void:call_deferred("_run")
func check(ok:bool,message:String)->void:
 if not ok:failures+=1;push_error(message)
func _run()->void:
 var athlete:=Athlete.new();root.add_child(athlete);var model=athlete.anatomical_model;var growth:Array=[.35,.35,.35,.35,.35,.35];athlete.walk(0.,0.,growth)
 var source:Mesh=D7.skin(model).mesh;var resolved:Mesh;var seen_geometry:Dictionary={};var seen:Dictionary={};var beards:Dictionary={};var eye_colors:Dictionary={};var tones:Dictionary={};var hair:Dictionary={}
 var crowd:=Crowd.new();crowd.become_authority([])
 for i in 30:
  var row:Array=Faces.profile(i);var profile:Dictionary=Phys.clean(crowd.profiles[i].physique,growth,i)
  model.set_face_identity(i);model.set_physique(profile,growth,i);athlete.walk(0.,0.,growth)
  seen[hash(model.face_profile)]=true;beards[int(row[7])]=true;eye_colors[int(row[6])]=true;tones[str(D7.actual_tone(model))]=true
  check(model.face_identity==i and model.face_profile==row,"Exact stable face ID and stored traits")
  if i==0:resolved=D7.skin(model).mesh
  check(model.d7_ready() and D7.skin(model).mesh==resolved and resolved!=source and model.body.mesh==null and not is_instance_valid(model.head_accessories),"Shared actual D7 resident mesh, no retired face mesh")
  check(resolved.get_blend_shape_count()==79,"Exactly 71 source and 8 directional identity morphs")
  var weights:=Face.resident_weights(row)
  var actual:=PackedFloat32Array()
  for k in weights.size():actual.append(D7.skin(model).get_blend_shape_value(Face.BASE_COUNT+k))
  check(actual==weights,"Actual resident morph coefficients bound to saved identity")
  seen_geometry[hash(actual)]=true
  check(model.cz_d7_visual.effective_beard()==[0,1,2,3,4,4,4,3,3,4][int(row[7])],"Actual visible beard mapping")
  check(model.cz_d7_visual.hair_nodes.size()==2 and model.cz_d7_visual.hair_materials.size()>0,"Actual licensed groom attachment")
  hair[str(model.cz_d7_visual.hair_materials[0].albedo_color)]=true
  model.set_face_damage([.5,.2,0.,.1,0.,0.,0.,0.]);athlete.pose(0,.5,0.,1.,0.,growth)
  check(model.face_identity==i and D7.skin(model).mesh==resolved and model.face_damage[0]>.4,"Pose and logical injury preserve identity and actual source")
  await process_frame
 check(seen.size()==30 and seen_geometry.size()==30 and beards.size()==10 and tones.size()==8 and hair.size()>1,"All 30 original identity data, actual complexion/groom color variation")
 check(crowd.profiles.size()==30,"All residents preserved")
 model.set_face_identity(-1)
 check(D7.skin(model).mesh==source,"Returning to player identity restores exact original D7 resource")
 print("D7 NPC appearance: ",seen_geometry.size()," unique actual morph combinations; ",seen.size()," retained traits, ",tones.size()," actual complexions, ",hair.size()," actual groom colors; failures=",failures)
 crowd.free();athlete.queue_free();await process_frame;quit(0 if failures==0 else 1)
