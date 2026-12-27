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
	print("MAP02_GEOMETRY side=",side," session=",g.session_ready," player=",g.nickname," actors=",g.npc_crowd.actors.size()," batches=",p.render_batches.size()," instances=",instances," triangles=",triangles," obstacles=",p.obstacles.size()," camera_surfaces=",p.camera_solids.size()," lamp_points=",p.lamp_positions.size())
	y.weather.set_quality(2);y.weather.set_weather(0);y.weather.set_time_mode(2);y.sync_time_visuals();p.set_visuals(2,0)
	if side=="after" and DisplayServer.get_name()!="headless":
		var w=y.weather;var mat:ShaderMaterial=w.sky_material
		if float(mat.get_shader_parameter("field_mix"))<.99 or mat.get_shader_parameter("daylight_field")==null:push_error("Clear High native HDR field is not bound");quit(2);return
		w.set_time_mode(4);if float(mat.get_shader_parameter("field_mix"))>.001:push_error("Midday HDR active at night");quit(2);return
		w.set_time_mode(2);w.set_weather(1);if float(mat.get_shader_parameter("field_mix"))>.001:push_error("Clear HDR overrides rain");quit(2);return
		w.set_weather(0);w.set_quality(0);if mat.get_shader_parameter("daylight_field")!=null:push_error("Low retains a daytime GPU resource");quit(2);return
		w.set_quality(2);w.set_weather(0);w.set_time_mode(2);y.sync_time_visuals();p.set_visuals(2,0)
		if float(mat.get_shader_parameter("field_mix"))<.99 or mat.get_shader_parameter("daylight_field")==null:push_error("Restored high HDR missing");quit(2);return
		print("SKY_NATIVE actual day=on night=off rain=off Low=unloaded High=restored")
	# Lock simulation only after new-career entry, so A/B transforms are the same; HUD and real render tree stay visible.
	app.process_mode=Node.PROCESS_MODE_DISABLED
	if render:
		if DisplayServer.get_name()=="headless":push_error("No native renderer");quit(2);return
		DirAccess.make_dir_recursive_absolute(out)
		root.mode=Window.MODE_WINDOWED;root.min_size=Vector2i.ZERO;root.size=Vector2i(960,540)
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED);Engine.max_fps=0
		await frames(4)
		print("MAP02_RENDER backend=",RenderingServer.get_current_rendering_method()," adapter=",RenderingServer.get_video_adapter_name()," viewport=",root.size)
		for view in [["avenue",Vector3(.4,1.67,16.3),Vector3(-.2,6.65,44.)],["court",Vector3(-6.8,1.64,-7.2),Vector3(3.0,4.0,4.)],["hall",Vector3(-2.2,1.65,-13.),Vector3(4.,2.55,-19.)]]:
			y.camera.position=view[1];y.camera.look_at(view[2]);y.camera.current=true
			for i in 8:
				await process_frame;await RenderingServer.frame_post_draw
			var times:=[];var dc:=[];var prim:=[]
			for i in 12:
				var t:=Time.get_ticks_usec()
				await process_frame;await RenderingServer.frame_post_draw
				times.append((Time.get_ticks_usec()-t)/1000.0)
				dc.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
				prim.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)))
			times.sort();dc.sort();prim.sort()
			var im:Image=root.get_texture().get_image();var file:=out.path_join(str(view[0])+".png")
			ck(im!=null and not im.is_empty() and im.save_png(file)==OK and im.get_width()>=940 and im.get_height()>=530,"Save unscaled original Windows client viewport "+str(view[0]))
			print("MAP02_FRAME side=",side," view=",view[0]," matched_eye=",y.camera.position," actual_px=",im.get_size()," frames=12 p50_ms=",times[6]," p95_ms=",times[11]," draw_calls_median=",dc[6]," primitives_median=",prim[6])
	print("MAP02_END side=",side," checks=",checks," errors=",fail);app.queue_free();await frames(3);quit(1 if fail else 0)
