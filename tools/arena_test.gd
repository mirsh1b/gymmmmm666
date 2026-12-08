extends SceneTree
const Game=preload("res://game.gd")
const Slots=preload("res://save_slots.gd")
const Wire=preload("res://arena_wire.gd")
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
	check(g.arena.slots[0].frame[0][5].size()==30,"player pose encoded")
	check(g.npc_crowd.agents[10].get("arena_fighting",false),"NPC training paused during fight")
	g.combat.stop()
	g.arena.release(1)
	g.arena.update_audience()
	check(g.arena.occupied()==0,"both rings released")
	for a in g.npc_crowd.agents:
		check(int(a.get("arena_ring",-1))<0,"spectators resume routine")
	g.queue_free()
	await process_frame
	store.delete_slot(0)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(dir))
	print("Arena failures: ",failures)
	quit(0 if failures==0 else 1)
