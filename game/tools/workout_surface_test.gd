extends SceneTree
# Real local/remote load channels, actual source body and durable packet.
# Source D7's region/tissue shading capability is explicit, never simulated
# by the old material. Keep selective inputs exact for new render shader.
const Athlete=preload("res://athlete.gd")
const Physique=preload("res://anatomical_physique.gd")
const Surface=preload("res://athlete_modules/workout_surface.gd")
const D7=preload("res://tools/d7_render_contract.gd")
var failures:=0
func check(ok:bool,label:String)->void:
 if not ok:failures+=1;push_error(label)
func _initialize()->void:call_deferred("_run")
func _run()->void:
 var actor:=Athlete.new();root.add_child(actor);var m=actor.anatomical_model;var g:=[.2,.2,.2,.2,.2,.2];m.set_physique(Physique.clean({},g),g);var mesh:Mesh=D7.skin(m).mesh;var shape:=D7.vertices(m);var bone_count:int=m.rig.get_bone_count()
 var local:=Physique.zero6();m.set_physiology(local,0.);check(m.workout_surface.has_regional_sample,"Dry real sample carries regional state")
 Physique.charge(local,[0.,0.,0.,1.,0.,0.],4.);m.set_physiology(local,.78);actor.set_gait_fatigue(.82)
 check(m.local_pump[3]>.6 and m.local_pump[0]==0. and m.local_pump[1]==0. and m.local_pump[2]==0. and m.local_pump[4]==0. and m.local_pump[5]==0.,"Actual flexor load remains strictly selective")
 check(absf(m.workout_surface.fatigue-.82)<.004 and is_equal_approx(m.sweat,.78),"Actual fatigue and perspiration independent")
 var source_skin:ShaderMaterial=m.material_slots[0]
 check(float(source_skin.get_shader_parameter("pump"))>.6 and absf(float(source_skin.get_shader_parameter("sweat"))-.78)<.00001 and source_skin.get_shader_parameter("vein_mask") is Texture2D,"Actual D7 render shader receives real pump, sweat and UV mask")
 var prior:float=m.local_pump[3];Physique.decay(local,65.);m.set_physiology(local,.47);var recovered:float=m.local_pump[3];check(recovered<prior and recovered>0. and absf(float(source_skin.get_shader_parameter("pump"))-recovered)<.004,"Actual pump shader and local selective inputs decay continuously")
 var packet:Array=m.physique_packet();m.set_physiology(Physique.zero6(),0.);m.set_physique_packet(packet,g);check(m.local_pump[3]>0. and is_equal_approx(m.sweat,.47),"Original remote packet restores selective inputs")
 m.set_physique_packet(packet.slice(0,18),g);check(m.local_pump==Physique.zero6() and not m.workout_surface.has_regional_sample and m.sweat==0.,"Legacy packet clears regional/wet state")
 check(float(source_skin.get_shader_parameter("pump"))==0. and float(source_skin.get_shader_parameter("sweat"))==0.,"Legacy packet clears the genuine D7 transient shader")
 actor.set_gait_fatigue(NAN);check(m.workout_surface.fatigue==0. and Surface.channel(INF)==0.,"Invalid fatigue cannot reach animated source")
 check(m.body.mesh==null and D7.skin(m).mesh==mesh and D7.vertices(m)==shape and m.rig.get_bone_count()==bone_count,"Transient inputs never rebuild lasting source shape or driver")
 actor.free();print("D7 Workout surface: selective state and source geometry, failures=",failures);quit(1 if failures else 0)
