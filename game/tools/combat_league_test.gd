extends SceneTree
const League=preload("res://combat_league.gd")
const Train=preload("res://npc_training.gd")
const Population=preload("res://district_population.gd")
const Game=preload("res://game.gd")
const Slots=preload("res://save_slots.gd")
const Fighter=preload("res://combat_fighter.gd")
var failures:=0
func _initialize() -> void:
	call_deferred("_run")
func check(ok: bool,msg: String) -> void:
	if not ok:
		failures+=1
		push_error(msg)
func _run() -> void:
	var roster:=Train.create_roster()
	roster.append_array(Population.make_profiles())
	var l:=League.new()
	check(l.rating==1000 and l.ratings.size()==30,"fresh rating")
	roster[29].arena_elo=1120
	check(l.rival_rating(29,roster)==1120,"Shared NPC ladder contributes to personal leaderboard")
	roster[29].erase("arena_elo")
	l.record("practice",0,"NPC","win","ko",4,0,30,roster)
	check(l.rating==1000 and l.wins==0 and l.history.size()==1,"practice not rated")
	check(l.begin("ranked",0,"NPC"),"ranked begin")
	var first:=l.record("ranked",0,"NPC","win","ko",4,1,30,roster)
	check(l.rating==1016 and l.ratings[0]==984 and l.wins==1 and first.delta==16 and "first" in l.awards,"ELO and reward")
	check(l.record("ranked",0,"NPC","win","ko",4,1,30,roster).is_empty(),"duplicate official result rejected")
	check(l.start_cup(roster) and l.tournament.ids.size()==8,"eight entrant bracket")
	var id:=l.next_opponent()
	check(l.begin("cup",id,"NPC"),"cup begin")
	l.record("cup",id,"NPC","draw","points",4,4,90,roster)
	check(l.next_opponent()==id and l.tournament.stage==0,"draw replays stage")
	for stage in range(3):
		id=l.next_opponent()
		check(l.begin("cup",id,League.names(roster,id)),"next stage")
		l.record("cup",id,League.names(roster,id),"win","ko",5,0,30,roster)
		if stage<2:
			check(l.active_cup() and l.tournament.ids.size()==(4>>stage),"bracket advances")
	check(l.cups==1 and l.finals==1 and l.tournament.status=="champion" and "gold" in l.awards,"champion reward")
	var learner:=Fighter.new()
	var partner:=Fighter.new()
	learner.configure({})
	partner.configure({})
	check(l.learn_bout(0,learner,partner,90.0)==[0.0,0.0,0.0],"Idle bout earns nothing")
	learner.energy_spent=80.0
	partner.clean_hits=3
	check(l.learn_bout(1,learner,partner,90.0)==[0.0,0.0,0.0],"Whiffing and taking hits cannot farm skill")
	learner.clean_hits=6
	learner.blocks=3
	learner.energy_spent=70.0
	partner.clean_hits=3
	var gain: Array=l.learn_bout(0,learner,partner,35.0)
	check(float(gain[0])>0.0 and float(gain[1])>0.0 and float(gain[2])>0.0,"Earned skills split by action")
	check(float(l.rival_skills[0][0])>0.0 and float(l.rival_skills[1][0])>0.0,"Opponents learn from their own contacts")
	check(float(l.rival_skills[2][0])==0.0,"Unplayed NPC remains unchanged")
	learner.attacks_started=8
	learner.dodges_started=3
	learner.health=70.0
	learner.knockdowns=2
	learner.ground_hits=1
	partner.attacks_started=10
	partner.clean_hits=4
	partner.blocks=2
	partner.energy_spent=55.0
	partner.dodges_started=2
	partner.health=62.0
	partner.knockdowns=1
	partner.ground_hits=2
	l.attach_bout_details(learner,partner,gain)
	check(float(l.history[-1].details.clean)==6.0 and float(l.history[-1].details.attempts)==8.0,"Bout telemetry retains true attempts and hits")
	check(float(l.history[-1].details.attempts_against)==10.0 and float(l.history[-1].details.knockdowns_received)==2.0,"Opponent attempts and knockdowns received are recorded")
	check(float(l.history[-1].details.dodges)==3.0 and float(l.history[-1].details.ground_hits_against)==2.0,"Dodge and ground-hit telemetry is recorded")
	check(is_equal_approx(float(l.career_stats.bouts),1.0) and is_equal_approx(float(l.career_stats.damage),38.0) and is_equal_approx(float(l.career_stats.received),30.0),"Lifetime career totals aggregate real HP damage")
	check(is_equal_approx(float(l.career_stats.ko_wins),1.0) and is_equal_approx(float(l.career_stats.knockdowns),1.0) and is_equal_approx(float(l.career_stats.knockdowns_received),2.0),"KO and knockdown ratios aggregate correctly")
	var career_bouts_before: float=float(l.career_stats.bouts)
	l.attach_bout_details(learner,partner,gain)
	check(is_equal_approx(float(l.career_stats.bouts),career_bouts_before),"Attaching telemetry twice cannot double-count a bout")
	var simulated:=Fighter.new()
	var fallen:=Fighter.new()
	simulated.configure({})
	fallen.configure({})
	fallen.knockdown(true)
	fallen.age=0.8
	fallen.ko_landed=true
	simulated.begin(Fighter.FINISH)
	var elapsed: float=0.0
	for cue in Fighter.FINISH_CUES:
		simulated.age=simulated.duration*float(cue)+0.001
		League.simulated_ground_contacts(simulated,fallen,elapsed)
		elapsed=simulated.age
	check(simulated.hits==5 and is_equal_approx(fallen.health,50.0),"Tournament uses all five contacts")
	var restored:=League.new()
	restored.restore(JSON.parse_string(JSON.stringify(l.snapshot())))
	check(restored.rating==l.rating and restored.cups==1 and restored.history.size()==l.history.size(),"JSON persistence")
	for channel in range(3):
		check(is_equal_approx(float(restored.skills[channel]),float(l.skills[channel])),"Experience survives JSON save/load")
		for rival in range(League.COUNT):
			check(is_equal_approx(float(restored.rival_skills[rival][channel]),float(l.rival_skills[rival][channel])),"Rival skill survives JSON save/load")
	check(restored.history[-1].details.clean==6.0,"Bout telemetry survives JSON roundtrip")
	check(is_equal_approx(float(restored.career_stats.damage),float(l.career_stats.damage)) and is_equal_approx(float(restored.career_stats.bouts),float(l.career_stats.bouts)),"Lifetime career telemetry survives JSON roundtrip")
	check(restored.start_cup(roster),"next tournament")
	id=restored.next_opponent()
	restored.begin("cup",id,"NPC")
	var loaded:=League.new()
	loaded.restore(restored.snapshot())
	loaded.recover_interrupted(roster)
	check(loaded.tournament.status=="eliminated" and loaded.pending.is_empty() and loaded.losses==restored.losses+1,"interrupted cup forfeit")
	loaded.restore({"ratings":[null,"bad"],"history":[null,{}],"tournament":{"status":"active","ids":[0]}})
	check(loaded.ratings.size()==30 and loaded.history.is_empty() and not loaded.active_cup(),"corrupt optional data sanitized")
	check(loaded.skills==[0.0,0.0,0.0] and loaded.rival_skills.size()==30,"Legacy save starts with no skill")
	var legacy_stats:=League.new()
	legacy_stats.restore({"history":[{"mode":"practice","outcome":"win","method":"ko","seconds":30,"details":{"attempts":5,"clean":3,"damage":40,"received":10,"knockdowns":1}}]})
	check(is_equal_approx(float(legacy_stats.career_stats.bouts),1.0) and is_equal_approx(float(legacy_stats.career_stats.damage),40.0),"Legacy saves rebuild career totals from retained bout telemetry")
	var live:=League.new()
	check(live.start_cup(roster),"Live tournament starts")
	var rival_id:=live.next_opponent()
	live.begin("cup",rival_id,"NPC")
	live.record("cup",rival_id,"NPC","win","points",4,1,90,roster,true)
	check(live.waiting_for_pairs() and live.next_opponent()==-1 and live.live_pairs().size()==3,"Next round waits for real NPC matches")
	var pairs:=live.live_pairs()
	check(live.resolve_live_pair(pairs[0],int(pairs[0][0]),roster),"First live result")
	check(not live.resolve_live_pair(pairs[0],int(pairs[0][0]),roster),"Duplicate result rejected")
	var resumed:=League.new()
	resumed.restore(JSON.parse_string(JSON.stringify(live.snapshot())))
	check(resumed.waiting_for_pairs() and resumed.live_pairs().size()==2,"Queue persists")
	for pair in resumed.live_pairs():
		resumed.resolve_live_pair(pair,int(pair[1]),roster)
	check(not resumed.waiting_for_pairs() and resumed.tournament.stage==1 and resumed.next_opponent()>=0,"Real results advance bracket")
	var dir:="user://league_test_%d" % OS.get_process_id()
	var store:=Slots.new(dir,dir.path_join("legacy.json"))
	var g:=Game.new()
	g.slot_index=0
	g.save_store=store
	g.save_game()
	root.add_child(g)
	for i in range(4):
		await process_frame
	g.set_process(false)
	g.set_physics_process(false)
	check(g.session_ready,"game ready")
	g.open_league()
	check(g.league_menu.visible and g.modal_ui_open() and not g.combat.can_start(),"league modal")
	g.league_menu.close()
	check(g.combat.start(3,"ranked"),"official arena available")
	if g.combat.active:
		check(g.combat.center.z>=40.0 and g.fight_league.pending.id==3,"official arena and pending result")
		g.combat.enemy.health=0.0
		g.combat.enemy.state=Fighter.KO
		g.combat.finish_round()
		check(g.fight_league.wins==1 and g.fight_league.rating==1016,"live fight recorded")
		g.combat.stop()
		check(store.read_slot(0).get("fight_league",{}).get("wins",0)==1,"save actual match")
	g.queue_free()
	await process_frame
	store.delete_slot(0)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(dir))
	print("League failures: ",failures)
	quit(0 if failures==0 else 1)
