extends SceneTree
const Physique=preload("res://anatomical_physique.gd")
const Athlete=preload("res://athlete.gd")
const Body=preload("res://body_model.gd")
const D7=preload("res://tools/d7_render_contract.gd")
const KEYS=["Chest","Back","Shoulders","Abdomen","Biceps","Triceps","Forearms","Legs"]
var failures:=0
func _initialize()->void:call_deferred("_run")
func check(ok:bool,msg:String)->void:
 if not ok:failures+=1;push_error(msg)
func near(a:float,b:float)->bool:return absf(a-b)<.000001
func _run()->void:
 var g:Array=[1.,1.,1.,1.,1.,1.];var groups:Array=[.20,.30,.40,.50,.60,.70,.80,.90,1.,1.10,1.20,1.30,1.40,1.50,1.55,1.60]
 var a:=Athlete.new();root.add_child(a);a.walk(0.,0.,g);var m=a.anatomical_model
 check(m.d7_ready() and m.rig.get_bone_count()==44,"Actual source loads for independent group channels")
 m.set_physiology(Physique.zero6(),0.);m.muscle_flex.fill(0.);m.muscle_activation.fill(0.);m.muscle_velocity.fill(0.)
 m.set_physique({"tone":3,"fat":12.,"groups":groups},g);m.refresh_muscle_uniforms(true)
 var source:Mesh=D7.skin(m).mesh;var before:=D7.vertices(m);var density:float=m.density_radius()
 for i in 16:
  var packed:Vector4=m.last_muscle_uniforms[i/4]
  check(near(packed[i%4],float(groups[i])*.015*density),"Every durable and internal tissue channel remains independent")
 var region_values:Array=Physique.region_values(m.physique)
 for i in 8:check(near(D7.value(m,KEYS[i]),float(region_values[i])/1.6),"Actual source morph uses owner-facing group "+KEYS[i])
 check(Physique.unpack(m.physique_packet(),g)==m.physique and m.physique_packet().size()==25,"All sixteen save channels roundtrip original network packet")
 var updated:Array=groups.duplicate();updated[1]=.70;m.set_physique({"tone":3,"fat":12.,"groups":updated},g);var back:=D7.vertices(m)
 check(back!=before and near(D7.value(m,"Chest"),float(region_values[0])/1.6),"Durable lats deform real source vertices, chest channel unchanged")
 updated[3]=1.55;m.set_physique({"tone":3,"fat":12.,"groups":updated},g);m.refresh_muscle_uniforms(true);var rectus:Vector4=m.last_muscle_uniforms[0];var oblique_before:Vector4=m.last_muscle_uniforms[1]
 updated[4]=1.55;m.set_physique({"tone":3,"fat":12.,"groups":updated},g);m.refresh_muscle_uniforms(true)
 check(near(m.last_muscle_uniforms[0].w,rectus.w) and m.last_muscle_uniforms[1].x>oblique_before.x,"Rectus and oblique stored/tissue channels remain independent; visible D7 abdomen is unified")
 check(near(D7.value(m,"Abdomen"),float(Physique.region_values(m.physique)[3])/1.6),"Visible abdomen follows actual combined trained group")
 var low:Array=updated.duplicate();for i in range(5,9):low[i]=0.
 m.set_physique({"tone":3,"fat":12.,"groups":low},g);var lowv:=D7.vertices(m);var high:Array=low.duplicate();for i in range(5,9):high[i]=1.6
 m.set_physique({"tone":3,"fat":12.,"groups":high},g);var highv:=D7.vertices(m);var neutral:PackedVector3Array=source.surface_get_arrays(0)[Mesh.ARRAY_VERTEX];var moved:=0;var upper:=0.
 for i in lowv.size():
  var d:float=lowv[i].distance_to(highv[i]);if neutral[i].y>1.05:upper=maxf(upper,d)
  if neutral[i].y>.17 and neutral[i].y<.85 and d>.003:moved+=1
 check(moved>100 and upper<.001,"Independent D7 leg volume measured directly; submillimetre upper seam")
 check(near(Physique.Balance.body_mass(g),100.) and m.rig.get_bone_count()==44 and D7.skin(m).mesh==source and Body.mesh_build_count==0,"Shape changes never change mass, rig, or create geometry copies")
 m.set_physique({"tone":3,"fat":12.,"groups":low},g);check(D7.vertices(m)==lowv,"Identical regional source blend recovered")
 print("D7 16 stored / 8 visible group contract, upper leg seam mm=",upper*1000.," failures=",failures);a.queue_free();await process_frame;quit(0 if failures==0 else 1)
