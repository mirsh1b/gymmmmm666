extends SceneTree
const Athlete=preload("res://athlete.gd")
const Crowd=preload("res://npc_crowd.gd")
const Faces=preload("res://npc_faces.gd")
const Origins=preload("res://npc_origins.gd")
func _initialize()->void:
	call_deferred("_run")
func _run()->void:
	var output:=ProjectSettings.globalize_path("user://faces-review")
	var native_only:bool=false
	var fullhd:bool=false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			output=arg.trim_prefix("--output=")
		if arg=="--native":
			native_only=true
		if arg=="--fullhd":fullhd=true
	DirAccess.make_dir_recursive_absolute(output)
	if native_only and RenderingServer.get_current_rendering_method()!="forward_plus":
		push_error("Expected native Forward+")
		quit(1)
		return
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.min_size=Vector2i.ZERO
	root.size=Vector2i(1920,1080) if fullhd else Vector2i(320,360)
	var world:=WorldEnvironment.new()
	var env:=Environment.new()
	env.background_mode=Environment.BG_COLOR
	env.background_color=Color("#b9c3ca")
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color("#e4e9f2")
	env.ambient_light_energy=0.36
	env.tonemap_mode=Environment.TONE_MAPPER_ACES if native_only else Environment.TONE_MAPPER_LINEAR
	env.tonemap_exposure=0.78 if native_only else 1.0
	world.environment=env
	root.add_child(world)
	var sun:=DirectionalLight3D.new()
	root.add_child(sun)
	sun.rotation_degrees=Vector3(-28,155,0)
	sun.light_energy=0.66
	var fill:=DirectionalLight3D.new()
	root.add_child(fill)
	fill.rotation_degrees=Vector3(-15,-130,0)
	fill.light_energy=0.22
	var a:=Athlete.new()
	root.add_child(a)
	var camera:=Camera3D.new()
	root.add_child(camera)
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.size=0.38
	camera.current=true
	seed(771)
	var crowd:=Crowd.new()
	crowd.become_authority([])
	var metadata:Array=[]
	var ids:Array=[0,5,6,9,10,12,16,24] if native_only else range(30)
	for i in ids:
		var p:Dictionary=crowd.profiles[i]
		var model=a.anatomical_model
		a.set_height_cm(178)
		model.set_outfit([0,0,0,0])
		var saved_hair:int=int(p.hair)
		if fullhd:saved_hair=[0,5,7,4,8,2,3,7][ids.find(i)] if ids.size()==8 else saved_hair
		model.set_hairstyle(saved_hair)
		model.set_physique(p.get("physique",{}),p.growth,i)
		model.apply_skin_quality(3,true)
		a.idle_clock=0.0
		a.walk(0.0,0.0,p.growth)
		var cz=model.cz_d7_visual
		var h:int=cz.source_id("Head")
		var center:Vector3=a.to_global((cz.targets[h]*cz.render_rest[h].affine_inverse())*Vector3(0,1.677,-.05))
		camera.position=center+Vector3(0.20,0.035,-0.80)
		camera.look_at(center)
		for frame in range(3 if native_only else 2):
			await process_frame
			await RenderingServer.frame_post_draw
		var img:Image=root.get_texture().get_image()
		if img==null or img.is_empty() or (fullhd and img.get_size()!=Vector2i(1920,1080)) or img.save_png(output.path_join("face_%02d.png"%i))!=OK:
			push_error("Portrait render failed")
			quit(1)
			return
		metadata.append({"slot":i,"name":Origins.display_name(p,i),"saved_beard_preference":Faces.beard_name(i),"active_face":"D7 identity geometry" if cz.has_method("effective_beard") else "shared D7 geometry", "hair":saved_hair,"visual_hair":cz.call("effective_hair") if cz.has_method("effective_hair") else saved_hair,"visual_beard":cz.call("effective_beard") if cz.has_method("effective_beard") else 0,"tone":int(model.physique.tone)})
	var file:=FileAccess.open(output.path_join("faces.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify(metadata))
	file.close()
	crowd.free()
	print("Rendered ",metadata.size()," real NPC faces with ",RenderingServer.get_current_rendering_method())
	quit(0)
