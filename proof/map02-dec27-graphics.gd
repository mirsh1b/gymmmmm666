extends SceneTree
# Diagnostic only. Do not include in production. Boot shipped scene, use the actual menu and viewport, then pin three comparison cameras.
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
	await frames(2);app.menu.nickname_input.grab_focus();key(KEY_ENTER);await frames(2);print("MAP02_MENU text=",app.menu.notice.text," starting=",app.starting," dialog=",app.menu.nickname_dialog.visible)
	var deadline:=Time.get_ticks_msec()+20000
	while (not is_instance_valid(app.game) or not app.game.session_ready) and Time.get_ticks_msec()<deadline:await process_frame
	ck(is_instance_valid(app.game) and app.game.session_ready and app.store.occupied(0),"Enter creates saved playable solo career")
	if fail:quit(1);return
	var g=app.game;var y=g.yard;var p=y.park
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
	if side=="after" and DisplayServer.get_name()!="headless":
		var audited:=0;var chunks:Dictionary=load("res://world/tree_belt.gd").placement_chunks(p)
		for lot in p.belt_lods:
			var tokens:=str(lot.name).split("_");var arr:Array=chunks[Vector2i(int(tokens[1]),int(tokens[2]))];var mm:MultiMesh=lot.multimesh
			for i in mm.instance_count:
				if not mm.get_instance_transform(i).is_equal_approx(arr[i]):push_error("Native tree transform differs from planting");quit(2);return
				audited+=1
		if audited!=50:push_error("Missing native external plantings");quit(2);return
		print("BELT_NATIVE exact source positions from rendering server=",audited)
	print("MAP02_GEOMETRY side=",side," session=",g.session_ready," player=",g.nickname," actors=",g.npc_crowd.actors.size()," batches=",p.render_batches.size()," instances=",instances," triangles=",triangles," obstacles=",p.obstacles.size()," camera_surfaces=",p.camera_solids.size()," lamp_points=",p.lamp_positions.size())
	y.weather.set_quality(2);y.weather.set_weather(0);y.weather.set_time_mode(2);y.sync_time_visuals();p.set_visuals(2,0)
	# Lock simulation only after new-career entry, so A/B transforms are the same; HUD and real render tree stay visible.
	app.process_mode=Node.PROCESS_MODE_DISABLED
	if render:
		if DisplayServer.get_name()=="headless":push_error("No native renderer");quit(2);return
		DirAccess.make_dir_recursive_absolute(out)
		root.mode=Window.MODE_WINDOWED;root.min_size=Vector2i.ZERO;root.size=Vector2i(960,540)
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED);Engine.max_fps=0
		await frames(4)
		print("MAP02_RENDER backend=",RenderingServer.get_current_rendering_method()," adapter=",RenderingServer.get_video_adapter_name()," viewport=",root.size)
		for view in [["approach",Vector3(.4,1.67,16.3),Vector3(-.2,3.5,44.)],["frontage",Vector3(-4.4,1.7,33.2),Vector3(4.,4.,44.)],["sideline",Vector3(30.2,1.72,-9.),Vector3(45.1,4.,4.)],["ultra",Vector3(-4.4,1.7,33.2),Vector3(4.,4.,44.)]]:
			var ultra:bool=view[0]=="ultra"
			if ultra:y.weather.set_quality(3);y.weather.set_weather(0);y.weather.set_time_mode(2);y.sync_time_visuals();p.set_visuals(3,0)
			if side=="after":
				for sh in p.belt_high_shadows:
					if sh.visible==ultra:push_error("High/Ultra proxy selection failed");quit(2);return
			y.camera.position=view[1];y.camera.look_at(view[2]);y.camera.current=true
			for i in (3 if ultra else 8):
				await process_frame;await RenderingServer.frame_post_draw
			var times:=[];var dc:=[];var prim:=[]
			var samples:int=4 if ultra else 12
			for i in samples:
				var t:=Time.get_ticks_usec()
				await process_frame;await RenderingServer.frame_post_draw
				times.append((Time.get_ticks_usec()-t)/1000.0)
				dc.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
				prim.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)))
			times.sort();dc.sort();prim.sort()
			var im:Image=root.get_texture().get_image();var file:=out.path_join(str(view[0])+".png")
			ck(im!=null and not im.is_empty() and im.save_png(file)==OK and im.get_width()>=940 and im.get_height()>=530,"Save unscaled original Windows client viewport "+str(view[0]))
			print("MAP02_FRAME side=",side," view=",view[0]," matched_eye=",y.camera.position," actual_px=",im.get_size()," frames=",samples," p50_ms=",times[samples/2]," p95_ms=",times[samples-1]," draw_calls_median=",dc[samples/2]," primitives_median=",prim[samples/2])
	print("MAP02_END side=",side," checks=",checks," errors=",fail);app.queue_free();await frames(3);quit(1 if fail else 0)
