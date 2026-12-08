extends SceneTree
const Train = preload("res://npc_training.gd")
const Crowd = preload("res://npc_crowd.gd")
const Remote = preload("res://remote_athlete.gd")
var failures := 0
func _initialize() -> void:
	call_deferred("_run")
func check(condition: bool, message: String) -> void:
	if not condition:
		failures+=1
		push_error(message)
func _run() -> void:
	var roster := Train.create_roster()
	check(roster.size()==5,"Five specialists")
	var names := {}
	for p in roster:
		names[p.name]=true
	check(names.size()==5,"Unique names")
	var p: Dictionary = roster[0]
	check(p.growth==[0.0,0.0,0.0,0.0,0.0,0.0],"Beginner starts untrained")
	check(Train.train_unit(p,1,0.0,1.5,1.0),"Clean pushup")
	check(float(p.growth[1])>float(p.growth[0]) and float(p.growth[4])>0.0,"Local muscle growth")
	check(float(p.records["1:0"])==1.0,"Record stored")
	var before := float(p.fatigue[1])
	Train.recover(p,2.0)
	check(float(p.fatigue[1])<before,"Rest restores reserve")
	check(not Train.train_unit(p,6,220.0,2.0,1.0),"Impossible lift rejected")
	check(not p.records.has("6:440"),"Failed lift has no record")
	var crowd := Crowd.new()
	crowd.become_authority([])
	var a: Dictionary = crowd.agents[0]
	a.phase="train"
	a.ex=1
	a.duration=2.0
	a.target=8
	a.blend=1.0
	a.station=-1
	a.unit=0.4
	crowd.simulate(1.0/60.0,[])
	var first := float(a.height)
	crowd.simulate(1.0/60.0,[])
	check(float(a.height)>first and float(a.height)-first<0.06,"Pose advances smoothly at 60 Hz")
	a.station=0
	a.pos=Vector3.ZERO
	crowd.finish(0)
	check(Vector3(a.pos).is_equal_approx(Vector3.ZERO),"Dismount does not teleport")
	crowd.simulate(0.1,[])
	check(float(Vector3(a.pos).z)>0.0 and float(Vector3(a.pos).z)<1.25,"Dismount interpolates")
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
	remote.queue_free()
	await process_frame
	if failures==0:
		print("NPC training tests OK")
	quit(0 if failures==0 else 1)
