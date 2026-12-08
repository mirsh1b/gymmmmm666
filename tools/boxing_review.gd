extends SceneTree
const Athlete=preload("res://athlete.gd")
const F=preload("res://combat_fighter.gd")
const P=preload("res://combat_animation.gd")
const KO=preload("res://combat_knockout.gd")
const FaceDamage=preload("res://face_damage.gd")
var output: String
var capture_failed: bool=false
func _initialize() -> void:
	call_deferred("_run")
func capture(name: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	var im: Image=root.get_texture().get_image()
	if im==null or im.is_empty() or im.save_png(output.path_join(name+".png"))!=OK:
		push_error("Cannot save "+name)
		capture_failed=true
# Short, actual rendering pass for native PC review of the revised solver.
func polish_review(actor: Athlete,f: F,shape: Array) -> bool:
	for id in range(5):
		f.configure({})
		f.configure_visual({},id)
		if actor.has_meta("combat_ragdoll"):
			actor.remove_meta("combat_ragdoll")
		actor.motion_mode=-1
		actor.walk(0.0,0.0,shape)
		for frame in range(30):
			P.pose(actor,f,shape,float(frame)/60.0,0.0,1.0/60.0,1.0,0.0)
		await capture("personal_style_%d"%id)
	f.configure({})
	actor.remove_meta("combat_ragdoll")
	actor.motion_mode=-1
	actor.walk(0.0,0.0,shape)
	for frame in range(30):
		P.pose(actor,f,shape,0.3,0.0,1.0/60.0,1.0,0.0)
	await capture("fresh_stance")
	f.stamina=0.0
	for frame in range(45):
		P.pose(actor,f,shape,0.3+float(frame)/60.0,0.0,1.0/60.0,1.0,0.0)
	await capture("fatigued_stance")
	var rag=actor.get_meta("combat_ragdoll",null)
	if rag==null or rag.points.size()!=15:
		push_error("Active rig unavailable for native polish review")
		return false
	f.ko_source=actor.last_pose.duplicate(true)
	f.knockdown(true)
	rag.impact(Vector3(0.65,0,1).normalized(),25.0,true,false,Vector3(actor.last_pose.head))
	rag.release(Vector3(0.65,0,1),true)
	for frame in range(100):
		P.pose(actor,f,shape,float(frame)/60.0,0.0,1.0/60.0,1.0,0.0)
		if frame in [12,35,99]:
			await capture("physical_fall_%02d"%frame)
	f.state=F.GETUP
	f.duration=F.GETUP_TIME
	for frame in range(64):
		f.age=minf(f.duration,float(frame)/60.0)
		P.pose(actor,f,shape,2.0+float(frame)/60.0,0.0,1.0/60.0,1.0,0.0)
		if frame in [20,62]:
			await capture("physical_recovery_%02d"%frame)
	print("Native combat polish review complete")
	return not capture_failed

func _run() -> void:
	output=ProjectSettings.globalize_path("user://boxing-review")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			output=arg.trim_prefix("--output=")
	DirAccess.make_dir_recursive_absolute(output)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.min_size=Vector2i.ZERO
	root.size=Vector2i(640,640)
	var stage:=Node3D.new()
	root.add_child(stage)
	var world:=WorldEnvironment.new()
	var env:=Environment.new()
	env.background_mode=Environment.BG_COLOR
	env.background_color=Color("#39434d")
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color("#d6e4ef")
	env.ambient_light_energy=0.64
	world.environment=env
	stage.add_child(world)
	var sun:=DirectionalLight3D.new()
	stage.add_child(sun)
	sun.rotation_degrees=Vector3(-35,-38,0)
	sun.light_energy=1.35
	sun.shadow_enabled=true
	var floor_node:=MeshInstance3D.new()
	var mesh:=BoxMesh.new()
	mesh.size=Vector3(8,0.1,8)
	floor_node.mesh=mesh
	floor_node.position.y=-0.05
	var mat:=StandardMaterial3D.new()
	mat.albedo_color=Color("#53595c")
	floor_node.material_override=mat
	stage.add_child(floor_node)
	var actor:=Athlete.new()
	stage.add_child(actor)
	var cam:=Camera3D.new()
	stage.add_child(cam)
	cam.projection=Camera3D.PROJECTION_ORTHOGONAL
	cam.size=2.35
	cam.position=Vector3(2.5,1.35,-3.3)
	cam.look_at(Vector3(0,0.93,0))
	cam.current=true
	var f:=F.new()
	var shape: Array=[0.7,0.7,0.7,0.7,0.7,0.7]
	if "--polish-only" in OS.get_cmdline_user_args():
		var ok: bool=await polish_review(actor,f,shape)
		quit(0 if ok else 1)
		return
	for action in [F.QUICK,F.HEAVY,F.DODGE,F.STAGGER]:
		f.configure({})
		actor.walk(0.0,0.0,shape)
		if action==F.STAGGER:
			f.receive(22.0,true)
			P.react(actor,-1.0,true,false)
		else:
			f.begin(action)
		for frame in range(19):
			f.age=f.duration*float(frame)/18.0
			if action==F.DODGE:
				actor.position.x+=0.012
			P.pose(actor,f,shape,float(frame)/30.0,1.0 if action==F.DODGE else 0.0,1.0/30.0,1.0,0.0)
			await capture("%d_%02d"%[action,frame])
		actor.position=Vector3.ZERO
	for heavy in [false,true]:
		f.configure({})
		P.pose(actor,f,shape,0.0,0.0,1.0/30.0,1.0,0.0)
		f.ko_source=actor.last_pose.duplicate(true)
		f.state=F.KO
		f.ko_heavy=heavy
		for frame in range(25):
			KO.pose(actor,f,shape,KO.DURATION*float(frame)/24.0)
			await capture("ko_%d_%02d"%[int(heavy),frame])
	actor.remove_meta("combat_ragdoll")
	actor.walk(0.0,0.0,shape)
	actor.anatomical_model.set_hairstyle(0)
	cam.size=0.46
	cam.position=Vector3(0,1.68,-2.0)
	cam.look_at(Vector3(0,1.66,0))
	actor.anatomical_model.set_face_damage([])
	await capture("face_0_clean")
	var damaged: Array=FaceDamage.hit([],0,22.0,"hit")
	actor.anatomical_model.set_face_damage(damaged)
	await capture("face_1_hit")
	for zone in [0,1,2,3]:
		damaged=FaceDamage.hit(damaged,zone,35.0,"ko" if zone==2 else "hit")
	actor.anatomical_model.set_face_damage(damaged)
	await capture("face_2_accumulated")
	actor.anatomical_model.set_injury_blood_visible(false)
	await capture("face_3_blood_off")
	actor.anatomical_model.set_injury_blood_visible(true)
	actor.anatomical_model.set_face_damage(FaceDamage.recover(damaged,140.0))
	await capture("face_4_recovered")
	print("Boxing review complete")
	quit(1 if capture_failed else 0)
