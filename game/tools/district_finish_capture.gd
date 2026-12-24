extends SceneTree
# Pure scenery and a fixed camera; explicitly refuse the dummy renderer and
# record native viewport statistics. CPU Mesa timing is not a consumer GPU FPS.
const Yard=preload("res://yard.gd")
const VIEWS:=[
	["crossing",Vector3(-1.3,1.67,33.2),Vector3(-3.2,1.75,57),0,2],
	["flats",Vector3(-15.6,1.75,31.1),Vector3(-21,5.6,48.5),0,2],
	["gym",Vector3(0,3.8,-5.8),Vector3(0,1.35,-11.5),0,2],
	["verge",Vector3(9.2,1.55,4.7),Vector3(6.7,.52,.7),0,2],
	["wet_crossing",Vector3(-1.3,1.67,33.2),Vector3(-3.2,1.75,57),1,2],
	["night_flats",Vector3(-15.6,1.75,31.1),Vector3(-21,5.6,48.5),0,4]]
func _initialize()->void:call_deferred("run")
func run()->void:
	if DisplayServer.get_name()=="headless" or RenderingServer.get_rendering_device()==null or RenderingServer.get_current_rendering_method()!="forward_plus":push_error("Real Vulkan framebuffer required");quit(1);return
	var folder:=OS.get_environment("DVOR_FINISH_OUTPUT")
	if folder.is_empty():push_error("Choose artifact folder");quit(1);return
	DirAccess.make_dir_recursive_absolute(folder)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.min_size=Vector2i.ZERO;root.size=Vector2i(1056,594)
	var y:=Yard.new();root.add_child(y);y.set_process(false)
	var frames:Dictionary={}
	for view in VIEWS:
		y.weather.set_quality(3);y.weather.set_weather(view[3]);y.weather.set_time_mode(view[4]);y.park.set_visuals(3,view[3]);y.sync_time_visuals()
		y.camera.current=true;y.camera.position=view[1];y.camera.look_at(view[2]);y.weather.follow(view[2])
		var sample_ms:Array=[]
		for i in 12:
			var start:=Time.get_ticks_usec()
			await process_frame
			await RenderingServer.frame_post_draw
			if i>3:sample_ms.append((Time.get_ticks_usec()-start)/1000.)
		var target:Vector3=(Vector3(view[2])-Vector3(view[1])).normalized()
		if y.camera.global_position.distance_to(view[1])>.001 or -y.camera.global_basis.z.dot(target)<.99999:push_error("Camera drift");quit(1);return
		var capture:Image=root.get_texture().get_image()
		if capture==null or capture.get_size()!=Vector2i(1056,594) or capture.save_png(folder.path_join(str(view[0])+".png"))!=OK:push_error("Native frame missing");quit(1);return
		var thumb:Image=capture.duplicate();thumb.resize(32,18,Image.INTERPOLATE_LANCZOS)
		var lo:=1.;var hi:=0.
		for ix in 32:
			for iy in 18:
				var light:=thumb.get_pixel(ix,iy).get_luminance();lo=minf(lo,light);hi=maxf(hi,light)
		if hi-lo<.08:push_error("Nonphotographic blank frame");quit(1);return
		sample_ms.sort()
		frames[view[0]]={"eye":var_to_str(view[1]),"at":var_to_str(view[2]),"quality":3,"weather":view[3],"time_mode":view[4],"fog_sky":y.weather.environment.fog_sky_affect,"distance_fog":y.weather.environment.fog_density,"light_span":[lo,hi],"viewport_primitives":root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME),"visible_draw_calls":root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),"wall_ms_p50":sample_ms[4],"wall_ms_p90":sample_ms[7]}
	var file:=FileAccess.open(folder.path_join("witness.json"),FileAccess.WRITE)
	if not file:quit(1);return
	file.store_string(JSON.stringify({"revision":OS.get_environment("DVOR_FINISH_SHA"),"godot":Engine.get_version_info().string,"method":RenderingServer.get_current_rendering_method(),"adapter":RenderingServer.get_video_adapter_name(),"fixtures":frames},"  "))
	print("DVOR_DISTRICT_NATIVE ",frames.size()," independent real frames");y.free();quit()
