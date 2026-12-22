extends SceneTree
## Matched-camera native art proof, not a headless substitute or a game mode.
## Run on BOTH sampled revisions with exactly this harness and no personal save.
const Athlete=preload("res://athlete.gd")
const Game=preload("res://game.gd")
const M=preload("res://core/movement.gd")
const C=preload("res://body_composition.gd")
const P=preload("res://anatomical_physique.gd")
var world:Node3D
var cam:Camera3D
var failures:=0
var rows:Array=[]

func _initialize()->void:call_deferred("_run")

func capture(path:String)->void:
	for i in 4:await process_frame
	await RenderingServer.frame_post_draw
	var im:=root.get_texture().get_image()
	if im==null or im.is_empty() or im.save_png("art-review/"+path+".png")!=OK:
		failures+=1;push_error("Cannot capture "+path)

func setup_camera(y:float,size:float)->void:
	cam.position=Vector3(0,y,-6.0);cam.look_at(Vector3(0,y,0));cam.size=size

func pose(rows_now:Array,what:String)->void:
	for r in rows_now:
		var actor:Athlete=r.a;var growth:Array=r.g
		match what:
			"idle":actor.walk(0,0,growth)
			"squat":
				for f in 20:actor.pose(22,lerpf(1.0,0.14,float(f)/19.0),0,1.0,60.0,growth,0,false,1,1.0/60,22,1.09)
			"pull":
				for f in 20:actor.pose(0,lerpf(0.0,0.64,float(f)/19.0),0,1.0,15.0,growth,0,false,1,1.0/60,0,1.08)
		actor.anatomical_model.refresh_muscle_uniforms(true)

func _run()->void:
	if DisplayServer.get_name()=="headless":
		push_error("A real rendering backend is required");quit(2);return
	DirAccess.make_dir_recursive_absolute("art-review")
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.size=Vector2i(1280,720)
	world=Node3D.new();root.add_child(world)
	var node:=WorldEnvironment.new();var env:=Environment.new()
	env.background_mode=Environment.BG_COLOR;env.background_color=Color("#282d34")
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;env.ambient_light_color=Color("#d4ddeb");env.ambient_light_energy=0.55
	node.environment=env;world.add_child(node)
	cam=Camera3D.new();cam.projection=Camera3D.PROJECTION_ORTHOGONAL;cam.current=true;world.add_child(cam)
	for i in 2:
		var key:=DirectionalLight3D.new();world.add_child(key)
		key.rotation_degrees=Vector3(-34,-35 if i==0 else 135,0)
		key.light_energy=1.15 if i==0 else 0.65;key.light_color=Color("#fff0df") if i==0 else Color("#c4dcff")
	var game:=Game.new();game.physique=P.clean({"tone":3},game.growth)
	var stage_groups:=[ [0,1,2,3], [5,6,7,8] ]
	for group in 2:
		var id:=0
		for stage:int in stage_groups[group]:
			game.preview_stage=stage
			M.update_inspection(game,1.0)
			var g:Array=game.inspect_draw_growth.duplicate();var profile:Dictionary=game.inspect_draw_profile.duplicate(true)
			var actor:=Athlete.new();world.add_child(actor)
			actor.position.x=(float(id)-1.5)*0.94;id+=1
			actor.set_height_cm(178);actor.anatomical_model.apply_skin_quality(3,true);actor.anatomical_model.set_high_geometry(true)
			actor.anatomical_model.set_physique(profile,g);actor.walk(0,0,g)
			rows.append({"a":actor,"g":g,"kg":C.PREVIEW_KG[stage]})
			print("Art sample stage=",stage," kg=",C.PREVIEW_KG[stage]," fat=",profile.fat," growth=",g)
		for state:String in ["idle","squat","pull"]:
			pose(rows,state)
			setup_camera(1.0 if state=="idle" else (0.90 if state=="squat" else 2.03),2.21)
			for angle:int in ([0,45,90,180] if state=="idle" else [45,90]):
				for r in rows:r.a.rotation_degrees.y=angle
				await capture("grid_%s_%s_%03d"%[group,state,angle])
		for r in rows:r.a.queue_free()
		rows.clear()
		await process_frame
	# Exact owner's 115/130 kg pair: neutral 14% profiles, same stance and
	# 45-degree angle; additionally an untextured mesh to distinguish materials.
	for i in 2:
		var a:=Athlete.new();world.add_child(a)
		var u:float=[1.3,1.6][i];var g:Array=[u,u,u,u,u,u]
		a.position.x=(float(i)-0.5)*1.05
		a.anatomical_model.set_physique(P.clean({"tone":3,"fat":14.0},g),g)
		a.anatomical_model.apply_skin_quality(3,true);a.anatomical_model.set_high_geometry(true)
		a.walk(0,0,g);a.rotation_degrees.y=45
		rows.append({"a":a,"g":g})
	setup_camera(1.0,2.14);await capture("owner_045")
	setup_camera(1.30,1.20);await capture("owner_chest_skin")
	var plain:=StandardMaterial3D.new();plain.albedo_color=Color("#b09e8c");plain.roughness=0.85
	for r in rows:
		r.a.anatomical_model.body.set_surface_override_material(0,plain)
	await capture("owner_chest_plain")
	for r in rows:
		r.a.anatomical_model.body.set_surface_override_material(0,r.a.anatomical_model.material_slots[0])
		r.a.set_height_cm(195)
		r.a.rotation_degrees.y=26
	for fraction:float in [0.0,0.22,0.63,1.0,0.18,0.0]:
		for r in rows:
			for f in 12:r.a.pose(0,fraction,0,1.0,15.0,r.g,0,false,1,1.0/60,0,1.08)
		setup_camera(2.42,1.23)
		await capture("pull_elbow_%03d"%roundi(fraction*100))
	game.free()
	quit(0 if failures==0 else 1)
