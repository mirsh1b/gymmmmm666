extends SceneTree
const Athlete = preload("res://athlete.gd")
const Yard = preload("res://yard.gd")
var failures: int = 0
func _initialize() -> void:
	call_deferred("_run")
func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)
func _run() -> void:
	var yard := Yard.new()
	root.add_child(yard)
	var a := Athlete.new()
	root.add_child(a)
	var mat: ShaderMaterial = a.anatomical_model.material_slots[0]
	yard.weather.set_quality(3)
	check(yard.weather.scale_index==yard.weather.NATIVE_SCALE_INDEX,"Desktop Ultra uses native render scale")
	yard.weather.set_graphics_option("scale",5)
	check(yard.weather.scale_index==yard.weather.NATIVE_SCALE_INDEX,"Desktop ignores legacy render-scale selection")
	yard.weather.set_graphics_option("fps",4)
	check(yard.weather.FPS_VALUES[yard.weather.fps_index]==165 and not yard.weather.custom_quality,"FPS limit independent of quality preset")
	yard.weather.set_graphics_option("window",1)
	check(yard.weather.window_mode==1,"Window mode selection")
	yard.weather.set_graphics_option("window",0)
	yard.weather.set_graphics_option("fps",0)
	check(int(mat.get_shader_parameter("detail_level"))==3,"Existing model quality")
	var other := Athlete.new()
	root.add_child(other)
	var other_mat: ShaderMaterial = other.anatomical_model.material_slots[0]
	check(int(other_mat.get_shader_parameter("detail_level"))==3,"New model inherits preset")
	yard.weather.set_graphics_option("veins",0)
	check(not bool(mat.get_shader_parameter("veins_enabled")) and not bool(other_mat.get_shader_parameter("veins_enabled")),"All bodies update")
	a.anatomical_model.set_visual_pump(0.8)
	check(absf(float(mat.get_shader_parameter("pump"))-0.8)<0.001,"Pump material")
	check(float(other_mat.get_shader_parameter("pump"))==0.0,"Pump must be per actor")
	yard.weather.set_quality(0)
	check(int(mat.get_shader_parameter("detail_level"))==0 and not yard.weather.sun.shadow_enabled,"Low preset")
	yard.weather.set_quality(2)
	check(int(mat.get_shader_parameter("detail_level"))==2 and yard.weather.sun.shadow_enabled,"High preset")
	yard.weather.set_graphics_option("npc_pose",1)
	check(yard.weather.npc_pose_quality==1 and yard.weather.pose_interval_for(80.0,true)==0.0,"Full NPC animation does not depend on distance")
	check(yard.weather.pose_interval_for(80.0,false)>0.0,"Optional distance mode remains")
	yard.weather.set_quality(0)
	check(yard.weather.npc_pose_quality==0,"Low preset restores distant pose throttling")
	print("Graphics regression failures=",failures)
	quit(0 if failures==0 else 1)
