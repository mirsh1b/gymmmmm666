extends SceneTree
# Start a real save in a disposable directory. A resident walks, mounts, holds
# a plank to fatigue, vacates the mat, then the player starts on the same spot.
const Startup=preload("res://startup.gd")
const Slots=preload("res://save_slots.gd")
const R=preload("res://competition/rules.gd")
const Move=preload("res://core/movement.gd")
const Duel=preload("res://npc/duels.gd")
const Plank=preload("res://competition/plank.gd")
var checks:=0
var bad:=0
func ck(value:bool,what:String)->void:
	checks+=1
	if not value:bad+=1;push_error(what)
func _initialize()->void:call_deferred("run")
func run()->void:
	seed(61811)
	var path:="user://competition_live_%d"%OS.get_process_id()
	var app:=Startup.new()
	app.store=Slots.new(path,path+"/legacy.json");root.add_child(app)
	await process_frame
	await app.start_slot(0,"Судья")
	var g=app.game
	if not is_instance_valid(g) or not g.session_ready:push_error("Fresh campus unavailable");quit(1);return
	g.set_process(false);g.set_physics_process(false)
	var c=g.npc_crowd;c.collect_humans()
	var id:=-1;var error:=""
	for i in c.agents.size():
		if c.agents[i].get("away",false) or c.agents[i].get("population_absent",false):continue
		error=c.start_world_duel(i,R.PLANK,0.,[],false,c.role_key())
		if error.is_empty():id=i;break
	ck(id>=0,"Real free resident and reachable marked mat: "+error)
	if id<0:app.queue_free();await process_frame;quit(1);return
	g.begin_sport_match_reward()
	var mat:=R.location(c.duel)
	ck(c.duel.station==-1 and c.duel.ex==1 and c.floor_spot_allowed(mat),"Official mat and original push-up rig")
	var seen_training:=false
	for _frame in 9000:
		c.simulate(1./30.,[])
		if c.agents[id].phase=="train":seen_training=true
		if c.duel.get("phase")=="ready":break
	ck(seen_training and c.duel.get("phase")=="ready","NPC performed a physical attempt and handed off the equipment")
	if c.duel.get("phase")!="ready":app.queue_free();await process_frame;quit(1);return
	ck(float(c.duel.npc_score)>0.0 and float(c.duel.npc_score)<R.LIMIT_SECONDS,"Only actual loaded time; finite local energy")
	ck(not c.begin_duel_player(-1),"Countdown blocks a premature start")
	for _frame in 95:c.simulate(1./30.,[])
	g.athlete.position=mat;g.walk_pos=mat
	g.start_floor()
	ck(g.mounted and g.exercise==1 and c.duel.get("phase")=="player","Real F-floor entry starts player leg on same mat")
	if g.mounted:
		g.active=true
		for i in 150:Plank.player(g,1./60.,true)
		Plank.player(g,1./60.,false)
		ck(c.duel.get("phase")=="done" and is_equal_approx(float(c.duel.player_score),2.5),"Release judges actual continuous seconds to a tenth")
		g.finish_set();g.process_sport_match_reward();g.process_sport_match_reward()
		ck(g.sport_meet.meet.contest_career.history.size()==1,"Repeated economy ticks do not duplicate final")
		ck(g.economy.balance==g.economy.START_BALANCE,"Ordinary matches do not mint cash")
		var error2:=Duel.continue_world(c,[])
		ck(error2.is_empty() and c.duel.get("phase")=="npc" and float(c.profiles[id].fatigue[5])>0.0,"Rematch keeps actual resident fatigue: "+error2)
	app.queue_free();await process_frame
	print("Live contest floor duel: %d checks, %d failures"%[checks,bad]);quit(int(bad>0))
