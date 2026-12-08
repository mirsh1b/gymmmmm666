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
	var restored:=League.new()
	restored.restore(JSON.parse_string(JSON.stringify(l.snapshot())))
	check(restored.rating==l.rating and restored.cups==1 and restored.history.size()==l.history.size(),"JSON persistence")
	check(restored.start_cup(roster),"next tournament")
	id=restored.next_opponent()
	restored.begin("cup",id,"NPC")
	var loaded:=League.new()
	loaded.restore(restored.snapshot())
	loaded.recover_interrupted(roster)
	check(loaded.tournament.status=="eliminated" and loaded.pending.is_empty() and loaded.losses==restored.losses+1,"interrupted cup forfeit")
	loaded.restore({"ratings":[null,"bad"],"history":[null,{}],"tournament":{"status":"active","ids":[0]}})
	check(loaded.ratings.size()==30 and loaded.history.is_empty() and not loaded.active_cup(),"corrupt optional data sanitized")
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
