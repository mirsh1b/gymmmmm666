extends SceneTree
## Active D7 anatomical regression, replacing the retired MakeHuman visual
## assumptions with actual source triangles/skin morphs. Preserve real
## gameplay, tissue state, save/network and independent group assertions.
const P=preload("res://anatomical_physique.gd")
const A=preload("res://athlete.gd")
const Body=preload("res://body_model.gd")
const D7=preload("res://tools/d7_render_contract.gd")
var failures:=0
func _initialize()->void:call_deferred("_run")
func check(ok:bool,msg:String)->void:
 if not ok:failures+=1;push_error(msg)
func torso(m)->Vector2:return D7.section(m,D7.vertices(m),1.20,1.36,["Pelvis","Spine","Chest","Neck"],false)
func _run()->void:
 var g:Array=[.6,.3,.5,.7,.4,.3];var p:=P.clean({},g);check(p.groups.size()==16 and P.NAMES.size()==16,"Sixteen independent stored groups")
 var old:Array=p.groups.duplicate();P.growth_step(p,[3.,0.,0.,4.,0.,1.],0,2,false);check(p.groups[11]>old[11] and p.groups[0]==old[0] and p.groups[11]!=p.groups[12],"Selective asymmetric paid physiology")
 var pump:=P.zero6();P.charge(pump,[1,0,0,1,0,0],4.);check(float(pump[0])>0. and float(pump[1])==0.,"Selective local pump");var charged:=float(pump[0]);P.decay(pump,65.);check(absf(float(pump[0])-charged*exp(-1.))<.00001,"Actual pump decay");check(P.unpack(P.packet(p,pump,.7),g)==p,"Original appearance packet roundtrip")
 var a:=A.new();var b:=A.new();root.add_child(a);root.add_child(b);var m:Body=a.anatomical_model;var other:Body=b.anatomical_model;a.walk(0.,0.,g);b.walk(0.,0.,g)
 check(m.d7_ready() and other.d7_ready() and m.body.mesh==null and other.body.mesh==null,"Only D7 visible, no old mesh")
 var mesh:Mesh=D7.skin(m).mesh;var arr:Array=mesh.surface_get_arrays(0);var neutral:PackedVector3Array=arr[Mesh.ARRAY_VERTEX];var ix:PackedInt32Array=arr[Mesh.ARRAY_INDEX];var owner:=D7.owners(m)
 check(D7.skin(other).mesh==mesh and m.cz_d7_visual.skin_material!=other.cz_d7_visual.skin_material,"Shared source and private appearance")
 check(neutral.size()==19679 and ix.size()/3==35764 and D7.skin(m).get_blend_shape_count()==71 and m.cz_d7_visual.render_meshes.size()==9,"Actual licensed indexed source data")
 check(D7.weight_error(m).x<.001 and D7.weight_error(m).y==0.,"Actual skin weight normalization and valid bones")
 var tones:Dictionary={}
 for tone in 8:
  p.tone=tone;p.fat=9.+tone*2.;m.set_physique(p,g);tones[str(D7.actual_tone(m))]=true
  check(m.physique_packet()[1]==p.fat and absf(D7.value(m,"Adipose")-(p.fat-12.)/14.)<.000001,"Actual fat morph and exact stored physiology")
 check(tones.size()==8,"Eight actual complexion material states")
 var zero:Array=[0.,0.,0.,0.,0.,0.];var novice:=P.clean({"fat":9.},zero);m.set_physique(novice,zero);m.set_physiology([1,1,1,1,1,1],1.);check(D7.value(m,"Abdomen")==0. and D7.value(m,"Low50_Fat09")==1.,"Novice source adipose form; transient pump is not earned abs")
 var isolated:=P.clean({"fat":12.},[1,1,1,1,1,1]);isolated.groups[3]=0.;isolated.groups[4]=1.20;check(P.core_definition(isolated)==Vector2(0,1),"Oblique training does not silently train rectus statistics")
 isolated.groups[3]=1.20;isolated.fat=26.;var covered:Vector2=P.core_definition(isolated);check(covered.x>0. and covered.x<.03 and is_equal_approx(covered.x,covered.y),"Stored fat covers logical rectus/oblique definition")
 for id in [-1,0,17,29]:
  var source:=P.clean({},g,id);var packet:=P.packet(source,pump,.7);other.set_physique_packet(packet,g,id);check(other.physique_packet()==packet and near(D7.value(other,"Adipose"),(clampf(source.fat,5.,26.)-12.)/14.),"Remote/NPC complete appearance, saved fat and actual visible adipose")
 other.set_physique_packet([],g);m.set_physiology(pump,.7);m.refresh_muscle_uniforms(true);check(other.sweat==0.,"Sweat isolated per actor")
 var dry:=P.clean({},g);var wet:=P.packet(dry,[1.,.2,.3,.4,.5,.6],.85);m.set_physique_packet(wet,g);check(m.physique_packet()==wet and near(m.sweat,.85),"Appearance and transient physiology staged together")
 for legacy in [[],wet.slice(0,24),null]:
  m.set_physique_packet(wet,g);m.refresh_muscle_uniforms(true);var before:Vector4=m.last_muscle_uniforms[0]
  m.set_physique_packet(legacy,g);m.refresh_muscle_uniforms(true);var after:Vector4=m.last_muscle_uniforms[0]
  check(m.physique_packet()==P.packet(dry,P.zero6(),0.) and m.sweat==0. and m.visual_pump==0. and after.y<before.y,"Legacy snapshot clears pump, sweat and lat tissue state immediately")
 m.set_visual_pump(.008);m.set_visual_pump(.002);m.set_physique_packet([],g);check(m.visual_pump==0.,"Reset bypasses threshold")
 a.set_height_cm(178);var previous:=Vector2.ZERO;var classic:=Vector2.ZERO;var elite:=Vector2.ZERO;var classic_v:=PackedVector3Array();var elite_v:=PackedVector3Array();var classic_anchors:=PackedVector3Array()
 for kg in [75,80,85,90,95,100,115,130]:
  var amount:float=(float(kg)-50.)/50.;var growth:Array=[];growth.resize(6);growth.fill(amount);var groups:Array=[];groups.resize(16);groups.fill(amount)
  m.set_physique({"fat":12.,"tone":2,"groups":groups},growth);a.walk(0.,0.,growth);var section:=torso(m)
  check(section.is_finite() and section.x>previous.x and section.y>previous.y,"Actual progressive chest section kg="+str(kg));previous=section
  if kg==100:classic=section;classic_v=D7.vertices(m);classic_anchors=m.rest_a.duplicate()
  if kg==130:elite=section;elite_v=D7.vertices(m)
 check(elite.x>classic.x and elite.y>classic.y and m.rest_a==classic_anchors,"Actual 130kg chest grows and driver anchors unchanged")
 var moved:=0;var leg:=0;var arm:=0;var max_delta:=0.;var head_max:=0.;var zero_tri:=0
 for i in elite_v.size():
  var dist:float=elite_v[i].distance_to(classic_v[i]);max_delta=maxf(max_delta,dist);check(elite_v[i].is_finite(),"Finite actual developed source vertices")
  if dist>.003:
   moved+=1
   if neutral[i].y<.85:leg+=1
   if owner[i].begins_with("UpperArm") or owner[i].begins_with("Forearm"):arm+=1
  if owner[i].begins_with("Head"):head_max=maxf(head_max,dist)
 for i in range(0,ix.size(),3):
  var aa:Vector3=elite_v[ix[i]];var bb:Vector3=elite_v[ix[i+1]];var cc:Vector3=elite_v[ix[i+2]]
  if (bb-aa).cross(cc-aa).length_squared()<1.e-20:zero_tri+=1
 check(moved>500 and leg>100 and arm>100 and max_delta<.16 and head_max<.001,"Real bounded source growth includes arms, legs, torso; protected head")
 check(zero_tri==0,"Positive area indexed developed source triangles")
 var maxed:Array=[1.6,1.6,1.6,1.6,1.6,1.6];check(near(P.Balance.body_mass([1.,1.,1.,1.,1.,1.]),100.) and near(P.Balance.body_mass(maxed),130.) and P.Balance.muscle_gain(1.,10)>0. and P.Balance.muscle_gain(1.6,10)==0.,"Legacy mass progression and cap retained")
 for ex in [0,1,5,6]:
  for phase in [0.,.5,1.]:
   a.pose(ex,phase,0.,1.,60. if ex==6 else 0.,maxed);check(m.last_target_errors[0]<.04 and m.last_target_errors[1]<.04,"Heavyweight controller grip stays aligned")
 for i in 40:a.pose(0,1.,0.,1.,30.,maxed)
 m.refresh_muscle_uniforms(true);var activation:Vector4=m.last_muscle_uniforms[7];check(activation.w>.05 and m.muscle_activation[11]<=1.,"Actual contracting biceps tissue state")
 var flexed:float=m.muscle_activation[11];for i in 60:a.walk(1./60.,0.,maxed)
 check(m.muscle_activation[11]<flexed,"Actual muscle motor relaxes")
 a.set_height_cm(167);b.set_height_cm(190);a.walk(0.,0.,maxed);b.walk(0.,0.,maxed)
 check(m.density_radius()>other.density_radius() and D7.value(m,"LegsStatureCalibrated")>D7.value(other,"LegsStatureCalibrated"),"Shorter athlete gets explicit lower-body stature correction")
 check(D7.skin(m).mesh==mesh and other.face_identity==29 and D7.skin(other).get_blend_shape_count()==79 and preload("res://tools/d7_original_face_source_contract.gd").matches(m,other) and Body.mesh_build_count==0 and m.rig.get_bone_count()==44,"No old build; same immutable 71 body morphs and actual shared head-only resident palette")
 print("D7 100→130 actual torso ",classic,"→",elite," max displacement mm=",max_delta*1000.," head mm=",head_max*1000.," zero triangles=",zero_tri)
 print("Anatomical body failures: ",failures);a.queue_free();b.queue_free();await process_frame;quit(0 if failures==0 else 1)
func near(a:float,b:float)->bool:return absf(a-b)<.000001
