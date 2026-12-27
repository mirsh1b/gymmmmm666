extends SceneTree
# Compatibility harness: explicit legacy single heat in a private local world.
# Default new solo careers use three rounds in series_career_test.gd.
# One fresh slot, through the actual on-site board, display, apparatus,
# movement controller, resident simulation, results ledger and grocery.
const Startup=preload("res://startup.gd")
const Slots=preload("res://save_slots.gd")
const Venue=preload("res://district_map.gd")
const Layout=preload("res://station_layout.gd")
const Wallet=preload("res://economy.gd")
const DT:=1.0/60.0
var checks:=0
var fails:=0
func ck(ok:bool,msg:String)->void:
	checks+=1
	if not ok:fails+=1;push_error(msg)
func _initialize()->void:call_deferred("run")
func to(g:Node,p:Vector3)->void:
	g.walk_pos=p;g.athlete.position=p;g.refresh_hud()
func e(g:Node,press:bool)->void:
	var key:=InputEventKey.new();key.physical_keycode=KEY_E;key.keycode=KEY_E;key.pressed=press
	Input.parse_input_event(key);Input.flush_buffered_events();g._physics_process(DT)
func move_time(g:Node,seconds:float)->void:
	# World advances the existing resident mover in 1/60 s substeps. No direct
	# clock writes, set spoofing, fake NPCs, guessed placements or cash grants.
	for i in range(roundi(seconds*5)):
		g._process(.20)
func run()->void:
	seed(92176)
	var dir:="user://meet_live_career_%d_%d"%[OS.get_process_id(),Time.get_ticks_usec()]
	var app:=Startup.new();app.store=Slots.new(dir,dir.path_join("legacy.json"));root.add_child(app)
	await process_frame
	await app.start_slot(0,"Тренер")
	var g=app.game
	if not is_instance_valid(g) or not g.session_ready:
		push_error("Fresh campus unavailable");quit(1);return
	g.set_process(false);g.set_physics_process(false)
	# Use the exact unchanged single-round network-compatible controller.
	# The old assertions remain deliberately untouched.
	g.sport_meet.restore({},g.meet_career_key,true)
	var board=g.competition_panel;var c=g.npc_crowd;var wallet=g.economy
	var initial:int=wallet.balance
	ck(initial==Wallet.START_BALANCE and not g.register_competition(0),"Fresh money; no remote registration")
	to(g,Venue.EVENT_ENTRY);e(g,true);e(g,false)
	ck(board.visible and g.modal_ui_open() and not board.tiers[0].action.disabled and board.tiers[2].action.disabled,"Physical E opens board; beginner eligible and advanced locked")
	board.tiers[2].action.pressed.emit();ck(g.competition_status().registered==-1,"Locked tier cannot enrol")
	board.tiers[0].action.pressed.emit()
	var status:Dictionary=g.competition_status()
	var event_id:int=status.id;var sid:int=status.station
	ck(status.registered==0 and Layout.station_type(sid)==0 and not status.attempt_available,"Entry assigns a real lane before the start")
	var candidates:Array=c.meet_scores(event_id)
	ck(not candidates.is_empty() and candidates.all(func(r):return r.score==0 and not r.done),"Board has real registered residents before any scores exist")
	if candidates.is_empty() or sid<0:
		app.queue_free();await process_frame;quit(1);return
	board.close()
	g.open_pause_menu()
	var past:float=g.competition_status().seconds_left;var cp:Array=c.checkpoint_data()
	move_time(g,1.0)
	ck(is_equal_approx(g.competition_status().seconds_left,past) and cp==c.checkpoint_data(),"Pausing a local field freezes both clock and actual competitors")
	g.close_pause_menu()
	move_time(g,36.4)
	status=g.competition_status()
	ck(status.phase=="live" and status.attempt_available and not g.register_competition(0),"Registration closes and attempt opens")
	to(g,Layout.center(sid)+Vector3(0,0,1.04));e(g,true);e(g,false)
	ck(g.mounted and g.station_id==sid and g.exercise==0 and g.grip==0 and is_zero_approx(g.mass) and g.sport_meet.locked(),"Physical E enters the assigned event apparatus under identical rules")
	g.change_grip();g.change_weight(1);ck(g.grip==0 and is_zero_approx(g.mass),"Cannot change load or grip mid-event")
	for f in range(90):g._physics_process(DT)
	var energy_before:float=g.nutrition_status().kcal
	g.effort_touch=true
	for f in range(420):
		g._physics_process(DT)
		if g.reached_top or g.failed:break
	g.effort_touch=false
	for f in range(180):
		g._physics_process(DT)
		if g.reps>0 or g.failed:break
	var actual:int=g.reps
	ck(actual==1 and not g.failed and g.nutrition_status().kcal<energy_before,"A completed physical tournament rep consumes energy and contributes one clean point")
	g.finish_set();g.finish_set()
	ck(wallet.balance==initial,"Submitting a result, even twice, cannot mint a prize directly")
	var snap:Dictionary=g.competition_status()
	for frame in range(400):
		if snap.phase=="complete" or snap.id!=event_id:break
		move_time(g,.2);snap=g.competition_status()
	var last:Dictionary=snap.last
	ck(not last.is_empty() and last.get("id",-1)==event_id and last.get("completed",false),"A real player and an actual NPC finish this tournament")
	if last.is_empty() or not last.has("standings"):
		app.queue_free();await process_frame;quit(1);return
	var expected_place:=1;var me:=-1;var residents:=0
	for r in last.standings:
		if r.player:me=int(r.score)
		else:
			if r.score>actual:expected_place+=1
			residents+=1
			ck(candidates.any(func(original):return original.id==r.id and original.name==r.name),"Standings preserve original opponent identity")
	var pay:int=Wallet.PURSES[0][expected_place-1] if expected_place<=3 else 12
	ck(me==actual and residents==candidates.size() and int(last.place)==expected_place and int(last.paid)==pay and wallet.balance==initial+pay,"Official positions, ties, actual player reps and precise unique purse agree")
	ck(wallet.award_competition(event_id,0,1,1.0)==0 and wallet.balance==initial+pay,"Settled tournament cannot be paid twice")
	ck(app.store.read_slot(0).economy.balance==wallet.balance,"Prize receipt stored on this fresh slot")
	g.toggle_mount()
	for f in range(90):g._physics_process(DT)
	to(g,Venue.SHOP_POINTS.grocery);e(g,true);e(g,false)
	ck(g.campus_shop.visible and g.campus_shop.store=="grocery","Normal grocery remains usable after a tournament")
	g.campus_shop.buttons.snack.pressed.emit();g.campus_shop.close()
	ck(wallet.balance==initial+pay-Wallet.stock_price("snack") and wallet.stock_count("snack")==1,"A real receipt can spend only the earned prize and existing money")
	var left:int=wallet.balance
	var next:int=event_id+1
	for f in range(900):
		var d:Dictionary=g.competition_status()
		if int(d.id)>=next and d.phase=="missed":break
		move_time(g,.2)
	snap=g.competition_status()
	ck(int(snap.id)==next and snap.phase=="missed" and wallet.balance==left and int(snap.last.id)==event_id,"Next scheduled discipline and missed start cannot mint money or overwrite results")
	print("FRESH_MEET_CAREER: %d checks, %d failures; reps %d, actual contestants %d, place %d, prize %d"%[checks,fails,actual,residents,expected_place,pay])
	app.queue_free();await process_frame;quit(1 if fails else 0)
