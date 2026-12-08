extends Node3D
const Train = preload("res://npc_training.gd")
const Layout = preload("res://station_layout.gd")
const Remote = preload("res://remote_athlete.gd")
const PATH = "user://park_npcs.json"
const SPAWNS = [Vector3(-1.6,0,5.4),Vector3(1.8,0,5.5),Vector3(4.0,0,-4.4),Vector3(-4.4,0,-4.4),Vector3(0,0,-4.1)]
const FLOOR = [Vector3(-2.2,0,2.8),Vector3(1.2,0,3.0),Vector3(5.5,0,2.1),Vector3(-2.1,0,-4.0),Vector3(1.2,0,-4.0)]
var profiles: Array = []
var agents: Array = []
var actors: Array = []
var owner_game: Node
var authority := false
var online := false
var grid := AStarGrid2D.new()
const MAX_STEP = 1.0 / 60.0
const NETWORK_INTERVAL = 0.085
var network_clock := 0.0
var save_clock := 0.0
var last_packet := -1
var local_storage := true

func setup(game: Node) -> void:
	owner_game = game
	online = is_instance_valid(game.online_connection)
	local_storage = not online and DisplayServer.get_name()!="headless"
	grid.region = Rect2i(-26,-20,53,47)
	grid.cell_size = Vector2(0.5,0.5)
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()
	for x in range(-26,27):
		for z in range(-20,27):
			if game.walk_blocked(Vector3(float(x)*0.5,0,float(z)*0.5)):
				grid.set_point_solid(Vector2i(x,z),true)
	if online:
		game.online_connection.send({"type":"npc_join"})
	else:
		var saved: Array = []
		if local_storage and FileAccess.file_exists(PATH):
			var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
			if parsed is Array:
				saved = parsed
		become_authority(saved)

func valid_profiles(value: Array) -> bool:
	if value.size()!=5:
		return false
	for i in range(5):
		if not value[i] is Dictionary:
			return false
		var p: Dictionary = value[i]
		if int(p.get("style",-1))!=i or not p.has("name") or not p.has("records"):
			return false
		for field in ["strength","endurance","growth","fatigue","recent"]:
			if not p.get(field) is Array or p[field].size()!=6:
				return false
		for field in ["grip","grip_endurance","grip_fatigue","power","training","cursor","sets","hair"]:
			if not p.has(field):
				return false
	return true

func become_authority(saved: Array) -> void:
	profiles = saved.duplicate(true) if valid_profiles(saved) else Train.create_roster()
	agents.clear()
	for i in range(5):
		agents.append({"pos":SPAWNS[i],"yaw":0.0,"phase":"rest","timer":1.0+float(i)*1.2,"station":-1,"ex":1,"kg":0.0,"reps":0,"hold":0.0,"unit":0.0,"duration":2.0,"target":5,"path":[],"speed":0.0,"height":0.0,"air":-1.0,"blend":0.0,"mount_yaw":0.0,"exit_from":Vector3.ZERO,"exit_to":Vector3.ZERO})
	authority = true
	network_clock = 1.0

func cell(p: Vector3) -> Vector2i:
	return Vector2i(roundi(p.x*2.0),roundi(p.z*2.0))

func open_cell(p: Vector3) -> Vector2i:
	var id := cell(p)
	if grid.region.has_point(id) and not grid.is_point_solid(id):
		return id
	for r in range(1,5):
		for x in range(-r,r+1):
			for z in range(-r,r+1):
				var c := id+Vector2i(x,z)
				if grid.region.has_point(c) and not grid.is_point_solid(c):
					return c
	return Vector2i.ZERO

func route(from: Vector3,to: Vector3) -> Array:
	var result: Array = []
	var points := grid.get_id_path(open_cell(from),open_cell(to))
	for id in points:
		result.append(Vector3(float(id.x)*0.5,0,float(id.y)*0.5))
	if not result.is_empty():
		result.append(to)
	return result

func occupied() -> Array:
	var result: Array = []
	if authority:
		for a in agents:
			if int(a.station)>=0 and str(a.phase) in ["mount","train","exit"]:
				result.append(int(a.station))
	else:
		for actor in actors:
			if is_instance_valid(actor):
				var id := Layout.remote_station(actor.snapshot)
				if id>=0 and not result.has(id):
					result.append(id)
	return result

func pick_station(ex: int, i: int, humans: Array) -> int:
	var kind := 0 if ex in [0,2,3,4,7,8,9] else ex
	var taken := humans.duplicate()
	for j in range(agents.size()):
		if j==i:
			continue
		var id := int(agents[j].station)
		if id>=0:
			taken.append(id)
			if Layout.station_type(id)==kind:
				return -1
	var best := -1
	var dist := INF
	var pos: Vector3 = agents[i].pos
	for id in range(6):
		if Layout.station_type(id)!=kind or taken.has(id):
			continue
		var d := pos.distance_to(Layout.center(id))
		if d<dist:
			dist=d
			best=id
	return best

func begin_plan(i: int, humans: Array) -> void:
	var p: Dictionary = profiles[i]
	var a: Dictionary = agents[i]
	var ex := Train.next_exercise(p)
	var id := -1 if ex==1 else pick_station(ex,i,humans)
	if ex!=1 and id<0:
		ex=1
	var kg := Train.load_for(p,ex)
	if not Train.can_train(p,ex,kg):
		a.timer=4.0
		return
	var destination: Vector3 = FLOOR[i] if ex==1 else Layout.center(id)+Vector3(0,0,1.25)
	var points := route(a.pos,destination)
	if points.is_empty():
		a.timer=3.0
		return
	a.ex=ex
	a.kg=kg
	a.station=id
	a.path=points
	a.phase="walk"
	a.reps=0
	a.hold=0.0
	a.unit=0.0
	a.blend=0.0
	a.target=1 if ex in [7,8] else 5 if int(p.style)==2 else 8 if int(p.style)==3 else 4 if int(p.style)==0 else 6
	if ex in [3,4,9]:
		a.target=5 if int(p.style)==0 else 8
	a.duration=Train.duration(p,ex,kg)

func finish(i: int) -> void:
	var a: Dictionary = agents[i]
	var p: Dictionary = profiles[i]
	if int(a.reps)>0 or float(a.hold)>=2.0:
		p.sets=int(p.sets)+1
	a.exit_from=a.pos
	a.exit_to=Layout.center(int(a.station))+Vector3(0,0,1.25) if int(a.station)>=0 else a.pos
	a.phase="exit"
	a.timer=0.0
	a.speed=0.0
	a.air=-1.0
	a.blend=0.0

func simulate(dt: float, humans: Array) -> void:
	for i in range(5):
		var a: Dictionary = agents[i]
		var p: Dictionary = profiles[i]
		var id := int(a.station)
		if id>=0 and humans.has(id) and str(a.phase)!="exit":
			if str(a.phase)=="walk":
				a.station=-1
				a.phase="rest"
				a.timer=2.0
				a.speed=0.0
			else:
				finish(i)
			continue
		match str(a.phase):
			"exit":
				a.timer=minf(0.42,float(a.timer)+dt)
				var from: Vector3 = a.exit_from
				var to: Vector3 = a.exit_to
				a.pos=from.lerp(to,smoothstep(0.0,0.42,float(a.timer)))
				if float(a.timer)>=0.42:
					a.station=-1
					a.phase="rest"
					a.timer=randf_range(8.0,15.0)
					a.height=0.0
			"rest":
				Train.recover(p,dt)
				a.timer=float(a.timer)-dt
				if float(a.timer)<=0.0:
					begin_plan(i,humans)
			"walk":
				Train.recover(p,dt*0.3)
				var points: Array = a.path
				var pos: Vector3 = a.pos
				# Consume short grid waypoints without pausing for a frame.
				while not points.is_empty() and pos.distance_to(Vector3(points[0]))<0.015:
					points.pop_front()
				if points.is_empty():
					a.phase="mount"
					a.speed=0.0
					a.height=1.0 if int(a.ex)==5 else 0.0
					a.mount_yaw=a.yaw
					continue
				var goal: Vector3 = points[0]
				var diff := goal-pos
				var remaining := pos.distance_to(Vector3(points[-1]))
				var desired_speed := minf(1.8,sqrt(2.0*5.0*remaining))
				a.speed=move_toward(float(a.speed),desired_speed,dt*5.0)
				var budget := maxf(0.02,float(a.speed))*dt
				a.yaw=lerp_angle(float(a.yaw),atan2(-diff.x,-diff.z),1.0-exp(-dt*12.0))
				while not points.is_empty() and budget>0.0:
					goal=points[0]
					var distance := pos.distance_to(goal)
					if distance<=budget:
						pos=goal
						budget-=distance
						points.pop_front()
					else:
						pos=pos.move_toward(goal,budget)
						budget=0.0
				a.pos=pos
			"mount":
				a.blend=minf(1.0,float(a.blend)+dt*2.0)
				var blend := smoothstep(0.0,1.0,float(a.blend))
				if id>=0:
					a.pos=Layout.center(id)+Vector3(0,0,1.25*(1.0-blend))
				a.yaw=lerp_angle(float(a.mount_yaw),0.0,blend)
				if float(a.blend)>=1.0:
					a.phase="train"
			"train":
				var ex := int(a.ex)
				var sec := float(a.duration)
				a.unit=float(a.unit)+dt
				var fraction := clampf(float(a.unit)/sec,0.0,1.0)
				if ex in [3,4,9]:
					a.height=0.0 if ex==9 else smoothstep(0.0,0.7,float(a.hold)+float(a.unit))
				elif ex in [7,8]:
					a.air=clampf((fraction-0.4)/0.6,0.0,1.0) if fraction>=0.4 else -1.0
					a.height=sin(minf(fraction/0.4,1.0)*PI)*0.7
					if float(a.air)>=0.0:
						var flight := float(a.air)
						a.pos=Layout.center(id)+Vector3(0,sin(flight*PI)*(0.62 if ex==8 else 0.46),sin(flight*PI)*0.32)
						a.yaw=wrapf(smoothstep(0.0,1.0,flight)*(TAU if ex==8 else PI),-PI,PI)
				else:
					a.height=0.5-0.5*cos(fraction*TAU)
					if ex==5:
						a.height=1.0-float(a.height)
				if fraction>=1.0:
					var record := float(a.hold)+sec if ex in [3,4,9] else float(a.reps)+1.0
					if not Train.train_unit(p,ex,float(a.kg),sec,record):
						finish(i)
						continue
					a.unit=maxf(0.0,float(a.unit)-sec)
					if ex in [3,4,9]:
						a.hold=record
					else:
						a.reps=int(a.reps)+1
					if int(a.reps)>=int(a.target) or float(a.hold)>=float(a.target)*2.0:
						finish(i)
					else:
						a.duration=Train.duration(p,ex,float(a.kg))

func snapshots() -> Array:
	var result: Array = []
	for i in range(5):
		var a: Dictionary = agents[i]
		var p: Dictionary = profiles[i]
		var pos: Vector3 = a.pos
		var mounted := str(a.phase) in ["mount","train"]
		result.append([pos.x,pos.y,pos.z,float(a.yaw),int(mounted),int(a.ex),float(a.height),0.0,1.0,float(a.kg),0,0,smoothstep(0.0,1.0,float(a.blend)),p.growth,int(p.hair),float(a.air),float(a.speed),int(a.reps),float(a.hold)])
	return result

func render_roster(ps: Array, states: Array) -> void:
	if not valid_profiles(ps) or states.size()!=5:
		return
	for i in range(5):
		if actors.size()<=i:
			var actor := Remote.new()
			add_child(actor)
			actors.append(actor)
		var p: Dictionary = ps[i]
		var state: Array = states[i]
		actors[i].set_npc_snapshot(state,str(p.name),str(Train.STYLES[i]),authority)

func persist() -> void:
	if not authority or profiles.size()!=5:
		return
	if online:
		owner_game.online_connection.send({"type":"npc_update","profiles":profiles,"states":snapshots()})
	elif local_storage:
		var f := FileAccess.open(PATH+".tmp",FileAccess.WRITE)
		if f!=null:
			f.store_string(JSON.stringify(profiles))
			f.close()
			DirAccess.rename_absolute(ProjectSettings.globalize_path(PATH+".tmp"),ProjectSettings.globalize_path(PATH))

func step(dt: float, humans: Array) -> void:
	if online:
		var net = owner_game.online_connection
		if not net.ready_online:
			authority=false
			return
		if net.npc_revision!=last_packet:
			last_packet=net.npc_revision
			var should_lead: bool = net.npc_owner==net.role and not net.npc_owner.is_empty()
			if should_lead and not authority:
				become_authority(net.npc_profiles)
			elif not should_lead:
				authority=false
				render_roster(net.npc_profiles,net.npc_states)
	if not authority:
		return
	# Update motion at display cadence, integrating long frames in small steps.
	var remaining := minf(dt,0.20)
	while remaining>0.000001:
		var tick := minf(remaining,MAX_STEP)
		simulate(tick,humans)
		remaining-=tick
	render_roster(profiles,snapshots())
	network_clock+=dt
	save_clock+=dt
	if online and network_clock>=NETWORK_INTERVAL:
		network_clock=fposmod(network_clock,NETWORK_INTERVAL)
		persist()
	elif not online and save_clock>=10.0:
		save_clock=0.0
		persist()
