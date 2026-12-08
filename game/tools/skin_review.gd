extends SceneTree
const Athlete = preload("res://athlete.gd")
var athlete: Athlete
var camera: Camera3D
var output: String
func _initialize() -> void:
	call_deferred("_run")
func capture(name: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	if img==null or img.is_empty() or img.save_png(output.path_join(name+".png"))!=OK:
		push_error("Cannot capture "+name)
		quit(1)
func _run() -> void:
	output = ProjectSettings.globalize_path("user://skin-review")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			output = arg.trim_prefix("--output=")
	DirAccess.make_dir_recursive_absolute(output)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.min_size = Vector2i.ZERO
	root.size = Vector2i(960,960)
	var stage := Node3D.new()
	root.add_child(stage)
	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#404951")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#d6e4ef")
	env.ambient_light_energy = 0.54
	world.environment = env
	stage.add_child(world)
	var sun := DirectionalLight3D.new()
	stage.add_child(sun)
	sun.rotation_degrees = Vector3(-35,-38,0)
	sun.light_energy = 1.44
	sun.light_color = Color("#ffe4c5")
	sun.shadow_enabled = true
	athlete = Athlete.new()
	stage.add_child(athlete)
	camera = Camera3D.new()
	stage.add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 1.47
	camera.current = true
	for shape in [0.0,0.5,1.0,1.3,1.6]:
		var growth: Array = [shape,shape,shape,shape,shape,shape]
		athlete.walk(0.0,0.0,growth)
		athlete.anatomical_model.set_physique({},growth)
		athlete.anatomical_model.set_physiology([0,0,0,0,0,0],0.0)
		for detail in [0,2,3]:
			athlete.anatomical_model.apply_skin_quality(detail,detail>0)
			athlete.anatomical_model.set_visual_pump(0.0)
			for view in range(3):
				camera.position = [Vector3(0,1.25,-3),Vector3(2.2,1.25,-3),Vector3(0,1.25,3)][view]
				camera.look_at(Vector3(0,1.20,0))
				await capture("%d_%d_%d"%[int(shape*100),detail,view])
		athlete.anatomical_model.set_visual_pump(0.8)
		athlete.anatomical_model.set_physiology([0.6,0.6,0.6,0.6,0.6,0.6],0.85)
		camera.position = Vector3(0,1.25,-3)
		camera.look_at(Vector3(0,1.20,0))
		await capture("%d_pump"%int(shape*100))
	# Face and ear close-ups under a backlight for SSS verification.
	var heavy: Array=[1.6,1.6,1.6,1.6,1.6,1.6]
	athlete.anatomical_model.apply_skin_quality(3,true)
	athlete.anatomical_model.set_physiology([0,0,0,0,0,0],0.0)
	athlete.anatomical_model.set_visual_pump(0.0)
	camera.size=0.38
	camera.position=Vector3(0.24,1.66,-1.0)
	camera.look_at(Vector3(0,1.64,0))
	for tone in [0,3,7]:
		athlete.anatomical_model.set_physique({"tone":tone,"fat":14.0},heavy)
		await capture("face_tone_%d"%tone)
	sun.rotation_degrees=Vector3(-18,145,0)
	await capture("face_backlight")
	print("Skin review complete")
	quit(0)
