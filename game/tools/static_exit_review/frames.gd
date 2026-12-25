extends SceneTree
# Diagnostic camera on the actual yard/game/player. No substitute meshes,
# raw recording fabrication, save reads from existing slots, network or audio.
const Game=preload("res://game.gd")
const Slots=preload("res://save_slots.gd")
const Stations=preload("res://station_layout.gd")
var dst:=""
var clip_count:=0
var images:=0
var failure:=""
func _initialize()->void:call_deferred("run")
func key(code:Key,down:bool)->void:
	var e:=InputEventKey.new();e.physical_keycode=code;e.keycode=code;e.pressed=down
	Input.parse_input_event(e);Input.flush_buffered_events()
func capture(dir:String,i:int)->void:
	await process_frame
	await RenderingServer.frame_post_draw
	var img:=root.get_texture().get_image()
	if img==null or img.is_empty() or img.get_width()<500 or img.get_height()<280:
		failure="Missing visible native framebuffer";return
	if img.save_png(dir.path_join("%03d.png"%i))!=OK:failure="Failed to save native framebuffer";return
	images+=1
func record(g:Node,cam:Camera3D,ex:int,cm:int,phase:float)->void:
	var dt:=1./30.
	key(KEY_E,false);key(KEY_SPACE,false)
	g.height_cm=cm;g.athlete.set_height_cm(cm)
	var floor_hold:=ex in [14,15,16]
	var sid:=-1 if floor_hold else 0
	var station:=Stations.FLOOR_POINTS[0] if floor_hold else Stations.center(sid)
	g.walk_pos=station;g.athlete.position=station
	g.station=1 if floor_hold else 0;g.station_id=sid;g.floor_position=station;g.exercise=ex;g.mass=0.;g.mount_here()
	for n in 45:g._physics_process(dt)
	g.strength.fill(990.);g.endurance.fill(990.);g.grip_strength=990.;g.grip_endurance=990.;g.fatigue.fill(0.);g.grip_fatigue=0.
	key(KEY_SPACE,true)
	for n in 100:
		g._physics_process(dt)
		if g.height>=phase-.011:break
	if not Input.is_physical_key_pressed(KEY_SPACE) or g.height<phase-.011:
		failure="No actual Space/hold";return
	var aim:=station+Vector3(0,1.27,.35 if floor_hold else .42)
	cam.global_position=aim+Vector3(3.9,.45,1.42);cam.look_at(aim,Vector3.UP);cam.make_current()
	var name:="%02d_%d_%s"%[ex,cm,"full" if phase>.9 else "early"]
	var dir:=dst.path_join(name)
	if DirAccess.make_dir_recursive_absolute(dir)!=OK:failure="Cannot create capture directory";return
	await capture(dir,0)
	key(KEY_E,true)
	for i in range(1,23):
		g._physics_process(dt)
		if i==1:
			if not g.dismounting or g.active or g.height!=0.0:failure="E while holding Space did not finish the set";return
			key(KEY_E,false)
		await capture(dir,i)
		if not failure.is_empty():return
	if g.mounted or g.dismounting:failure="Station remained occupied";return
	key(KEY_SPACE,false)
	clip_count+=1
	print("STATIC_CAPTURE ",name," frames=23 fps=30 actual_UI_keys=E+Space")
func run()->void:
	if not OS.has_feature("windows") or DisplayServer.get_name()=="headless" or RenderingServer.get_rendering_device()==null or RenderingServer.get_current_rendering_method()!="forward_plus":
		push_error("Native Windows + Forward Plus required");quit(2);return
	dst=OS.get_environment("STATIC_RETURN_OUT").replace("\\","/")
	if dst.is_empty() or not dst.is_absolute_path():push_error("Missing artifact directory");quit(2);return
	seed(424242)
	var g:=Game.new();var d:="user://return_camera_%d"%Time.get_ticks_usec()
	g.save_store=Slots.new(d,d.path_join("unused.json"));g.slot_index=1;root.add_child(g);await process_frame
	g.set_process(false);g.set_physics_process(false);g.npc_crowd.set_process(false);g.yard.set_process(false)
	for c in g.get_children():
		if c is CanvasLayer:c.hide()
	root.mode=Window.MODE_WINDOWED;root.borderless=true;root.unresizable=false;root.size=Vector2i(850,500)
	var cam:=Camera3D.new();g.add_child(cam);cam.projection=Camera3D.PROJECTION_ORTHOGONAL;cam.size=3.35
	for case in [[16,167,.39],[16,195,1.],[14,178,.39],[15,195,1.],[3,178,1.],[12,195,.39]]:
		await record(g,cam,case[0],case[1],case[2])
		if not failure.is_empty():push_error(failure);quit(2);return
	if clip_count!=6 or images!=138:push_error("Missing sequence");quit(2);return
	print("STATIC_NATIVE_PASS ",clip_count," clips ",images," raw frames | ",RenderingServer.get_current_rendering_method()," ",RenderingServer.get_video_adapter_name())
	quit()
