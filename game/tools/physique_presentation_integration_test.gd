extends SceneTree
## Real inspection phenotype, remote 19/25 wire contracts and D7 blend
## geometry. Logical face response is preserved; source expressions pending.
const Remote=preload("res://remote_athlete.gd")
const Game=preload("res://game.gd")
const Movement=preload("res://core/movement.gd")
const P=preload("res://anatomical_physique.gd")
const Composition=preload("res://body_composition.gd")
const D7=preload("res://tools/d7_render_contract.gd")
var checks:=0;var failures:=0
func check(ok:bool,msg:String)->void:
 checks+=1;if not ok:failures+=1;push_error(msg)
func _initialize()->void:call_deferred("_run")
func _run()->void:
 var game:=Game.new();game.growth=[.5,.5,.5,.5,.5,.5];game.physique=P.clean({"fat":14.,"tone":6},game.growth);var career:Dictionary=game.physique.duplicate(true)
 var remote:=Remote.new();root.add_child(remote);remote.set_process(false);var m=remote.actor.anatomical_model;m.set_face_identity(7);var skin:Material=m.cz_d7_visual.skin_material;var bones:int=m.rig.get_bone_count();var rendered:Array=[];var previous_vertices:=PackedVector3Array()
 for stage in [3,4]:
  game.preview_stage=stage;Movement.update_inspection(game,1.0);var shape:Dictionary=game.inspect_draw_profile;var growth:Array=game.inspect_draw_growth;var body:=Composition.describe(178,growth,shape);var pump:=P.zero6();P.charge(pump,[0.,0.,0.,1.,0.,0.],3.);var packet:=P.packet(shape,pump,.55)
  var snapshot:=[0.,0.,0.,0.,0,-1,0.,0.,0.,0.,0,0,0.,growth,0,-1.,0.,0,0.];remote.set_snapshot(snapshot,"guest",1000*stage,0,1000*stage);remote.set_motion({"physique":packet,"gait_fatigue":.84,"height_cm":178});remote.actor.walk(0.,0.,growth)
  check(is_equal_approx(body.total_kg,75.) and m.physique_packet()==packet,"F2 75kg phenotype survives actual remote packet")
  check(m.face_identity==7 and skin==m.cz_d7_visual.skin_material and bones==m.rig.get_bone_count() and m.body.mesh==null,"Identity and actual D7 source instance unchanged")
  check(absf(D7.value(m,"Adipose")-(clampf(float(shape.fat),5.,26.)-12.)/14.)<.000001 and absf(float((skin as ShaderMaterial).get_shader_parameter("body_fat"))-float(shape.fat))<.000001,"Actual source adipose and PBR shader follow saved fat")
  check(m.local_pump[3]>.4 and m.local_pump[4]==0. and m.local_pump[5]==0. and absf(m.workout_surface.fatigue-.84)<.004,"Selective remote load and fatigue coexist")
  m.react_to_result(true);m.face_performance.advance(.4,.7,.84);var expression:Vector4=m.face_performance.weights;check(expression.z>.3 and expression.y>.25,"Logical result and fatigue channels retained")
  var identity_mesh:Mesh=D7.skin(m).mesh;var vs:=D7.vertices(m);if not previous_vertices.is_empty():check(vs!=previous_vertices,"Same-weight different body compositions give real different source shape")
  previous_vertices=vs;P.decay(pump,65.);m.set_physiology(pump,.2);check(D7.skin(m).mesh==identity_mesh and m.face_performance.weights==expression,"Physiology neither replaces source nor erases logical result")
  rendered.append([body.muscle_kg,body.fat_kg,float(m.physique.fat),m.physique.groups.duplicate()])
 check(rendered[0][0]>rendered[1][0] and rendered[0][1]<rendered[1][1] and rendered[0][2]<rendered[1][2] and rendered[0][3]!=rendered[1][3],"Same-weight phenotype has different actual composition and source geometry")
 check(game.physique==career and game.growth==[.5,.5,.5,.5,.5,.5],"Inspection and packet rendering never mutate career")
 var legacy:=m.physique_packet().slice(0,18);remote.set_motion({"physique":legacy,"gait_fatigue":0.});check(m.sweat==0. and m.local_pump==P.zero6() and m.workout_surface.fatigue==0.,"Legacy snapshot clears temporary inputs")
 remote.free();game.free();print("Integrated actual D7 physique/remote/face state: ",checks," checks, failures=",failures);quit(1 if failures else 0)
