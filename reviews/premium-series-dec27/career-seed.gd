extends SceneTree
# Original real yard, real equipment and resident simulation. The fixture
# fixes only career identity so the deterministic draw is reproducible.
const Startup=preload("res://startup.gd")
const Slots=preload("res://save_slots.gd")
const Game=preload("res://game.gd")
const Venue=preload("res://district_map.gd")
const Layout=preload("res://station_layout.gd")
const Rules=preload("res://sport_series_rules.gd")
const Series=preload("res://sport_series.gd")
const Wallet=preload("res://economy.gd")
const DT:=1./60.
var checks:=0
var bad:=0
var draw_with_hold:=true
var partial_test:=false
var tier:=0
func ck(ok:bool,what:String)->void:
	checks+=1
	if not ok:bad+=1;printerr("FAIL "+what)
func _initialize()->void:call_deferred("run")
func to(g:Node,p:Vector3)->void:
	g.walk_pos=p;g.athlete.position=p;g.refresh_hud()
func key(g:Node,k:Key,press:bool)->void:
	var input:=InputEventKey.new();input.physical_keycode=k;input.keycode=k;input.pressed=press
	Input.parse_input_event(input);Input.flush_buffered_events();g._physics_process(DT)
func tap(g:Node,k:Key)->void:key(g,k,true);key(g,k,false)
func world(g:Node,seconds:float)->void:
	for tick in range(roundi(seconds*5.)):g._process(.20)
func wait_for_round(g:Node,n:int)->bool:
	for i in range(2200):
		var state:Dictionary=g.competition_status()
		if state.phase=="complete":return false
		if int(state.get("round",0))==n and bool(state.attempt_available):return true
		world(g,.20)
	return false
func play(g:Node,ex:int)->float:
	var holding:=false
	for tick in range(90):g._physics_process(DT)
	if ex in [5,9]:
		key(g,KEY_SPACE,true);holding=true
	for i in range(900):
		if g.failed or g.reps>0 or g.best_hold>=3.0:break
		var effort:bool=true if Rules.is_hold(ex) else (g.dip_lowered if ex==5 else not g.reached_top)
		if effort!=holding:key(g,KEY_SPACE,effort);holding=effort
		else:g._physics_process(DT)
		if not g.failed and effort and Game.Balance.has_transfer(ex) and not g.transitioned and not g.reached_top and g.transfer_blocker(true).is_empty():
			key(g,KEY_SHIFT,true);key(g,KEY_SHIFT,false)
		elif not g.failed and g.sway>=.27 and g.control_cooldown<=0. and effort and not Rules.is_hold(ex) and (not Game.Balance.has_transfer(ex) or g.transitioned):
			key(g,KEY_SHIFT,true);key(g,KEY_SHIFT,false)
		if i%30==0 and ex==5:print("DIP_TRACE ",i," active=",g.active," lowered=",g.dip_lowered," height=",g.height," ratio=",g.capacity(g.weights())/g.demand()," sway=",g.sway," fat=",g.max_fatigue()," msg=",g.message)
		if i%12==11:world(g,.20)
	if holding:key(g,KEY_SPACE,false)
	var score:=Rules.score(ex,g.reps,g.best_hold)
	print("PLAY_RESULT ex=",ex," score=",score," failed=",g.failed," active=",g.active," msg=",g.message)
	tap(g,KEY_E)
	for i in range(100):g._physics_process(DT)
	return score
func run()->void:
	if not OS.get_user_data_dir().contains("dvor-premium-series-native-qa") or DisplayServer.get_name()!="headless":quit(5);return
	draw_with_hold=not OS.get_cmdline_user_args().has("--no-hold");partial_test=OS.get_cmdline_user_args().has("--partial");tier=2 if OS.get_cmdline_user_args().has("--elite") else 0
	seed(92176)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS;root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP;root.content_scale_size=Vector2i(1920,1080);root.content_scale_factor=.85;root.size=Vector2i(1280,720)
	var dir:="user://premium-series-native-completed"
	var app:=Startup.new();app.store=Slots.new(dir,dir.path_join("never_used.json"))
	var fixture:=Game.new();fixture.slot_index=0;fixture.save_store=app.store;fixture.height_cm=167;fixture.nickname="Атлет серии"
	for i in range(100):
		var seed_key:="career:series-test:%d"%i
		var plan:=Rules.cards(seed_key,1,tier)
		var has_hold:bool=plan.any(func(r):return int(r.exercise)==9)
		var has_exit:bool=plan.any(func(r):return int(r.exercise)==2)
		if (tier==0 and has_hold==draw_with_hold) or (tier==2 and has_exit and has_hold and plan.any(func(r):return int(r.exercise)==6)):
			fixture.meet_career_key=seed_key
			if tier==2:
				# Private old-career training fixture; prior records only unlock
				# the bracket. All three live scores below still require actual
				# physical input, actual NPC attempts and real progression.
				fixture.growth=[.5,.5,.5,.5,.5,.5];fixture.strength=[140.,140.,110.,130.,130.,125.];fixture.endurance=[150.,150.,150.,150.,150.,150.];fixture.grip_strength=260.;fixture.grip_endurance=130.;fixture.explosive_power=110.
				for spec in plan:
					var key_name:="%d:%d"%[int(spec.exercise),roundi(float(spec.kg)*2.)]
					fixture.records[key_name]=float(spec.required)
			break
	ck(fixture.save_game(),"actual prior-format fixture saved")
	fixture.free()
	root.add_child(app);await process_frame;await app.start_slot(0)
	var g=app.game
	if not is_instance_valid(g) or not g.session_ready:ck(false,"actual real career starts");quit(1);return
	g.set_process(false);g.set_physics_process(false)
	var board=g.competition_panel;var c=g.npc_crowd;var initial:int=g.economy.balance
	ck(g.sport_meet.meet is Series and initial==Wallet.START_BALANCE and not g.register_competition(tier),"new offline real series, no remote registration")
	var preview:Array=g.competition_status().tiers[tier].plan.duplicate(true)
	ck(preview.size()==3 and preview.any(func(r):return int(r.exercise)==9)==draw_with_hold,"reproducible genuinely selected cards")
	to(g,Venue.EVENT_ENTRY);tap(g,KEY_E);await process_frame
	ck(board.visible and board.state.series and board.tiers[tier].plan.text.count("\n")==2 and not board.tiers[tier].action.disabled and (tier!=0 or board.tiers[2].action.disabled),"real E preview all three before signup")
	# The actual button is keyboard-focusable and uses the real enrollment handler.
	board.tiers[tier].action.grab_focus();key(g,KEY_ENTER,true);key(g,KEY_ENTER,false);await process_frame
	ck(g.competition_status().registered==tier and g.competition_status().plan==preview and not g.competition_status().attempt_available,"actual signup freezes advertised exact three cards")
	ck(app.store.read_slot(0).sport_meet.series_version==1 and not g.register_competition(tier),"durable registration, no reroll or double entry")
	board.close();g.open_pause_menu();var past:float=g.sport_meet.meet.clock;world(g,1.0);ck(g.sport_meet.meet.clock==past,"pause really freezes series calendar");g.close_pause_menu()
	var event_id:int=g.sport_meet.meet.id();var ids:Array=[];var scores:Array=[]
	for round_idx in range(3):
		var index:=round_idx+1
		var ready:=wait_for_round(g,index)
		if not ready:
			ck(false,"real round %d unavailable; state %s"%[index,JSON.stringify(g.competition_status())]);break
		var s:Dictionary=g.competition_status();var ex:int=s.exercise;var sid:int=s.station
		var meet:Series=g.sport_meet.meet as Series
		var field:Array=c.meet_scores(meet.heat_id())
		var current:Array=[]
		for row in field:current.append(int(row.id))
		if ids.is_empty():ids=current.duplicate()
		ck(ids==current and not ids.is_empty() and Layout.station_type(sid)==Layout.family(ex) and ex==int(preview[round_idx].exercise),"round %d real same named field and advertised apparatus"%index)
		ck(g.economy.balance==initial and not g.register_competition(tier),"no partial purse or second registration")
		# View the actual scheduled round and ongoing real NPC standings at
		# the physical board before walking to the assigned player station.
		if round_idx==0:
			to(g,Venue.EVENT_ENTRY);tap(g,KEY_E);board.select_page(1);await process_frame
			var screen:Dictionary=board.state
			var real_ids:Array=[]
			for row in screen.get("round_standings",[]):real_ids.append(int(row.id))
			real_ids.sort()
			var expected_ids:Array=ids.duplicate();expected_ids.sort()
			ck(board.visible and screen.plan==preview and int(screen.round)==1 and real_ids==expected_ids and str(screen.round_units)==str(preview[0].units) and board.result_title.text.contains("Результаты"),"live activity/table uses exact plan, actual NPC IDs and first round units")
			board.close()
		to(g,Layout.center(sid)+Vector3(0,0,1.04));tap(g,KEY_E)
		ck(g.mounted and g.exercise==ex and g.grip==0 and is_equal_approx(g.mass,float(preview[round_idx].kg)) and g.sport_meet.locked(),"actual E starts locked round "+str(index))
		var load:float=g.mass;g.change_weight(1);g.change_grip();ck(g.mass==load and g.grip==0,"locked advertised load/grip")
		var score:=0.
		if partial_test and round_idx==0:
			tap(g,KEY_E)
			for k in range(100):g._physics_process(DT)
		else:score=play(g,ex)
		scores.append(score)
		ck((score==0.0 if partial_test and round_idx==0 else score>0.0) and meet.submitted and meet.actual_score==score and g.economy.balance==initial,"real completed player score, no instant money")
		# Watch actual NPC controller scores until the round is sealed. No
		# synthetic result, completion, force increment or purse calls.
		var observed:=false;var participants:Dictionary={}
		for tick in range(1600):
			var live:Array=c.meet_scores(meet.heat_id())
			for row in live:
				if float(row.score)>0.:observed=true
				participants[int(row.id)]=row.duplicate(true)
			world(g,.20)
			if meet.results.size()>round_idx or meet.finalized:break
		ck(meet.results.size()==index,"real player and NPCs seal round "+str(index))
		if meet.results.size()!=index:break
		var result:Dictionary=meet.results[round_idx]
		var resident_ids:Array=[]
		for row in result.standings:
			if row.player:ck(float(row.score)==score,"player score is actual completed rep or hold")
			else:resident_ids.append(int(row.id))
		resident_ids.sort();var sorted_ids:Array=ids.duplicate();sorted_ids.sort()
		ck(resident_ids==sorted_ids and observed,"same real NPCs and actual nonzero observed performance")
		print("SERIES_REAL_ROUND ",JSON.stringify(result))
		if round_idx==0:
			# Actual application exit/reopen between rounds; roster checkpoint
			# and source result must survive, no fresh draw.
			var checkpoint:Array=meet.results.duplicate(true);var before_clock:float=meet.clock
			# Headless games intentionally do not write the ordinary resident
			# roster. Use the actual disk serializer and production authority
			# restore with a separate fixture file, never the owner's roster.
			var prior_heat:int=Rules.heat_id(event_id,0)
			var prior_npc:Array=c.meet_scores(prior_heat).duplicate(true)
			var roster_file:String=dir.path_join("npc_round_checkpoint.json")
			var old_profiles:Array=c.profiles.duplicate(true)
			ck(c.DiskSave.write(ProjectSettings.globalize_path(roster_file),{"profiles":c.profiles,"checkpoint":c.checkpoint_data()})==OK,"actual completed NPC field written by production disk serializer")
			ck(g.save_game(),"actual first round checkpoint saved");c.persist()
			app.end_game()
			for i in range(4):await process_frame
			await app.start_slot(0);g=app.game;g.set_process(false);g.set_physics_process(false);c=g.npc_crowd;board=g.competition_panel
			var stored:Variant=c.DiskSave.read(roster_file)
			ck(stored is Dictionary and stored.profiles.size()==c.COUNT and stored.checkpoint.size()==c.COUNT,"actual NPC disk snapshot read")
			if stored is Dictionary:
				c.become_authority(stored.profiles,stored.checkpoint)
				var equal_profiles:=true
				for npc_id in ids:
					var new_profile:Dictionary=c.profiles[npc_id];var old_profile:Dictionary=old_profiles[npc_id]
					for channel in ["strength","growth"]:
						for k in range(6):equal_profiles=equal_profiles and absf(float(new_profile[channel][k])-float(old_profile[channel][k]))<0.00000001
					equal_profiles=equal_profiles and new_profile.records.size()==old_profile.records.size()
					for key_name in old_profile.records:equal_profiles=equal_profiles and new_profile.records.has(key_name) and absf(float(new_profile.records.get(key_name,-1.))-float(old_profile.records[key_name]))<0.00000001
				ck(c.meet_scores(prior_heat)==prior_npc and equal_profiles and c.Meet.state(c).series_active,"production NPC restore keeps actual completed scores, strength/records and roster lease")
				var waiting_ex:int=g.sport_meet.meet.ex();var expected_family:int=Layout.family(waiting_ex)
				var ordinary:=0
				while ids.has(ordinary):ordinary+=1
				var ordinary_before:Dictionary=c.agents[ordinary].duplicate(true)
				ck(g.sport_meet.waiting_family()==expected_family and c.pick_station(waiting_ex,ordinary,[])==-1 and c.agents[ordinary]==ordinary_before,"ordinary new reservation waits; no displacement or mutation")
			var restored:Series=g.sport_meet.meet as Series
			ck(restored.plan==preview and restored.results.size()==1 and restored.results[0].player_score==checkpoint[0].player_score and restored.id()==event_id and restored.clock>=before_clock and restored.round_index==1,"actual restart keeps first result, plan and next round")
	var final:Dictionary=g.competition_status()
	var last:Dictionary=final.last
	ck(scores.size()==3 and bool(last.get("completed",false)) and last.get("rounds",[]).size()==3 and int(last.get("id",-1))==event_id,"three real distinct rounds completed")
	if bool(last.get("completed",false)):
		var totals:Dictionary={}
		for r in last.rounds:
			for row in r.standings:
				var who:int=int(row.id);totals[who]=float(totals.get(who,0.))+(maxi(0,r.standings.size()+1-int(row.place)) if float(row.score)>0. else 0)
		var expected_place:=1
		for who in totals:
			if int(who)!=-1 and float(totals[who])>float(totals[-1]):expected_place+=1
		var pay:int=0 if partial_test else (Wallet.PURSES[tier][expected_place-1] if expected_place<=3 else 12)
		ck(int(last.place)==expected_place and int(last.paid)==pay and g.economy.balance==initial+pay,"rank-points aggregate, actual one-time prize")
		ck(g.economy.award_competition(event_id,tier,1,1.0)==0 and g.economy.balance==initial+pay,"no duplicate reward")
		ck(int(app.store.read_slot(0).economy.balance)==g.economy.balance,"actual final prize durable")
		to(g,Venue.EVENT_ENTRY);tap(g,KEY_E);board.select_page(2);await process_frame
		ck(board.visible and board.result_title.text.contains("Три дисциплины") and board.result_rows.get_child_count()>last.standings.size(),"actual board past history includes three real round rows")
		print("SERIES_REAL_LAST ",JSON.stringify(last))
		# Simulate the precise two-file stale checkpoint order: the career
		# already paid/retired, but an older actual NPC lease is restored
		# from the earlier round fixture. It must not block a future event.
		var old_disk:Variant=c.DiskSave.read(dir.path_join("npc_round_checkpoint.json"))
		if old_disk is Dictionary:
			var before_cash:int=g.economy.balance;var before_last:Dictionary=last.duplicate(true)
			c.become_authority(old_disk.profiles,old_disk.checkpoint)
			ck(c.Meet.active(c),"actual older saved lease reproduced after final receipt")
			world(g,.20)
			ck(not c.Meet.active(c) and g.economy.balance==before_cash and g.competition_status().last==before_last,"stale lease released without altering completed receipt/result")
		ck(g.save_game(),"actual completed fixture saved for native original history")
	app.queue_free()
	for k in range(6):await process_frame
	print("SERIES CAREER ",checks," checks, ",bad," failures; advertised ",preview," real player scores ",scores)
	quit(1 if bad else 0)
