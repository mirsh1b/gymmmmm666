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
# Reference implementation: keep the original ordered arithmetic.
func reference_traffic(agents: Array,humans: Array) -> Array[Vector3]:
	var result: Array[Vector3]=[]
	for i in range(agents.size()):
		var a: Dictionary=agents[i]
		var push:=Vector3.ZERO
		if str(a.phase) in ["walk","social_walk"]:
			for j in range(agents.size()):
				if i==j:
					continue
				var diff:=Vector3(a.pos)-Vector3(agents[j].pos)
				diff.y=0.0
				var squared:=diff.length_squared()
				if squared<0.85*0.85:
					var d:=sqrt(squared)
					var side:=Vector3.RIGHT.rotated(Vector3.UP,float(a.yaw))
					if d>0.02:
						side=diff/d
					push+=side*(0.85-d)*0.9
			for point in humans:
				var diff:=Vector3(a.pos)-Vector3(point)
				diff.y=0.0
				var squared:=diff.length_squared()
				if squared<1.0:
					var d:=sqrt(squared)
					push+=(diff/d if d>0.02 else Vector3.RIGHT.rotated(Vector3.UP,float(a.yaw)))*(1.0-d)*0.8
		result.append(push.limit_length(0.42))
	return result

func _run() -> void:
	var worker:=AI.new()
	for i in range(30):
		worker.agents.append({"pos":Vector3(float(i%5)*0.45,0,float(i/5)*0.35),"yaw":float(i)*0.2,"phase":"walk" if i%3!=0 else "rest"})
	worker.humans=[Vector3.ZERO,Vector3(1,0,1)]
	var serial: Array=worker.calculate(false).duplicate()
	check(serial==worker.calculate(true),"Exact crowd avoidance parity")
	check(serial==reference_traffic(worker.agents,worker.humans),"Packed inputs preserve original traffic")
	var rng:=RandomNumberGenerator.new()
	rng.seed=41702
	var serial_usec:=0
	var parallel_usec:=0
	var reference_usec:=0
	for sample in range(48):
		for a in worker.agents:
			a.pos=Vector3(rng.randf_range(-2.0,2.0),rng.randf_range(-1.0,1.0),rng.randf_range(-2.0,2.0))
			a.phase=["rest","walk","social_walk"][rng.randi_range(0,2)]
		worker.agents[0].pos=Vector3.ZERO
		worker.agents[1].pos=Vector3.ZERO
		worker.agents[0].phase="walk"
		var started:=Time.get_ticks_usec()
		var expected:=reference_traffic(worker.agents,worker.humans)
		reference_usec+=Time.get_ticks_usec()-started
		started=Time.get_ticks_usec()
		var packed_result:=worker.calculate(false).duplicate()
		serial_usec+=Time.get_ticks_usec()-started
		started=Time.get_ticks_usec()
		var threaded_result:=worker.calculate(true)
		parallel_usec+=Time.get_ticks_usec()-started
		check(expected==packed_result and expected==threaded_result,"Traffic matches reference for randomized and coincident positions")
	print("Traffic microbenchmark 48 samples, usec: reference=",reference_usec," packed serial=",serial_usec," packed threaded=",parallel_usec)
	var profiles: Array=Train.create_roster()
	for p in profiles:
		for ex in [0,1,5,6]:
			for intensity in range(4):
				var before: Dictionary=p.duplicate(true)
				check(Train.load_for(p,ex,intensity,0,false)==Train.load_for(p,ex,intensity,0,true),"Identical training load")
				check(before==p,"Decision workers did not mutate profile")
	print("NPC AI workers failures: ",failures)
	quit(0 if failures==0 else 1)
