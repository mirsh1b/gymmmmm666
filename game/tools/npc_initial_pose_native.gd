extends SceneTree
## Actual new-career input, first roster display and mature idle at fixed steps.
const Slots=preload("res://save_slots.gd")
var side:="";var out:="";var fail:=0;var checks:=0
func _initialize()->void:call_deferred("go")
func ck(ok:bool,what:String)->void:
	checks+=1
	if not ok:fail+=1;push_error(what)
func frames(n:int)->void:
	for i in n:await process_frame
func key(code:Key,unicode_value:=0)->void:
	for down in [true,false]:
		var e:=InputEventKey.new();e.pressed=down;e.keycode=code;e.physical_keycode=code;e.unicode=unicode_value if down else 0
		Input.parse_input_event(e);Input.flush_buffered_events()
func sample(g:Node,label:String)->Dictionary:
	var visible:=0;var absent:=0;var bad:=0;var pending:=0;var idle_count:=0;var lo:=180.;var hi:=0.
	for i in g.npc_crowd.actors.size():
		var r=g.npc_crowd.actors[i]
		if not is_instance_valid(r) or not r.visible:continue
		var a=r.actor;var model=a.anatomical_model;var c=model.cz_d7_visual
		if not c.valid:continue
		var rig:Skeleton3D=c.render_rig
		var l:Vector3=rig.get_bone_global_pose(c.source_id("Forearm.L")).origin-rig.get_bone_global_pose(c.source_id("UpperArm.L")).origin
		var rr:Vector3=rig.get_bone_global_pose(c.source_id("Forearm.R")).origin-rig.get_bone_global_pose(c.source_id("UpperArm.R")).origin
		var angle:=Vector2(rad_to_deg(l.angle_to(Vector3.DOWN)),rad_to_deg(rr.angle_to(Vector3.DOWN)))
		var phase:=str(g.npc_crowd.agents[i].phase)
		var stationary:bool=phase in ["rest","walk","social_walk"] and float(g.npc_crowd.agents[i].speed)<.18
		visible+=1;absent+=int(a.last_pose.is_empty());pending+=int(model.pose_task>=0)
		if stationary:
			idle_count+=1;bad+=int(minf(angle.x,angle.y)>30.);lo=minf(lo,minf(angle.x,angle.y));hi=maxf(hi,maxf(angle.x,angle.y))
	print("NPC_FIRST_POSE side=",side," label=",label," visible=",visible," no_pose=",absent," pose_pending=",pending," stationary=",idle_count," arms_out=",bad," angle_minmax=",lo,"/",hi)
	return {"visible":visible,"absent":absent,"pending":pending,"idle":idle_count,"bad":bad}
func screenshot(g:Node,name:String,eye:Vector3,target:Vector3)->void:
	if out.is_empty():return
	g.yard.camera.position=eye;g.yard.camera.look_at(target);g.yard.camera.current=true
	for i in 4:
		await process_frame;await RenderingServer.frame_post_draw
	var im:Image=root.get_texture().get_image()
	ck(im!=null and not im.is_empty() and im.get_width()>=940 and im.get_height()>=530 and im.save_png(out.path_join(name+".png"))==OK,"Original client viewport: "+name)
	print("NPC_FIRST_FRAME side=",side," name=",name," eye=",eye," target=",target," px=",im.get_size())
func go()->void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--side="):side=a.trim_prefix("--side=")
		if a.begins_with("--png="):out=a.trim_prefix("--png=")
	if not side in ["before","after"]:quit(2);return
	if not out.is_empty():
		if DisplayServer.get_name()=="headless":quit(2);return
		DirAccess.make_dir_recursive_absolute(out);root.mode=Window.MODE_WINDOWED;root.min_size=Vector2i.ZERO;root.size=Vector2i(960,540)
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED);Engine.max_fps=0
	seed(270612)
	var app=load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	var path:="user://npc-pose-proof-%d-%d"%[OS.get_process_id(),Time.get_ticks_usec()]
	app.store=Slots.new(path,path+"/legacy.json");root.add_child(app);await frames(4)
	ck(is_instance_valid(app.menu) and app.menu.visible and not app.store.occupied(0),"Actual menu with empty career")
	key(KEY_1);await frames(2)
	ck(is_instance_valid(app.menu.nickname_dialog) and app.menu.nickname_dialog.visible,"1 opens nickname dialog")
	if fail:quit(1);return
	app.menu.nickname_input.grab_focus()
	for item in [[KEY_N,110],[KEY_P,112],[KEY_C,99]]:key(item[0],item[1])
	ck(app.menu.nickname_input.text=="npc","Real nickname keyboard entry")
	await frames(2);app.menu.nickname_input.grab_focus();key(KEY_ENTER);await frames(2)
	var deadline:=Time.get_ticks_msec()+120000
	while (not is_instance_valid(app.game) or not app.game.session_ready) and Time.get_ticks_msec()<deadline:await process_frame
	ck(is_instance_valid(app.game) and app.game.session_ready and app.store.occupied(0),"Enter creates a playable saved career")
	if fail:quit(1);return
	var g=app.game
	while g.npc_crowd.actors.size()<30 and Time.get_ticks_msec()<deadline:await process_frame
	ck(g.nickname=="npc" and g.npc_crowd.actors.size()==30,"All thirty actual NPCs")
	if fail:quit(1);return
	var first:=sample(g,"first")
	ck(first.visible==30 and first.idle>=20,"Thirty visible, actual resting roster")
	if side=="after":ck(first.absent==0 and first.pending==0 and first.bad==0,"First solved D7 pose before render, no resting arms-out")
	else:ck(first.absent>0 and first.bad>0,"Original first-frame A-pose reproduced")
	g.yard.weather.set_quality(2);g.yard.weather.set_weather(0);g.yard.weather.set_time_mode(2);g.yard.sync_time_visuals();g.yard.park.set_visuals(2,0)
	# Capture first-frame state without letting baseline catch up during GPU draw.
	app.process_mode=Node.PROCESS_MODE_DISABLED
	await screenshot(g,"first-park",Vector3(4.6,2.35,5.1),Vector3(-.2,1.15,.1))
	var index:=0;var nearest:=INF;var interest:=Vector3(-.2,0,.1)
	for i in g.npc_crowd.actors.size():
		var resident=g.npc_crowd.actors[i]
		if not is_instance_valid(resident) or not resident.visible:continue
		var d:float=resident.position.distance_squared_to(interest)
		if d<nearest:nearest=d;index=i
	var r=g.npc_crowd.actors[index];var origin:Vector3=r.position;var front:=Vector3.FORWARD.rotated(Vector3.UP,r.actor.rotation.y)
	print("NPC_CLOSE identity=",index," position=",origin," yaw=",r.actor.rotation.y)
	await screenshot(g,"first-near",origin+front*3.+Vector3.UP*1.35,origin+Vector3.UP*.98)
	app.process_mode=Node.PROCESS_MODE_INHERIT
	await frames(120)
	var late:=sample(g,"120")
	ck(late.visible==30 and late.absent==0 and late.bad==0,"After 120 frames, all residents posed and no resting A pose")
	app.process_mode=Node.PROCESS_MODE_DISABLED
	await screenshot(g,"late-park",Vector3(4.6,2.35,5.1),Vector3(-.2,1.15,.1))
	print("NPC_FIRST_END side=",side," checks=",checks," errors=",fail)
	app.queue_free();await frames(3);quit(1 if fail else 0)
