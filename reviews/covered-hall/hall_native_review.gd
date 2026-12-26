extends SceneTree
# Standalone witness, attached to any exact project revision as an external script.
# Captures the same static in-game Yard; not a full-career or an owner's GPU test.
const Yard=preload("res://yard.gd")
const VIEWS:=[["entry",Vector3(.12,1.67,-5.85),Vector3(-1.45,.37,-12.3)]]
func _initialize()->void:call_deferred("run")
func run()->void:
	var method:=RenderingServer.get_current_rendering_method()
	if OS.get_name()!="Windows" or method!="forward_plus":
		push_error("This witness requires Windows and native Forward+.");quit(2);return
	var folder:=OS.get_environment("MAP06_NATIVE_OUT")
	if not DirAccess.dir_exists_absolute(folder):push_error("Missing output folder");quit(3);return
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.min_size=Vector2i.ZERO;root.size=Vector2i(960,540)
	Engine.max_fps=0;DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var y:=Yard.new();root.add_child(y);y.set_process(false)
	y.weather.set_quality(3);y.weather.set_weather(0);y.weather.set_time_mode(2)
	y.park.set_visuals(3,0);y.sync_time_visuals()
	root.mode=Window.MODE_WINDOWED;root.size=Vector2i(960,540);root.scaling_3d_scale=1.;y.camera.current=true;y.camera.fov=52.
	var rec:={"os":OS.get_name(),"engine":Engine.get_version_info().string,"method":method,"adapter":RenderingServer.get_video_adapter_name(),"screen":var_to_str(DisplayServer.screen_get_size()),"preset":"Ultra / 100% render scale, fixed clear noon", "vsync_requested":false, "views":{}}
	var floor_count:=0
	for child in y.get_children():
		if child is MeshInstance3D and child.mesh is BoxMesh and child.mesh.size.is_equal_approx(Vector3(22,.04,15)):
			floor_count+=1
			var mat:Material=child.get_active_material(0)
			rec["floor"]={"size":var_to_str(child.mesh.size),"origin":var_to_str(child.global_position),"triangles":child.mesh.get_mesh_arrays()[Mesh.ARRAY_INDEX].size()/3,"material":mat.get_class(),"material_path":mat.resource_path}
	if floor_count!=1 or rec.floor.triangles!=12:
		push_error("Original floor slab missing");quit(6);return
	var rid:=root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid,true)
	for v in VIEWS:
		y.camera.look_at_from_position(v[1],v[2]);y.weather.follow(v[2])
		var dur:Array[float]=[];var gpu:Array[float]=[];var cpur:Array[float]=[]
		var times:=80 if v[0]=="entry" else 12
		for i in times:
			var start:=Time.get_ticks_usec();await process_frame;await RenderingServer.frame_post_draw
			if i>=(32 if v[0]=="entry" else 6):
				dur.append((Time.get_ticks_usec()-start)*.001)
				var g:=RenderingServer.viewport_get_measured_render_time_gpu(rid)
				var c:=RenderingServer.viewport_get_measured_render_time_cpu(rid)
				if g>0.:gpu.append(g)
				if c>0.:cpur.append(c)
		var drift:float=y.camera.global_position.distance_to(v[1])
		var aim:Vector3=(v[2]-v[1]).normalized()
		if drift>.001 or (-y.camera.global_transform.basis.z).dot(aim)<.99999:
			push_error("Camera drift");quit(4);return
		var b:=root.get_texture().get_image()
		if not b or b.is_empty() or b.get_width()<920 or b.get_width()>960 or b.get_height()<510 or b.get_height()>540 or b.save_png(folder.path_join(str(v[0])+".png"))!=OK:
			push_error("No usable original viewport capture; never resize");quit(5);return
		var sorted:=dur.duplicate();sorted.sort()
		rec.views[v[0]]={"eye":var_to_str(v[1]),"look_at":var_to_str(v[2]),"render3d_scale":root.scaling_3d_scale,"actual_dimensions":var_to_str(b.get_size()),"frame_ms":dur,"viewport_gpu_ms_if_supported":gpu,"viewport_render_cpu_ms_if_supported":cpur,"p50_ms":sorted[sorted.size()/2],"p95_ms":sorted[ceili(.95*sorted.size())-1],"draw_calls":RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),"primitives":RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)}
	FileAccess.open(folder.path_join("native.json"),FileAccess.WRITE).store_string(JSON.stringify(rec,"  "))
	print("HALL_REVIEW one original unscaled frame; Windows Forward+ ",rec.adapter)
	y.free();quit()
