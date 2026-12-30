extends SceneTree
# Same source script for before/after. Actual main scene, saved career,
# physical scenery and real native Godot screenshots, no mocked models.
const Slots=preload("res://save_slots.gd")
const Game=preload("res://game.gd")
const CENTER=Vector3(-10,0,-28.3)
var side:=""
var out:=""
var failures:=0
var checks:=0
func _initialize()->void:call_deferred("go")
func ck(ok:bool,what:String)->bool:
	checks+=1
	if not ok:failures+=1;printerr("FAIL "+what)
	return ok
func frames(n:int)->void:
	for i in n:await process_frame
func supported_client(size:Vector2i)->bool:
	return size.x>=1272 and size.x<=1280 and size.y>=716 and size.y<=720
func snap(y:Node,p:Vector3,aim:Vector3,extent:float,name:String)->void:
	y.camera.position=p;y.camera.look_at(aim)
	y.camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	y.camera.size=extent;y.camera.current=true
	for i in 5:await process_frame;await RenderingServer.frame_post_draw
	var im:=root.get_texture().get_image()
	# Windows hosted runners independently quantize client width and height
	# (observed 1272x716 and 1280x716 for request 1280x720). Never resize.
	# Enforce exact actual viewport equality and paired pixel size.
	var actual:=root.size
	var original_ok:=im!=null and not im.is_empty() and im.get_size()==actual and supported_client(actual)
	if not ck(original_ok,"Real native matched-size client "+name):return
	ck(im.save_png(out.path_join(name+".png"))==OK,"Original unscaled native PNG "+name)
	print("POSE_FRAME ",side," ",name," size=",im.get_size())
func go()->void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--side="):side=arg.trim_prefix("--side=")
		if arg.begins_with("--png="):out=arg.trim_prefix("--png=")
	var data:=OS.get_environment("APPDATA").replace("\\","/")
	var xdg:=OS.get_environment("XDG_DATA_HOME").replace("\\","/")
	var user:=OS.get_user_data_dir().replace("\\","/")
	if not side in ["before","after"] or out.is_empty() or DisplayServer.get_name()=="headless" or not ((data.contains("DvorPoseAudit") and user.begins_with(data+"/")) or (xdg.contains("pose4") and user.begins_with(xdg+"/"))):
		printerr("Native output/private profile required");quit(2);return
	seed(20261230)
	var app=load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	var path:="user://pose-native-%d-%d"%[OS.get_process_id(),Time.get_ticks_usec()]
	app.store=Slots.new(path,path+"/unused.json")
	# Use the production serializer, including required strength/endurance
	# arrays. The earlier hand-built incomplete document was correctly
	# rejected by SaveSlots on both before and after Windows.
	var fixture:=Game.new()
	fixture.save_store=app.store;fixture.slot_index=0;fixture.nickname="Позинг QA";fixture.height_cm=190
	fixture.growth.fill(1.0);fixture.physique=Game.Physique.clean({"fat":12.,"tone":2},fixture.growth)
	fixture.saved_population=7;fixture.hairstyle=3
	if not ck(fixture.save_game() and app.store.occupied(0),"Native career fixture saved and readable"):
		fixture.free();quit(1);return
	fixture.free()
	root.add_child(app);await frames(4);await app.start_slot(0,"Позинг QA")
	if not ck(is_instance_valid(app.game) and app.game.session_ready,"Actual menu and saved slot"):quit(1);return
	var g=app.game;var y=g.yard;var c=g.npc_crowd;var a=g.athlete
	g.set_process(false);g.set_physics_process(false);y.set_process(false)
	root.mode=Window.MODE_WINDOWED;root.min_size=Vector2i.ZERO;root.borderless=true
	await frames(3);root.size=Vector2i(1280,720);root.position=DisplayServer.screen_get_position(DisplayServer.window_get_current_screen())
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED);Engine.max_fps=0
	await frames(3)
	ck(supported_client(root.size),"Exact supported actual Windows client area")
	print("POSE_NATIVE_VIEWPORT side=",side," actual=",root.size)
	y.weather.set_quality(2);y.weather.set_weather(0);y.weather.set_time_mode(2);y.sync_time_visuals();y.park.set_visuals(2,0)
	ck(c.request_population(7),"Seven real residents")
	await frames(3)
	for i in 7:
		var resident:Dictionary=c.agents[i]
		var point:=Vector3(-15.4+float(i)*1.8,0,-23.8+(float(i%2)*0.45))
		ck(not g.walk_static_blocked(point),"Initial free resident location")
		resident.pos=point;resident.phase="rest";resident.timer=30.;resident.social_kind="";resident.station=-1;resident.speed=0.;resident.away=false;resident.path=[]
	a.position=CENTER;g.walk_pos=CENTER;a.rotation.y=PI
	a.anatomical_model.apply_skin_quality(3,true)
	a.walk(0.,0.,g.growth)
	if side=="after":
		ck("posing" in g,"Candidate scene action present")
		g.toggle_mount()
		ck(g.posing.active,"Actual stage interaction")
		for tick in 220:
			g.posing.attendance(g,.1);c.simulate(.1,[])
		var performers:=0;var viewers:=0
		for row in c.agents:
			performers+=1 if row.phase=="social" and row.social_kind=="pose_stage" else 0
			viewers+=1 if row.phase=="social" and row.social_kind=="pose_watch" else 0
		ck(performers==4 and viewers==3,"Four genuine arrived athletes and three genuine arrived observers")
		print("POSE_NATIVE_PRESENT ",performers," + player; viewers=",viewers)
	c._render_local_roster(true)
	await frames(3)
	for i in 7:
		var r=c.actors[i]
		if is_instance_valid(r):
			for n in 12:r._process(.1)
			r.actor.anatomical_model.finish_pose_frame();r.actor.anatomical_model.wait_tissue()
	if side=="after":
		for n in 12:g.posing.renderer.render(a,0,.1,g.growth,PI)
	a.anatomical_model.finish_pose_frame();a.anatomical_model.wait_tissue()
	for node in g.get_children():
		if node is CanvasLayer:node.visible=false
	app.process_mode=Node.PROCESS_MODE_DISABLED
	DirAccess.make_dir_recursive_absolute(out)
	await snap(y,CENTER+Vector3(0,5.1,10.5),CENTER+Vector3(0,1.15,0.75),6.8,"00_group")
	await snap(y,CENTER+Vector3(0,1.2,5.8),CENTER+Vector3(0,1.02,0),2.6,"01_player")
	if side=="after":
		# Sit in each of the 12 distinct live D7 poses. Same world/camera.
		for id in 12:
			for n in 12:g.posing.renderer.render(a,id,.1,g.growth,PI)
			a.anatomical_model.finish_pose_frame();a.anatomical_model.wait_tissue()
			await snap(y,CENTER+Vector3(0,1.18,5.8),CENTER+Vector3(0,1.02,0),2.6,"pose_%02d"%id)
		app.process_mode=Node.PROCESS_MODE_INHERIT
		g.posing.stop(g)
		ck(a.anatomical_model.visual_outfit()==g.outfit,"Stage clothing restored after actual action")
		app.process_mode=Node.PROCESS_MODE_DISABLED
	print("POSE_NATIVE_END side=",side," checks=",checks," errors=",failures)
	app.queue_free();await frames(3);quit(1 if failures else 0)
