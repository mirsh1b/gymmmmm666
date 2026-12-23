extends SceneTree
# Same route and actual renderer for the reference revision and the candidate.
# Only this tooling sets the camera path / three resident positions to make the comparison reproducible.
const Game=preload("res://game.gd")
const Slots=preload("res://save_slots.gd")
const Start=preload("res://save_menu.gd")
const Map=preload("res://district_map.gd")
const Layout=preload("res://station_layout.gd")
var review:=""
var before:=false
var checks:=0
var bad:=0

func _initialize()->void:call_deferred("run")
func check(ok:bool,what:String)->void:
	checks+=1
	if not ok:bad+=1;push_error(what)
func step(n:int=3)->void:
	for tick in n:await process_frame
func snap(name:String)->void:
	if review.is_empty():return
	await RenderingServer.frame_post_draw
	var im:=root.get_texture().get_image()
	check(im!=null and not im.is_empty() and im.save_png(review.path_join(name+".png"))==OK,"Capture "+name)
func key(code:Key)->InputEventKey:
	var e:=InputEventKey.new();e.physical_keycode=code;e.keycode=code;e.pressed=true;return e

func run()->void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):review=arg.trim_prefix("--output=")
		if arg=="--baseline":before=true
	if not review.is_empty():
		DirAccess.make_dir_recursive_absolute(review)
		check(RenderingServer.get_current_rendering_method()=="forward_plus" and DisplayServer.get_name()!="headless","Requires genuine Forward+")
		print("RENDERER ",RenderingServer.get_current_rendering_method()," ",RenderingServer.get_video_adapter_name()," / ",DisplayServer.get_name())
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_size=Vector2i(1920,1080);root.content_scale_factor=.85;root.size=Vector2i(1280,720)
	var d:="user://field_ui_%d"%Time.get_ticks_usec()
	var menu:=Start.new();menu.store=Slots.new(d,d.path_join("prior.json"));root.add_child(menu);await step(5)
	await snap("01-career")
	if not before:
		check(menu.get("home_action").has_focus() and menu.get("home_slot")==0,"New career is the primary entry, not the LAN action")
	menu.queue_free();await step()
	var g:Node=Game.new();g.save_store=Slots.new(d,d.path_join("prior.json"));g.slot_index=1
	root.add_child(g);await step(5)
	g.set_physics_process(false);g.yard.set_process(false);g.npc_crowd.set_process(false)
	var cam:Camera3D=g.yard.camera
	var base:=Layout.center(0)
	g.walk_pos=base+Vector3(-1.6,0,1.3);g.athlete.position=g.walk_pos
	g.yard.weather.set_time_mode(0);g.yard.weather.set_weather(2)
	g.npc_crowd.apply_population_target(3)
	var subjects:=[base,base+Vector3(.68,0,.24),base+Vector3(1.38,0,.45)]
	var ids:Array[int]=[]
	for i in g.npc_crowd.agents.size():
		if not bool(g.npc_crowd.agents[i].get("population_absent",false)):
			ids.append(i)
			if ids.size()==3:break
	check(ids.size()==3,"Real population setting supplies three present residents")
	if ids.size()!=3:quit(1);return
	for i in 3:
		var a:Dictionary=g.npc_crowd.agents[ids[i]]
		a.merge({"pos":subjects[i],"yaw":PI,"speed":0,"phase":"train" if i==0 else "rest","ex":0,"blend":1.0 if i==0 else 0.0,"height":.5,"speech":"Работаем ровно." if i==1 else "","speech_left":2.0 if i==1 else 0.0},true)
	g.npc_crowd._render_local_roster(true)
	g.refresh_hud();await step()
	var count_min:=99
	for j in 18:
		var angle:=lerpf(-.30,.30,float(j)/17)
		cam.position=base+Vector3(sin(angle)*5.5,2.2,cos(angle)*5.5)
		cam.look_at(base+Vector3(0,1.6,0))
		g.npc_crowd.update_nameplates()
		await step(2)
		if not before:
			var overlay=g.npc_crowd.get("nameplates")
			var seen:Array[Rect2]=[]
			for card:PanelContainer in overlay.cards:
				if not card.is_visible_in_tree():continue
				var rect:=card.get_global_rect()
				for other in seen:check(not rect.intersects(other),"Resident names/speech may not overlap")
				seen.append(rect)
			count_min=mini(count_min,seen.size())
		if j in [0,8,17]:await snap("02-bar-%02d"%j)
	if not before:
		check(count_min>=2,"At least two close residents remain readable throughout the orbit, without 3D text doubles (min %d)"%count_min)
		for i in 3:check(not g.npc_crowd.actors[ids[i]].tag is Label3D,"Resident uses a projection anchor, not another 3D caption")
		check(g.vitals_label.text.contains("2400 ккал") and g.vitals_label.is_visible_in_tree(),"Persistent reserve and player mass")
		g._input(key(KEY_I));await step()
		check(g.character_panel.visible and g.character_bars.size()==8 and g.character_stats[5].text.contains("%"),"I opens real fat, eight groups and strength/endurance")
	else:g.open_character_menu()
	await snap("03-profile")
	g.close_character_menu()
	g.walk_pos=Map.SHOP_POINTS["grocery"];g.athlete.position=g.walk_pos
	check(g.campus_shop.enter(),"Actual grocery counter accepts entry")
	await step();await snap("04-grocery")
	if not before:
		var shop=g.campus_shop
		shop.tabs[2].pressed.emit();check(shop.buttons.drink.visible and not shop.buttons.snack.visible,"Drink shelf is not food")
		shop.tabs[1].pressed.emit();check(shop.buttons.snack.visible and not shop.buttons.drink.visible,"Food shelf is not drinks")
		check(shop.product_icons.snack.item=="snack" and shop.product_icons.meal.item=="meal","Distinct item illustrations")
	g.campus_shop.close()
	g.walk_pos=Map.SHOP_POINTS["sports"];g.athlete.position=g.walk_pos
	check(g.campus_shop.enter(),"Actual sports counter accepts entry")
	g.campus_shop.select_shelf(2);await step();await snap("05-kit")
	g.campus_shop.close()
	if not before and preload("res://npc_faces.gd").clean_id(39)==39:
		g.walk_pos=g.yard.locker_position+Vector3(0,0,-.65);g.athlete.position=g.walk_pos
		g.open_wardrobe();await step()
		check(g.wardrobe_open,"Locker opens at its real position")
		g.face_select.item_selected.emit(8)
		check(g.athlete.anatomical_model.face_identity==39 and g.player_face==-1,"Live preview never commits a face early")
		await snap("06-locker")
		g.close_wardrobe(false);check(g.athlete.anatomical_model.face_identity==-1 and g.player_face==-1,"Cancel restores original face")
		g.walk_pos=g.yard.locker_position+Vector3(0,0,-.65);g.athlete.position=g.walk_pos
		g.open_wardrobe();g.face_select.item_selected.emit(1);g.close_wardrobe(true)
		check(int(g.save_store.read_slot(g.slot_index).get("face_id",-100))==32 and g.athlete.anatomical_model.face_identity==32,"Saving the chosen concrete face writes the same ID to the career")
	if not before and "squat_stack" in g:
		g.mounted=true;g.exercise=22;g.station=22;g.mount_blend=1.;g.refresh_hud();await step()
		var back:=InputEventJoypadButton.new();back.button_index=JOY_BUTTON_BACK;back.pressed=true;g._input(back)
		check(g.bench_plate_select.has_focus() and not g.plus.is_visible_in_tree(),"Controller selects the squat plate list, never a hidden +/-")
		g.leave_field_controls()
	if not before and g.has_method("set_explosive_effort"):
		g.mounted=true;g.exercise=0;g.station=0;g.mount_blend=1.;g.refresh_hud()
		check(g.set_plan_panel.burst.value==50.,"Fresh career begins at 50% effort")
		g._input(key(KEY_BRACKETRIGHT));check(g.explosive_effort==55.,"Right bracket controls the actual session property")
		g.set_plan_panel.burst.value=100.;check(g.explosive_effort==100.,"Pointer slider controls the actual session")
		var pad:=InputEventJoypadButton.new();pad.button_index=JOY_BUTTON_LEFT_SHOULDER;pad.pressed=true;g._input(pad)
		check(g.explosive_effort==95.,"LB changes effort without changing weight")
		await step();await snap("06-effort")
	g.queue_free();await step(3)
	print("Field UI ",checks," checks, ",bad," failures; minimum distinct cards during orbit=",count_min)
	quit(int(bad>0))
