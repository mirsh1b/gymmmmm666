extends SceneTree
# Actual native solo entry, input dispatch, physics step, body yaw, collision and pose.
const Startup=preload("res://startup.gd")
const Slots=preload("res://save_slots.gd")
const DT:=1./60.
const START:=Vector3(0,0,24)
var failures:=0
var checks:=0

func check(ok:bool,msg:String)->void:
	checks+=1
	if not ok:
		failures+=1
		push_error(msg)

func _initialize()->void: call_deferred("_run")

func key(code:Key, down:bool)->void:
	var e:=InputEventKey.new()
	e.physical_keycode=code;e.keycode=code;e.pressed=down
	Input.parse_input_event(e);Input.flush_buffered_events()

func axis(code:JoyAxis,v:float)->void:
	var e:=InputEventJoypadMotion.new()
	e.device=0;e.axis=code;e.axis_value=v
	Input.parse_input_event(e);Input.flush_buffered_events()

func reset(g:Node,yaw:float)->void:
	g.athlete.position=START;g.walk_pos=START;g.athlete.rotation.y=-0.44
	g.yard.rendered_yaw=yaw;g.yard.yaw=yaw
	g.net_walk_speed=0.;g.walk_angular_velocity=0.
	g.walk_motion_direction=Vector3.FORWARD.rotated(Vector3.UP,-0.44)

func travel(g:Node,ticks:int)->Vector3:
	var before:Vector3=g.athlete.position
	for f in ticks:g._physics_process(DT)
	return g.athlete.position-before

func _run()->void:
	var dir:="user://camera_walk_%s_%s"%[OS.get_process_id(),Time.get_ticks_usec()]
	var app:=Startup.new();app.store=Slots.new(dir,dir.path_join("legacy.json"));root.add_child(app)
	await process_frame
	await app.start_slot(0,"Ходьба")
	var g=app.game
	if not is_instance_valid(g) or not g.session_ready:
		push_error("Fresh solo career unavailable");quit(1);return
	g.set_process(false);g.set_physics_process(false)
	print("DISPLAY=",DisplayServer.get_name()," native session=",g.session_ready)
	for yaw:float in [0.,1.4,-2.25]:
		for sample in [[KEY_W,Vector3.FORWARD],[KEY_S,Vector3.BACK],[KEY_A,Vector3.LEFT],[KEY_D,Vector3.RIGHT]]:
			reset(g,yaw);key(sample[0],true)
			var moved:=travel(g,72);key(sample[0],false)
			var wanted:Vector3=sample[1].rotated(Vector3.UP,yaw)
			var facing:Vector3=Vector3.FORWARD.rotated(Vector3.UP,g.athlete.rotation.y)
			check(moved.dot(wanted)>0.6 and moved.normalized().dot(wanted)>.90 and facing.dot(wanted)>.985,
				"%s camera %.1f dot %.3f distance %.3f body %.3f"%[OS.get_keycode_string(sample[0]),yaw,moved.normalized().dot(wanted),moved.length(),facing.dot(wanted)])
	reset(g,.9)
	key(KEY_W,true);key(KEY_D,true)
	var diagonal:=travel(g,78);key(KEY_W,false);key(KEY_D,false)
	check(diagonal.normalized().dot(Vector3(1,0,-1).normalized().rotated(Vector3.UP,.9))>.95,"Diagonal direction")
	var peak:float=g.net_walk_speed;check(peak<=g.athlete.WALK_SPEED+.01,"Diagonal speed bounded")
	travel(g,60);check(g.net_walk_speed<.02,"Released keys return to rest")
	reset(g,.9);axis(JOY_AXIS_LEFT_X,.09);axis(JOY_AXIS_LEFT_Y,.05)
	check(travel(g,30).length()<.002,"Stick drift at rest")
	axis(JOY_AXIS_LEFT_X,.8);axis(JOY_AXIS_LEFT_Y,0.)
	var stick:=travel(g,84);var analog_speed:float=g.net_walk_speed
	check(stick.dot(Vector3.RIGHT.rotated(Vector3.UP,.9))>.6 and stick.normalized().dot(Vector3.RIGHT.rotated(Vector3.UP,.9))>.96,"Left stick used by actual controller")
	reset(g,.9);axis(JOY_AXIS_LEFT_X,.45)
	var slow:=travel(g,84)
	check(slow.length()>.12 and g.net_walk_speed<analog_speed*.70,"Partial tilt meters walking speed")
	axis(JOY_AXIS_LEFT_X,0.);axis(JOY_AXIS_LEFT_Y,0.)
	reset(g,.7);g.open_pause_menu();key(KEY_A,true)
	check(travel(g,30).length()<.002,"Paused world ignores movement")
	key(KEY_A,false);g.close_pause_menu()
	print("SOLO_CAMERA_WALK ",checks," checks, ",failures," failures; stick travel ",stick.length()," / partial ",slow.length())
	app.queue_free();await process_frame
	quit(1 if failures else 0)
