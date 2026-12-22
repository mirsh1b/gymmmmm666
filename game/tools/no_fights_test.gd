extends SceneTree
# Current game, fresh isolated slot: no legacy-save inspection or migration benchmark.
const Startup=preload("res://startup.gd")
const Slots=preload("res://save_slots.gd")
const Events=preload("res://district_events.gd")
var errors:=0
func check(ok: bool, message: String) -> void:
	if not ok:
		errors+=1
		push_error(message)
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	var directory: String="user://workout_only_%d_%d"%[OS.get_process_id(),Time.get_ticks_usec()]
	var app:=Startup.new()
	app.store=Slots.new(directory,directory.path_join("legacy.json"))
	root.add_child(app)
	await process_frame
	await app.start_slot(0,"Тренер")
	var game=app.game
	if not is_instance_valid(game) or not game.session_ready:
		push_error("Fresh slot did not reach gameplay")
		quit(1)
		return
	var crowd=game.npc_crowd
	check(crowd.agents.size()==30 and crowd.profiles.size()==30,"All thirty residents still simulate")
	for p in crowd.profiles:
		check(str(p.get("faction","")).is_empty(),"New resident was assigned a faction")
	for key in [KEY_B,KEY_U,KEY_P]:
		var e:=InputEventKey.new()
		e.pressed=true
		e.keycode=key
		e.physical_keycode=key
		game._input(e)
		check(not game.modal_ui_open(),"Retired shortcut opened a modal")
	var bank=preload("res://npc_conversation_bank.gd")
	check(bank.count_unique()==6144,"All 6144 distinct conversation variants remain")
	for topic in bank.TOPICS:
		for turn in topic[2]:
			for line in turn:
				for term in ["спарринг","нокаут","боксёр","боксер","на ринг","в бою","бои на","боёв","война банд","территориальн"]:
					check(not term in str(line).to_lower(),"Retired live topic: "+str(line))
	var banned=["спарринг","арена [","пати / бои","банд","начать бой","стиль боя","следующего боя"]
	for button in game.find_children("*","Button",true,false):
		for term in banned: check(not term in button.text.to_lower(),"Unexpected live button: "+button.text)
	# Exercise the real authoritative entry point; a removed command must not
	# reserve a resident, interrupt an approach, or alter any athlete's history.
	var before_profiles: Array=crowd.profiles.duplicate(true)
	var before_state: Array=crowd.checkpoint_data()
	for action in ["gang_join","gang_train","gang_contest"]:
		crowd.event_for("solo",action,crowd.agents[0].pos,0)
	check(before_state==crowd.checkpoint_data() and before_profiles==crowd.profiles,"Retired commands changed a resident or a profile")
	check(not crowd.agents[0].has("gang_state"),"New world allocated a faction state")
	check(not "cup" in Events.KINDS and not "rivalry" in Events.KINDS,"A fight event can be scheduled")
	game.exercise=0
	game.reset_set()
	game.consume(1.0,game.weights(),1.0,true)
	game.credit_work(3.2)
	check(float(game.earned_work[0])>0.0,"Ordinary workout no longer earns stimulus")
	check(crowd.has_method("start_world_duel") and crowd.has_method("duel_active"),"Exercise competition removed")
	print("WORKOUT_ONLY: new career, 30 residents, retired B/U/P, menus, events, exercise stimulus: ",errors," errors")
	app.queue_free()
	await process_frame
	quit(1 if errors else 0)
