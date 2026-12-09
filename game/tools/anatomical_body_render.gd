extends SceneTree
const Athlete=preload("res://athlete.gd")
const P=preload("res://anatomical_physique.gd")
func _initialize() -> void:
	call_deferred("_run")
func capture(path: String) -> void:
	for i in range(8):
		await process_frame
	await RenderingServer.frame_post_draw
	var image:=root.get_texture().get_image()
	if image.is_empty() or image.save_png(path)!=OK:
		push_error("Cannot save anatomy render")
func _run() -> void:
	root.size=Vector2i(1200,720)
	var world:=Node3D.new()
	root.add_child(world)
	var env:=WorldEnvironment.new()
	var e:=Environment.new()
	e.background_mode=Environment.BG_COLOR
	e.background_color=Color("#252a31")
	e.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color=Color("#d4ddeb")
	e.ambient_light_energy=0.55
	env.environment=e
	world.add_child(env)
	var camera:=Camera3D.new()
	world.add_child(camera)
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.size=4.8
	camera.position=Vector3(0,1.17,-6.0)
	camera.look_at(Vector3(0,1.10,0))
	camera.current=true
	for i in range(2):
		var l:=DirectionalLight3D.new()
		world.add_child(l)
		l.rotation_degrees=Vector3(-34,-35 if i==0 else 135,0)
		l.light_energy=1.15 if i==0 else 0.65
		l.light_color=Color("#fff0df") if i==0 else Color("#c4dcff")
	var actors: Array=[]
	for i in range(8):
		var a:=Athlete.new()
		world.add_child(a)
		a.position=Vector3((i%4-1.5)*1.12,2.1 if i<4 else 0,0)
		var g: Array=[0.7,0.7,0.65,0.7,0.7,0.55]
		a.walk(0.0,0.0,g)
		var p:=P.clean({},g)
		p.tone=i
		p.fat=11.0+float(i%3)*4.0
		a.anatomical_model.set_physique(p,g)
		a.anatomical_model.apply_skin_quality(3,true)
		a.anatomical_model.set_high_geometry(true)
		actors.append(a)
	camera.position.y=2.0
	camera.look_at(Vector3(0,2.0,0))
	await capture("anatomy-preview/tones.png")
	for a in actors:
		a.queue_free()
	await process_frame
	var g: Array=[0.8,0.65,0.75,0.85,0.7,0.65]
	camera.position=Vector3(0,1.85,-6)
	camera.look_at(Vector3(0,1.85,0))
	camera.size=3.6
	for i in range(3):
		var a:=Athlete.new()
		world.add_child(a)
		a.position.x=(i-1)*1.25
		var p:=P.clean({},g)
		p.tone=2+i
		p.fat=11.0
		a.anatomical_model.set_physique(p,g)
		a.anatomical_model.set_physiology([0.85,0.0,0.25,0.9,0.0,0.5],0.7)
		a.anatomical_model.apply_skin_quality(3,true)
		a.anatomical_model.set_high_geometry(true)
		for frame in range(45):
			a.pose(0,float(i)*0.5,0.0,1.0,20.0,g)
		a.anatomical_model.refresh_muscle_uniforms(true)
	await capture("anatomy-preview/pullup.png")
	for node in world.get_children():
		if node is Athlete:
			node.queue_free()
	await process_frame
	camera.size=2.35
	camera.position=Vector3(0,1.0,-6)
	camera.look_at(Vector3(0,1.0,0))
	for i in range(3):
		var a:=Athlete.new()
		world.add_child(a)
		a.position.x=(i-1)*1.05
		a.set_height_cm([167,178,190][i])
		var elite: Array=[1.6,1.6,1.6,1.6,1.6,1.6]
		var p:=P.clean({},elite)
		p.fat=11.0
		a.anatomical_model.set_physique(p,elite)
		a.anatomical_model.apply_skin_quality(3,true)
		a.anatomical_model.set_high_geometry(true)
		a.walk(0.0,0.0,elite)
	await capture("anatomy-preview/130kg_height_comparison.png")
	for node in world.get_children():
		if node is Athlete:
			node.queue_free()
	await process_frame
	actors.clear()
	camera.size=2.65
	for i in range(3):
		var a:=Athlete.new()
		world.add_child(a)
		a.position.x=(i-1)*1.45
		var amount: float=[1.0,1.3,1.6][i]
		var stage: Array=[amount,amount,amount,amount,amount,amount]
		var profile:=P.clean({"fat":14.0,"tone":3},stage)
		a.anatomical_model.set_physique(profile,stage)
		a.anatomical_model.apply_skin_quality(3,true)
		a.anatomical_model.set_high_geometry(true)
		a.walk(0.0,0.0,stage)
		actors.append(a)
	for angle in [0,45,90,180]:
		for a in actors:
			a.rotation_degrees.y=float(angle)
		await capture("anatomy-preview/heavy_100_115_130_%03d.png"%angle)
	# Compare the actual silhouettes of three equally weighted athletes with
	# different lower-body training. No changes to lighting/camera per actor.
	for a in actors:
		a.queue_free()
	await process_frame
	actors.clear()
	camera.size=2.65
	var equal_growth: Array=[1.0,1.0,1.0,1.0,1.0,1.0]
	for i in range(3):
		var a:=Athlete.new()
		world.add_child(a)
		a.position.x=(i-1)*1.45
		var profile:=P.clean({"fat":12.0,"tone":3},equal_growth)
		for j in range(5,9):
			profile.groups[j]=[0.0,0.8,1.6][i]
		a.anatomical_model.set_physique(profile,equal_growth)
		a.anatomical_model.apply_skin_quality(3,true)
		a.anatomical_model.set_high_geometry(true)
		a.walk(0.0,0.0,equal_growth)
		actors.append(a)
	for angle in [0,90,180]:
		for a in actors:
			a.rotation_degrees.y=float(angle)
		await capture("anatomy-preview/independent_legs_%03d.png"%angle)
	quit(0)
