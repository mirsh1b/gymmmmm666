extends SceneTree
## Same actual saved-career, grocery and Tab controls on before/after.
const Start=preload("res://startup.gd")
const G=preload("res://game.gd")
const N=preload("res://sport_nutrition.gd")
const Slots=preload("res://save_slots.gd")
const Map=preload("res://district_map.gd")
const C=preload("res://career_composition.gd")
const DT=1./60.
var frame_px:=Vector2i.ZERO
var g:G;var side:="after";var dir:="";var checks:=0;var bad:=0
func _initialize()->void:call_deferred("go")
func ck(ok:bool,msg:String)->void:
	checks+=1
	if not ok:bad+=1;printerr("FAIL ",msg)
func frames(n:=3)->void:
	for i in n:await process_frame
func key(k:Key,on:bool)->void:
	var e:=InputEventKey.new();e.keycode=k;e.physical_keycode=k;e.pressed=on;Input.parse_input_event(e);Input.flush_buffered_events()
func tap(k:Key)->void:key(k,true);key(k,false)
func physical(k:Key)->void:
	key(k,true);g._physics_process(DT);key(k,false);g._physics_process(DT)
func capture(name:String)->void:
	if dir.is_empty():return
	await frames(2);await RenderingServer.frame_post_draw
	var im:=root.get_texture().get_image()
	if im==null or im.is_empty():ck(false,"native nonempty "+name);return
	if frame_px==Vector2i.ZERO:frame_px=im.get_size()
	ck(im.get_size()==frame_px and im.get_width()>=940 and im.get_height()>=530 and im.save_png(dir.path_join(name+".png"))==OK,"native original matched client viewport "+name)
	print("NUTRITION FRAME stage=",name," px=",im.get_width(),"x",im.get_height()," side=",side)
func stats()->Dictionary:return C.stats(g.composition_v1,g.height_cm,g.growth,g.physique)
func buy_meals(count:int)->void:
	g.walk_pos=Map.SHOP_POINTS.grocery;g.athlete.position=g.walk_pos;g.refresh_hud();g.last_e=false;physical(KEY_E);await frames()
	var sh:=g.campus_shop;ck(sh.visible and sh.store=="grocery","physical E opens actual grocery")
	var coins:=g.economy.balance
	for i in count:sh.buttons.meal.pressed.emit();await frames(1)
	ck(g.economy.balance==coins-18*count and g.economy.stock_count("meal")==count,"actual paid grocery stock")
	sh.close_button.pressed.emit();await frames();g.toggle_bag();await frames()
	var prior_fatigue:=float(g.fatigue[0]);var prior_grip:=g.grip_fatigue;var prior_power:=g.power_fatigue
	for i in count:g.bag_items.meal.pressed.emit();await frames(1)
	if count==1:ck(absf(float(g.fatigue[0])-maxf(0.,prior_fatigue-35.))<1.e-6 and absf(g.grip_fatigue-maxf(0.,prior_grip-21.))<1.e-6 and absf(g.power_fatigue-maxf(0.,prior_power-21.))<1.e-6,"actual meal recovery35 and grip/power21")
	ck(g.economy.stock_count("meal")==0,"actual bag food use")
	g.toggle_bag();await frames()
func real_rep(goal:int)->bool:
	for tick in range(3600):
		if g.failed:return false
		if g.reps>=goal:return true
		g.control_cooldown=maxf(0.,g.control_cooldown-DT);g.decay_training_dose(DT)
		var effort:=g.dip_lowered if g.exercise==22 else not g.reached_top
		if g.uses_grip() and not g.grip_step(DT,effort or (g.height>0. and not g.reached_top)):return false
		if g.exercise==22:g.squat_step(DT,effort,false)
		else:g.dynamic_step(DT,effort,g.sway>=.34 and g.control_cooldown<=0.)
		g.total_training+=DT
	return false
func work(tag:String)->void:
	var before:=stats();var groups:Array=g.physique.groups.duplicate()
	for i in range(12):
		g.exercise=1 if i%2==0 else 22;g.mass=20. if g.exercise==22 else 0.
		g.reset_set();g.active=true;ck(real_rep(5),"actual clean five reps "+tag);g.finish_set()
		g.resting=true;g.recover_step(30.);g.decay_training_dose(30.)
	var after:=stats();ck(g.athlete.anatomical_model.physique_growth==g.growth and g.athlete.anatomical_model.physique==g.physique,"real player visual inputs match settled body")
	ck(absf(float(after.total_kg)-g.body_mass())<1.e-7,"controller mass matches measured stats")
	if side=="after":
		ck(float(after.total_kg)-float(after.fat_kg)>=float(before.total_kg)-float(before.fat_kg)-1.e-6 and float(after.muscle_kg)>=float(before.muscle_kg)-1.e-6,"no existing tissue loss")
		ck((after.fat_kg<before.fat_kg) if tag=="cut" else (after.fat_kg>before.fat_kg),"selected reserve actually changes adipose")
		for i in range(16):ck(float(g.physique.groups[i])>=float(groups[i])-1.e-8,"real regional growth preserved")
	print("NATIVE NUTRITION ",tag," ",JSON.stringify({"before":before,"after":after,"kcal":g.nutrition.kcal,"cash":g.economy.balance}))
	# Actual Tab UI, same scroll to live financial/physical stats.
	tap(KEY_TAB);await frames();var board:=g.status_board;ck(board.visible,"physical Tab opens actual dashboard")
	board.tabs.get_child(1).pressed.emit();board.refresh();await frames();board.scroll.scroll_vertical=99999;await frames()
	ck(board.body_details.text.contains("Мышцы %.1f кг"%after.muscle_kg) and board.body_details.text.contains("жир %.1f кг"%after.fat_kg) and board.summary.text.contains("%.1f кг"%after.total_kg),"live real mass and tissue readouts")
	await capture(tag+"-tab");tap(KEY_ESCAPE);await frames()
	# Actual player model, same scene and camera without any photo manipulation.
	g.walk_pos=Vector3(0,0,14.4);g.athlete.position=g.walk_pos;g.athlete.rotation.y=0.;g.yard.camera.position=g.walk_pos+Vector3(1.8,1.3,3.8);g.yard.camera.look_at(g.walk_pos+Vector3.UP*.95);g.yard.camera.current=true
	g.refresh_hud();await capture(tag+"-body")
func go()->void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--side="):side=a.trim_prefix("--side=")
		if a.begins_with("--png="):dir=a.trim_prefix("--png=")
	if not dir.is_empty():
		DirAccess.make_dir_recursive_absolute(dir);ck(DisplayServer.get_name()!="headless" and RenderingServer.get_current_rendering_method()=="forward_plus","native Windows renderer");print("NUTRITION RENDER ",RenderingServer.get_current_rendering_method()," ",RenderingServer.get_video_adapter_name())
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS;root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP;root.content_scale_size=Vector2i(1920,1080);root.content_scale_factor=.85;root.size=Vector2i(960,540)
	seed(42872);var app:=Start.new();var d:="user://nutrition-native-"+str(Time.get_ticks_usec());app.store=Slots.new(d,d+"/legacy.json")
	var fixture:=G.new();fixture.save_store=app.store;fixture.slot_index=0;fixture.nickname="Атлет";fixture.height_cm=167;fixture.growth.fill(.6);fixture.physique=G.Physique.clean({"fat":18.},fixture.growth);fixture.strength.fill(73.);fixture.endurance.fill(140.);fixture.nutrition.restore({"kcal":0.});fixture.economy.balance=200;ck(fixture.save_game(),"real existing 80kg fixture saved before loading normal menu");fixture.free()
	root.add_child(app);await frames();await app.start_slot(0,"Атлет");g=app.game
	if not is_instance_valid(g) or not g.session_ready:quit(3);return
	g.set_process(false);g.set_physics_process(false);g.npc_crowd.set_process(false);g.yard.set_process(false);g.yard.set_physics_process(false)
	if not dir.is_empty():
		root.mode=Window.MODE_WINDOWED;root.min_size=Vector2i.ZERO;root.size=Vector2i(960,540)
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED);Engine.max_fps=0
		g.yard.weather.set_quality(2);g.yard.weather.set_weather(0);g.yard.weather.set_time_mode(2);g.yard.sync_time_visuals();await frames(4)
	ck(absf(g.body_mass()-80.)<1.e-7 and g.nutrition.kcal==0. and g.economy.balance==200,"actual career input loaded")
	g.fatigue.fill(50.);g.grip_fatigue=50.;g.power_fatigue=50.
	await buy_meals(1);ck(g.nutrition.kcal==1000. and g.economy.balance==182,"actual affordable cut fuel")
	g.walk_pos=Map.SHOP_POINTS.grocery;g.athlete.position=g.walk_pos;g.refresh_hud();g.last_e=false;physical(KEY_E);await frames()
	if side=="after":ck(g.nutrition_status().get("fat_mode")=="Сушка" and g.campus_shop.buttons.meal.tooltip_text.contains("+10%"),"actual cut status and paid meal quality catalogue")
	await capture("cut-shop");g.campus_shop.close_button.pressed.emit();await frames();await work("cut")
	await buy_meals(5);ck(g.nutrition.kcal>=4800. and g.economy.balance==92,"actual bulk meal budget")
	g.walk_pos=Map.SHOP_POINTS.grocery;g.athlete.position=g.walk_pos;g.refresh_hud();g.last_e=false;physical(KEY_E);await frames()
	if side=="after":ck(g.nutrition_status().get("fat_mode")=="Набор","actual bulk status")
	await capture("bulk-shop");g.campus_shop.close_button.pressed.emit();await frames();await work("bulk")
	var final:=stats();var saved:=G.new();saved.save_store=app.store;saved.slot_index=0;saved.load_game();var recovered:=C.stats(saved.composition_v1,saved.height_cm,saved.growth,saved.physique)
	ck(absf(float(final.total_kg)-float(recovered.total_kg))<1.e-6 and absf(float(final.muscle_kg)-float(recovered.muscle_kg))<1.e-6 and absf(float(final.fat_kg)-float(recovered.fat_kg))<1.e-6,"actual live save reopen")
	if not dir.is_empty():var f:=FileAccess.open(dir.path_join("slot.json"),FileAccess.WRITE);f.store_string(JSON.stringify(app.store.read_slot(0)));f.close()
	saved.free();app.queue_free();await frames();print("NUTRITION NATIVE RESULT ",side," ",checks," checks ",bad," failures");quit(1 if bad else 0)
