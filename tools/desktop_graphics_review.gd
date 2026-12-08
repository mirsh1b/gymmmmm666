extends SceneTree
# Real native render, not a headless property-only test.
const Yard=preload("res://yard.gd")
const Athlete=preload("res://athlete.gd")
func _initialize() -> void:
	call_deferred("_run")
func _run() -> void:
	var output:=ProjectSettings.globalize_path("user://desktop-review")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			output=arg.trim_prefix("--output=")
	DirAccess.make_dir_recursive_absolute(output)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.min_size=Vector2i.ZERO
	root.size=Vector2i(800,450)
	var yard:=Yard.new()
	root.add_child(yard)
	yard.set_process(false)
	var a:=Athlete.new()
	root.add_child(a)
	a.position=Vector3(0,0,1.5)
	a.walk(0.0,0.0,[0.5,0.5,0.5,0.5,0.5,0.5])
	var w=yard.weather
	if not w.native_advanced:
		push_error("Expected real Forward+ renderer")
		quit(1)
		return
	if not is_instance_valid(yard.desktop_landscape) or yard.desktop_landscape.instance_total()<1000:
		push_error("Native vegetation missing")
		quit(1)
		return
	w.set_quality(3)
	if w.npc_pose_quality!=1 or not is_instance_valid(w.rain_gpu) or not is_instance_valid(w.snow_gpu):
		push_error("Native full animation and GPU precipitation missing")
		quit(1)
		return
	# Keep the software renderer's workload bounded while testing all passes.
	w.set_graphics_option("scale",2)
	yard.camera.position=Vector3(4.5,2.4,5.5)
	yard.camera.look_at(Vector3(0,1.2,0))
	for state in [[0,2,"day"],[1,3,"rain"],[0,4,"night"]]:
		w.set_weather(int(state[0]))
		if int(state[0])==1 and (not w.rain_gpu.emitting or w.rain.emitting or w.rain_gpu.amount!=10000):
			push_error("Native Ultra rain must use GPU particles")
			quit(1)
			return
		w.set_time_mode(int(state[1]))
		yard.park.set_visuals(3,int(state[0]))
		yard.sync_time_visuals()
		w.follow(Vector3(0,1.0,0))
		yard.sync_time_visuals()
		for frame in range(10):
			await process_frame
			await RenderingServer.frame_post_draw
		var img: Image=root.get_texture().get_image()
		if img==null or img.is_empty() or img.save_png(output.path_join(str(state[2])+".png"))!=OK:
			push_error("Desktop screenshot capture failed")
			quit(1)
			return
	w.set_weather(0)
	w.set_time_mode(2)
	yard.camera.position=Vector3(9.2,1.55,4.7)
	yard.camera.look_at(Vector3(6.7,0.52,0.7))
	w.follow(Vector3(8.0,0,3.0))
	yard.sync_time_visuals()
	for frame in range(8):
		await process_frame
		await RenderingServer.frame_post_draw
	var detail_image: Image=root.get_texture().get_image()
	if detail_image.save_png(output.path_join("landscape.png"))!=OK:
		quit(1)
		return
	print("Native grass instances: ",yard.desktop_landscape.instance_total())
	for view in [[Vector3(-21,0,6),"facades",0,2],[Vector3(0,0,-12),"gym",0,4],[Vector3(23,0,25),"boxing",1,4],[Vector3(-22,0,26),"park",0,2],[Vector3(-22,0,48),"west",1,4]]:
		var focus: Vector3=view[0]
		w.set_weather(int(view[2]))
		w.set_time_mode(int(view[3]))
		yard.camera.position=focus+Vector3(5,3,5)
		yard.camera.look_at(focus+Vector3(0,1.5,0))
		w.follow(focus)
		yard.sync_time_visuals()
		for frame in range(5):
			await process_frame
			await RenderingServer.frame_post_draw
		var shot: Image=root.get_texture().get_image()
		if shot==null or shot.is_empty() or shot.save_png(output.path_join("architecture_"+str(view[1])+".png"))!=OK:
			push_error("Architecture render capture failed")
			quit(1)
			return
	w.set_weather(2)
	if not w.snow_gpu.emitting or w.snow.emitting or w.snow_gpu.amount!=7000:
		push_error("Native Ultra snow must use GPU particles")
		quit(1)
		return
	w.set_quality(0)
	if w.snow_gpu.emitting or not w.snow.emitting:
		push_error("Low preset restores CPU weather")
		quit(1)
		return
	w.set_weather(0)
	yard.sync_time_visuals()
	for chunk in yard.desktop_landscape.chunks:
		if chunk.visible:
			push_error("Low preset retained grass")
			quit(1)
			return
	if w.environment.ssao_enabled or w.environment.ssil_enabled or w.environment.ssr_enabled or w.environment.volumetric_fog_enabled or root.use_taa:
		push_error("Low preset retained advanced effects")
		quit(1)
		return
	print("Forward+ native rendering: day, rain, night OK")
	quit(0)
