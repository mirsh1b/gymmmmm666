extends SceneTree
# Same proof runs on the published before and the candidate after. No production toggles.
const Startup=preload("res://startup.gd")
const Slots=preload("res://save_slots.gd")
const C=preload("res://career_composition.gd")
const Body=preload("res://body_composition.gd")
const Stations=preload("res://station_layout.gd")
const OLD=Vector3(4.5,0,3.)
var g;var before:=false;var dir:="";var side:="after";var total:=0;var bad:=0
func _initialize()->void:call_deferred("go")
func ck(ok:bool,m:String)->void:
	total+=1
	if not ok:bad+=1;printerr("FAIL "+m)
func frames(n:=2):
	for i in n:await process_frame
func key(k:Key,on:bool):
	var ev:=InputEventKey.new();ev.keycode=k;ev.physical_keycode=k;ev.pressed=on;Input.parse_input_event(ev);Input.flush_buffered_events()
func tap(k:Key):key(k,true);key(k,false)
func step(n:int):
	for i in n:g._physics_process(1./60.)
func physical(k:Key):
	key(k,true);step(1);key(k,false);step(1)
func place(pos:Vector3):
	g.walk_pos=pos;g.athlete.position=pos;step(2);g.refresh_hud()
func capture(label:String):
	if dir.is_empty():return
	await frames(2);await RenderingServer.frame_post_draw
	var im:=root.get_texture().get_image();print("SCALE_FRAME ",side," ",label," view=",g.yard.camera.position," pixel=",im.get_size());ck(im!=null and not im.is_empty() and im.save_png(dir.path_join(label+".png"))==OK,"Save original Windows "+label)
func go():
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--side="):side=a.trim_prefix("--side=");before=side=="before"
		if a.begins_with("--png="):dir=a.trim_prefix("--png=")
	if not dir.is_empty():
		DirAccess.make_dir_recursive_absolute(dir);ck(DisplayServer.get_name()!="headless" and RenderingServer.get_current_rendering_method()=="forward_plus","Actual native Windows renderer");print("SCALE_RENDER ",RenderingServer.get_current_rendering_method()," ",RenderingServer.get_video_adapter_name())
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS;root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP;root.content_scale_size=Vector2i(1920,1080);root.content_scale_factor=.85;root.size=Vector2i(1280,720)
	var app:=Startup.new();var d:="user://retired-scale-"+str(Time.get_ticks_usec());app.store=Slots.new(d,d+"/legacy.json");root.add_child(app);await frames(3);await app.start_slot(0,"Север");g=app.game;g.set_process(false);g.set_physics_process(false)
	ck(g.session_ready,"Actual persisted solo career")
	var y=g.yard;y.set_process(false);y.set_physics_process(false);var mesh_count:=0;var sign_count:=0
	for ch in y.get_children():
		if ch is MeshInstance3D and ch.position.distance_to(OLD+Vector3.UP*.035)<.001:mesh_count+=1
	for label in y.equipment_labels:
		if label.text=="ВЕСЫ":sign_count+=1
	ck(mesh_count==(1 if before else 0) and sign_count==(1 if before else 0),"Physical deck and its floating sign both disappear")
	ck(y.park.obstacles.size()==117 and y.park.camera_solids.size()==30 and y.park.lamp_positions.size()==29,"Other physics and camera registrations identical")
	# Show the same camera and career at the exact old location.
	place(OLD);y.camera.position=Vector3(5.5,1.52,5.3);y.camera.look_at(OLD+Vector3.UP*.28);y.camera.current=true
	ck(g.floor_training_safe(OLD)==not before,"Only obsolete no-floor radius is unblocked")
	if before:ck(g.get("right_panel").visible and g.message.contains("Весы"),"Baseline automatically opens physical readout")
	else:ck(not g.get("status_board").visible and not g.message.contains("Весы"),"No automatic statistics or tooltip in old location")
	await capture("old_spot")
	# Tab is the same non-pausing action away from all legacy equipment.
	place(Vector3(0,0,14.4));var saved:Dictionary=g.composition_v1.duplicate(true);var physique:Dictionary=g.physique.duplicate(true);var cash:int=g.economy.balance
	tap(KEY_TAB);await frames();var board=g.status_board;ck(board.is_visible_in_tree() and board.muscles.visible,"Physical Tab anywhere")
	var c:=C.stats(g.composition_v1,g.height_cm,g.growth,g.physique,float(g.local_pump.max()),Body.conditioning(g.strength,g.endurance))
	ck(board.summary.text.contains(str(g.height_cm)+" см") and board.summary.text.contains("%.1f кг"%c.total_kg) and board.summary.text.contains("%.1f%%"%c.fat_percent),"Same saved height, mass, fat")
	board.tabs.get_child(1).pressed.emit();board.refresh();await frames();board.scroll.scroll_vertical=99999;await frames()
	if not before:
		ck(board.body_details.is_visible_in_tree() and board.body_details.text.contains("Мышцы %.1f кг"%c.muscle_kg) and board.body_details.text.contains("жир %.1f кг"%c.fat_kg) and board.body_details.text.contains("форма %.0f%%"%(c.fitness*100.)) and board.body_details.text.contains("падения %d"%g.deaths),"All retired tissue, fitness and fall values really readable")
		ck(board.condition_details.text.contains("рельеф %d%%"%roundi(c.definition*100.)) and board.condition_details.text.contains("венозность %d%%"%roundi(c.vascularity*100.)) and board.condition_details.text.contains("памп %d%%"%roundi(c.pump*100.)),"Read-only material/body indices directly on Tab")
		ck(board.scroll.get_global_rect().intersects(board.body_details.get_global_rect()) and board.scroll.get_global_rect().intersects(board.condition_details.get_global_rect()),"Both lines scroll into the actual viewport")
	for i in 6:ck(board.cells[i][1].text=="%.1f"%g.strength[i] and board.cells[i][2].text=="%.1f"%g.endurance[i] and board.cells[i][4].text=="%.2f"%g.last_load[i],"Original six performance axes")
	if not before and dir.is_empty():
		for wh in [Vector2i(800,600),Vector2i(1280,720),Vector2i(1920,1080)]:
			root.size=wh;await frames()
			for pref in [0,1,2]:
				g.hud_text_index=pref;g.apply_hud_text_scale();board.fit();await frames(3)
				# A font/layout change invalidates the previous scroll range until the container sorts.
				board.scroll.scroll_vertical=roundi(board.scroll.get_v_scroll_bar().max_value);await frames(2)
				var clip:Rect2=board.scroll.get_global_rect()
				for readout:Label in [board.body_details,board.condition_details]:
					var item:=readout.get_global_rect()
					if not clip.grow(2.).encloses(item) or readout.get_visible_line_count()!=readout.get_line_count():print("SCALE_LAYOUT ",wh," pref=",pref," clip=",clip," item=",item," lines=",readout.get_visible_line_count(),"/",readout.get_line_count()," scroll=",board.scroll.scroll_vertical," max=",board.scroll.get_v_scroll_bar().max_value)
					ck(clip.grow(2.).encloses(item) and readout.is_visible_in_tree() and readout.get_visible_line_count()==readout.get_line_count(),"Every old measurement fits and can be read at "+str(wh)+" pref="+str(pref))
		root.size=Vector2i(1280,720);g.hud_text_index=1;g.apply_hud_text_scale();board.fit();await frames();board.scroll.scroll_vertical=99999
	await capture("tab_details");tap(KEY_ESCAPE);ck(not board.visible and g.economy.balance==cash and g.physique==physique and g.composition_v1==saved,"Inspection does not mutate career")
	# Physical F on the old object, then normal F on an exercise mat in both revisions.
	place(OLD);physical(KEY_F);ck(g.mounted==not before,"F now means the normal floor action, never weighing")
	if not before:
		step(120);physical(KEY_E);step(140);ck(not g.mounted,"Normal E dismount preserved on the reopened floor")
	place(Stations.FLOOR_POINTS[1]);physical(KEY_F)
	y.camera.position=Vector3(4.6,1.84,10.6);y.camera.look_at(Stations.FLOOR_POINTS[1]+Vector3.UP*.65)
	step(125);ck(g.mounted and g.exercise==1 and not g.active,"Floor remains mounted")
	key(KEY_SPACE,true);step(7);tap(KEY_TAB);ck(g.active and board.visible,"Real Tab during an active floor set")
	await capture("live_set")
	for i in 300:
		if g.reached_top or g.failed:break
		step(1)
	key(KEY_SPACE,false)
	for i in 300:
		if g.reps>0 or g.failed:break
		step(1)
	ck(g.reps==1 and not g.failed and board.visible,"Real counted rep without closing Tab")
	tap(KEY_TAB);g.finish_set();g.save_game();app.end_game();await frames(3);await app.start_slot(0);g=app.game;g.set_process(false);g.set_physics_process(false);tap(KEY_TAB);ck(g.status_board.visible and g.status_board.title.text.contains("Север"),"Same save loads; statistics still available")
	app.queue_free();await frames();print("SCALE_RETIRE side=",side," checks=",total," errors=",bad," meshes=",mesh_count," signs=",sign_count);quit(1 if bad else 0)
