extends SceneTree
# Native A/B, scenery only: a Yard and its fixed camera, no session or characters.
const Yard=preload("res://yard.gd")
const VIEWS:=[
	["day_gate",0,2,Vector3(1.48,2.1,29.),Vector3(-.2,1.35,43.)],
	["day_crossing",0,2,Vector3(-1.3,1.67,33.2),Vector3(-3.2,1.75,57.)],
	["day_sky",0,2,Vector3(1.48,2.1,29.),Vector3(-.2,14.,48.)],
	["rain_gate",1,2,Vector3(1.48,2.1,29.),Vector3(-.2,1.35,43.)],
	["night_gate",0,4,Vector3(1.48,2.1,29.),Vector3(-.2,1.35,43.)]]
func _initialize()->void:call_deferred("capture")
func capture()->void:
	var native:=RenderingServer.get_current_rendering_method()
	if native!="forward_plus":push_error("Forward+ required");quit(1);return
	var folder:=OS.get_environment("DVOR_DAY_FRAMES")
	if folder.is_empty():folder=ProjectSettings.globalize_path("user://clear-day-street-review")
	DirAccess.make_dir_recursive_absolute(folder)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.min_size=Vector2i.ZERO;root.size=Vector2i(1056,594)
	var y:=Yard.new();root.add_child(y)
	y.set_process(false) # Freeze only the review fixture, never let its orbit camera overwrite the witness.
	y.weather.set_quality(2)
	var fixture:Dictionary={}
	for view in VIEWS:
		y.weather.set_weather(view[1]);y.weather.set_time_mode(view[2])
		y.park.set_visuals(2,view[1]);y.sync_time_visuals()
		y.camera.current=true;y.camera.position=view[3];y.camera.look_at(view[4]);y.weather.follow(view[4])
		for i in 6:
			await process_frame
			await RenderingServer.frame_post_draw
		var aim:Vector3=(Vector3(view[4])-Vector3(view[3])).normalized()
		var camera_eye:=y.camera.global_position
		var forward:Vector3=-y.camera.global_transform.basis.z
		if camera_eye.distance_to(view[3])>.001 or forward.dot(aim)<.99999:
			push_error("Witness camera drifted");quit(1);return
		var frame:Image=root.get_texture().get_image()
		if frame==null or frame.is_empty() or frame.save_png(folder.path_join(str(view[0])+".png"))!=OK:
			push_error("Missing native frame");quit(1);return
		var sample:=frame.duplicate() as Image
		sample.resize(28,16,Image.INTERPOLATE_LANCZOS)
		var darkest:=1.;var lightest:=0.
		for x in 28:
			for z in 16:
				var light:=sample.get_pixel(x,z).get_luminance()
				darkest=minf(darkest,light);lightest=maxf(lightest,light)
		if str(view[0])!="day_sky" and lightest-darkest<.025:push_error("Blank native frame");quit(1);return
		fixture[str(view[0])]={"eye":var_to_str(camera_eye),"target":var_to_str(view[4]),"hour":y.weather.hour,"weather":y.weather.mode,"fog_sky":y.weather.environment.fog_sky_affect,"distance_fog":y.weather.environment.fog_density,"luma_span":lightest-darkest}
	var f:=FileAccess.open(folder.path_join("witness.json"),FileAccess.WRITE)
	if not f:quit(1);return
	f.store_string(JSON.stringify({"renderer":native,"adapter":RenderingServer.get_video_adapter_name(),"fixtures":fixture},"  "))
	print("DVOR_CLEAR_DAY frames=",fixture.size()," renderer=",native)
	y.free();quit()
