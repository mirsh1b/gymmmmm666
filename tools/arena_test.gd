extends SceneTree
const Game=preload("res://game.gd")
const Slots=preload("res://save_slots.gd")
const Wire=preload("res://arena_wire.gd")
const Relations=preload("res://arena_relationships.gd")
const Fighter=preload("res://combat_fighter.gd")
var failures:=0
func _initialize() -> void:
	call_deferred("_run")
func check(v: bool,msg: String) -> void:
	if not v:
		failures+=1
		push_error(msg)
func _run() -> void:
	var dir:="user://arena_test_%d" % OS.get_process_id()
	var store:=Slots.new(dir)
	var g:=Game.new()
	g.slot_index=0
	g.save_store=store
	g.save_game()
	root.add_child(g)
	for i in range(4):
		await process_frame
	g.set_physics_process(false)
	g.set_process(false)
	g.arena.automatic=false
	check(g.combat.clear_circle(Wire.CENTERS[0]) and g.combat.clear_circle(Wire.CENTERS[1]),"both physical rings unobstructed")
	check(Wire.CENTERS[0].distance_to(Wire.CENTERS[1])>2.0*Wire.RADIUS,"rings do not overlap")
	check(g.combat.start(0,"practice"),"player on ring one")
	var slot: int=g.arena.request("npc",[10,11])
	check(slot==1,"second bout on ring two")
	g.arena.begin_npc(slot,[10,11])
	check(g.arena.occupied()==2 and g.arena.request("npc",[12,13])==-1,"third fight denied")
	check(g.arena.request_player(10,"ranked")==-1,"duplicate opponent denied")
	# Place interested resting residents near the ring for deterministic routing.
	for i in [12,13,21,24]:
		var a: Dictionary=g.npc_crowd.agents[i]
		a.pos=Vector3(-3.8,0,39.0+float(i%3))
		a.station=-1
		a.phase="rest"
		a.away=false
	g.arena.update_audience()
	var count:=0
	for a in g.npc_crowd.agents:
		if int(a.get("arena_ring",-1))>=0:
			count+=1
	check(count>0,"real residents recruited as spectators")
	for i in range(240):
		g.arena.tick(1.0/60.0)
		g.npc_crowd.simulate(1.0/60.0,[])
		g.combat.step(1.0/60.0)
	check(g.arena.bouts.has(1) and g.arena.slots[1].frame.size()==2,"live NPC frames generated")
	check(g.arena.slots[0].frame[0][5].size() in [54,63],"player pose includes joint orientation")
	var decoded:=Wire.unpack(g.arena.slots[0].frame[0][5])
	check(decoded.has("gait") and decoded.gait.hand_axes.size()==2,"Wire preserves hand orientation")
	check(Wire.unpack([0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0]).has("hip"),"Legacy frames remain readable")
	check(g.npc_crowd.agents[10].get("arena_fighting",false),"NPC training paused during fight")
	var bout=g.arena.bouts[1]
	# Complete the actual simulation rather than injecting a winner.
	for step in range(60*100):
		bout.step(1.0/60.0)
		if bout.finished:
			break
	check(bout.finished and bout.winner in bout.ids,"Live bout reaches a genuine decision")
	check(bout.hits>0 and bout.contact_count>=bout.hits,"Real NPC bout deals damage only on collision")
	print("Public bout: ",bout.clock,"s, contacts=",bout.contact_count,", damaging/blocking hits=",bout.hits,", winner=",bout.winner)
	var a_id: int=int(bout.winner)
	var b_id: int=int(bout.ids[1] if a_id==int(bout.ids[0]) else bout.ids[0])
	g.arena.record_bout(bout)
	g.arena.record_bout(bout)
	var rel: Dictionary=g.npc_crowd.profiles[a_id].arena_relations[str(b_id)]
	check(rel.wins==1 and g.npc_crowd.profiles[b_id].arena_relations[str(a_id)].losses==1,"Reciprocal results recorded once")
	var first_skill: Array=g.npc_crowd.profiles[a_id].arena_skill
	var second_skill: Array=g.npc_crowd.profiles[b_id].arena_skill
	check(float(first_skill[0])+float(first_skill[1])+float(second_skill[0])+float(second_skill[1])>0.0,"Public fight develops skill")
	check(float(g.npc_crowd.profiles[a_id].fatigue[2])+float(g.npc_crowd.profiles[b_id].fatigue[2])>0.0,"Public fight causes fatigue")
	check(g.npc_crowd.agents[a_id].arena_cooldown>0.0,"Cooldown prevents immediate repeat")
	g.combat.stop()
	g.arena.release(1)
	g.arena.update_audience()
	check(g.arena.occupied()==0,"both rings released")
	for a in g.npc_crowd.agents:
		check(int(a.get("arena_ring",-1))<0,"spectators resume routine")
	for id in [21,24]:
		var a: Dictionary=g.npc_crowd.agents[id]
		a.pos=Vector3(-5,0,46+float(id%2))
		a.phase="rest"
		a.station=-1
	check(g.arena.plan_travel([21,24]),"Autonomous pair gets paths to arena")
	check(g.npc_crowd.agents[21].social_kind=="arena_prepare" and not g.npc_crowd.agents[21].path.is_empty(),"Participants walk to event")
	for step in range(60*20):
		g.npc_crowd.simulate(1.0/60.0,[])
		g.arena.advance_travel(1.0/60.0)
		if g.arena.npc_slot(21)>=0:
			break
	check(g.arena.npc_slot(21)>=0 and g.arena.npc_slot(21)==g.arena.npc_slot(24),"Arrived pair automatically books ring")
	if g.arena.npc_slot(21)>=0:
		g.arena.release(g.arena.npc_slot(21))
	g.arena.clear_travel()
	check(g.arena.travel_pair.is_empty(),"No stale schedule reservation")
	g.queue_free()
	await process_frame
	store.delete_slot(0)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(dir))
	print("Arena failures: ",failures)
	quit(0 if failures==0 else 1)
