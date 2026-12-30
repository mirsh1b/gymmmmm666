extends "res://tools/advanced_iron_goal_scene_test.gd"
## Earning the elite tier with four physically performed sets. Only strength/
## physique are a trained fixture; records, notices, money and claims start empty.
var before_build:=false
var states:Array=[]
func observe(g:Node,tag:String,rank:int)->void:
	var pb_notice:String=g.record_popup_text.text
	tap(g,KEY_J);await settle(5)
	var book=g.record_book
	check(book.is_visible_in_tree(),"physical J for "+tag)
	var actual:=-1
	for p in book.get_property_list():
		if p.name=="club":actual=int(book.get("club").rank);break
	check(actual==(-1 if before_build else rank),"earned club tier after "+tag)
	states.append({"stage":tag,"rank":actual,"records":g.records.duplicate(true),"cash":g.economy.balance,"ordinary_claims":g.economy.claimed.duplicate(true),"nutrition":g.nutrition.status().duplicate(true),"body":g.body_mass(),"strength":g.strength.duplicate(),"endurance":g.endurance.duplicate(),"growth":g.growth.duplicate(),"mastery":g.mastery.duplicate(),"grip":g.grip_strength,"popup":pb_notice})
	book.hide();await settle(3);g.refresh_hud()
func bench_five(g:Node)->void:
	if not mount(g,6):check(false,"Could not occupy bench");return
	var w=g.load_workbench;w.trigger.pressed.emit()
	check(w.visible and w.selected_ex==6,"physical bench equipment panel")
	var previous:int=g.bench_stack.size()
	for i in range(previous):w.previous.pressed.emit()
	w.chips[Plates.VALUES.find(30.)].pressed.emit();w.close.pressed.emit()
	check(g.mass==80. and Plates.matches(g.bench_stack,80.),"80 kg = 20 kg bar plus a real 30 kg pair")
	var held:=false
	for frame in range(2200):
		if g.failed or g.reps>=5:break
		var effort:bool=not g.reached_top
		if held!=effort:key(g,KEY_SPACE,effort);held=effort
		else:g._physics_process(DT)
		if effort and g.sway>.28 and g.control_cooldown<=0.:tap(g,KEY_SHIFT)
	if held:key(g,KEY_SPACE,false)
	check(g.reps==5 and not g.failed and g.records.get("6:160",0.)==5.,"actual bench 80 kg × 5")
	finish_loaded(g)
func ring_hold(g:Node)->void:
	if not mount(g,33):check(false,"Could not occupy rings");return
	check(not g.records.has("33:0"),"rings have no seeded record")
	step(g,30);key(g,KEY_SPACE,true)
	for frame in range(2400):
		if g.failed or g.best_hold>=15.1:break
		if g.height>=.99 and g.form<=.944 and g.control_cooldown<=0.:
			tap(g,KEY_SHIFT)
		else:g._physics_process(DT)
	key(g,KEY_SPACE,false)
	check(not g.failed and g.best_hold>=15. and g.reps==0 and g.credited_hold>=14.,"continuous 15s on the real ring controller")
	finish_loaded(g)
func run()->void:
	before_build="--before" in OS.get_cmdline_user_args()
	seed(42872)
	var app=load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	var folder:="user://club_elite_%d_%d"%[OS.get_process_id(),Time.get_ticks_usec()]
	app.store=Slots.new(folder,folder.path_join("unused.json"));root.add_child(app);await settle()
	await app.start_slot(0,"Норматив")
	var g=app.game
	if not is_instance_valid(g) or not g.session_ready:check(false,"actual opening failed");quit(1);return
	g.set_process(false);g.set_physics_process(false);g.npc_crowd.set_process(false)
	train_fixture(g)
	check(g.records.is_empty() and g.economy.claimed.is_empty(),"trained body alone grants no achievement")
	await observe(g,"trained_none",0)
	loaded_reps(g,25,28.,8);await observe(g,"paired_dumbbells",0)
	loaded_reps(g,22,100.,5);await observe(g,"barbell_squat",1)
	bench_five(g);await observe(g,"barbell_bench",3)
	ring_hold(g);await observe(g,"ring_support",4)
	var saved:Dictionary=app.store.read_slot(0)
	check(saved.records==g.records and saved.records.size()==4 and saved.economy.balance==200,"four real local PB keys, cash unchanged, ordinary save")
	await g.leave_to_menu();await settle();await app.start_slot(0)
	g=app.game;g.set_process(false);g.set_physics_process(false);g.npc_crowd.set_process(false)
	await observe(g,"reopened_elite",4)
	check(g.record_popup_time<=0. and g.economy.balance==200 and g.records==saved.records,"highest status rederived without a second event or wallet grant")
	print("CLUB_ELITE_INPUTSET ",JSON.stringify(states))
	print("CLUB_ELITE before=%s checks=%d failures=%d"%[before_build,checks,failures])
	app.queue_free();await settle();quit(1 if failures else 0)
