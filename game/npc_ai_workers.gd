extends RefCounted
# Pure traffic avoidance from numeric snapshots; no Node or game mutation.
var agents: Array=[]
var humans: Array=[]
var traffic: Array[Vector3]=[]
static func enabled() -> bool:
	return OS.get_cmdline_user_args().has("--experimental-workers") and not OS.has_feature("web") and OS.get_processor_count()>=4 and not OS.get_cmdline_user_args().has("--single-thread-ai")

func traffic_one(i: int) -> Vector3:
	var push:=Vector3.ZERO
	var a: Dictionary=agents[i]
	if str(a.phase) in ["walk","social_walk"]:
		for j in range(agents.size()):
			if j==i:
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
	return push.limit_length(0.42)

func traffic_chunk(chunk: int) -> void:
	for i in range(chunk*5,mini(chunk*5+5,agents.size())):
		traffic[i]=traffic_one(i)

func calculate(threaded: bool) -> Array[Vector3]:
	traffic.resize(agents.size())
	var count: int=ceili(float(agents.size())/5.0)
	if threaded and count>1:
		var task: int=WorkerThreadPool.add_group_task(traffic_chunk,count,-1,true,"NPC crowd perception")
		WorkerThreadPool.wait_for_group_task_completion(task)
	else:
		for i in range(count):
			traffic_chunk(i)
	return traffic
