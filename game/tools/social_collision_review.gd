extends SceneTree
# Real rig review for networked spectator emotions and sprint-impact recovery.
const Athlete=preload("res://athlete.gd")
const Remote=preload("res://remote_athlete.gd")
const Collision=preload("res://character_collision.gd")
var output: String
var stage: Node3D
var camera: Camera3D
var player: Athlete
var resident: Remote
var growth: Array=[0.72,0.72,0.72,0.72,0.72,0.72]

func _initialize() -> void:
	call_deferred("_run")

func block(at: Vector3,size: Vector3,color: Color) -> void:
	var mesh:=BoxMesh.new()
	mesh.size=size
	var instance:=MeshInstance3D.new()
	instance.mesh=mesh
	var material:=StandardMaterial3D.new()
	material.albedo_color=color
	instance.material_override=material
	stage.add_child(instance)
	instance.position=at

func capture(name: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	var image: Image=root.get_texture().get_image()
	if image==null or image.is_empty() or image.save_png(output.path_join(name+".png"))!=OK:
		push_error("Cannot capture "+name)
		quit(1)

func set_emotion(kind: String,left: float,time: float) -> void:
	resident.set_social({"phase":"social","social_kind":"watch","social_time":time,"social_duration":10.0,"arena_ring":1,"arena_seat":2,"arena_emote":kind,"arena_emote_left":left,"away":false},true)
	resident._process(1.0/30.0)

func _run() -> void:
	if DisplayServer.get_name()=="headless":
		push_error("Social/collision review requires xvfb rendering")
		quit(1)
		return
	output=ProjectSettings.globalize_path("user://social-collision-review")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			output=arg.trim_prefix("--output=")
	if not DirAccess.dir_exists_absolute(output) and DirAccess.make_dir_recursive_absolute(output)!=OK:
		push_error("Cannot create review output")
		quit(1)
		return
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.size=Vector2i(640,480)
	stage=Node3D.new()
	root.add_child(stage)
	var world:=WorldEnvironment.new()
	var env:=Environment.new()
	env.background_mode=Environment.BG_COLOR
	env.background_color=Color("#b7aaa0")
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color("#fff0df")
	env.ambient_light_energy=0.75
	world.environment=env
	stage.add_child(world)
	var sun:=DirectionalLight3D.new()
	stage.add_child(sun)
	sun.rotation_degrees=Vector3(-42,-28,0)
	sun.light_energy=1.15
	sun.shadow_enabled=true
	block(Vector3(0,-0.07,0),Vector3(14,0.14,14),Color("#51443d"))
	block(Vector3(0,2.65,-4.2),Vector3(14,5.3,0.18),Color("#8d6a5a"))
	for x in [-2.0,2.0]:
		block(Vector3(x,1.35,-1.3),Vector3(0.12,2.7,0.12),Color("#40302a"))
		block(Vector3(x,2.72,-1.3),Vector3(0.16,0.12,2.7),Color("#40302a"))
	for x in [-2.5,2.5]:
		block(Vector3(x,0.012,0),Vector3(0.025,0.012,7.0),Color("#d4c8bd"))
	player=Athlete.new()
	stage.add_child(player)
	player.position=Vector3(0,0,0.86)
	player.rotation.y=0.0
	player.set_height_cm(181)
	player.anatomical_model.apply_skin_quality(3,true)
	player.walk(0.0,0.0,growth)
	resident=Remote.new()
	stage.add_child(resident)
	resident.set_process(false)
	resident.npc_identity=3
	resident.set_npc_snapshot([0.0,0.0,-0.86,PI,0,0,0.0,0.0,1.0,0.0,0,0,0.0,growth,2,-1.0,0.0,0,0.0],"Пауэрлифтер","Наблюдает",true)
	resident.actor.set_height_cm(181)
	resident.actor.anatomical_model.apply_skin_quality(3,true)
	resident.actor.walk(0.0,0.0,growth)
	camera=Camera3D.new()
	stage.add_child(camera)
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.size=3.9
	camera.position=Vector3(3.55,2.15,3.55)
	camera.look_at(Vector3(0,1.05,0))
	camera.current=true
	await process_frame

	# Cheer -> clap -> neutral: each emotion switch is blended from the
	# currently displayed pose, not snapped to the next arm target.
	# Keep the entire NPC visible, including the feet, and capture every gesture.
	player.hide()
	camera.size=2.65
	camera.position=resident.position+Vector3(2.6,1.8,3.8)
	camera.look_at(resident.position+Vector3(0,0.95,0))
	var start_time:=0.0
	for kind in ["cheer","clap","raise","surprise","tense"]:
		for frame in range(67):
			var elapsed:=float(frame)/30.0
			set_emotion(kind,maxf(0.0,2.2-elapsed),start_time+elapsed)
			await capture("emotion_%s_%03d"%[kind,frame])
		start_time+=2.2
	for frame in range(18):
		var elapsed:=float(frame)/30.0
		set_emotion("",0.0,start_time+elapsed)
		await capture("emotion_neutral_%03d"%frame)

	# Use the same momentum rule as gameplay, then drive the actual rig's
	# position-based ragdoll and recovery sequence.
	player.show()
	camera.size=3.9
	camera.position=Vector3(3.55,2.15,3.55)
	camera.look_at(Vector3(0,1.05,0))
	var impact: Dictionary=Collision.resolve(95.0,35.0,65.0,35.0,3.9,1.0)
	if impact.result!="defender_falls":
		push_error("Review collision did not select the expected weaker target")
		quit(1)
		return
	var direction: Vector3=(resident.position-player.position).normalized()
	direction.y=0.0
	for frame in range(24):
		resident.actor.physical_fall_pose(float(frame)/23.0,growth,1.0/30.0,direction,bool(impact.heavy))
		await capture("collision_fall_%03d"%frame)
	for frame in range(12):
		resident.actor.physical_fall_pose(1.0,growth,1.0/30.0,direction,bool(impact.heavy))
		await capture("collision_settle_%03d"%frame)
	for frame in range(24):
		resident.actor.physical_getup_pose(float(frame)/23.0,growth)
		await capture("collision_getup_%03d"%frame)
	print("Emotion and collision review frames saved: ",output)
	quit(0)
