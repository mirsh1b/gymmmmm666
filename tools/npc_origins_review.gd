extends SceneTree
# Actual Godot portraits, one fixed camera/lighting setup for every resident.
const Athlete = preload("res://athlete.gd")
const Crowd = preload("res://npc_crowd.gd")
const Train = preload("res://npc_training.gd")
const Origins = preload("res://npc_origins.gd")
const Cosmetics = preload("res://cosmetic_catalog.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	if DisplayServer.get_name()=="headless":
		quit(1)
		return
	var output: String=ProjectSettings.globalize_path("user://npc-origins-review")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			output=arg.trim_prefix("--output=")
	if DirAccess.make_dir_recursive_absolute(output)!=OK:
		quit(1)
		return
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.min_size=Vector2i.ZERO
	root.size=Vector2i(360,440)
	var stage := Node3D.new()
	root.add_child(stage)
	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode=Environment.BG_COLOR
	env.background_color=Color("#dce2e7")
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color.WHITE
	env.ambient_light_energy=0.8
	world.environment=env
	stage.add_child(world)
	var sun := DirectionalLight3D.new()
	stage.add_child(sun)
	sun.rotation_degrees=Vector3(-45,-35,0)
	sun.light_energy=1.2
	sun.shadow_enabled=true
	var ground := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size=Vector3(10,0.10,10)
	ground.mesh=mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color=Color("#b1bbc2")
	ground.material_override=mat
	stage.add_child(ground)
	ground.position.y=-0.055
	var camera := Camera3D.new()
	stage.add_child(camera)
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.size=2.20
	camera.position=Vector3(1.55,1.42,-4.0)
	camera.look_at(Vector3(0,0.90,0))
	camera.current=true
	var athlete := Athlete.new()
	stage.add_child(athlete)
	if not athlete.anatomical_model.loaded:
		quit(1)
		return
	var crowd := Crowd.new()
	crowd.become_authority([])
	var metadata: Array=[]
	for i in range(crowd.profiles.size()):
		var p: Dictionary=crowd.profiles[i]
		athlete.anatomical_model.set_npc_face(i)
		athlete.anatomical_model.set_hairstyle(int(p.hair))
		athlete.anatomical_model.set_outfit(Cosmetics.npc_outfit(p))
		athlete.idle_clock=0.0
		athlete.set_height_cm(p.get("height_cm",178))
		athlete.walk(0.0,0.0,p.growth)
		await process_frame
		await RenderingServer.frame_post_draw
		var image: Image=root.get_texture().get_image()
		if image==null or image.is_empty() or image.save_png(output.path_join("npc_%02d.png"%i))!=OK:
			push_error("Cannot capture NPC %d"%i)
			quit(1)
			return
		camera.size=0.36
		camera.position=athlete.to_global(Vector3(0.19,1.68,-1.0))
		camera.look_at(athlete.to_global(Vector3(0,1.66,-0.05)))
		await process_frame
		await RenderingServer.frame_post_draw
		var face_image: Image=root.get_texture().get_image()
		if face_image==null or face_image.is_empty() or face_image.save_png(output.path_join("face_%02d.png"%i))!=OK:
			push_error("Cannot capture face %d"%i)
			quit(1)
			return
		camera.size=2.20
		camera.position=Vector3(1.55,1.42,-4.0)
		camera.look_at(Vector3(0,0.90,0))
		metadata.append({"slot":i,"name":p.name,"role":p.get("role",Train.STYLES[int(p.style)]),"mass":Train.mass(p),"height_cm":p.get("height_cm",178),"growth":p.growth,"bio":Origins.biography(p)})
	athlete.anatomical_model.set_npc_face(-1)
	# Controlled same-height before/after, with the same muscles and lighting.
	camera.position=Vector3(0,1.42,-4.0)
	camera.look_at(Vector3(0,0.90,0))
	athlete.anatomical_model.set_hairstyle(2)
	athlete.anatomical_model.set_outfit([0,0,0,0])
	var comparison: Array=[0.40,0.40,0.40,0.40,0.40,0.40]
	athlete.anatomical_model.set_physique({},comparison)
	for view in range(2):
		if view==1:
			camera.position=Vector3(2.6,1.42,-3.3)
			camera.look_at(Vector3(0,0.90,0))
		for sample in range(3):
			athlete.set_height_cm(167 if sample==0 else 195)
			athlete.anatomical_model.set_frame_breadth(0.0 if sample==1 else Athlete.Genetics.frame_breadth(athlete.height_cm))
			athlete.idle_clock=0.0
			athlete.walk(0.0,0.0,comparison)
			await process_frame
			await RenderingServer.frame_post_draw
			var shot: Image=root.get_texture().get_image()
			if shot==null or shot.is_empty() or shot.save_png(output.path_join("frame_%d_%d.png"%[view,sample]))!=OK:
				push_error("Cannot capture frame comparison")
				quit(1)
				return
	var file:=FileAccess.open(output.path_join("roster.json"),FileAccess.WRITE)
	if file==null:
		quit(1)
		return
	file.store_string(JSON.stringify(metadata))
	file.close()
	crowd.free()
	print("Rendered ",metadata.size()," real NPC models")
	quit(0)
