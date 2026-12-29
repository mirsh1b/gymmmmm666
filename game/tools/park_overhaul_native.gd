extends SceneTree
# QA only, no runtime hook. Boot the shipped scene and pin three matched cameras.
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
	var path:="user://map-proof-%d-%d"%[OS.get_process_id(),Time.get_ticks_usec()]
	app.store=Slots.new(path,path+"/unused.json");root.add_child(app);await frames(4)
	ck(is_instance_valid(app.menu) and app.menu.visible and not app.store.occupied(0),"Unoccupied new career / actual menu")
	key(KEY_1);await frames(2)
	ck(is_instance_valid(app.menu.nickname_dialog) and app.menu.nickname_dialog.visible,"1 opens new athlete dialog")
	if fail:quit(1);return
	app.menu.nickname_input.grab_focus()
	for item in [[KEY_M,109],[KEY_A,97],[KEY_P,112]]:key(item[0],item[1])
	ck(app.menu.nickname_input.text=="map","Real keyboard text in visible nickname input")
	if fail:quit(1);return
	await frames(2);app.menu.nickname_input.grab_focus();key(KEY_ENTER);await frames(2);print("MOUNTS_MENU text=",app.menu.notice.text," starting=",app.starting," dialog=",app.menu.nickname_dialog.visible)
	var deadline:=Time.get_ticks_msec()+90000
	while (not is_instance_valid(app.game) or not app.game.session_ready) and Time.get_ticks_msec()<deadline:await process_frame
	ck(is_instance_valid(app.game) and app.game.session_ready and app.store.occupied(0),"Enter creates saved playable solo career")
	if fail:quit(1);return
	var g=app.game;var y=g.yard;var p=y.park
	var crowd_deadline:=Time.get_ticks_msec()+60000
	while g.npc_crowd.actors.size()<30 and Time.get_ticks_msec()<crowd_deadline:await process_frame
	ck(g.nickname=="map" and p.render_batches.size()>100 and g.npc_crowd.actors.size()==30,"Real game data, yard and 30 residents")
	# Do not freeze new NPC rigs in bind pose. Let the usual runtime
	# complete presentation; no injected poses or hidden residents.
	await frames(10)
	var pose_deadline:=Time.get_ticks_msec()+90000
	var ready:=0
	while ready<30 and Time.get_ticks_msec()<pose_deadline:
		ready=0
		for npc in g.npc_crowd.actors:
			if is_instance_valid(npc) and npc.visual_ready and not npc.actor.last_pose.is_empty() and npc.actor.anatomical_model.pose_task<0:ready+=1
		if ready<30:await process_frame
	ck(ready==30,"All 30 actual residents have their completed first runtime pose")
	print("MOUNTS_POSE_READY count=",ready)
	if fail:quit(1);return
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
	var sig:Array=[]
	for n in y.get_children():
		if n is MeshInstance3D and n.mesh is CylinderMesh:
			var m:CylinderMesh=n.mesh
			if (is_equal_approx(m.top_radius,.034) or is_equal_approx(m.top_radius,.035)) and absf(n.transform.basis.y.y)<.002:
				sig.append([n.position,n.rotation,m.top_radius,m.bottom_radius,m.height,m.radial_segments,m.get_mesh_arrays()])
	ck(sig.size()==15,"Real 15 contact meshes")
	var hash:=HashingContext.new();hash.start(HashingContext.HASH_SHA256);hash.update(var_to_bytes(sig))
	print("MOUNTS_SHAFTS count=",sig.size()," sha256=",hash.finish().hex_encode())
	print("MOUNTS_GEOMETRY side=",side," session=",g.session_ready," player=",g.nickname," actors=",g.npc_crowd.actors.size()," batches=",p.render_batches.size()," instances=",instances," triangles=",triangles," obstacles=",p.obstacles.size()," camera_surfaces=",p.camera_solids.size()," lamp_points=",p.lamp_positions.size())
	y.weather.set_quality(2);y.weather.set_weather(0);y.weather.set_time_mode(2);y.sync_time_visuals();p.set_visuals(2,0)
	# Lock simulation only after new-career entry, so A/B transforms are the same; HUD and real render tree stay visible.
	app.process_mode=Node.PROCESS_MODE_DISABLED
	if render:
		if DisplayServer.get_name()=="headless":push_error("No native renderer");quit(2);return
		DirAccess.make_dir_recursive_absolute(out)
		root.mode=Window.MODE_WINDOWED;root.min_size=Vector2i.ZERO;root.size=Vector2i(960,540)
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED);Engine.max_fps=0
		await frames(4)
		print("MOUNTS_RENDER backend=",RenderingServer.get_current_rendering_method()," adapter=",RenderingServer.get_video_adapter_name()," viewport=",root.size)
		# Same camera/state sequence and measurements in one Windows job.
		var views:=[
			["high-clear-overview",2,0,2,Vector3(16.,13.2,17.4),Vector3(-3.1,.45,3.8)],
			["high-clear-court",2,0,2,Vector3(4.6,2.35,5.1),Vector3(-.2,1.15,.1)],
			["high-clear-promenade",2,0,2,Vector3(-24.4,2.9,14.4),Vector3(-29.8,1.65,5.0)],
			["high-rain-overview",2,1,2,Vector3(16.,13.2,17.4),Vector3(-3.1,.45,3.8)],
			["high-rain-promenade",2,1,2,Vector3(-24.4,2.9,14.4),Vector3(-29.8,1.65,5.0)],
			["high-night-court",2,0,4,Vector3(4.6,2.35,5.1),Vector3(-.2,1.15,.1)],
			["low-day-overview",0,0,2,Vector3(16.,13.2,17.4),Vector3(-3.1,.45,3.8)],
			["ultra-day-overview",3,0,2,Vector3(16.,13.2,17.4),Vector3(-3.1,.45,3.8)]]
		for view in views:
			y.weather.set_quality(view[1]);y.weather.set_weather(view[2]);y.weather.set_time_mode(view[3])
			y.weather.advance_time(96. if view[2]==1 else 600.);y._process(0.)
			y.weather.follow(view[5]);y.sync_time_visuals();p.set_visuals(view[1],view[2])
			ck((y.weather.climate.wetness>.9 if view[2]==1 else y.weather.climate.wetness<.01),"Authoritative matched wet/dry state")
			ck(p.camera_distance(view[5],view[4])>=Vector3(view[5]).distance_to(view[4])-.001,"Camera has no intervening opaque wall")
			y.camera.position=view[4];y.camera.look_at(view[5]);y.camera.current=true
			for i in 6:
				await process_frame;await RenderingServer.frame_post_draw
			var times:=[];var dc:=[];var prim:=[]
			for i in 6:
				var t:=Time.get_ticks_usec()
				await process_frame;await RenderingServer.frame_post_draw
				times.append((Time.get_ticks_usec()-t)/1000.0)
				dc.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
				prim.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)))
			times.sort();dc.sort();prim.sort()
			var im:Image=root.get_texture().get_image();var file:=out.path_join(str(view[0])+".png")
			ck(im!=null and not im.is_empty() and im.save_png(file)==OK and im.get_width()>=940 and im.get_height()>=530,"Save original Windows viewport "+str(view[0]))
			print("OVERHAUL_FRAME side=",side," view=",view[0]," eye=",y.camera.position," actual_px=",im.get_size()," wet=",y.weather.climate.wetness," frames=6 p50_ms=",(times[2]+times[3])*.5," max_ms=",times[5]," draw_calls_median=",dc[3]," primitives_median=",prim[3])
	print("MOUNTS_END side=",side," checks=",checks," errors=",fail);app.queue_free();await frames(3);quit(1 if fail else 0)
