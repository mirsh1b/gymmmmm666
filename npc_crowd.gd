extends Node3D
const Cosmetics = preload("res://cosmetic_catalog.gd")
const Train = preload("res://npc_training.gd")
const Layout = preload("res://station_layout.gd")
const Remote = preload("res://remote_athlete.gd")
const DistrictPopulation = preload("res://district_population.gd")
const District = preload("res://district_map.gd")
const COUNT = DistrictPopulation.COUNT
var floor_points: Array[Vector3] = []
var rest_points: Array[Vector3] = []
var route_cache: Dictionary = {}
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
const NETWORK_INTERVAL = 0.17
var network_clock := 0.0
var save_clock := 0.0
var last_packet := -1
var world_epoch := -1
var world_sequence := 0
var join_clock := 0.0
var local_storage := true
# A duel is a real sequential pair of sets, not a predicted or stored record.
var duel: Dictionary = {}

func setup(game: Node) -> void:
	owner_game = game
	online = is_instance_valid(game.online_connection)
	local_storage = not online and DisplayServer.get_name()!="headless"
	grid.region = Rect2i(int(District.MIN_X*2),int(District.MIN_Z*2),int((District.MAX_X-District.MIN_X)*2)+1,int((District.MAX_Z-District.MIN_Z)*2)+1)
	grid.cell_size = Vector2(0.5,0.5)
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()
	for x in range(grid.region.position.x,grid.region.end.x):
		for z in range(grid.region.position.y,grid.region.end.y):
			if game.walk_blocked(Vector3(float(x)*0.5,0,float(z)*0.5)):
				grid.set_point_solid(Vector2i(x,z),true)
	build_home_points()
	if online:
		game.online_connection.send({"type":"npc_join"})
	else:
		var saved: Array = []
		if local_storage and FileAccess.file_exists(PATH):
			var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
			if parsed is Array:
				saved = parsed
		become_authority(saved)

func valid_profiles(value: Array, legacy: bool = false) -> bool:
	if value.size()!=COUNT and not (legacy and value.size()==5):
		return false
	for i in range(value.size()):
		if not value[i] is Dictionary:
			return false
		var p: Dictionary = value[i]
		if int(p.get("style",-1))<0 or int(p.get("style",-1))>=Train.STYLES.size() or (i<5 and int(p.style)!=i) or not p.has("name") or not p.has("records"):
			return false
		for field in ["strength","endurance","growth","fatigue","recent"]:
			if not p.get(field) is Array or p[field].size()!=6:
				return false
		for field in ["grip","grip_endurance","grip_fatigue","power","training","cursor","sets","hair"]:
			if not p.has(field):
				return false
	return true

func become_authority(saved: Array, checkpoint: Array = []) -> void:
	duel.clear()
	profiles = saved.duplicate(true) if valid_profiles(saved,true) else Train.create_roster()
	if profiles.size()==5:
		profiles.append_array(DistrictPopulation.make_profiles())
	for p in profiles:
		Train.migrate(p)
	agents.clear()
	for i in range(COUNT):
		var spawn: Vector3 = SPAWNS[i] if i<5 else home_point(i,false)
		agents.append({"pos":spawn,"yaw":0.0,"phase":"rest","timer":1.0+float(i)*1.2,"station":-1,"ex":1,"kg":0.0,"reps":0,"hold":0.0,"unit":0.0,"duration":2.0,"target":5,"path":[],"speed":0.0,"height":0.0,"air":-1.0,"blend":0.0,"mount_yaw":0.0,"exit_from":Vector3.ZERO,"exit_to":Vector3.ZERO,"intensity":1,"grip":0})
		Train.reset_set(agents[i])
	if valid_profiles(saved,true) and checkpoint.size()==saved.size():
		restore_checkpoint(checkpoint)
	authority = true
	network_clock = 1.0

# JSON does not preserve Vector3; serialize the actual simulation, not just poses.
func checkpoint_data() -> Array:
	var result := agents.duplicate(true)
	for i in range(result.size()):
		var a: Dictionary=result[i]
		if i<actors.size() and is_instance_valid(actors[i]):
			a.motion={"walk_phase":actors[i].actor.walk_phase,"idle_clock":actors[i].actor.idle_clock}
		for field in ["pos","exit_from","exit_to"]:
			var v: Vector3 = a[field]
			a[field]=[v.x,v.y,v.z]
		var path: Array = []
		for v in a.path:
			path.append([v.x,v.y,v.z])
		a.path=path
	return result

func decode_vector(v: Array) -> Vector3:
	return Vector3(float(v[0]),float(v[1]),float(v[2]))

func restore_checkpoint(value: Array) -> void:
	var restored := value.duplicate(true)
	for a in restored:
		if not a is Dictionary:
			return
		for field in ["pos","exit_from","exit_to"]:
			if not a.get(field) is Array or a[field].size()!=3:
				return
			a[field]=decode_vector(a[field])
		if not a.get("path") is Array:
			return
		var path: Array=[]
		for v in a.path:
			if not v is Array or v.size()!=3:
				return
			path.append(decode_vector(v))
		a.path=path
		# A disconnected player's private duel ends, but the NPC's set
		# and earned work continue without teleporting or resetting stats.
		a.challenge=false
		if int(a.target)>=100000:
			a.target=maxi(1,int(a.reps)+1)
	if restored.size()==5 and agents.size()==COUNT:
		for i in range(5):
			agents[i]=restored[i]
	elif restored.size()==COUNT:
		agents=restored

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

func home_point(i: int, alternate: bool) -> Vector3:
	if i<5:
		return FLOOR[i]
	var points := rest_points if alternate else floor_points
	return points[i-5] if points.size()==COUNT-5 else DistrictPopulation.home(i,alternate)

func build_home_points() -> void:
	floor_points.clear()
	rest_points.clear()
	for i in range(5,COUNT):
		var home := DistrictPopulation.home(i,false)
		var alternate := DistrictPopulation.home(i,true)
		var a := open_cell(home)
		var c := open_cell(alternate)
		var best := a
		var distance := INF
		for x in range(-5,6):
			for z in range(-5,6):
				var candidate := a+Vector2i(x,z)
				var clear := true
				for dx in range(-1,2):
					for dz in range(-2,3):
						var id := candidate+Vector2i(dx,dz)
						if not grid.region.has_point(id) or grid.is_point_solid(id):
							clear=false
				var p := Vector3(float(candidate.x)*0.5,0,float(candidate.y)*0.5)
				for other in floor_points:
					if p.distance_to(other)<1.9:
						clear=false
				if clear and p.distance_to(home)<distance:
					best=candidate
					distance=p.distance_to(home)
		floor_points.append(Vector3(float(best.x)*0.5,0,float(best.y)*0.5))
		rest_points.append(Vector3(float(c.x)*0.5,0,float(c.y)*0.5))

func route(from: Vector3,to: Vector3) -> Array:
	var start := open_cell(from)
	var end := open_cell(to)
	var key := "%s:%s"%[str(start),str(end)]
	if not route_cache.has(key):
		if route_cache.size()>=256:
			route_cache.clear()
		var path: Array = []
		for id in grid.get_id_path(start,end):
			path.append(Vector3(float(id.x)*0.5,0,float(id.y)*0.5))
		route_cache[key]=path
	var result: Array = route_cache[key].duplicate()
	if not result.is_empty():
		result.append(to)
	return result

func occupied() -> Array:
	var result: Array = []
	if authority:
		for a in agents:
			if int(a.station)>=0 and str(a.phase) in ["mount","train","exit","failed","fall"]:
				result.append(int(a.station))
	elif online and is_instance_valid(owner_game.online_connection):
		for id in owner_game.online_connection.npc_stations:
			result.append(int(id))
	return result

func pick_station(ex: int, i: int, humans: Array) -> int:
	var kind := 0 if Train.uses_grip(ex) else ex
	var taken := humans.duplicate()
	if str(duel.get("phase","")) in ["ready","player"]:
		taken.append(int(duel.station))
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
	if i>=5 and int(p.cursor)%3==1:
		var points := route(a.pos,home_point(i,true) if int(p.cursor)%2==1 else home_point(i,false))
		if not points.is_empty():
			a.station=-1
			a.path=points
			a.phase="walk"
			a.roam=true
			a.speed=0.0
			return
	a.roam=false
	var id := -1 if Train.is_floor(ex) else pick_station(ex,i,humans)
	if not Train.is_floor(ex) and id<0:
		ex=1
	var intensity := Train.choose_intensity(int(p.style),randf())
	var grip := randi_range(0,2) if ex==0 and int(p.style)!=0 else 0
	var kg := Train.load_for(p,ex,intensity,grip)
	if Train.reserve(p,ex,kg,grip)<(0.94 if intensity==3 else 1.05):
		a.timer=4.0
		return
	var destination: Vector3 = home_point(i,false) if Train.is_floor(ex) else Layout.center(id)+Vector3(0,0,1.25)
	var points := route(a.pos,destination)
	if points.is_empty():
		a.timer=3.0
		return
	a.ex=ex
	a.kg=kg
	a.grip=grip
	a.intensity=intensity
	a.station=id
	a.path=points
	a.phase="walk"
	a.reps=0
	a.hold=0.0
	a.blend=0.0
	Train.reset_set(a)
	a.challenge=false
	a.bad_unit=randf()<Train.risk(p,a)
	# Rep ranges are goals only, never guaranteed completions.
	if Train.is_hold(ex):
		a.target=randi_range(6,14) if intensity==0 else randi_range(4,10) if intensity==1 else randi_range(2,7)
	elif ex in [7,8]:
		a.target=1
	elif intensity==0:
		a.target=randi_range(12,20)
	elif intensity==1:
		a.target=randi_range(8,15) if int(p.style)==3 else randi_range(6,12)
	elif intensity==2:
		a.target=randi_range(3,6)
	else:
		a.target=randi_range(1,3)
	a.duration=Train.duration(p,ex,kg)

func finish(i: int) -> void:
	var a: Dictionary = agents[i]
	var p: Dictionary = profiles[i]
	Train.apply_earned(p,a)
	if str(duel.get("phase",""))=="npc" and int(duel.id)==i and bool(a.get("challenge",false)):
		duel.npc_score=score(int(a.ex),int(a.reps),float(a.hold))
		duel.phase="exit"
	a.challenge=false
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
	for i in range(agents.size()):
		var a: Dictionary = agents[i]
		var p: Dictionary = profiles[i]
		var id := int(a.station)
		if id>=0 and humans.has(id) and str(a.phase) in ["walk","mount","train"]:
			if str(duel.get("phase",""))=="npc" and int(duel.id)==i:
				duel.phase="cancelled"
				duel.reason="Снаряд занял другой игрок."
				a.challenge=false
			if str(a.phase)=="walk":
				a.station=-1
				a.phase="rest"
				a.timer=2.0
				a.speed=0.0
			else:
				finish(i)
			continue
		match str(a.phase):
			"fall":
				a.timer+=dt
				a.fall=clampf(float(a.timer)/0.72,0.0,1.0)
				var origin: Vector3 = a.exit_from
				a.pos=origin+Vector3(0,-origin.y*smoothstep(0.0,0.65,float(a.fall)),0.90*smoothstep(0.0,1.0,float(a.fall))).rotated(Vector3.UP,float(a.yaw))
				if float(a.timer)>=2.2:
					finish(i)
			"failed":
				a.timer+=dt
				a.height=move_toward(float(a.height),0.0,dt*(3.4 if int(a.ex)==6 else 1.4))
				if float(a.timer)>=0.8:
					finish(i)
			"exit":
				a.timer=minf(0.42,float(a.timer)+dt)
				var from: Vector3 = a.exit_from
				var to: Vector3 = a.exit_to
				a.pos=from.lerp(to,smoothstep(0.0,0.42,float(a.timer)))
				if float(a.timer)>=0.42:
					if str(duel.get("phase",""))=="exit" and int(duel.id)==i:
						duel.phase="ready"
					a.station=-1
					a.phase="rest"
					a.timer=randf_range(10.0,20.0) if int(a.intensity)>=2 or bool(a.failed) else randf_range(6.0,12.0)
					if i>=5 and str(p.get("home","")) in ["peace_park","north_square","central_square","street"]:
						a.timer+=20.0
					a.failed=false
					a.height=0.0
			"rest":
				Train.recover(p,dt)
				a.timer=float(a.timer)-dt
				if float(a.timer)<=0.0:
					if str(duel.get("phase","")) in ["ready","player"] and int(duel.id)==i:
						a.timer=1.0
					else:
						begin_plan(i,humans)
			"walk":
				Train.recover(p,dt,false)
				var points: Array = a.path
				var pos: Vector3 = a.pos
				# Consume short grid waypoints without pausing for a frame.
				while not points.is_empty() and pos.distance_to(Vector3(points[0]))<0.015:
					points.pop_front()
				if points.is_empty():
					if bool(a.get("roam",false)):
						a.phase="rest"
						a.timer=8.0+float(i%5)*2.0
						a.speed=0.0
						a.roam=false
						continue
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
					if Train.uses_grip(int(a.ex)) and not Train.grip_step(p,a,dt,false):
						start_failure(i,true)
			"train":
				var outcome := Train.tick(p,a,dt)
				if float(a.air)>=0.0 and int(a.ex) in [7,8]:
					var flight := float(a.air)
					a.pos=Layout.center(id)+Vector3(0,sin(flight*PI)*(0.62 if int(a.ex)==8 else 0.46),sin(flight*PI)*0.32)
					a.yaw=wrapf(smoothstep(0.0,1.0,flight)*(TAU if int(a.ex)==8 else PI),-PI,PI)
				match outcome:
					"done": finish(i)
					"failed": start_failure(i,false)
					"fall": start_failure(i,true)

func start_failure(i: int,fall: bool) -> void:
	var a: Dictionary = agents[i]
	var p: Dictionary = profiles[i]
	Train.discard(a)
	p.failures=int(p.failures)+1
	a.failed=true
	a.timer=0.0
	a.air=-1.0
	a.speed=0.0
	if fall:
		p.deaths=int(p.deaths)+1
		a.phase="fall"
		a.fall=0.0
		a.exit_from=a.pos
	else:
		a.phase="failed"


func snapshots() -> Array:
	var result: Array = []
	for i in range(agents.size()):
		var a: Dictionary = agents[i]
		var p: Dictionary = profiles[i]
		var pos: Vector3 = a.pos
		var mounted := str(a.phase) in ["mount","train","failed"]
		result.append([pos.x,pos.y,pos.z,float(a.yaw),int(mounted),int(a.ex),float(a.height),clampf(float(a.sway),0.0,1.0),clampf(float(a.form),0.0,1.0),float(a.kg),int(a.grip),int(str(a.phase) in ["fall","failed"]),smoothstep(0.0,1.0,float(a.blend)),p.growth,int(p.hair),float(a.fall) if str(a.phase)=="fall" else float(a.air),float(a.speed),int(a.reps),float(a.hold)])
	return result

func render_roster(ps: Array, states: Array, checkpoint: Array = []) -> void:
	if not valid_profiles(ps) or states.size()!=COUNT:
		return
	for i in range(COUNT):
		if actors.size()<=i:
			var actor := Remote.new()
			add_child(actor)
			actors.append(actor)
		var p: Dictionary = ps[i]
		var state: Array = states[i]
		actors[i].set_npc_snapshot(state,str(p.name),str(p.get("role",Train.STYLES[int(p.style)])),authority)
		if not authority and checkpoint.size()==COUNT and checkpoint[i] is Dictionary:
			var motion: Variant=checkpoint[i].get("motion",{})
			if motion is Dictionary:
				actors[i].set_motion(motion)
		var signature := hash(p.get("records",{}))
		if not actors[i].has_meta("cosmetic_records") or int(actors[i].get_meta("cosmetic_records")) != signature:
			actors[i].set_meta("cosmetic_records",signature)
			actors[i].set_outfit(Cosmetics.npc_outfit(p))
		if is_instance_valid(owner_game) and is_instance_valid(owner_game.athlete):
			var distance: float = actors[i].position.distance_to(owner_game.athlete.position)
			actors[i].pose_interval = 0.0 if distance<18.0 else 1.0/20.0
			actors[i].tag.visible=distance<9.0

func persist() -> void:
	if not authority or profiles.size()!=COUNT:
		return
	if online:
		world_sequence+=1
		owner_game.online_connection.send({"type":"npc_update","epoch":world_epoch,"sequence":world_sequence,"profiles":profiles,"states":snapshots(),"checkpoint":checkpoint_data()})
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
			for actor in actors:
				actor.queue_free()
			actors.clear()
			return
		if net.npc_owner.is_empty():
			join_clock+=dt
			if join_clock>=2.0:
				join_clock=0.0
				net.send({"type":"npc_join"})
		if net.npc_revision!=last_packet:
			last_packet=net.npc_revision
			var should_lead: bool = net.npc_owner==net.role and not net.npc_owner.is_empty()
			if should_lead and (not authority or world_epoch!=net.npc_epoch):
				world_epoch=net.npc_epoch
				world_sequence=maxi(0,net.npc_sequence)
				become_authority(net.npc_profiles,net.npc_checkpoint)
			elif not should_lead:
				authority=false
				render_roster(net.npc_profiles,net.npc_states,net.npc_checkpoint)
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

# A dialogue reads the same authoritative roster that drives visible actors.
func conversation_data(id: int) -> Dictionary:
	if id<0 or id>=actors.size() or not is_instance_valid(actors[id]):
		return {}
	var roster: Array=profiles
	if online:
		if not is_instance_valid(owner_game.online_connection) or not owner_game.online_connection.ready_online:
			return {}
		if not authority:
			roster=owner_game.online_connection.npc_profiles
	if not valid_profiles(roster) or id>=roster.size():
		return {}
	var state: Array=actors[id].snapshot
	if state.size()!=19:
		return {}
	return {"profile":roster[id],"state":state}

func can_converse(id: int,point: Vector3,radius: float=2.4) -> bool:
	return not conversation_data(id).is_empty() and actors[id].position.distance_to(point)<=radius

func nearest_conversation(point: Vector3,radius: float=2.4) -> int:
	var nearest := -1
	var best := radius
	for id in range(actors.size()):
		if not is_instance_valid(actors[id]) or actors[id].snapshot.size()!=19:
			continue
		var distance: float=actors[id].position.distance_to(point)
		if distance<=best:
			nearest=id
			best=distance
	return nearest

static func score(ex: int,reps: int,hold: float) -> float:
	return floorf(maxf(hold,0.0)*10.0)/10.0 if ex==4 else float(maxi(reps,0))

func duel_active() -> bool:
	return str(duel.get("phase","")) in ["npc","exit","ready","player"]

func start_duel(i: int,ex: int,kg: float,humans: Array) -> String:
	if not authority:
		return "В коопе вызов отправляет ведущий симуляции NPC."
	if duel_active():
		return "Сначала закончи текущее соревнование."
	if i<0 or i>=agents.size() or ex not in [0,4,6]:
		return "Недоступное соревнование."
	if ex==6 and (kg<20.0 or kg>300.0 or not is_equal_approx(kg/2.5,roundf(kg/2.5))):
		return "Выбери общий вес от 20 до 300 кг."
	if ex!=6 and kg!=0.0:
		return "В этом соревновании используется собственный вес."
	var a: Dictionary=agents[i]
	if str(a.phase) not in ["rest","walk"]:
		return "Я сейчас в подходе. Давай после него!"
	var id := pick_station(ex,i,humans)
	if id<0:
		return "Подожди, пока освободится снаряд."
	var destination := Layout.center(id)+Vector3(0,0,1.25)
	var points := route(a.pos,destination)
	if points.is_empty():
		return "Не могу добраться до снаряда."
	duel={"id":i,"name":str(profiles[i].name),"ex":ex,"kg":kg,"station":id,"phase":"npc","npc_score":0.0,"player_score":0.0}
	a.ex=ex
	a.kg=kg
	a.grip=0
	a.intensity=3
	a.station=id
	a.path=points
	a.phase="walk"
	a.reps=0
	a.hold=0.0
	a.blend=0.0
	Train.reset_set(a)
	a.challenge=true
	a.roam=false
	a.bad_unit=randf()<Train.risk(profiles[i],a)
	# No planned repetition cap: stop on actual strength, form or grip failure.
	a.target=100000
	return ""

func submit_duel_player(ex: int,kg: float,grip: int,reps: int,hold: float) -> bool:
	if str(duel.get("phase",""))!="player":
		return false
	if ex!=int(duel.ex) or not is_equal_approx(kg,float(duel.kg)) or (ex==0 and grip!=0):
		duel.phase="cancelled"
		duel.reason="Условия подхода изменились."
		return false
	duel.player_score=score(ex,reps,hold)
	duel.phase="done"
	return true

func cancel_duel() -> void:
	if not duel_active():
		return
	var i := int(duel.id)
	var was_npc := str(duel.phase)=="npc"
	duel.phase="cancelled"
	duel.reason="Соревнование отменено."
	if was_npc and i>=0 and i<agents.size():
		var a: Dictionary=agents[i]
		a.challenge=false
		if str(a.phase)=="walk":
			a.phase="rest"
			a.station=-1
			a.speed=0.0
			a.timer=2.0
		elif str(a.phase) in ["mount","train"]:
			finish(i)
