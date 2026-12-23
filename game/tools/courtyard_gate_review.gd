extends SceneTree
# Forward+ visual witness. Same script runs on the previous and candidate
# projects in independent processes. The recovery challenge is deliberately
# distinct from the *unmodified fresh career* evidence.
const Game=preload("res://game.gd")
const Slots=preload("res://save_slots.gd")
var output:String
var game
var failed:=false
var captures:Dictionary={}
func _initialize()->void:call_deferred("_run")
func shot(key:String,eye:Vector3,target:Vector3)->void:
	var cam:Camera3D=game.yard.camera
	cam.current=true;cam.global_position=eye;cam.look_at(target)
	game.yard.weather.follow(target)
	for frame in range(4):await process_frame;await RenderingServer.frame_post_draw
	var pixels:Image=root.get_texture().get_image()
	if pixels==null or pixels.is_empty() or pixels.save_png(output.path_join(key+".png"))!=OK:
		push_error("Missing native frame: "+key);failed=true;return
	var sample:=pixels.duplicate() as Image
	sample.resize(28,16,Image.INTERPOLATE_LANCZOS)
	var lo:=1.;var hi:=0.
	for x in sample.get_width():
		for y in sample.get_height():
			var lum:=sample.get_pixel(x,y).get_luminance()
			lo=minf(lo,lum);hi=maxf(hi,lum)
	if hi-lo<.08:failed=true;push_error("Blank capture: "+key)
	var residents:Array=[]
	for i in 30:
		var actor=game.npc_crowd.actors[i]
		var point:Vector3=actor.global_position
		residents.append([i,point.x,point.y,point.z])
	captures[key]={"camera":[eye.x,eye.y,eye.z],"target":[target.x,target.y,target.z],"resident_world_positions":residents,"luminance_span":hi-lo}
func _run()->void:
	output=OS.get_environment("DVOR_MAP_CAPTURES")
	if output.is_empty():output=ProjectSettings.globalize_path("user://courtyard-gate-review")
	DirAccess.make_dir_recursive_absolute(output)
	if RenderingServer.get_current_rendering_method()!="forward_plus":
		push_error("Native Forward+ required for these captures");quit(1);return
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.min_size=Vector2i.ZERO;root.size=Vector2i(1056,594)
	seed(23122026)
	game=Game.new();game.slot_index=-1
	game.save_store=Slots.new("user://courtyard_gate_review_%d"%OS.get_process_id(),"")
	root.add_child(game)
	game.process_mode=Node.PROCESS_MODE_DISABLED
	game.hud_root.hide()
	game.walk_pos=Vector3(-1.6,0,31.9)
	game.athlete.position=game.walk_pos;game.athlete.rotation.y=PI
	game.athlete.walk(0.,0.,game.growth)
	game.yard.weather.set_quality(2);game.yard.weather.set_weather(0);game.yard.weather.set_time_mode(2)
	game.yard.park.set_visuals(2,0)
	var c=game.npc_crowd;c.apply_population_target(30);c.collect_humans()
	for n in range(180):c.simulate(1./30.,[])
	c._render_local_roster(true)
	for model in c.actors:model._process(.05)
	var eye:=Vector3(1.48,2.1,29.)
	var target:=Vector3(-.2,1.35,43.)
	await shot("gate_fresh_30",eye,target)
	var state:Array=c.checkpoint_data()
	for idx in 6:
		var id:int=[3,7,10,14,17,20][idx]
		state[id].pos=[[-5.,-3.1,-.8,1.15,3.8,6.][idx],0.,46.+(idx%3)]
		state[id].phase="social";state[id].social_kind="lookaround";state[id].social_duration=180.;state[id].social_time=0.
	c.restore_checkpoint(state);c._render_local_roster(true)
	for model in c.actors:model._process(.05)
	await shot("gate_simulated_handoff",eye,target)
	await shot("grocery_counter",Vector3(-10.56,1.70,18.16),Vector3(-14.18,1.37,19.12))
	await shot("sports_counter",Vector3(10.43,1.67,20.44),Vector3(14.20,1.40,19.09))
	await shot("residential_front_from_courtyard",Vector3(-15.6,1.75,31.1),Vector3(-21.0,5.6,48.5))
	var f:=FileAccess.open(output.path_join("witness.json"),FileAccess.WRITE)
	if f==null:failed=true
	else:f.store_string(JSON.stringify({"rendering_method":RenderingServer.get_current_rendering_method(),
		"adapter":RenderingServer.get_video_adapter_name(),"fixtures":captures},"  "))
	print("DVOR_NATIVE_GATE images=",captures.size()," renderer=",RenderingServer.get_current_rendering_method()," failed=",failed)
	game.free();quit(1 if failed else 0)
