extends SceneTree
# QA entry point; no runtime hook. Boot the currently shipped scene, then pin identical before/after cameras.
const Slots=preload("res://save_slots.gd")
var side:="";var out:="";var render:=false;var fail:=0;var checks:=0
func _initialize()->void:call_deferred("go")
func ck(b:bool,m:String)->void:
	checks+=1
	if not b:fail+=1;push_error(m)
func key(code:Key,unicode_value:=0)->void:
	for down in [true,false]:
		var e:=InputEventKey.new();e.pressed=down;e.keycode=code;e.physical_keycode=code;e.unicode=unicode_value if down else 0
		Input.parse_input_event(e);Input.flush_buffered_events()
func frames(n:int)->void:
	for i in n:await process_frame
func go()->void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--side="):side=a.trim_prefix("--side=")
		if a.begins_with("--png="):out=a.trim_prefix("--png=");render=true
	seed(270612)
	var app=load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	var path:="user://locker-proof-%d-%d"%[OS.get_process_id(),Time.get_ticks_usec()]
	app.store=Slots.new(path,path+"/unused.json");root.add_child(app);await frames(4)
	ck(is_instance_valid(app.menu) and app.menu.visible and not app.store.occupied(0),"Unoccupied new career / actual menu")
	key(KEY_1);await frames(2)
	ck(is_instance_valid(app.menu.nickname_dialog) and app.menu.nickname_dialog.visible,"1 opens new athlete dialog")
	if fail:quit(1);return
	app.menu.nickname_input.grab_focus()
	for item in [[KEY_M,109],[KEY_A,97],[KEY_P,112]]:key(item[0],item[1])
	ck(app.menu.nickname_input.text=="map","Real keyboard text in visible nickname input")
	if fail:quit(1);return
	await frames(2);app.menu.nickname_input.grab_focus();key(KEY_ENTER);await frames(2);print("WEST_LOCKERS_MENU text=",app.menu.notice.text," starting=",app.starting," dialog=",app.menu.nickname_dialog.visible)
	var deadline:=Time.get_ticks_msec()+90000
	while (not is_instance_valid(app.game) or not app.game.session_ready) and Time.get_ticks_msec()<deadline:await process_frame
	ck(is_instance_valid(app.game) and app.game.session_ready and app.store.occupied(0),"Enter creates saved playable solo career")
	if fail:quit(1);return
	var g=app.game;var y=g.yard;var p=y.park
	ck(side in ["before","after"] and (p.get_node_or_null("WestHallLockerFronts")!=null)==(side=="after"),"Correct before or after actual career; never two copies of one build")
	ck(g.yard.specialty.dumbbells.pairs.size()==18 and g.yard.specialty.dumbbells.rails.size()==12 and is_instance_valid(g.yard.specialty.free_bars[16].get_node_or_null("ParkedEZ/Shaft4")),"Keep both current #726 equipment systems in the real career")
	var crowd_deadline:=Time.get_ticks_msec()+60000
	while g.npc_crowd.actors.size()<30 and Time.get_ticks_msec()<crowd_deadline:await process_frame
	ck(g.nickname=="map" and p.render_batches.size()>100 and g.npc_crowd.actors.size()==30,"Real game data, yard and 30 residents")
	var instances:=0;var triangles:=0
	for batch in p.render_batches:
		var mm:MultiMesh=batch.multimesh
		var m:=mm.mesh;var tris:=0
		for surf in m.get_surface_count():
			var a=m.surface_get_arrays(surf)
			if a.size()==0:continue
			var idx=a[Mesh.ARRAY_INDEX]
			var count:int=idx.size() if idx!=null and idx.size()>0 else a[Mesh.ARRAY_VERTEX].size()
			tris+=count/3
		instances+=mm.instance_count;triangles+=tris*mm.instance_count
	print("WEST_LOCKERS_GEOMETRY side=",side," session=",g.session_ready," player=",g.nickname," actors=",g.npc_crowd.actors.size()," batches=",p.render_batches.size()," instances=",instances," triangles=",triangles," obstacles=",p.obstacles.size()," camera_surfaces=",p.camera_solids.size()," lamp_points=",p.lamp_positions.size())
	y.weather.set_quality(2);y.weather.set_weather(0);y.weather.set_time_mode(2);y.sync_time_visuals();p.set_visuals(2,0)
	# Lock simulation only after new-career entry, so A/B transforms are the same; HUD and real render tree stay visible.
	app.process_mode=Node.PROCESS_MODE_DISABLED
	if render:
		if DisplayServer.get_name()=="headless" or OS.get_name()!="Windows" or RenderingServer.get_current_rendering_method()!="forward_plus" or RenderingServer.get_current_rendering_driver_name()!="d3d12":push_error("Expected a real Windows Forward+ D3D12 render");quit(2);return
		DirAccess.make_dir_recursive_absolute(out)
		root.mode=Window.MODE_WINDOWED;root.min_size=Vector2i.ZERO;root.size=Vector2i(960,540)
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED);Engine.max_fps=0
		await frames(4)
		print("WEST_LOCKERS_RENDER backend=",RenderingServer.get_current_rendering_method()," adapter=",RenderingServer.get_video_adapter_name()," viewport=",root.size)
		for view in [["bank",Vector3(-4.55,1.61,-14.05),Vector3(-8.38,1.02,-15.90),55.],["detail",Vector3(-6.88,1.62,-14.84),Vector3(-8.24,1.42,-15.63),46.]]:
			y.camera.keep_aspect=Camera3D.KEEP_WIDTH;y.camera.fov=float(view[3]);y.camera.position=view[1];y.camera.look_at(view[2]);y.camera.current=true
			for solid:AABB in p.camera_solids:ck(not solid.has_point(y.camera.global_position),"Fixed native eye is outside actual camera solids")
			for i in 40:
				await process_frame;await RenderingServer.frame_post_draw
			var times:=[];var dc:=[];var prim:=[]
			for i in 90:
				var t:=Time.get_ticks_usec()
				await process_frame;await RenderingServer.frame_post_draw
				times.append((Time.get_ticks_usec()-t)/1000.0)
				dc.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
				prim.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)))
			times.sort();dc.sort();prim.sort()
			var im:Image=root.get_texture().get_image();var file:=out.path_join(str(view[0])+".png")
			ck(im!=null and not im.is_empty() and im.save_png(file)==OK and im.get_width()>=940 and im.get_height()>=530,"Save unscaled original Windows client viewport "+str(view[0]))
			print("WEST_LOCKERS_FRAME side=",side," view=",view[0]," matched_eye=",y.camera.position," target=",view[2]," fov_horizontal=",y.camera.fov," backend=",RenderingServer.get_current_rendering_driver_name()," actual_px=",im.get_size()," warmup=40 frames=90 p50_ms=",times[44]," p95_ms=",times[85]," draw_calls_median=",dc[44]," primitives_median=",prim[44])
	print("WEST_LOCKERS_END side=",side," checks=",checks," errors=",fail);app.queue_free();await frames(3);quit(1 if fail else 0)
