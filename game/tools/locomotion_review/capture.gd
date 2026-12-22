extends SceneTree
## Review-only fixed-step photography. Uses shipped Game, controller, skinned
## skeleton, scenery and apparatus; no rendered stand-ins and no user profile.
const Session = preload("res://game.gd")
const Slots = preload("res://save_slots.gd")
const Drive = preload("res://locomotion/player_controller.gd")
const Layout = preload("res://station_layout.gd")
const DT := 1.0/60.0
var g: Session
var eye: Camera3D
var trace: FileAccess
var out := ""
var trace_only := false
var empty_frames := 0
var captured := 0
var route := ""
var camera_side := Vector3(3.1,0.28,1.8)
var frames := 0
var director:=preload("res://tools/locomotion_review/framing.gd").new()
var focus_y:=1.00

func _initialize()->void: call_deferred("record")

func record()->void:
	out=OS.get_environment("DVOR_MOTION_ART")
	trace_only=OS.get_environment("DVOR_TRACE_ONLY")=="1"
	if out.is_empty() or not out.is_absolute_path(): quit(2);return
	if not trace_only and RenderingServer.get_current_rendering_method()!="forward_plus":
		printerr("Expected actual Forward+ viewport");quit(2);return
	if not OS.get_user_data_dir().contains("dvor-motion-review") and not OS.get_user_data_dir().get_file().begins_with("DvorAudit_"):
		printerr("Refusing non-review profile");quit(2);return
	DirAccess.make_dir_recursive_absolute(out)
	trace=FileAccess.open(out.path_join("motion.csv"),FileAccess.WRITE)
	if not trace:quit(2);return
	trace.store_csv_line(PackedStringArray(["shot","frame","root_x","root_y","root_z","speed","yaw","airborne","pelvis_x","pelvis_y","pelvis_z","r_ankle_x","r_ankle_y","r_ankle_z","l_ankle_x","l_ankle_y","l_ankle_z","r_planted","l_planted","r_ik_error","l_ik_error"]))
	g=Session.new();g.save_store=Slots.new("user://locomotion-shot","user://unused.json");g.slot_index=1;root.add_child(g)
	await process_frame;await process_frame
	if not g.session_ready:quit(3);return
	g.set_process(false);g.set_physics_process(false);g.yard.set_process(false)
	for child in g.get_children():
		if child is CanvasLayer:child.visible=false
	if is_instance_valid(g.hud_root):g.hud_root.hide()
	eye=Camera3D.new();eye.fov=38.0;root.add_child(eye);eye.make_current()
	# Never modify actor population, skin quality or project renderer to pass.
	print("Review: ",RenderingServer.get_current_rendering_method()," · ",RenderingServer.get_video_adapter_name()," · crowd=",g.npc_crowd.actors.size())
	if not trace_only:director.survey(g.yard,g.npc_crowd.actors)
	await shoot_flat();await shoot_turn();await shoot_stairs();await shoot_bar();await shoot_ramp()
	trace.close();print("Locomotion photography done: ",captured," non-synthetic Forward+ frames; trace ticks=",frames,", capture errors=",empty_frames)
	g.free();eye.free();quit(1 if empty_frames else 0)

func start(shot:String,pos:Vector3,yaw:float,offset:Vector3)->void:
	route=shot
	focus_y=1.58 if shot=="04_bar" else (1.32 if shot=="03_steps_jump" else (0.90 if shot=="05_ramp" else 1.00))
	camera_side=offset if trace_only else director.choose(shot,pos,offset,focus_y)
	DirAccess.make_dir_recursive_absolute(out.path_join(route))
	g.mounted=false;g.dismounting=false;g.athlete.ground_motion.reset();g.athlete.reset_gait_contacts()
	g.athlete.position=pos;g.athlete.position.y=g.yard.park.footing.height_at(pos)
	g.athlete.rotation=Vector3(0,yaw,0);g.walk_motion_direction=Vector3.FORWARD.rotated(Vector3.UP,yaw)
	g.yard.rendered_yaw=yaw
	# Compatible with both the currently shipped orbit and the separately reviewed camera.
	if "wall_offset" in g.yard:g.yard.set("wall_offset",0.0)
	if "actual_orbit_yaw" in g.yard:g.yard.set("actual_orbit_yaw",yaw)
	g.net_walk_speed=0.0;g.walk_angular_velocity=0.0;g.athlete.walk(0,0,g.growth)

func lane()->Vector3:
	# Pick a real unobstructed outdoor lane for the gait comparison. No collider
	# or resident is removed. Test the complete length and the camera side.
	for x:int in [0,19,22,28,30,-25,-29,12,16,6]:
		for z:int in [30,32,28,24,16,8]:
			var clear:=true
			for i in 42:
				var point:=Vector3(x,0,z-float(i)*0.25)
				if g.walk_static_blocked(point) or absf(g.yard.park.footing.height_at(point))>0.08:clear=false;break
			if clear:return Vector3(x,0,z)
	return Vector3(0.45,0,3.8)

func tick(k:int,axis:Vector2,slow:bool=false,jog:bool=false,sprint:bool=false,jump:bool=false)->void:
	Drive.advance(g,DT,axis,slow,jog,sprint,jump)
	await sample(k)

func sample(k:int)->void:
	frames+=1
	var a=g.athlete;var model=a.anatomical_model;var rig:Skeleton3D=model.rig
	var row:Array=[route,k,a.position.x,a.position.y,a.position.z,g.net_walk_speed,a.rotation.y,int(a.ground_motion.airborne)]
	for bone:int in [0,7,13]:
		var world:=rig.to_global(rig.get_bone_global_pose(bone).origin)
		row.append_array([world.x,world.y,world.z])
	row.append_array([int(a.planted[0]),int(a.planted[1]),model.last_foot_errors[0],model.last_foot_errors[1]])
	var values:=PackedStringArray();for v in row:values.append(str(v))
	trace.store_csv_line(values)
	if k%4!=0 or trace_only:return
	# Fixed vertical reference on jumps and bars; only the incline shot
	# follows the grade. Bare soles, head and the bar must stay in the frame.
	var focus:=Vector3(a.position.x,focus_y,a.position.z)
	if route=="05_ramp":focus.y+=g.yard.park.footing.height_at(a.position)
	eye.position=focus+camera_side;eye.look_at(focus);eye.make_current()
	await process_frame;await RenderingServer.frame_post_draw
	var img:=root.get_texture().get_image()
	if img==null or img.is_empty():empty_frames+=1;return
	var err:=img.save_png(out.path_join(route).path_join("%03d.png"%int(k/4)))
	if err!=OK:empty_frames+=1
	else:captured+=1

func shoot_flat()->void:
	start("01_paces",lane(),0.0,Vector3(3.10,0.24,1.30))
	for k in 284:
		await tick(k,Vector2.UP if k<192 else Vector2.ZERO,k<55,k>=103 and k<148,k>=148 and k<192)

func shoot_turn()->void:
	start("02_direction",lane()+Vector3(0,0,-1),0.0,Vector3(2.40,0.30,-2.35))
	for k in 180:
		if k>=118:g.yard.rendered_yaw=PI*smoothstep(118.,152.,float(k))
		var axis:=Vector2.RIGHT if k<42 else (Vector2.DOWN if k<92 else Vector2.UP)
		await tick(k,axis if k<155 else Vector2.ZERO)

func shoot_stairs()->void:
	start("03_steps_jump",Vector3(24.2,0,23.05),PI,Vector3(-4.45,0.58,1.04))
	for k in 189:
		await tick(k,Vector2.UP if k<140 else Vector2.ZERO,false,false,false,k==64)

func shoot_bar()->void:
	var center:=Layout.center(0)
	start("04_bar",center+Vector3(0,0,0.60),1.2,Vector3(3.30,1.16,4.35))
	g.station_id=0;g.station=0;g.exercise=0;g.mount_here()
	for k in 144:
		if k<40:g._physics_process(DT)
		elif k<100:
			var phase:=sin(PI*float(k-40)/59.0)
			g.athlete.pose(0,phase,0.,1.,0.,g.growth,0,false,1.,DT,0)
		else:
			if k==100:g.toggle_mount()
			if g.dismounting:g.dismount_step(DT)
		await sample(k)

func shoot_ramp()->void:
	start("05_ramp",Vector3(20.35,0,24.64),-PI/2,Vector3(-0.74,0.38,3.04))
	for k in 146:
		await tick(k,Vector2.UP if k<114 else Vector2.ZERO,k<55)
