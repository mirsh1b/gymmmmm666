extends SceneTree
## Compare real authored D7 source vertices at known neutral anatomical
## stations, not input stats or the retired mesh. Art/contact QA separate.
const Athlete=preload("res://athlete.gd")
const Profile=preload("res://anatomical_physique.gd")
const D7=preload("res://tools/d7_render_contract.gd")
var failures:=0
func ck(value:bool,label:String)->void:
 if not value:failures+=1;push_error(label)
func _initialize()->void:call_deferred("_run")
func _run()->void:
 var a:=Athlete.new();root.add_child(a);var m=a.anatomical_model;var baseline:=Vector4.ZERO;var previous:=Vector4.ZERO
 for kg in [50,60,70,75,85,100,115,130]:
  var amount:float=(float(kg)-50.)/50.;var growth:Array=[];growth.resize(6);growth.fill(amount);var groups:Array=[];groups.resize(16);groups.fill(amount)
  m.set_physique({"fat":12.,"tone":3,"groups":groups},growth);a.walk(0.,0.,growth);var data:=D7.vertices(m)
  var thigh:=D7.section(m,data,.55,.70,["Thigh"],true);var calf:=D7.section(m,data,.25,.40,["Shin"],true);var widths:=Vector4(thigh.x,thigh.y,calf.x,calf.y)
  ck(widths.is_finite() and m.rig.get_bone_count()==44 and m.d7_ready(),"Finite original 44 and actual D7 source")
  ck(data.size()==19679 and m.body.mesh==null,"Exact topology and no retired mesh")
  if kg==50:baseline=widths
  else:ck(widths.x>=previous.x-.002 and widths.z>=previous.z-.002,"Actual leg silhouette grows continuously")
  print("D7 kg=",kg," thigh width/depth=",thigh," calf=",calf);previous=widths
 ck(previous.x>baseline.x*1.30 and previous.z>baseline.z*1.19,"Actual heavy source widens thigh and calf visibly")
 ck(previous.x>previous.z*1.15,"Broad trained thigh above smaller calf")
 print("Torso/leg landmarks failures=",failures);a.queue_free();await process_frame;quit(0 if failures==0 else 1)
