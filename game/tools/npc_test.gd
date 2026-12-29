extends SceneTree
const Train = preload("res://npc_training.gd")
const Game = preload("res://game.gd")
const Crowd = preload("res://npc_crowd.gd")
const Remote = preload("res://remote_athlete.gd")
const Balance = preload("res://training_balance.gd")
const Dialogue = preload("res://npc_dialogue.gd")
const Info = preload("res://npc_info.gd")
var failures := 0
func _initialize() -> void:
	call_deferred("_run")
func check(condition: bool, message: String) -> void:
	if not condition:
		failures+=1
		push_error(message)
func athlete_set(ex: int,kg: float,intensity: int=1) -> Dictionary:
	var a := {"ex":ex,"kg":kg,"intensity":intensity,"grip":0,"height":1.0 if ex==5 else 0.0,"reps":0,"hold":0.0,"air":-1.0,"target":12}
	Train.reset_set(a)
	return a
func run_unit(p: Dictionary,a: Dictionary,seconds: float) -> String:
	for i in range(roundi(seconds*60.0)):
		var status := Train.tick(p,a,1.0/60.0)
		if status!="continue":
			return status
	return "continue"
func _run() -> void:
	seed(9876)
	var roster := Train.create_roster()
	var social=preload("res://npc_social.gd")
	var relation: Dictionary=social.relationship(roster[0],"host")
	social.apply_event(roster[0],"host","win")
	check(float(relation.wins)==1.0 and float(social.relationship(roster[0],"guest").wins)==0.0,"Independent co-op relationships")
	check(not social.goal_text(roster[0]).is_empty(),"Actual record-based goal")
	check(roster.size()==5,"Five specialists")
	var names := {}
	for p in roster:
		names[p.name]=true
	check(names.size()==5,"Unique names")
	var p: Dictionary = roster[0]
	check(p.growth==[0.0,0.0,0.0,0.0,0.0,0.0],"Beginner starts untrained")
	check(p.mastery.size()==Balance.EXERCISE_COUNT,"Mastery covers new exercises")
	for resident in roster:
		for ex in range(Balance.EXERCISE_COUNT):
			check(is_equal_approx(float(resident.mastery[ex]),0.0) and is_equal_approx(float(resident.mastery_work_seconds[ex]),0.0),"Every new NPC starts with zero mastery")
	# Save migration is idempotent and a valid rep must never lower legacy mastery.
	var mastery_probe: Dictionary=p.duplicate(true)
	mastery_probe.mastery[1]=40.0
	mastery_probe.mastery_work_seconds[1]=12.0
	mastery_probe.mastery[2]=NAN
	mastery_probe.mastery_work_seconds[2]=540.0
	mastery_probe.mastery[3]=25.0
	mastery_probe.mastery_work_seconds[3]=null
	Train.migrate(mastery_probe)
	check(is_equal_approx(float(mastery_probe.mastery[1]),40.0) and is_equal_approx(float(mastery_probe.mastery_work_seconds[1]),12.0),"Handoff preserves existing valid mastery pair")
	check(is_equal_approx(float(mastery_probe.mastery[2]),10.0),"Invalid mastery recovers from productive time")
	check(is_equal_approx(float(mastery_probe.mastery_work_seconds[3]),1350.0),"Damaged work slot recovers from visible mastery")
	var mastery_snapshot: Dictionary=mastery_probe.duplicate(true)
	Train.migrate(mastery_probe)
	check(mastery_probe.mastery==mastery_snapshot.mastery and mastery_probe.mastery_work_seconds==mastery_snapshot.mastery_work_seconds,"Mastery migration is idempotent")
	var mastery_unit:=athlete_set(1,0.0)
	mastery_unit.pending_mastery_seconds=2.5
	Train.credit(mastery_probe,mastery_unit,1.0,1.0)
	check(float(mastery_probe.mastery[1])>40.0 and is_equal_approx(float(mastery_probe.mastery_work_seconds[1]),2162.5),"First valid unit after handoff cannot lower mastery")
	check(is_equal_approx(float(mastery_probe.mastery[2]),10.0),"Other exercise mastery remains unchanged")
	var human := Game.new()
	for ex in range(Balance.EXERCISE_COUNT):
		human.exercise=ex
		human.mass=50.0 if ex==6 else 0.0
		human.grip=0
		human.transitioned=false
		check(human.weights()==Train.weights(ex),"Identical muscle weights %d" % ex)
		check(is_equal_approx(human.demand(),Train.demand(p,ex,human.mass)),"Identical demand %d" % ex)
		check(human.uses_grip()==Train.uses_grip(ex),"Identical grip rule %d" % ex)
		check(is_equal_approx(human.grip_load(),Train.grip_load(p,ex,human.mass)),"Identical grip load %d" % ex)
		check(is_equal_approx(human.squat_capacity() if ex==Balance.SQUAT else (human.capacity(human.weights()) if ex!=6 else human.bench_limit()),Train.capacity(p,ex)),"Identical strength capacity %d" % ex)
		if Balance.has_transfer(ex):
			human.transitioned=true
			check(human.weights()==Train.weights(ex,0,true) and is_equal_approx(human.demand(),Train.demand(p,ex,0.0,true)),"Identical press phase")
	human.free()
	var grip_limited: Dictionary=Train.create_roster()[1]
	grip_limited.strength.fill(200.0)
	grip_limited.grip=Train.mass(grip_limited)*1.85
	check(Train.reserve(grip_limited,19,0.0)<1.0,"Plan rejects grip insufficient for one-arm dynamic peak")
	check(Balance.planned_grip_load(19,0.0,50.0,0)>Balance.planned_grip_load(2,0.0,50.0,0),"One-arm grip peak exceeds two-arm")
	var weak: Dictionary=Train.create_roster()[0]
	var hard := athlete_set(19,0.0)
	check(Train.tick(weak,hard,0.02)=="fall","Weak NPC cannot hang one-handed at extreme load")
	var trained: Dictionary=Train.create_roster()[1]
	trained.strength.fill(200.0)
	trained.endurance.fill(200.0)
	trained.grip=300.0
	trained.grip_endurance=200.0
	trained.power=90.0
	for ex in [17,18,19,20,21]:
		var move := athlete_set(ex,0.0)
		move.target=1
		var outcome := run_unit(trained,move,15.0)
		check(outcome=="done" and (int(move.reps)>0 or float(move.hold)>=2.0),"Trained NPC can complete new move %d" % ex)
		Train.recover(trained,30.0)
	var determined: Dictionary=roster[1].duplicate(true)
	determined.personality="Упорный"
	var relaxed: Dictionary=roster[1].duplicate(true)
	relaxed.personality="Спокойный"
	check(Train.effort_mode(determined,0.5)=="failure" and Train.effort_mode(relaxed,0.8)=="easy","Personality affects real training intentions")
	var effort_set:=athlete_set(1,0.0)
	effort_set.effort_mode="failure"
	check(not Train.target_reached(effort_set,12.0,12.0) and not Train.should_stop(determined,effort_set),"Failure mode attempts next real unit")
	effort_set.work_time=111.0
	check(Train.should_stop(determined,effort_set),"Failure mode has a finite time budget")
	effort_set.effort_mode="easy"
	check(Train.target_reached(effort_set,4.0,4.0),"Relaxed set respects shorter goal")
	var a := athlete_set(1,0.0)
	Train.tick(p,a,0.1)
	check(float(p.fatigue[1])>0.0,"Partial effort spends stamina immediately")
	check(float(p.growth[1])==0.0 and p.records.is_empty(),"Partial rep cannot train")
	run_unit(p,a,20.0)
	Train.apply_earned(p,a)
	check(int(a.reps)>0 and float(p.growth[1])>float(p.growth[0]) and float(p.growth[4])>0.0,"Clean work grows specific muscles")
	check(float(p.mastery[1])>0.0 and float(p.mastery[0])==0.0,"Local mastery")
	var before := float(p.fatigue[1])
	Train.recover(p,2.0)
	check(float(p.fatigue[1])<before,"Rest restores reserve")
	var strong: Dictionary = roster[2]
	check(Train.load_for(strong,6,0)<Train.load_for(strong,6,2),"Light and heavy bench differ")
	check(Train.load_for(strong,6,2)>Train.load_for(roster[0],6,2),"Strength affects load")
	var fresh: Dictionary = Train.create_roster()[0]
	var impossible := athlete_set(6,300.0,3)
	check(run_unit(fresh,impossible,12.0)=="failed","Overload fails during ascent")
	Train.apply_earned(fresh,impossible)
	check(fresh.records.is_empty() and float(fresh.growth[1])==0.0,"Failed lift earns no gains")
	fresh.grip_fatigue=99.0
	var hang := athlete_set(9,0.0)
	check(Train.tick(fresh,hang,0.02)=="fall","Exhausted grip releases bar")
	var crowd := Crowd.new()
	crowd.become_authority([])
	var collision_agent: Dictionary=crowd.agents[0]
	collision_agent.pos=Vector3.ZERO
	collision_agent.phase="rest"
	collision_agent.away=false
	collision_agent.arena_ring=-1
	crowd.resolve_character_collision("solo",Vector3(0,0,-0.5),0,110.0,3.9)
	check(float(collision_agent.collision_fall)==0.0,"Strong running collision starts an NPC ragdoll")
	check(collision_agent.collision_direction is Array and collision_agent.collision_direction.size()==3,"NPC collision direction is checkpoint-safe")
	collision_agent.collision_fall=1.89
	crowd.simulate(0.02,[])
	check(float(collision_agent.collision_fall)<0.0 and collision_agent.phase=="rest","NPC fall timer completes and returns to a safe idle state")
	collision_agent.collision_cooldown=0.0
	crowd.resolve_character_collision("solo",Vector3(0,0,-0.5),0,75.0,2.6)
	check(float(collision_agent.collision_fall)<0.0,"A light shoulder bump does not knock an NPC down")
	var bump_velocity: Vector3=Vector3(collision_agent.get("collision_velocity",Vector3.ZERO))
	check(bump_velocity.length()>0.1,"A light bump transfers momentum into the NPC")
	var bump_crowd:=Crowd.new()
	bump_crowd.become_authority([])
	for other_id in range(bump_crowd.agents.size()):
		bump_crowd.agents[other_id].pos=Vector3(10.0+float(other_id),0,10.0)
		bump_crowd.agents[other_id].phase="rest"
		bump_crowd.agents[other_id].speed=0.0
		bump_crowd.agents[other_id].path=[]
	var bump_agent: Dictionary=bump_crowd.agents[0]
	bump_agent.pos=Vector3.ZERO
	bump_agent.phase="rest"
	bump_agent.away=false
	bump_agent.arena_ring=-1
	bump_agent.timer=1000.0
	bump_agent.visit_left=1000.0
	bump_agent.social_cooldown=1000.0
	bump_agent.social_kind=""
	bump_agent.path=[]
	bump_agent.speed=0.0
	bump_crowd.resolve_character_collision("solo",Vector3(0,0,-0.5),0,75.0,2.6)
	var bump_origin: Vector3=Vector3(bump_agent.pos)
	bump_crowd.simulate(1.0/60.0,[])
	check(Vector3(bump_agent.pos).distance_to(bump_origin)>0.001,"NPC impulse produces a real world-space displacement")
	var collision_checkpoint: Array=bump_crowd.checkpoint_data()
	check(collision_checkpoint[0].collision_velocity is Array and collision_checkpoint[0].collision_velocity.size()==3,"Co-op checkpoint serializes the active collision impulse")
	var restored_crowd:=Crowd.new()
	restored_crowd.become_authority(bump_crowd.profiles,collision_checkpoint)
	check(Vector3(restored_crowd.agents[0].collision_velocity).distance_to(Vector3(bump_agent.collision_velocity))<0.001,"Co-op checkpoint restores collision momentum without loss")
	restored_crowd.free()
	bump_crowd.free()
	collision_agent.collision_cooldown=0.0
	collision_agent.phase="train"
	crowd.resolve_character_collision("solo",Vector3(0,0,-0.5),0,110.0,3.9)
	check(float(collision_agent.collision_fall)<0.0,"Collision cannot interrupt an NPC exercise")
	collision_agent.phase="rest"
	var events=preload("res://district_events.gd")
	var ev: Dictionary=events.state(crowd)
	ev.kind="district"
	ev.stage="sets"
	ev.ids=[0,1]
	ev.scores=[-1.0,-1.0]
	ev.left=15.0
	check(events.reserved(crowd,0) and not events.reserved(crowd,2),"District event reserves only its participants")
	crowd.agents[0].reps=7
	events.finish_set(crowd,0)
	events.finish_set(crowd,0)
	crowd.agents[1].reps=5
	events.finish_set(crowd,1)
	events.tick(crowd,0.01)
	check(ev.stage=="result" and ev.scores==[7.0,5.0] and events.banner(ev).contains("7"),"District event counts actual reps exactly once")
	var event_checkpoint: Array=JSON.parse_string(JSON.stringify(crowd.checkpoint_data()))
	var event_successor:=Crowd.new()
	event_successor.become_authority(crowd.profiles,event_checkpoint)
	check(events.state(event_successor).stage=="result" and events.state(event_successor).scores==ev.scores,"Event survives authority handoff")
	event_successor.free()
	var event_crowd:=Crowd.new()
	event_crowd.become_authority([])
	event_crowd.grid.region=Rect2i(-26,-20,53,47)
	event_crowd.grid.cell_size=Vector2(0.5,0.5)
	event_crowd.grid.update()
	for id in range(event_crowd.agents.size()):
		event_crowd.agents[id].pos=Vector3(10,0,10)
	for id in [0,1]:
		event_crowd.agents[id].pos=Vector3(0,0,float(id))
		event_crowd.profiles[id].strength.fill(200.0)
		event_crowd.profiles[id].endurance.fill(200.0)
	var live: Dictionary=events.state(event_crowd)
	check(events.begin_sets(event_crowd,live,"district",[0,1]),"Event routes real competitors")
	check(event_crowd.agents[0].phase=="walk" and event_crowd.agents[1].phase=="walk","No teleport to exercise")
	for id in [0,1]:
		var live_agent: Dictionary=event_crowd.agents[id]
		live_agent.phase="train"
		live_agent.target=3
		live_agent.bad_unit=false # controlled clean-technique scenario
		var outcome:=run_unit(event_crowd.profiles[id],live_agent,30.0)
		check(outcome in ["done","failed"] and int(live_agent.reps)>0,"Event competitor executes real training")
		event_crowd.finish(id)
	events.tick(event_crowd,0.01)
	check(live.stage=="result" and float(live.scores[0])>0.0,"Real sets determine event result")
	check(str(live.kind)=="district" and not events.reserved(event_crowd,0),"Finished exercise releases the athlete")
	event_crowd.free()
	crowd.agents[0].erase("district_event")
	crowd.agents[0].reps=0
	crowd.agents[1].reps=0
	var agent: Dictionary = crowd.agents[0]
	agent.phase="train"
	agent.ex=1
	agent.target=8
	agent.blend=1.0
	agent.station=-1
	Train.reset_set(agent)
	agent.height=0.4
	crowd.simulate(1.0/60.0,[])
	var first := float(agent.height)
	crowd.simulate(1.0/60.0,[])
	check(float(agent.height)>first and float(agent.height)-first<0.06,"Smooth physical ascent")
	agent.station=0
	agent.pos=Vector3.ZERO
	crowd.start_failure(0,true)
	check(agent.phase=="fall" and float(crowd.profiles[0].deaths)==1.0,"Grip failure triggers fall")
	crowd.simulate(0.1,[])
	check(float(agent.fall)>0.0 and float(agent.fall)<1.0,"Fall progresses")
	crowd.finish(0)
	var pos: Vector3 = agent.pos
	check(Vector3(agent.pos).is_equal_approx(pos),"Dismount does not teleport")
	crowd.simulate(0.1,[])
	check(float(Vector3(agent.pos).z)>pos.z and float(Vector3(agent.pos).z)<1.25,"Dismount interpolates")
	# Round-trip a live set exactly as it travels through the host.
	var checkpoint: Array = JSON.parse_string(JSON.stringify(crowd.checkpoint_data()))
	var successor := Crowd.new()
	successor.become_authority(crowd.profiles,checkpoint)
	var roster_handoff_ok: bool=successor.agents.size()==30 and successor.profiles.size()==crowd.profiles.size()
	for i in range(mini(successor.profiles.size(),crowd.profiles.size())):
		var source_profile: Dictionary=crowd.profiles[i]
		var restored_profile: Dictionary=successor.profiles[i]
		for field in ["name","strength","endurance","growth","records","mastery","mastery_work_seconds"]:
			var source_value: Variant=source_profile.get(field)
			var restored_value: Variant=restored_profile.get(field)
			var field_matches: bool=source_value==restored_value
			if field in ["mastery","mastery_work_seconds"] and source_value is Array and restored_value is Array:
				field_matches=source_value.size()==restored_value.size()
				for ex in range(mini(source_value.size(),restored_value.size())):
					if not is_equal_approx(float(source_value[ex]),float(restored_value[ex])):
						field_matches=false
						print("NPC handoff mismatch · profile %d · %s[%d] · %.6f != %.6f" % [i,field,ex,float(source_value[ex]),float(restored_value[ex])])
			if not field_matches:
				roster_handoff_ok=false
				if field not in ["mastery","mastery_work_seconds"]:
					print("NPC handoff mismatch · profile %d · %s" % [i,field])
	check(roster_handoff_ok,"Handoff retains NPC roster, stats and mastery progression")
	check(Vector3(successor.agents[0].pos).is_equal_approx(crowd.agents[0].pos),"Handoff retains exact location")
	check(successor.agents[0].phase==crowd.agents[0].phase and is_equal_approx(float(successor.agents[0].timer),float(crowd.agents[0].timer)),"Handoff retains current phase and timer")
	check(successor.agents[0].earned_s==crowd.agents[0].earned_s,"Handoff retains earned training")
	successor.free()
	crowd.free()
	var remote := Remote.new()
	root.add_child(remote)
	remote.set_process(false)
	var snapshot := [0,0,0,0,1,1,0.0,0,1,0,0,0,1,[0,0,0,0,0,0],2,-1,0,0,0]
	remote.set_npc_snapshot(snapshot,"Test","NPC")
	remote._process(1.0/60.0)
	var next := snapshot.duplicate(true)
	next[6]=1.0
	remote.set_npc_snapshot(next,"Test","NPC")
	remote._process(1.0/60.0)
	check(remote.visual_height>0.0 and remote.visual_height<1.0,"Network pose interpolates")
	var idle: Array=snapshot.duplicate(true)
	idle[4]=0
	remote.set_social({"phase":"social","social_kind":"phone","social_time":1.0,"away":false})
	remote.set_npc_snapshot(idle,"Test","NPC")
	remote._process(0.1)
	check(is_instance_valid(remote.social_prop) and remote.social_prop.visible,"Phone is visible only during social pose")
	remote.set_social({"phase":"away","away":true})
	check(not remote.visible and not remote.social_prop.visible,"Absent NPC and prop hidden")
	remote.queue_free()
	await process_frame
	var speaker: Dictionary=Train.create_roster()[0]
	var panel := Dialogue.new()
	root.add_child(panel)
	panel.open_for(0,func(): return {"profile":speaker,"state":snapshot})
	check(panel.visible and panel.heading.text.contains(str(speaker.name)),"Invite names its opponent")
	check(panel.mark.text.contains("нет записи"),"No fabricated personal best")
	speaker.records={"0:0:0":5.0,"0:20:1":99.0,"6:100":2.0}
	panel.select_sport(0)
	check(panel.mark.text.contains("5 повт.") and not panel.mark.text.contains("99"),"Compare exact weight and grip only")
	panel.select_sport(6)
	check(panel.mark.text.contains("2 повт."),"Common bench weight selects the real personal best")
	panel.bench_input.value=52.5
	check(panel.mark.text.contains("нет записи"),"No record is borrowed from a different weight")
	panel.close_dialogue()
	check(not panel.visible and panel.target_id==-1,"Close without sending")
	panel.queue_free()
	await process_frame
	var match_crowd := Crowd.new()
	match_crowd.become_authority([])
	match_crowd.grid.region=Rect2i(-26,-20,53,47)
	match_crowd.grid.cell_size=Vector2(0.5,0.5)
	match_crowd.grid.update()
	check(match_crowd.start_duel(0,6,50.0,[]).is_empty(),"Duel uses real station and load")
	check(match_crowd.agents[0].kg==50.0 and match_crowd.agents[0].target==100000,"Common weight and uncapped attempt")
	match_crowd.agents[0].reps=3
	match_crowd.finish(0)
	check(match_crowd.duel.phase=="exit" and match_crowd.duel.npc_score==3.0,"Actual completed score retained")
	match_crowd.simulate(Crowd.EQUIPMENT_EXIT_DURATION + 0.02,[])
	check(match_crowd.duel.phase=="ready","Wait for NPC to release apparatus")
	check(match_crowd.begin_duel_player(int(match_crowd.duel.station)),"Exact contest station starts player turn")
	check(match_crowd.submit_duel_player(6,50.0,0,4,0.0),"Player submits same exercise and weight")
	check(match_crowd.duel.phase=="done" and match_crowd.duel.player_score==4.0,"Player score is attempt, not record")
	check(not match_crowd.submit_duel_player(6,50.0,0,99,0.0),"Cannot submit twice")
	check(Crowd.score(4,0,3.29)==3.2,"Continuous hold score")
	check(float(match_crowd.profiles[0].relations.solo.wins)==1.0,"Duel result updates memory exactly once")
	match_crowd.duel.clear()
	check(match_crowd.start_world_duel(0,0,0.0,[],true,"guest").is_empty(),"Remote participant can own shared session")
	check(match_crowd.duel.is_empty() and match_crowd.world_duel_active(),"Other player UI remains independent")
	check(match_crowd.checkpoint_data()[0].duel_state.role=="guest","Contest owner replicated")
	match_crowd.cancel_world_duel()
	match_crowd.world_duel.clear()
	var visitor: Dictionary=match_crowd.agents[1]
	visitor.phase="rest"
	visitor.visit_left=0.0
	var visits_before:int=int(match_crowd.profiles[1].visits)
	var cursor_before:int=int(match_crowd.profiles[1].cursor)
	var goal_before:int=int(match_crowd.profiles[1].goal_cursor)
	var original_pos:Vector3=visitor.pos
	check(not match_crowd.begin_social(1),"Detached owner has no physical scenery route")
	check(int(match_crowd.profiles[1].visits)==visits_before and int(match_crowd.profiles[1].cursor)==cursor_before and int(match_crowd.profiles[1].goal_cursor)==goal_before and visitor.pos==original_pos and not visitor.away and not visitor.has("itinerary_v1"),"Timer/invalid owner alone cannot invent visit, plan or movement")
	# Separate legacy social checkpoint fixture; real arrival is covered by
	# npc_itinerary_world_test through the actual Game route controller.
	visitor.erase("itinerary_v1")
	visitor.phase="social"
	visitor.social_kind="water"
	visitor.social_time=1.0
	var social_checkpoint: Array=JSON.parse_string(JSON.stringify(match_crowd.checkpoint_data()))
	var next_crowd := Crowd.new()
	next_crowd.become_authority(match_crowd.profiles,social_checkpoint)
	check(next_crowd.agents[1].social_kind=="water" and is_equal_approx(float(next_crowd.agents[1].social_time),1.0),"Social activity survives handoff")
	next_crowd.free()
	match_crowd.free()
	var info := Info.new()
	root.add_child(info)
	info.render({"profile":speaker,"state":snapshot},true)
	check(info.visible and info.heading.text.contains(str(speaker.name)) and info.rows.size()==6,"Live NPC stats card")
	info.render({},false)
	check(not info.visible,"Stats hide without nearby athlete")
	info.queue_free()
	await process_frame
	var underpowered: Dictionary=Train.create_roster()[0]
	underpowered.strength.fill(200.0)
	underpowered.endurance.fill(200.0)
	underpowered.grip=300.0
	underpowered.grip_endurance=200.0
	underpowered.power=32.0
	var underpowered_move := athlete_set(2,0.0)
	check(run_unit(underpowered,underpowered_move,15.0)=="failed" and int(underpowered_move.reps)==0,"Strong but untrained NPC cannot strict muscle-up")

	var ready_power: Dictionary=Train.create_roster()[1]
	ready_power.strength.fill(200.0)
	ready_power.endurance.fill(200.0)
	ready_power.grip=300.0
	ready_power.grip_endurance=200.0
	ready_power.power=50.0
	var ready_move := athlete_set(2,0.0)
	ready_move.target=1
	check(run_unit(ready_power,ready_move,15.0)=="done" and int(ready_move.reps)>0,"NPC with trained explosive power completes strict muscle-up")

	# A bar veteran is not already a ring expert. Identical player/NPC histories
	# must carry the same partial coordination, not bypass the two-phase exit.
	for ring_ex in [28,29,30,31,32,33]:
		var ring_human:=Game.new()
		var peer:Dictionary=Train.create_roster()[0]
		var related:int=preload("res://ring_training.gd").base_exercise(ring_ex)
		ring_human.exercise=ring_ex
		var initial:float=Train.capacity(peer,ring_ex)
		peer.mastery[related]=100.0
		ring_human.mastery[related]=100.0
		var bar_only:float=Train.capacity(peer,ring_ex)
		check(is_equal_approx(ring_human.capacity(ring_human.weights()),bar_only),"Shared partial bar-to-ring carryover")
		peer.mastery[ring_ex]=100.0
		ring_human.mastery[ring_ex]=100.0
		check(is_equal_approx(ring_human.capacity(ring_human.weights()),Train.capacity(peer,ring_ex)) and initial<bar_only and bar_only<Train.capacity(peer,ring_ex),"Specific ring mastery closes the remaining capacity gap")
		ring_human.free()
	for ring_ex in [30,31]:
		var ring_athlete:Dictionary=Train.create_roster()[0]
		ring_athlete.strength.fill(105.0);ring_athlete.endurance.fill(110.0);ring_athlete.grip=205.0
		ring_athlete.power=20.0
		var weak_exit:=athlete_set(ring_ex,0.0)
		weak_exit.target=1
		check(not Train.can_train(ring_athlete,ring_ex,0.0) and run_unit(ring_athlete,weak_exit,12.0)=="failed" and int(weak_exit.reps)==0,"NPC cannot skip ring power gate")
		ring_athlete.power=100.0
		Train.recover(ring_athlete,60.0)
		var good_exit:=athlete_set(ring_ex,0.0)
		good_exit.target=1
		var saw_press:=false
		var saw_windup:=false
		for f in 720:
			var outcome:=Train.tick(ring_athlete,good_exit,1.0/60.0)
			saw_press=saw_press or bool(good_exit.transition)
			saw_windup=saw_windup or float(good_exit.kip_charge)>0.0
			if outcome!="continue":break
		check(saw_press and int(good_exit.reps)==1 and (saw_windup==(ring_ex==31)),"NPC completes both ring phases; only kipping winds up")
	var dipping:Dictionary=Train.create_roster()[1]
	dipping.strength.fill(90.0);dipping.endurance.fill(85.0);dipping.grip=160.0
	var dip:=athlete_set(32,0.0)
	dip.target=1
	var reached_bottom:=false
	check(float(dip.height)==1.0 and bool(dip.down),"Ring dips start in top support")
	for f in 720:
		var outcome:=Train.tick(dipping,dip,1.0/60.0)
		reached_bottom=reached_bottom or float(dip.height)<=0.01
		if outcome!="continue":break
	check(reached_bottom and int(dip.reps)==1 and float(dip.height)>=0.99,"Ring dip counted only on return to support")

	if failures==0:
		print("NPC training, dialogue and duel tests OK")
	quit(0 if failures==0 else 1)
