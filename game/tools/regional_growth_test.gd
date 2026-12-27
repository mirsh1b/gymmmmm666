extends SceneTree
## Actual D7 independent source morphs at fixed body mass and stature. The
## source has unified eight visible groups, while sixteen save groups remain.
const Athlete=preload("res://athlete.gd")
const Physique=preload("res://anatomical_physique.gd")
const Balance=preload("res://training_balance.gd")
const Body=preload("res://body_model.gd")
const D7=preload("res://tools/d7_render_contract.gd")
const GROUPS=[[0],[1,2],[9,10],[3,4],[11,12],[13,14],[15],[5,6,7,8]]
const KEYS=["Chest","Back","Shoulders","Abdomen","Biceps","Triceps","Forearms","Legs"]
var fails:=0
func _initialize()->void:call_deferred("run")
func ck(v:bool,msg:String)->void:
 if not v:fails+=1;push_error(msg)
func run()->void:
 var a:=Athlete.new();root.add_child(a);var m=a.anatomical_model
 var g:Array=[.7,.7,.7,.7,.7,.7];var base:Array=[];base.resize(16);base.fill(.5);a.set_height_cm(178);a.walk(0.,0.,g)
 m.set_physique({"fat":14.,"tone":3,"groups":base},g);var mesh:Mesh=D7.skin(m).mesh;var v0:=D7.vertices(m);var neutral:PackedVector3Array=mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX];var owners:=D7.owners(m);var rest:Transform3D=m.rig.get_bone_rest(2);var bi:=PackedVector3Array();var source_values:Array=[]
 for key in KEYS:source_values.append(D7.value(m,key))
 for region in 8:
  var variant:Array=base.duplicate();for i in GROUPS[region]:variant[i]=1.60
  m.set_physique({"fat":14.,"tone":3,"groups":variant},g)
  var v:=D7.vertices(m);var peak:=0.;var moved:=0;var head:=0.;var hands:=0.;var feet:=0.;var off_lower:=0.;var off_upper:=0.;var shared:=0.;var bi_only:=0;var tri_only:=0;var dot:=0.;var bnorm:=0.;var tnorm:=0.;var deltas:=PackedVector3Array();deltas.resize(v.size())
  for i in v.size():
   var p:Vector3=neutral[i];var delta:Vector3=v[i]-v0[i];var dist:=delta.length();deltas[i]=delta;peak=maxf(peak,dist)
   if dist>.001:moved+=1
   var name:String=owners[i]
   if name.begins_with("Head"):head=maxf(head,dist)
   if name.begins_with("Foot"):feet=maxf(feet,dist)
   if name.begins_with("Hand") or name.begins_with("Thumb") or name.begins_with("Index") or name.begins_with("Middle") or name.begins_with("Ring") or name.begins_with("Little"):hands=maxf(hands,dist)
   if region!=7 and p.y<.85:off_lower=maxf(off_lower,dist)
   if region==7 and p.y>1.05:off_upper=maxf(off_upper,dist)
   if region==5:
    var bn:float=bi[i].length();shared=maxf(shared,minf(bn,dist));dot+=bi[i].dot(delta);bnorm+=bi[i].length_squared();tnorm+=delta.length_squared()
    if bn>2.*dist+.002:bi_only+=1
    if dist>2.*bn+.002:tri_only+=1
  if region==4:bi=deltas
  ck(peak>.010 and moved>36,"Real independent source surface "+KEYS[region])
  # D7 has measured small continuous region seams; they are explicitly
  # bounded in physical millimetres, not misreported as perfect old pins.
  ck(head<.001 and feet<.0016 and hands<.0033 and off_lower<.0012 and off_upper<.0006,"Bounded distant D7 shape displacement "+KEYS[region])
  for k in 8:ck(absf(D7.value(m,KEYS[k])-(1. if k==region else float(source_values[k])))<.000001,"Only selected visible growth morph changes: "+KEYS[region]+" / "+KEYS[k])
  if region==5:ck(bi_only>100 and tri_only>100 and dot/sqrt(bnorm*tnorm)<.65,"Separate anterior/posterior source fields, not identical cylinder growth")
  ck(is_equal_approx(Balance.body_mass(g),85.) and m.rig.get_bone_rest(2)==rest and D7.skin(m).mesh==mesh and m.body.mesh==null,"Mass and 44 rig unchanged")
  print(KEYS[region]," moved>1mm=",moved," peak mm=",peak*1000.," head/hand/foot mm=",Vector3(head,hands,feet)*1000.," biceps-triceps shared mm=",shared*1000.)
  m.set_physique({"fat":14.,"tone":3,"groups":base},g);ck(D7.vertices(m)==v0,"Exact source morph reversal "+KEYS[region])
 for tone in 8:
  for fat:float in [9.,14.,26.,28.]:
   m.set_physique({"fat":fat,"tone":tone,"groups":base},g)
   ck(D7.skin(m).mesh==mesh and D7.actual_tone(m)!=Color.BLACK and int(m.physique.tone)==tone,"Tone is private shared-source material state")
   ck(absf(float(m.physique.fat)-fat)<.000001 and absf(D7.value(m,"Adipose")-(clampf(fat,5.,26.)-12.)/14.)<.000001,"Exact saved fat; source geometry range explicit")
 var n:=Body.mesh_build_count
 for i in 30:m.set_physiology([.6,.2,.4,.1,.8,.9],.5);a.walk(1./60.,0.,g)
 ck(n==Body.mesh_build_count and D7.skin(m).mesh==mesh,"Movement and transient physiology never rebuild lasting source mesh")
 print("D7 Regional silhouettes: 8 independent visible groups; 8 tones x 4 stored fats; failures=",fails);a.queue_free();await process_frame;quit(0 if fails==0 else 1)
