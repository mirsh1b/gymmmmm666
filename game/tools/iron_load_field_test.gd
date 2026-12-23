extends SceneTree
# New career, on-site exercise prompts, real HUD button callbacks, poses and visible metal.
const Start=preload("res://startup.gd")
const Slots=preload("res://save_slots.gd")
const Stations=preload("res://station_layout.gd")
const P=preload("res://plate_load.gd")
const W=preload("res://free_weights.gd")
const Bell=preload("res://dumbbell_cast.gd")
var checks:=0
var bad:=0
const DT:=1./60.
func ck(ok:bool,msg:String)->void:
	checks+=1
	if not ok:
		bad+=1;push_error(msg)
func _initialize()->void:call_deferred("run")
func enter(g:Node,id:int)->void:
	if g.mounted:
		g.toggle_mount()
		for i in 75:g._physics_process(DT)
	g.athlete.position=Stations.center(id)+Vector3(0,0,1.08);g.walk_pos=g.athlete.position
	var key:=InputEventKey.new();key.physical_keycode=KEY_E;key.keycode=KEY_E;key.pressed=true
	Input.parse_input_event(key);Input.flush_buffered_events();g._physics_process(DT)
	key=key.duplicate();key.pressed=false;Input.parse_input_event(key);Input.flush_buffered_events();g._physics_process(DT)
	for i in 80:g._physics_process(DT)
	ck(g.mounted and g.station_id==id,"Actual E at station "+str(id))
func amount(g:Node,unit:float)->void:
	g.bench_plate_select.select(P.VALUES.find(unit));g.refresh_hud()
	ck(not g.bench_add.disabled,"Manual pair available: "+str(unit))
	g.bench_add.pressed.emit()
func sample(g:Node,frames:int=5)->void:
	for f in frames:g._physics_process(DT)
var output:=""
func capture(g:Node,file:String,focus:Vector3,offset:Vector3)->void:
	if output.is_empty():return
	g.hud_root.hide()
	g.yard.camera.position=focus+offset;g.yard.camera.look_at(focus);g.yard.weather.follow(focus)
	for frame in 4:
		await process_frame
		await RenderingServer.frame_post_draw
	var img:=root.get_texture().get_image()
	ck(img!=null and not img.is_empty() and img.save_png(output.path_join(file+".png"))==OK,"Game camera frame "+file)
	g.hud_root.show()

func run()->void:
	var slot:="user://load_field_%d_%d"%[OS.get_process_id(),Time.get_ticks_usec()]
	var app:=Start.new();app.store=Slots.new(slot,slot.path_join("legacy.json"));root.add_child(app)
	await process_frame;await app.start_slot(0,"Снаряды")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):output=arg.trim_prefix("--output=")
	var g=app.game
	if not is_instance_valid(g) or not g.session_ready:push_error("Solo game unavailable");quit(1);return
	g.set_process(false);g.set_physics_process(false)
	if not output.is_empty():
		DirAccess.make_dir_recursive_absolute(output)
		ck(RenderingServer.get_current_rendering_method()=="forward_plus","Visual gate requires native Forward+")
		root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
		root.min_size=Vector2i.ZERO;root.size=Vector2i(1280,720)
		g.yard.set_process(false);g.yard.weather.set_time_mode(2);g.yard.weather.set_weather(0);g.yard.sync_time_visuals()
		g.yard.camera.fov=52.
	var castings=g.yard.get_node("HallPlateCradle").get_children()
	ck(castings.size()==P.VALUES.size()*2,"A real floor pair for every denomination")
	for i in P.VALUES.size():
		var m:MeshInstance3D=castings[i*2]
		ck(is_equal_approx(m.position.y-m.mesh.get_aabb().size.x*.5,.059) and is_equal_approx(float(m.get_meta("casting_kg")),P.VALUES[i]),"Plate on cradle matches physical mass and height")
		ck(m.get_node("CastMark1").mesh.text.contains("KG") and m.get_node("CastMark-1").visible,"Visible stamps on both faces")
	await capture(g,"hall_plate_cradle",Vector3(-8.08,.42,-9.6),Vector3(3.2,1.1,1.1))
	for id in [2,9]:
		enter(g,id);ck(g.bench_plate_panel.visible,"Full bar has visible manual loader")
		g.bench_clear.pressed.emit()
		for kg:float in [50.,50.,50.,40.]:amount(g,kg)
		sample(g,48)
		ck(g.mass==400. and g.bench_add.disabled and g.athlete.plates.filter(func(n):return n.visible).size()==8,"400 kg is eight physical discs plus a 20 kg bar")
		ck(is_equal_approx(g.athlete.plates[0].mesh.get_aabb().size.x,1.2) and is_equal_approx(g.athlete.plates[0].mesh.get_aabb().size.y,.28),"50 kg actual mesh is 120 cm wide by 28 cm deep")
		ck(absf(g.athlete.plates[3].position.x+g.athlete.plates[8].position.x)<.0005,"Real symmetric outer pair")
		ck((g.athlete.plates[3].mesh==g.athlete.plates[8].mesh) and absf(g.athlete.plates[8].position.x)+g.athlete.plates[8].mesh.get_aabb().size.y*.5<g.athlete.bar.get_child(0).mesh.height*.5,"Outermost plate stays on sleeve")
		if id==2:await capture(g,"bench_400kg",g.athlete.bar.global_position,Vector3(2.4,1.12,3.8))
		g.bench_clear.pressed.emit()
		for i in 5:amount(g,5.)
		ck(g.mass==70. and g.bench_add.disabled,"No sixth pair on a bar even below mass cap")
	enter(g,16);g.bench_clear.pressed.emit();g.bench_plate_select.select(2);g.refresh_hud()
	for i in 5:g.bench_add.pressed.emit()
	sample(g);ck(g.scott_stack==[5.,5.,5.,5.,5.] and g.mass==58. and g.bench_add.disabled,"Scott also accepts exactly ten manually selected discs")
	enter(g,17)
	for ex in [24,25,26,27]:
		g.choose(ex);g.refresh_hud()
		while not g.minus.disabled:g.minus.pressed.emit()
		sample(g,35)
		var h=g.athlete.hand_equipment;var low:float=h.db[0].get_node("BellHead0").mesh.get_aabb().size.x
		if ex==24:await capture(g,"dumbbells_2kg",g.athlete.global_position+Vector3(0,.71,0),Vector3(1.48,1.1,1.3))
		var expected:=0
		while not g.plus.disabled and expected<W.DB_LOADS.size():
			ck(g.mass==W.DB_LOADS[expected],"Dumbbell denomination from actual + button")
			g.plus.pressed.emit();expected+=1
		sample(g,35)
		ck(g.mass==100. and g.plus.disabled and expected==W.DB_LOADS.size()-1,"100 kg per hand reachable on exercise "+str(ex))
		if ex==24:await capture(g,"dumbbells_100kg",g.athlete.global_position+Vector3(0,.71,0),Vector3(1.48,1.1,1.3))
		var head=h.db[0].get_node("BellHead0")
		ck(head.mesh.get_aabb().size.x>low*2.7 and head.get_node("CastMark1").mesh.text=="100 KG","Growth is in physical head and readable mass: %s to %s, %s"%[low,head.mesh.get_aabb().size.x,head.get_node("CastMark1").mesh.text])
		ck(h.db[0].visible and h.db[1].visible==(ex!=27),"No second dumbbell for two-hand triceps")
	for route in [[7,5,25],[18,29,5]]:
		enter(g,route[0]);g.choose(route[1]);g.refresh_hud()
		for n in 10:
			if g.mass>=float(route[2]):break
			g.plus.pressed.emit()
		sample(g,80)
		ck(g.mounted and g.mass==float(route[2]) and g.athlete.hanging.visible,"Actual weighted exercise shows load: ex %s, exercise %s, mass %s, visible %s"%[route,g.exercise,g.mass,g.athlete.hanging.visible])
		var disc=g.athlete.hang_plates[0]
		ck(disc.visible and disc.get_node("CastMark1").mesh.text=="%d KG"%route[2],"Raised cast stamp on weighted exercise")
		await capture(g,"belt_%d"%route[1],g.athlete.hanging.global_position+Vector3.UP*.18,Vector3(1.22,.72,-1.65))
	print("SOLO_IRON_FIELD ",checks," checks, ",bad," failures; 153 bench weights, ",W.DB_LOADS.size()," hand denominations")
	app.queue_free();await process_frame;quit(1 if bad else 0)
