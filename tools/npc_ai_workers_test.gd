extends SceneTree
const AI=preload("res://npc_ai_workers.gd")
const Train=preload("res://npc_training.gd")
var failures:=0
func _initialize() -> void:
	call_deferred("_run")
func check(ok: bool,msg: String) -> void:
	if not ok:
		failures+=1
		push_error(msg)
func _run() -> void:
	var worker:=AI.new()
	for i in range(30):
		worker.agents.append({"pos":Vector3(float(i%5)*0.45,0,float(i/5)*0.35),"yaw":float(i)*0.2,"phase":"walk" if i%3!=0 else "rest"})
	worker.humans=[Vector3.ZERO,Vector3(1,0,1)]
	var serial: Array=worker.calculate(false).duplicate()
	check(serial==worker.calculate(true),"Exact crowd avoidance parity")
	var profiles: Array=Train.create_roster()
	for p in profiles:
		for ex in [0,1,5,6]:
			for intensity in range(4):
				var before: Dictionary=p.duplicate(true)
				check(Train.load_for(p,ex,intensity,0,false)==Train.load_for(p,ex,intensity,0,true),"Identical training load")
				check(before==p,"Decision workers did not mutate profile")
	print("NPC AI workers failures: ",failures)
	quit(0 if failures==0 else 1)
