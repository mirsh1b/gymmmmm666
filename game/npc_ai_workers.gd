extends RefCounted
# Pure traffic avoidance from numeric snapshots; no Node or game mutation.
var agents: Array=[]
var humans: Array=[]
var traffic: Array[Vector3]=[]
var positions:=PackedVector3Array()
var walking:=PackedByteArray()
var yaws:=PackedFloat64Array()
var human_positions:=PackedVector3Array()
var result_lock:=Mutex.new()
# One-metre cells cover the 0.85 m resident interaction radius. The grid
# is built once on the caller thread and never mutated by traffic workers.
var traffic_candidates: Array=[]
static func enabled() -> bool:
	return OS.get_cmdline_user_args().has("--experimental-workers") and not OS.has_feature("web") and OS.get_processor_count()>=4 and not OS.get_cmdline_user_args().has("--single-thread-ai")

func build_candidates() -> void:
	traffic_candidates.clear()
	# Measured on 30/100/300 residents: the grid overhead outweighs its
	# savings for the current 30-NPC roster. Use it only for larger crowds.
	if positions.size()<80 or walking.count(1)<24:
		return
	var bins: Dictionary={}
	var keys: Array[Vector2i]=[]
	for i in range(positions.size()):
		var p: Vector3=positions[i]
		# Retain the original path for malformed/unbounded input.
		if not p.is_finite() or absf(p.x)>1000000.0 or absf(p.z)>1000000.0:
			return
		var key:=Vector2i(floori(p.x),floori(p.z))
		keys.append(key)
		if not bins.has(key):
			bins[key]=[]
		var bucket: Array=bins[key]
		bucket.append(i)
	var by_cell: Dictionary={}
	traffic_candidates.resize(positions.size())
	for i in range(positions.size()):
		if walking[i]==0:
			continue
		var key: Vector2i=keys[i]
		if not by_cell.has(key):
			var nearby: Array=[]
			for z in range(-1,2):
				for x in range(-1,2):
					var neighbor:=key+Vector2i(x,z)
					if bins.has(neighbor):
						nearby.append_array(bins[neighbor])
			# Preserve original ascending resident ID addition order exactly.
			nearby.sort()
			by_cell[key]=nearby
		traffic_candidates[i]=by_cell[key]

func traffic_one(i: int) -> Vector3:
	var push:=Vector3.ZERO
	var origin: Vector3=positions[i]
	if walking[i]!=0:
		for j in range(positions.size()):
			if j==i:
				continue
			var diff:=origin-positions[j]
			diff.y=0.0
			var squared:=diff.length_squared()
			if squared<0.85*0.85:
				var d:=sqrt(squared)
				var side:=diff/d if d>0.02 else Vector3.RIGHT.rotated(Vector3.UP,yaws[i])
				push+=side*(0.85-d)*0.9
		for point in human_positions:
			var diff:=origin-point
			diff.y=0.0
			var squared:=diff.length_squared()
			if squared<1.0:
				var d:=sqrt(squared)
				push+=(diff/d if d>0.02 else Vector3.RIGHT.rotated(Vector3.UP,yaws[i]))*(1.0-d)*0.8
	return push.limit_length(0.42)

func traffic_one_grid(i: int) -> Vector3:
	var push:=Vector3.ZERO
	var origin: Vector3=positions[i]
	if walking[i]!=0:
		for j: int in traffic_candidates[i]:
			if j==i:
				continue
			var diff:=origin-positions[j]
			diff.y=0.0
			var squared:=diff.length_squared()
			if squared<0.85*0.85:
				var d:=sqrt(squared)
				var side:=diff/d if d>0.02 else Vector3.RIGHT.rotated(Vector3.UP,yaws[i])
				push+=side*(0.85-d)*0.9
		for point in human_positions:
			var diff:=origin-point
			diff.y=0.0
			var squared:=diff.length_squared()
			if squared<1.0:
				var d:=sqrt(squared)
				push+=(diff/d if d>0.02 else Vector3.RIGHT.rotated(Vector3.UP,yaws[i]))*(1.0-d)*0.8
	return push.limit_length(0.42)

func traffic_chunk(chunk: int) -> void:
	var start: int=chunk*5
	var stop: int=mini(start+5,positions.size())
	var computed:=PackedVector3Array()
	for i in range(start,stop):
		computed.append(traffic_one(i) if traffic_candidates.is_empty() else traffic_one_grid(i))
	# Publish only after computation; no concurrent writes to shared Array.
	result_lock.lock()
	for i in range(start,stop):
		traffic[i]=computed[i-start]
	result_lock.unlock()

func calculate(threaded: bool) -> Array[Vector3]:
	# Convert each dictionary exactly once, rather than at every pair.
	positions.resize(agents.size())
	walking.resize(agents.size())
	yaws.resize(agents.size())
	for i in range(agents.size()):
		var a: Dictionary=agents[i]
		positions[i]=a.pos
		walking[i]=int(str(a.phase) in ["walk","social_walk"])
		yaws[i]=float(a.yaw)
	human_positions=PackedVector3Array(humans)
	build_candidates()
	traffic.resize(agents.size())
	var count: int=ceili(float(agents.size())/5.0)
	if threaded and count>1:
		var task: int=WorkerThreadPool.add_group_task(traffic_chunk,count,-1,true,"NPC crowd perception")
		WorkerThreadPool.wait_for_group_task_completion(task)
	else:
		# Serial execution needs neither a temporary chunk nor a mutex.
		if traffic_candidates.is_empty():
			for i in range(positions.size()):
				traffic[i]=traffic_one(i)
		else:
			for i in range(positions.size()):
				traffic[i]=traffic_one_grid(i)
	return traffic
