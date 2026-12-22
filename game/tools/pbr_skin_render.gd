extends SceneTree
const Athlete=preload("res://athlete.gd")
var failures:=0
var actor: Athlete
var camera: Camera3D
var key: DirectionalLight3D
var rim: DirectionalLight3D
func _initialize() -> void:
	call_deferred("_run")
func capture(name: String) -> void:
	for i in range(4):
		await process_frame
	await RenderingServer.frame_post_draw
	var img:=root.get_texture().get_image()
	if img==null or img.is_empty() or img.save_png("ultimate-preview/"+name+".png")!=OK:
		failures+=1
		push_error("PBR capture failed "+name)
func set_shape(amount: float,tone: int=3,wet: float=0.0) -> void:
	var g: Array=[amount,amount,amount,amount,amount,amount]
	actor.walk(0.0,0.0,g)
	actor.anatomical_model.set_physique({"tone":tone,"fat":14.0},g)
	actor.anatomical_model.set_physiology([wet,wet,wet,wet,wet,wet],wet)
	actor.anatomical_model.set_visual_pump(wet*0.75)
	actor.anatomical_model.refresh_muscle_uniforms(true)
# Opt in with -- --workout-review: compare exactly the same body, camera
# and lighting. Load and recovery go through the gameplay pump equations.
func capture_workout_series() -> void:
	const P=preload("res://anatomical_physique.gd")
	var m=actor.anatomical_model
	var local:=P.zero6()
	set_shape(0.45)
	actor.set_gait_fatigue(0.0)
	await capture("workout_rest")
	P.charge(local,[0.,0.,0.,1.,0.,0.],5.0)
	m.set_physiology(local,0.0)
	m.refresh_muscle_uniforms(true)
	await capture("workout_flexors")
	actor.set_gait_fatigue(0.90)
	m.set_physiology(local,0.85)
	m.refresh_muscle_uniforms(true)
	await capture("workout_fatigue_wet")
	P.decay(local,130.0)
	actor.set_gait_fatigue(0.15)
	m.set_physiology(local,0.10)
	m.refresh_muscle_uniforms(true)
	await capture("workout_recovery")
	actor.set_gait_fatigue(0.0)

func _run() -> void:
	if RenderingServer.get_current_rendering_method()!="forward_plus":
		push_error("Expected real Forward+ for SSS")
		quit(1)
		return
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.min_size=Vector2i.ZERO
	root.size=Vector2i(800,800)
	var world:=Node3D.new()
	root.add_child(world)
	var environment:=WorldEnvironment.new()
	var env:=Environment.new()
	env.background_mode=Environment.BG_COLOR
	env.background_color=Color("#35383e")
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color("#e2e8ef")
	env.ambient_light_energy=0.40
	environment.environment=env
	world.add_child(environment)
	key=DirectionalLight3D.new()
	world.add_child(key)
	key.rotation_degrees=Vector3(-32,-32,0)
	key.light_color=Color("#fff0e4")
	key.light_energy=1.35
	key.shadow_enabled=true
	rim=DirectionalLight3D.new()
	world.add_child(rim)
	rim.rotation_degrees=Vector3(-17,145,0)
	rim.light_color=Color("#fff0e8")
	rim.light_energy=0.75
	actor=Athlete.new()
	world.add_child(actor)
	actor.anatomical_model.apply_skin_quality(3,true)
	actor.anatomical_model.set_high_geometry(true)
	camera=Camera3D.new()
	world.add_child(camera)
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.size=1.45
	camera.position=Vector3(0.5,1.28,-3.0)
	camera.look_at(Vector3(0,1.25,0))
	camera.current=true
	if OS.get_cmdline_user_args().has("--workout-review"):
		await capture_workout_series()
	set_shape(1.3)
	await capture("skin_115_dry")
	set_shape(1.6)
	await capture("skin_130_dry")
	set_shape(1.6,3,0.85)
	await capture("skin_130_wet")
	set_shape(1.6)
	camera.size=0.34
	camera.position=Vector3(0.30,1.64,-1.0)
	camera.look_at(Vector3(0,1.64,0))
	await capture("skin_face_front")
	key.light_energy=0.15
	rim.light_energy=2.0
	await capture("skin_face_backlight")
	key.light_energy=1.35
	rim.light_energy=0.75
	set_shape(1.6,7)
	await capture("skin_face_dark")
	# Inspect skin microrelief on actual hero-scale regions, not only the face.
	set_shape(1.6,3,0.35)
	camera.size=0.36
	camera.position=Vector3(0.20,1.31,-0.95)
	camera.look_at(Vector3(0.10,1.31,0.0))
	await capture("skin_pec_close")
	camera.position=Vector3(0.30,1.23,-0.85)
	camera.look_at(Vector3(0.30,1.23,0.0))
	await capture("skin_arm_close")
	print("Forward+ PBR skin render failures: ",failures)
	quit(0 if failures==0 else 1)
