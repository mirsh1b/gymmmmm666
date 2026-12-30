extends "res://tools/practice_circuit_scene_test.gd"
## This same test also runs on unmodified #778 with -- --before.
## Only the athlete's approach to each station is positioned by the harness.
const MainBook=preload("res://record_book.gd")
var before_build:=false
var readouts:={}
func measure(g:Node,stage:String)->Dictionary:
	var b=g.record_book
	var state:Dictionary={}
	for p in b.get_property_list():
		if p.name=="club":state=b.get("club");break
	var snap:Dictionary={"rank":int(state.get("rank",-1)),"need":int(state.get("need",-1)),"have":int(state.get("have",-1)),"summary":b.summary.text,"records":g.records.duplicate(true),"balance":g.economy.balance,"claimed":g.economy.claimed.duplicate(true),"kcals":float(g.nutrition.status().get("kcal",-1)),"body":g.body_mass(),"strength":g.strength.duplicate(),"endurance":g.endurance.duplicate(),"growth":g.growth.duplicate(),"grip":g.grip_strength,"mastery":g.mastery.duplicate(),"nutrition":g.nutrition.status().duplicate(true)}
	readouts[stage]=snap
	return snap
func read_journal(g:Node)->void:
	tap(g,KEY_J);await settle(8)
	ck(g.record_book.is_visible_in_tree(),"physical J opens actual journal")
func hide_journal(g:Node)->void:
	g.record_book.hide();await settle(3);g.refresh_hud()
func run()->void:
	before_build="--before" in OS.get_cmdline_user_args()
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP
	root.content_scale_size=Vector2i(1920,1080);root.content_scale_factor=.85;root.size=Vector2i(800,600)
	seed(42872)
	var scene:String=ProjectSettings.get_setting("application/run/main_scene")
	var app=load(scene).instantiate()
	var folder:="user://club_standards_%d_%d"%[OS.get_process_id(),Time.get_ticks_usec()]
	app.store=Slots.new(folder,folder.path_join("unused.json"));root.add_child(app);await settle()
	ck(app.name=="WorkoutApp" and is_instance_valid(app.menu),"project.godot entry → real slot menu")
	await app.start_slot(0,"Норматив")
	var g=app.game
	if not is_instance_valid(g) or not g.session_ready:
		ck(false,"failed to enter live yard");quit(1);return
	g.set_process(false);g.set_physics_process(false);g.npc_crowd.set_process(false)
	g.hud_text_index=2;g.apply_hud_text_scale();g.refresh_hud();await settle()
	var wallet:int=g.economy.balance
	await read_journal(g);var fresh:=measure(g,"fresh")
	ck(fresh.rank==(-1 if before_build else 0) and g.records.is_empty(),"fresh title / no fictional records")
	await hide_journal(g)
	ck(mount(g,9),"physical E on free bar");hang(g,1.15);finish(g)
	await read_journal(g);var partial:=measure(g,"partial")
	ck(partial.have==(-1 if before_build else 0) and g.records.get("9:0",0.)<2.,"1.15s hold cannot count")
	await hide_journal(g);ck(mount(g,9),"remount after normal recovery");hang(g,2.18);finish(g)
	await read_journal(g);var first:=measure(g,"hang")
	ck(first.have==(-1 if before_build else 1) and first.rank==(-1 if before_build else 0) and g.records.get("9:0",0.)>=2.,"one genuine discipline, no title")
	await hide_journal(g)
	ck(mount(g,1),"physical F on free mat");reps(g,1,3)
	ck(g.reps==3 and g.records.get("1:0",0.)==3.,"three genuine counted repetitions")
	finish(g);var popup:String=g.record_popup_text.text
	ck(popup.contains("Дебют")!=before_build,"finish-set notices the actual title crossing")
	await read_journal(g);var earned:=measure(g,"debut")
	ck(earned.rank==(-1 if before_build else 1) and not g.economy.claimed.size() and g.economy.balance==wallet,"first title; no milestone, currency or power granted for title")
	var b=g.record_book
	b.tabs[MainBook.ACHIEVEMENTS].pressed.emit();await settle()
	var found:=false
	for label in b.list.find_children("*","Label",true,false):
		if label.text.contains("Клубная ступень"):
			found=true;ck(label.text.contains("База") and label.text.contains("Присед") and label.text.contains("или"),"four real choices visible on J → achievements")
	ck(found!=before_build,"next standards rendered only in candidate")
	await hide_journal(g)
	var saved:Dictionary=app.store.read_slot(0)
	ck(not saved.has("club") and not saved.has("rank") and saved.records==g.records,"old-format slot, actual records only")
	await g.leave_to_menu();await settle();await app.start_slot(0)
	g=app.game
	ck(is_instance_valid(g) and g.session_ready,"ordinary reopen from slot menu")
	g.set_process(false);g.set_physics_process(false);g.npc_crowd.set_process(false)
	await read_journal(g);var reopened:=measure(g,"reload")
	ck(reopened.rank==earned.rank and reopened.records==earned.records and reopened.balance==wallet and reopened.claimed.is_empty(),"title reconstructed, no repeat award")
	ck(g.record_popup_time<=0. and g.npc_crowd.profiles.size()==30,"no popup on load and resident count unchanged")
	await hide_journal(g)
	ck(mount(g,1),"repeat equal physical F set");reps(g,1,3);finish(g)
	ck(g.records==reopened.records and g.record_popup_time<=0.,"repeating a three-rep PB cannot award the title again")
	ck(mount(g,9),"bar for second level");hang(g,8.18);finish(g)
	await read_journal(g);var hold_base:=measure(g,"base_hold")
	ck(hold_base.have==(-1 if before_build else 1) and hold_base.rank==earned.rank,"8 continuous seconds, only one of three disciplines")
	await hide_journal(g)
	ck(mount(g,1),"mat for second level");reps(g,1,8)
	ck(g.reps==8 and not g.failed,"eight real push-ups")
	finish(g);await read_journal(g);var two:=measure(g,"base_push")
	ck(two.have==(-1 if before_build else 2) and two.rank==earned.rank,"8 push-ups plus hang, no early title")
	await hide_journal(g)
	ck(mount(g,22) and g.mass==20.,"physical rack, actual empty 20 kg bar")
	reps(g,22,3);ck(g.reps==3 and not g.failed,"three actual squat repetitions through the controller")
	finish(g);var second_notice:String=g.record_popup_text.text
	ck(second_notice.contains("База")!=before_build,"second crossing exactly on third distinct discipline")
	await read_journal(g);var second:=measure(g,"base_squat")
	ck(second.rank==(-1 if before_build else 2) and second.balance==wallet and second.claimed.keys()==["squat20"],"second title, only the separately-earned ordinary squat milestone")
	await hide_journal(g)
	var last:Dictionary=app.store.read_slot(0)
	ck(last.records==second.records and last.economy.balance==wallet and not last.has("club"),"both actual levels remain plain original records on disk")
	print("CLUB_SECOND_NOTICE ",second_notice)
	print("CLUB_LIVE_INPUTSET ",JSON.stringify(readouts))
	print("CLUB_SCENE before=%s checks=%d failures=%d notice=%s"%[before_build,checks,failures,popup])
	app.queue_free();await settle();quit(1 if failures else 0)
