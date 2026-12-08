extends SceneTree
const Yard = preload("res://yard.gd")
const Crowd = preload("res://npc_crowd.gd")
const Train = preload("res://npc_training.gd")
const Stations = preload("res://station_layout.gd")
var failures := 0
class MockGame extends Node:
	var yard: Node
	var athlete: Node3D
	var online_connection: Node
	func walk_blocked(p: Vector3) -> bool:
		return yard.park.blocked(p) or Stations.blocked(p)

func _initialize() -> void:
	call_deferred("_run")

func check(value: bool, message: String) -> void:
	if not value:
		failures+=1
		push_error(message)

func _run() -> void:
	seed(154)
	var game := MockGame.new()
	root.add_child(game)
	game.yard=Yard.new()
	game.add_child(game.yard)
	game.athlete=Node3D.new()
	game.add_child(game.athlete)
	var crowd := Crowd.new()
	game.add_child(crowd)
	crowd.setup(game)
	check(crowd.profiles.size()==30 and crowd.agents.size()==30,"Thirty real profiles and agents")
	var original := Train.create_roster()
	original[0].strength[0]=123.0
	crowd.become_authority(original)
	check(crowd.profiles.size()==30 and crowd.profiles[0].strength[0]==123.0,"Legacy profile migration")
	var names := {}
	for p in crowd.profiles:
		names[p.name]=true
	check(names.size()==30,"Unique names")
	for i in range(5,30):
		var a: Dictionary = crowd.agents[i]
		var p: Dictionary = crowd.profiles[i]
		a.phase="train"
		a.pos=crowd.training_spots[(i-5)%crowd.training_spots.size()]
		a.ex=1
		a.kg=0.0
		a.target=8
		a.blend=1.0
		a.station=-1
		Train.reset_set(a)
		var before := float(p.fatigue[1])
		crowd.simulate(1.0/60.0,[])
		check(float(p.fatigue[1])>before,"Every district NPC spends actual fatigue %d"%i)
		var path: Array = crowd.route(crowd.home_point(i,false),crowd.home_point(i,true))
		check(not path.is_empty(),"Resident route %d"%i)
		for point in path:
			check(not game.walk_blocked(point),"Route avoids obstacles %d"%i)
	var simulation_start := Time.get_ticks_usec()
	for j in range(60*35):
		crowd.simulate(1.0/60.0,[])
	var simulation_usec := Time.get_ticks_usec()-simulation_start
	print("30 NPC simulation: 2100 ticks; mean tick usec=",float(simulation_usec)/2100.0)
	check(crowd.agents.size()==30,"No NPC may be dropped during simulation")
	var earned := 0
	for i in range(5,30):
		if not crowd.profiles[i].records.is_empty():
			earned+=1
	check(earned>15,"Training earns real records across district")
	var checkpoint: Array = JSON.parse_string(JSON.stringify(crowd.checkpoint_data()))
	var replacement := Crowd.new()
	replacement.become_authority(crowd.profiles,checkpoint)
	check(replacement.agents.size()==30 and replacement.profiles==crowd.profiles,"Complete 30-NPC handoff")
	check(replacement.agents[29].pos==crowd.agents[29].pos,"Last NPC checkpoint retained")
	replacement.free()
	# The camera is far from the sports facilities after the forced training test.
	game.athlete.position=Vector3(32,0,50)
	crowd.render_roster(crowd.profiles,crowd.snapshots())
	check(crowd.actors.size()==30,"All 30 have full character models")
	var remote = crowd.actors[29]
	var next := crowd.snapshots()
	next[29][0]=float(next[29][0])+0.25
	crowd.render_roster(crowd.profiles,next,[],false)
	check(remote.snapshot==next[29],"Throttled cosmetic metadata never drops motion")
	var far_count := 0
	for actor in crowd.actors:
		if actor.pose_interval>=1.0/8.0:
			far_count+=1
	check(far_count>0,"Distant NPC skeleton work is reduced without removing models")
	check(not crowd.conversation_data(29).is_empty(),"Last NPC has dialogue and stats")
	game.queue_free()
	await process_frame
	print("Active district population tests: ",failures," failures")
	quit(0 if failures==0 else 1)
