extends SceneTree
# Controlled render A/B: same skeleton, mesh, camera, light and pose.
const Athlete=preload("res://athlete.gd")
const Physique=preload("res://anatomical_physique.gd")
var failures:=0
func _initialize() -> void:
	call_deferred("_run")
func check(ok: bool,msg: String) -> void:
	if not ok:
		failures+=1
		push_error(msg)
func capture(path: String) -> Image:
	for frame in range(5):
		await process_frame
	await RenderingServer.frame_post_draw
	var img:=root.get_texture().get_image()
	check(not img.is_empty() and img.save_png("ultimate-preview/"+path+".png")==OK,"Could not save "+path)
	return img
func difference(a: Image,b: Image) -> float:
	if a.is_empty() or b.is_empty() or a.get_size()!=b.get_size():
		return 0.0
	var sum:=0.0
	for y in range(0,a.get_height(),3):
		for x in range(0,a.get_width(),3):
			var c: Color=a.get_pixel(x,y)
			var d: Color=b.get_pixel(x,y)
			sum+=absf(c.r-d.r)+absf(c.g-d.g)+absf(c.b-d.b)
	return sum/float(ceili(float(a.get_height())/3.0)*ceili(float(a.get_width())/3.0)*3)
# Toggle only the new core relief. Same skin, pose, camera and lighting.
func core_pair(material: ShaderMaterial,tag: String) -> float:
	material.set_shader_parameter("core_refinement",false)
	var before: Image=await capture("core_"+tag+"_before")
	material.set_shader_parameter("core_refinement",true)
	var after: Image=await capture("core_"+tag+"_after")
	var delta: float=difference(before,after)
	print("CORE_AB ",tag," delta=",delta)
	return delta

func review_core(a: Athlete,camera: Camera3D) -> void:
	var model=a.anatomical_model
	var material: ShaderMaterial=model.material_slots[0]
	camera.size=0.78
	camera.position=Vector3(1.3,1.17,-4)
	camera.look_at(Vector3(0,1.17,0))
	var lean_delta: float=0.0
	for level in [1.0,1.3,1.6]:
		var growth: Array=[level,level,level,level,level,level]
		a.walk(0.0,0.0,growth)
		var profile: Dictionary=Physique.clean({},growth)
		profile.fat=9.0
		model.set_physique(profile,growth)
		material.set_shader_parameter("body_fat",profile.fat)
		model.set_physiology(Physique.zero6(),0.0)
		model.refresh_muscle_uniforms(true)
		var tag: String=str(roundi(Physique.Balance.body_mass(growth)))
		lean_delta=await core_pair(material,tag)
		check(lean_delta>0.000002,"Core relief must visibly affect trained "+tag+" kg physique")
	# Same final weight, pose and camera; higher fat hides the new relief.
	var heavy: Array=[1.6,1.6,1.6,1.6,1.6,1.6]
	var soft_profile: Dictionary=Physique.clean({},heavy)
	soft_profile.fat=28.0
	model.set_physique(soft_profile,heavy)
	# Exercise the dormant diagnostic range directly, never via save data.
	material.set_shader_parameter("body_fat",soft_profile.fat)
	model.refresh_muscle_uniforms(true)
	var soft_delta: float=await core_pair(material,"130_soft")
	check(soft_delta<lean_delta,"Body fat must suppress the extra abdominal relief")
	soft_profile.fat=9.0
	model.set_physique(soft_profile,heavy)
	material.set_shader_parameter("body_fat",soft_profile.fat)
	model.refresh_muscle_uniforms(true)
	camera.position=Vector3(0,1.17,4)
	camera.look_at(Vector3(0,1.17,0))
	var rear_delta: float=await core_pair(material,"130_back")
	print("Rear core delta (includes indirect shadow changes)=",rear_delta)

func review_polish(a: Athlete,camera: Camera3D) -> void:
	var model=a.anatomical_model
	var material: ShaderMaterial=model.material_slots[0]
	var growth: Array=[1.6,1.6,1.6,1.6,1.6,1.6]
	var profile:=Physique.clean({"fat":9.0},growth)
	model.set_physique(profile,growth)
	material.set_shader_parameter("body_fat",profile.fat)
	model.set_physiology(Physique.zero6(),0.0)
	a.walk(0.0,0.0,growth)
	model.refresh_muscle_uniforms(true)
	camera.size=2.1
	for angle in [0,45,90,180]:
		var direction:=Vector3(0,0,-1).rotated(Vector3.UP,deg_to_rad(float(angle)))
		camera.position=Vector3(0,1.05,0)+direction*4.0
		camera.look_at(Vector3(0,1.05,0))
		material.set_shader_parameter("sculpt_polish",false)
		var before: Image=await capture("polish_%03d_before"%angle)
		material.set_shader_parameter("sculpt_polish",true)
		var after: Image=await capture("polish_%03d_after"%angle)
		var delta: float=difference(before,after)
		print("SCULPT_POLISH angle=",angle," pixel_delta=",delta)
		check(delta>0.000001,"Regional polish is visible at angle "+str(angle))

func _run() -> void:
	check(RenderingServer.get_current_rendering_method()=="forward_plus","Native renderer required")
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.min_size=Vector2i.ZERO
	root.size=Vector2i(640,720)
	DirAccess.make_dir_recursive_absolute("ultimate-preview")
	var stage:=Node3D.new()
	root.add_child(stage)
	var world:=WorldEnvironment.new()
	var env:=Environment.new()
	env.background_mode=Environment.BG_COLOR
	env.background_color=Color("#282c35")
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color("#dce4ef")
	env.ambient_light_energy=0.42
	world.environment=env
	stage.add_child(world)
	var sun:=DirectionalLight3D.new()
	stage.add_child(sun)
	sun.rotation_degrees=Vector3(-35,-42,0)
	sun.light_energy=1.35
	sun.shadow_enabled=true
	var rim:=DirectionalLight3D.new()
	stage.add_child(rim)
	rim.rotation_degrees=Vector3(-22,140,0)
	rim.light_energy=0.65
	var camera:=Camera3D.new()
	stage.add_child(camera)
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.size=1.25
	camera.position=Vector3(0,1.22,-4)
	camera.look_at(Vector3(0,1.22,0))
	camera.current=true
	var a:=Athlete.new()
	stage.add_child(a)
	var growth: Array=[1.15,1.18,1.13,1.12,1.09,0.96]
	a.walk(0.0,0.0,growth)
	var model=a.anatomical_model
	var profile:=Physique.clean({},growth)
	profile.fat=9.0
	model.set_physique(profile,growth)
	model.apply_skin_quality(3,false)
	model.set_high_geometry(true)
	model.refresh_muscle_uniforms(true)
	var material: ShaderMaterial=model.material_slots[0]
	material.set_shader_parameter("body_fat",profile.fat)
	material.set_shader_parameter("relief_strength",0.0)
	var base: Image=await capture("relief_reference")
	material.set_shader_parameter("relief_strength",1.0)
	var front: Image=await capture("relief_front")
	var delta:=difference(base,front)
	check(delta>0.00015,"New surface relief is not visible in the actual native render")
	print("Native relief image delta=",delta)
	camera.position=Vector3(0,1.22,4)
	camera.look_at(Vector3(0,1.22,0))
	material.set_shader_parameter("relief_strength",0.0)
	var back_base: Image=await capture("relief_back_reference")
	material.set_shader_parameter("relief_strength",1.0)
	var back: Image=await capture("relief_back")
	var back_delta:=difference(back_base,back)
	check(back_delta>0.00015,"Posterior lats, traps and scapular relief are visible in Forward+")
	print("Posterior muscle relief image delta=",back_delta)
	camera.position=Vector3(0,1.22,-4)
	camera.look_at(Vector3(0,1.22,0))
	profile.fat=28.0
	model.set_physique(profile,growth)
	material.set_shader_parameter("body_fat",profile.fat)
	model.refresh_muscle_uniforms(true)
	material.set_shader_parameter("relief_strength",0.0)
	var soft_base: Image=await capture("relief_soft_reference")
	material.set_shader_parameter("relief_strength",1.0)
	var soft: Image=await capture("relief_soft")
	var soft_delta:=difference(soft_base,soft)
	check(soft_delta<delta,"Higher body fat must attenuate visible contour")
	print("Fat-attenuated relief image delta=",soft_delta)
	profile.fat=9.0
	model.set_physique(profile,growth)
	material.set_shader_parameter("body_fat",profile.fat)
	model.set_physiology([0.75,0.65,0.55,0.85,0.48,0.2],0.35)
	camera.size=1.55
	camera.position=Vector3(0.7,1.22,-4)
	camera.look_at(Vector3(0,1.22,0))
	var pose: Dictionary=a.standing_targets()
	var gait: Dictionary={
		"pelvis_yaw":0.0,"pelvis_roll":0.0,"foot_yaws":[-0.09,0.09],
		"arm_poles":[Vector3(-1,0,0.2),Vector3(1,0,0.2)],
		"hand_axes":[Vector3.DOWN,Vector3.DOWN],
		"hand_palms":[Vector3.RIGHT,Vector3.LEFT],
		"curl":0.15,"head_yaw":0.0
	}
	gait["physique_flex"]=0.0
	pose["gait"]=gait
	model.contraction_dt=1.0/60.0
	for frame in range(75):
		a.draw_targets(pose,growth,-1,0,0.0)
	model.refresh_muscle_uniforms(true)
	var relaxed: Image=await capture("relief_relaxed")
	gait["physique_flex"]=1.0
	pose["gait"]=gait
	for frame in range(75):
		a.draw_targets(pose,growth,-1,0,0.0)
	model.refresh_muscle_uniforms(true)
	var flexed: Image=await capture("relief_flexed")
	var contraction_delta:=difference(relaxed,flexed)
	check(contraction_delta>0.000002,"Muscle contraction changes the actual rendered silhouette")
	print("Relaxed-to-flexed surface delta=",contraction_delta)
	await capture("relief_loaded")
	# Clear contraction before the controlled abdomen/oblique review.
	model.muscle_flex.fill(0.0)
	model.muscle_activation.fill(0.0)
	model.muscle_velocity.fill(0.0)
	await review_core(a,camera)
	await review_polish(a,camera)
	print("Muscle relief visual checks: failures=",failures)
	quit(0 if failures==0 else 1)
