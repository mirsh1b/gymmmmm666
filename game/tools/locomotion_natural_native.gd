extends SceneTree
# Render the real skinned athlete without modifying gameplay or save files.
const Athlete = preload("res://athlete.gd")
const Steering = preload("res://locomotion_steering.gd")
const NAMES = ["pullup","pushup","muscleup","l_sit","front_lever","dips","bench","180","360","dead_hang","tuck_lever","advanced_tuck","one_leg_lever","straddle_lever","tuck_planche","planche","handstand","asymmetric_muscleup","kip_muscleup","one_arm_muscleup","human_flag","front_lever_pullup"]
var athlete: Athlete
var camera: Camera3D
var stage: Node3D
var equipment: Node3D
var output: String
var growth: Array = [0.0,0.0,0.0,0.0,0.0,0.0]
var sprint_only: bool = false
var native_motion: bool=false
var exercise_only: bool=false
var mount_review_only: bool=false

func _initialize() -> void:
	call_deferred("_run")

func block(parent: Node3D, at: Vector3, dimensions: Vector3, tint: Color) -> void:
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = tint
	instance.material_override = material
	parent.add_child(instance)
	instance.position = at

func rod(a: Vector3,b: Vector3,radius: float) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = a.distance_to(b)
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("#71808a")
	instance.material_override = material
	equipment.add_child(instance)
	instance.position = (a+b)*0.5
	instance.quaternion = Quaternion(Vector3.UP,(b-a).normalized())

func apparatus(ex: int) -> void:
	for child in equipment.get_children():
		equipment.remove_child(child)
		child.queue_free()
	if ex in [0,2,3,4,7,8,9,10,11,12,13,17,18,19,20,21]:
		rod(Vector3(-1.22,2.65,0),Vector3(1.22,2.65,0),0.034)
		for x in [-1.22,1.22]:
			rod(Vector3(x,0,0),Vector3(x,2.75,0),0.075)
	elif ex==5:
		for x in [-0.35,0.35]:
			rod(Vector3(x,1.20,-0.75),Vector3(x,1.20,0.75),0.035)
			rod(Vector3(x,0,0.65),Vector3(x,1.20,0.65),0.04)
	elif ex==6:
		block(equipment,Vector3(0,0.46,0.15),Vector3(0.36,0.12,1.58),Color("#394650"))
		block(equipment,Vector3(0,0.24,0.15),Vector3(0.12,0.48,0.6),Color("#71808a"))

func capture(name: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	var image: Image = root.get_texture().get_image()
	if image == null or image.is_empty() or image.save_png(output.path_join(name+".png"))!=OK:
		push_error("Cannot capture "+name)
		quit(1)

func _run() -> void:
	if DisplayServer.get_name()=="headless":
		push_error("Visual review requires a real rendering display (use xvfb-run on Linux)")
		quit(1)
		return
	output = ProjectSettings.globalize_path("user://animation-review")
	for arg in OS.get_cmdline_user_args():
		if arg=="--sprint-only":
			sprint_only=true
		if arg=="--exercise-only":
			exercise_only=true
		if arg=="--mount-review":
			mount_review_only=true
		if arg=="--native-motion":
			native_motion=true
			sprint_only=true
		if arg.begins_with("--output="):
			output = arg.trim_prefix("--output=")
	if DirAccess.make_dir_recursive_absolute(output)!=OK:
		push_error("Cannot create review directory")
		quit(1)
		return
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.min_size = Vector2i(0,0)
	root.size = Vector2i(720,720) if native_motion else (Vector2i(448,448) if sprint_only else Vector2i(640,640))
	stage = Node3D.new()
	root.add_child(stage)
	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#dae0e5")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	env.ambient_light_energy = 0.48 if native_motion else 0.7
	if native_motion:
		env.tonemap_mode=Environment.TONE_MAPPER_ACES
		env.ssao_enabled=true
		env.ssao_radius=0.55
		root.msaa_3d=Viewport.MSAA_2X
	world.environment = env
	stage.add_child(world)
	var sun := DirectionalLight3D.new()
	stage.add_child(sun)
	sun.rotation_degrees = Vector3(-45,-35,0)
	sun.light_energy = 0.95 if native_motion else 1.2
	sun.shadow_enabled = true
	block(stage,Vector3(0,-0.055,0),Vector3(30,0.10,30) if sprint_only else Vector3(14,0.10,14),Color("#adb7bd"))
	equipment = Node3D.new()
	stage.add_child(equipment)
	athlete = Athlete.new()
	stage.add_child(athlete)
	if not athlete.anatomical_model.loaded:
		push_error("Review character did not load")
		quit(1)
		return
	camera = Camera3D.new()
	stage.add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 3.65
	camera.current = true
	if mount_review_only:
		await mount_review()
		quit(0)
		return
	if exercise_only:
		await exercise_review()
		quit(0)
		return
	if native_motion:
		if OS.get_name()!="Windows" or RenderingServer.get_current_rendering_method()!="forward_plus" or RenderingServer.get_current_rendering_driver_name()!="d3d12":
			push_error("Desktop preview requires Forward+")
			quit(1)
			return
		growth=[0.6,0.6,0.6,0.6,0.6,0.6]
		athlete.anatomical_model.apply_skin_quality(3,true)
		athlete.set_height_cm(185)
		camera.size=2.65
		var offset:=Vector3(3.2,1.52,-2.5)
		camera.position=offset
		camera.look_at(Vector3(0,0.98,0))
		for x in range(-14,15,2):
			for z in range(-14,15,2):
				block(stage,Vector3(x,-0.004,z),Vector3(0.13,0.008,0.13),Color("#8b969d"))
		athlete.walk(0.0,0.0,growth)
		var pace: float=0.0
		var angular: float=0.0
		# 15 fps capture, simulated at 60 Hz. The camera follows the root;
		# world markers show the actual foot contact and movement speed.
		for frame in range(108):
			for sub in range(4):
				var desired: float=0.45 if frame<28 else (Athlete.WALK_SPEED if frame<46 else (Athlete.RUN_SPEED if frame<72 else 0.0))
				var heading: float=0.0 if frame<54 else (PI*0.5 if frame<90 else PI)
				var steering: Dictionary=Steering.step(athlete.rotation.y,angular,heading,pace,desired,1.0/60.0)
				athlete.rotation.y=float(steering.yaw)
				angular=float(steering.angular)
				pace=Athlete.locomotion_speed(pace,float(steering.speed),1.0/60.0)
				athlete.position+=Vector3.FORWARD.rotated(Vector3.UP,athlete.rotation.y)*pace/60.0
				athlete.walk(1.0/60.0,pace,growth)
			camera.position=athlete.position+offset
			athlete.anatomical_model.finish_pose_frame();athlete.anatomical_model.wait_tissue()
			if not athlete.anatomical_model.cz_d7_visual.valid or athlete.anatomical_model.cz_d7_visual.held_frames!=0:
				push_error("D7 held or missing");quit(1);return
			await capture("desktop_motion_%03d"%frame)
		print("Native locomotion preview complete")
		quit(0)
		return
	if sprint_only:
		growth = [0.7,0.7,0.7,0.7,0.7,0.7]
		camera.size=2.55
		var offset := Vector3(3.55,1.52,-2.05)
		camera.position=offset
		camera.look_at(Vector3(0,0.94,0))
		# Ground marks reveal movement speed relative to the world.
		for i in range(-14,15):
			block(stage,Vector3(0.9,-0.003,float(i)),Vector3(0.24,0.01,0.025),Color("#84919a"))
		athlete.walk(0.0,0.0,growth)
		var pace: float = 0.0
		for frame in range(180):
			for sub in range(2):
				var desired: float = Athlete.RUN_SPEED if frame>=9 and frame<110 else 0.0
				pace = Athlete.locomotion_speed(pace,desired,1.0/60.0)
				athlete.position += Vector3.FORWARD*pace/60.0
				athlete.walk(1.0/60.0,pace,growth)
			camera.position=offset+athlete.position
			await capture("sprint_%03d"%frame)
		# A closer front view reveals hand clearance and wrist movement.
		athlete.position=Vector3.ZERO
		athlete.rotation=Vector3.ZERO
		athlete.walk(0.0,Athlete.RUN_SPEED,growth)
		camera.size=1.36
		offset=Vector3(2.7,1.43,-3.3)
		camera.position=offset
		camera.look_at(Vector3(0,1.21,0))
		for frame in range(40):
			for sub in range(2):
				athlete.position += Vector3.FORWARD*Athlete.RUN_SPEED/60.0
				athlete.walk(1.0/60.0,Athlete.RUN_SPEED,growth)
			camera.position=offset+athlete.position
			await capture("arms_%03d"%frame)
		# Full locomotion demonstration: walk, run, arc turn, release.
		athlete.position=Vector3.ZERO
		athlete.rotation=Vector3.ZERO
		athlete.walk(0.0,0.0,growth)
		camera.size=2.65
		offset=Vector3(3.3,1.65,-2.7)
		camera.position=offset
		camera.look_at(Vector3(0,0.95,0))
		pace=0.0
		var angular: float=0.0
		for frame in range(210):
			for sub in range(2):
				var desired: float=Athlete.WALK_SPEED if frame<60 else (Athlete.RUN_SPEED if frame<155 else 0.0)
				var heading: float=0.0 if frame<100 else PI*0.5
				var steering: Dictionary=Steering.step(athlete.rotation.y,angular,heading,pace,desired,1.0/60.0)
				athlete.rotation.y=float(steering.yaw)
				angular=float(steering.angular)
				pace=Athlete.locomotion_speed(pace,float(steering.speed),1.0/60.0)
				athlete.position+=Vector3.FORWARD.rotated(Vector3.UP,athlete.rotation.y)*pace/60.0
				athlete.walk(1.0/60.0,pace,growth)
			camera.position=offset+athlete.position
			await capture("motion_%03d"%frame)
		print("Sprint preview frames saved: ",output)
		quit(0)
		return
	# Matched side/three-quarter views across all physique stages.
	for shape in [0.0,0.5,1.0]:
		growth = [shape,shape,shape,shape,shape,shape]
		var prefix: String = str(int(shape*100))
		for view in range(2):
			camera.position = Vector3(4.0,1.65,0.0) if view==0 else Vector3(3.0,2.0,-3.0)
			camera.look_at(Vector3(0,1.70,0))
			var label: String = prefix+"_"+str(view)+"_"
			camera.size = 2.45
			camera.look_at(Vector3(0,0.95,0))
			apparatus(-1)
			for speed in [0.0,2.6,3.9]:
				athlete.walk(0.0,speed,growth)
				var name: String = "idle" if speed==0.0 else ("walk" if speed<3.0 else "run")
				for frame in range(24):
					for sub in range(2):
						athlete.position += Vector3.FORWARD*speed/60.0
						athlete.walk(1.0/60.0,speed,growth)
					camera.position.z = (0.0 if view==0 else -3.0)+athlete.position.z
					await capture(label+name+"_%02d"%frame)
				athlete.position = Vector3.ZERO
				camera.position.z = 0.0 if view==0 else -3.0
			# One continuous start, acceleration, turn, and stop preview.
			if shape==0.5:
				athlete.walk(0.0,0.0,growth)
				var pace: float = 0.0
				var camera_offset: Vector3 = camera.position
				for frame in range(185):
					for sub in range(2):
						var desired: float = 2.6 if frame<24 else (3.9 if frame<118 else 0.0)
						var heading: float = 0.0 if frame<36 else PI*0.5
						pace = Athlete.locomotion_speed(pace,desired,1.0/60.0)
						athlete.rotation.y = rotate_toward(athlete.rotation.y,heading,8.0/60.0)
						athlete.position += Vector3.FORWARD.rotated(Vector3.UP,athlete.rotation.y)*pace/60.0
						athlete.walk(1.0/60.0,pace,growth)
					camera.position = camera_offset+athlete.position
					await capture(label+"locomotion_%02d"%frame)
				athlete.position = Vector3.ZERO
				athlete.rotation = Vector3.ZERO
				camera.position = camera_offset
			for ex in [0,1,2,3,4,5,6,10,11,12,13,14,15,16,17,18,19,20,21]:
				var bar_ex: bool = ex in [0,2,3,4,5,10,11,12,13,17,18,19,20,21]
				camera.size = 3.80 if bar_ex else (2.65 if ex==16 else 2.50)
				camera.look_at(Vector3(0,1.85 if bar_ex else (1.05 if ex==16 else 0.70),0.45 if ex in [1,6,14,15] else 0.0))
				if ex==20:
					camera.look_at(Vector3(-1.22,1.60,0.80))
				apparatus(ex)
				for grip in range(3 if ex==0 else 1):
					athlete.walk(0.0,0.0,growth)
					if ex==21:
						for frame in range(9):
							athlete.pose(21,0.0,0.0,float(frame)/8.0,0.0,growth)
							await capture(label+"front_lever_pullup_entry_%02d"%frame)
					var count: int = 13 if ex>=10 or ex==2 else 9
					for frame in range(count):
						var p: float = float(frame)/float(count-1)
						athlete.pose(ex,p,0.0,1.0,60.0 if ex==6 else (15.0 if ex in [0,5] else 0.0),growth,grip)
						await capture(label+str(NAMES[ex])+"_"+str(grip)+"_%02d"%frame)
			# Real-time balance and grip loss from a difficult hold.
			apparatus(20)
			camera.size = 3.80
			camera.look_at(Vector3(-1.22,1.60,0.80))
			athlete.walk(0.0,0.0,growth)
			athlete.pose(20,1.0,0.0,1.0,0.0,growth)
			for frame in range(13):
				athlete.pose(20,1.0,0.0,0.92,0.0,growth,0,false,1.0,0.10)
				await capture(label+"flag_balance_%02d"%frame)
			for frame in range(13):
				athlete.slip_pose(float(frame)/12.0,growth)
				await capture(label+"flag_slip_%02d"%frame)
			apparatus(6)
			camera.size = 2.50
			camera.look_at(Vector3(0,0.70,0.45))
			for frame in range(5):
				athlete.pose(6,1.0-float(frame)/4.0,0.8,1.0,100.0,growth,0,true)
				await capture(label+"bench_fail_%02d"%frame)
			camera.size = 3.65
			camera.look_at(Vector3(0,1.75,0))
			apparatus(7)
			for turn in [PI,TAU]:
				athlete.pose(0,0.0,0.0,1.0,0.0,growth)
				for frame in range(13):
					var p: float = float(frame)/12.0
					athlete.position = Vector3(0,sin(p*PI)*0.50,sin(p*PI)*0.32)
					athlete.rotation.y = smoothstep(0.0,1.0,p)*turn
					athlete.airborne_pose(p,growth,turn>PI+0.1)
					await capture(label+"trick_"+str(int(rad_to_deg(turn)))+"_%02d"%frame)
				athlete.position = Vector3.ZERO
				athlete.rotation = Vector3.ZERO
			apparatus(-1)
			athlete.pose(0,0.0,0.0,1.0,0.0,growth)
			for frame in range(13):
				athlete.fall_pose(float(frame)/12.0,growth)
				await capture(label+"fall_%02d"%frame)
	print("Animation review frames saved: ",output)
	quit(0)


# Review every entry style from the actual skinned rig. Captures both mounting
# and the exact reverse path used by the dismount controller.
func mount_review() -> void:
	root.size=Vector2i(512,512)
	growth=[0.72,0.72,0.72,0.72,0.72,0.72]
	athlete.anatomical_model.apply_skin_quality(3,true)
	var labels: Dictionary={0:"pullup",5:"dips",6:"bench"}
	for ex in [0,5,6]:
		for style in range(4):
			athlete.position=Vector3.ZERO
			athlete.rotation=Vector3.ZERO
			athlete.walk(0.0,0.0,growth)
			apparatus(ex)
			if ex==6:
				athlete.bench_entry_style=style
			else:
				athlete.equipment_entry_style=style
			camera.size=3.35 if ex==0 else (2.65 if ex==5 else 2.55)
			camera.position=Vector3(3.65,1.85,-3.0) if ex!=6 else Vector3(3.25,1.65,-2.65)
			camera.look_at(Vector3(0,1.55,0.20) if ex==0 else (Vector3(0,0.95,0.18) if ex==5 else Vector3(0,0.82,0.24)))
			for frame in range(37):
				var progress:=float(frame)/36.0
				athlete.pose(ex,0.0,0.0,1.0,60.0 if ex==6 else 0.0,growth,0,false,progress,1.0/60.0,ex)
				if frame in [0,9,18,27,36]:
					await capture("mount_%s_s%d_%02d"%[labels[ex],style,frame])
			for frame in range(1,37):
				var progress:=1.0-float(frame)/36.0
				athlete.pose(ex,0.0,0.0,1.0,60.0 if ex==6 else 0.0,growth,0,false,progress,1.0/60.0,ex)
				if frame in [9,18,27,36]:
					await capture("mount_%s_s%d_exit_%02d"%[labels[ex],style,frame])
	print("Equipment mount/dismount review complete: 3 apparatuses x 4 styles")

# Native visual samples of a complete ascent and eccentric return, not
# isolated static targets. The underlying real mesh and weights are rendered.
func exercise_review() -> void:
	root.size=Vector2i(448,448)
	growth=[0.78,0.78,0.78,0.78,0.78,0.78]
	athlete.anatomical_model.apply_skin_quality(3,true)
	for ex in range(NAMES.size()):
		athlete.position=Vector3.ZERO
		athlete.rotation=Vector3.ZERO
		athlete.walk(0.0,0.0,growth)
		apparatus(ex)
		var bar_ex: bool=ex in [0,2,3,4,5,7,8,9,10,11,12,13,17,18,19,20,21]
		camera.size=3.65 if bar_ex else (2.65 if ex==16 else 2.45)
		camera.position=Vector3(4.0,2.0,-3.0)
		var focus:=Vector3(0,1.8 if bar_ex else (1.0 if ex==16 else 0.7),0.35 if ex in [1,6,14,15] else 0.0)
		if ex==20:
			focus=Vector3(-1.22,1.6,0.65)
		camera.look_at(focus)
		for frame in range(61):
			var t: float=float(frame)/60.0
			var p: float=0.5-0.5*cos(t*TAU) if ex not in [3,4,10,11,12,13,14,15,16,20] else smoothstep(0.0,0.65,t)
			if ex in [7,8]:
				if frame==0:
					athlete.pose(0,0.0,0.0,1.0,0.0,growth)
				athlete.position=Vector3(0,sin(t*PI)*0.46,sin(t*PI)*0.32)
				athlete.rotation.y=smoothstep(0.0,1.0,t)*(TAU if ex==8 else PI)
				athlete.airborne_pose(t,growth,ex==8)
			else:
				var kind: int=0 if ex==9 else ex
				athlete.pose(kind,0.0 if ex==9 else p,0.18*sin(t*TAU),0.97,65.0 if ex==6 else (15.0 if ex in [0,5] else 0.0),growth,0,false,1.0,1.0/60.0,ex)
			if frame in [0,15,30,45,60] or ex in [2,17,18,19]:
				await capture("pc_%02d_%s_%02d"%[ex,NAMES[ex],frame])
	print("Native exercise review: 22 exercises, 334 samples")
