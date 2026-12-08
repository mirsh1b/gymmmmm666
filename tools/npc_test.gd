extends SceneTree
const Train = preload("res://npc_training.gd")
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
	if failures==0:
		print("NPC training tests OK")
	quit(0 if failures==0 else 1)
