extends SceneTree
# Run with: godot --headless --path game --script res://tools/npc_navigation_test.gd
# The real player collision query sees rendered residents. Park-only fixtures
# do not reproduce the self-block that appeared after the first snapshot.
const Game = preload("res://game.gd")
const Slots = preload("res://save_slots.gd")
const STEP := 1.0 / 60.0
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures+=1
		push_error(message)

func _run() -> void:
	seed(4722026)
	var game := Game.new()
	# The audit runner discovers *_test.gd without passing user flags.
	# Bind no athlete before _ready() and keep even fallback I/O off the
	# player's directory. SaveSlots rejects -1 before touching the disk.
	game.save_store=Slots.new("user://npc_navigation_%d" % OS.get_process_id(),"")
	game.slot_index=-1
	root.add_child(game)
	# Drive the real crowd and actor below with identical, bounded steps.
	game.set_process(false)
	game.set_physics_process(false)
	var crowd=game.npc_crowd
	crowd.render_roster(crowd.profiles,crowd.snapshots())
	check(crowd.actors.size()==30,"Resident models must exist before testing navigation")
	if crowd.actors.size()!=30:
		game.free()
		quit(1)
		return
	var model=crowd.actors[0]
	model._process(STEP)
	var start: Vector3=crowd.agents[0].pos
	var step:=start+Vector3.RIGHT*0.12
	game.athlete.position=start+Vector3.BACK*2.0
	crowd.collect_humans()
	check(model.visible and model.position.is_equal_approx(start),"Visible resident at its own start")
	check(game.walk_blocked(start),"Player must not enter the resident's body")
	check(not crowd.near_walk_blocked(start,step),"Resident must not hit its own rendered body")
	check(crowd.clear_view(start,step),"Local sight line must be free of self-occlusion")
	for removed in [Vector3(-6.7,0,4),Vector3(6.7,0,1.3),Vector3(3,0,-2.95),Vector3(-5.4,0,-1)]:
		check(not game.walk_static_blocked(removed),"Removed physical prop must not still block navigation")
	var locker: Vector3=game.yard.locker_position
	check(game.walk_blocked(locker) and crowd.near_walk_blocked(locker+Vector3.RIGHT*0.72,locker),"Locker still blocks both paths")
	var occupied:=start+Vector3.RIGHT*0.70
	var other: Vector3=crowd.agents[1].pos
	crowd.agents[1].pos=occupied
	check(not crowd.pedestrian_clear(0,start,step),"Approaching a neighbour must be blocked")
	crowd.agents[1].pos=other
	crowd.human_points["guest"]=occupied
	check(not crowd.pedestrian_clear(0,start,step),"Approaching a human must be blocked")
	check(crowd.pedestrian_clear(0,step,start),"Retreat from human contact must stay possible")
	crowd.collect_humans()
	check(crowd.social_route(0,start+Vector3.RIGHT*1.1,"stroll",2.0),"Open stroll route")
	var phase: float=model.actor.walk_phase
	var foot: Vector3=model.actor.last_gait_ankles[0]
	var cycled:=false
	var stepped:=false
	for frame in range(32):
		crowd.step(STEP,[])
		model._process(STEP)
		cycled=cycled or not is_equal_approx(model.actor.walk_phase,phase)
		stepped=stepped or foot.distance_to(model.actor.last_gait_ankles[0])>0.01
	check(start.distance_to(crowd.agents[0].pos)>0.10,"Resident must move after models have appeared")
	check(model.position.is_equal_approx(crowd.agents[0].pos),"Model must follow the authoritative resident")
	check(cycled and stepped,"The moving resident must stride, not slide")
	game.queue_free()
	await process_frame
	print("Resident navigation with rendered actors: ",failures," failures")
	quit(0 if failures==0 else 1)
