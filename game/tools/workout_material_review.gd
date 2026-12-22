extends "res://tools/pbr_skin_render.gd"
## Matched captures: same script is executed against the baseline and candidate
## runtime. All conditions use one real skinned actor, gameplay pump and decay.
const Physiology=preload("res://anatomical_physique.gd")
const PROFILES={"novice":[0.27,20.0,2],"lean":[0.83,11.5,5],"power":[1.30,21.0,4]}
var images_saved:=0
var overview_position:=Vector3(0.5,1.28,-3.0)
var overview_target:=Vector3(0,1.25,0)

func shot(tag: String) -> void:
	await capture(tag)
	images_saved+=1

func view_at(pos: Vector3, target: Vector3, ortho_size: float) -> void:
	camera.size=ortho_size
	camera.position=pos
	camera.look_at(target,Vector3.UP)

func paired_stage(profile: String, stage: String) -> void:
	view_at(overview_position,overview_target,1.45)
	await shot(profile+"_"+stage)
	if profile=="lean":
		view_at(Vector3(0.30,1.23,-0.85),Vector3(0.30,1.23,0),0.36)
		await shot(profile+"_arm_"+stage)
		view_at(Vector3(0.20,1.31,-0.95),Vector3(0.10,1.31,0),0.36)
		await shot(profile+"_chest_"+stage)

func _run() -> void:
	if RenderingServer.get_current_rendering_method()!="forward_plus" or DisplayServer.get_name()=="headless":
		push_error("A real Forward+ graphics context is required")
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
	var m=actor.anatomical_model
	# The comparison is about body material, not two randomly timed blinks.
	m.head_accessories.set_process(false)
	if m.shared_skin_microdetail!=null and m.shared_skin_microdetail.get_image()==null:
		await m.shared_skin_microdetail.changed
	for key_name in PROFILES:
		var profile: Array=PROFILES[key_name]
		var growth: Array=[]
		growth.resize(6);growth.fill(float(profile[0]))
		actor.walk(0.0,0.0,growth)
		m.set_physique(Physiology.clean({"fat":profile[1],"tone":profile[2]},growth),growth)
		var dose:=Physiology.zero6()
		actor.set_gait_fatigue(0.0)
		m.set_physiology(dose,0.0);m.refresh_muscle_uniforms(true)
		await paired_stage(key_name,"rest")
		Physiology.charge(dose,[0.,0.,0.,1.,0.,0.],5.0)
		m.set_physiology(dose,0.0);m.refresh_muscle_uniforms(true)
		await paired_stage(key_name,"flexors")
		actor.set_gait_fatigue(0.88)
		m.set_physiology(dose,0.87);m.refresh_muscle_uniforms(true)
		await paired_stage(key_name,"sweat")
		Physiology.decay(dose,130.0)
		actor.set_gait_fatigue(0.15)
		m.set_physiology(dose,0.10);m.refresh_muscle_uniforms(true)
		await paired_stage(key_name,"recovery")
	print("Matched native workout review: ",images_saved," images; failures=",failures)
	quit(1 if failures>0 or images_saved!=20 else 0)
