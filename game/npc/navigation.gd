extends RefCounted
const Crowd = preload("res://npc_crowd.gd")

# Only scenery belongs in the path grid and lookahead. The player movement
# query uses the player's origin and includes this resident's own visible
# model, so even the first few centimetres would be rejected. Actual steps
# still go through pedestrian_clear() against all peers and human players.
static func _path_blocked(crowd: Crowd, candidate: Vector3) -> bool:
	if not Crowd.District.contains_resident(candidate):return true
	if crowd.owner_game.has_method(&"walk_static_blocked"):
		return crowd.owner_game.walk_static_blocked(candidate)
	# Lightweight park-only owners expose the original scenery query.
	return crowd.owner_game.walk_blocked(candidate)

static func prepare_navigation(crowd: Crowd) -> void:
	if crowd.navigation_ready or not is_instance_valid(crowd.owner_game):
		return
	crowd.grid.region = Rect2i(int(Crowd.District.MIN_X*2),int(Crowd.District.MIN_Z*2),int((Crowd.District.MAX_X-Crowd.District.MIN_X)*2)+1,int((Crowd.District.MAX_Z-Crowd.District.MIN_Z)*2)+1)
	crowd.grid.cell_size = Vector2(0.5,0.5)
	crowd.grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	crowd.grid.update()
	for x in range(crowd.grid.region.position.x,crowd.grid.region.end.x):
		for z in range(crowd.grid.region.position.y,crowd.grid.region.end.y):
			var point:=Vector3(float(x)*0.5,0,float(z)*0.5)
			if crowd._path_blocked(point):
				crowd.grid.set_point_solid(Vector2i(x,z),true)
	crowd.build_home_points()
	crowd.build_training_spots()
	crowd.navigation_ready=true

static func safe_destination(crowd: Crowd, p: Vector3) -> Vector3:
	if not Crowd.District.contains_resident(p):
		p=Crowd.District.constrain_to_site(p) if p.is_finite() else Crowd.District.GATE
	if is_instance_valid(crowd.owner_game) and crowd._path_blocked(p):
		var id := crowd.open_cell(p)
		return Vector3(float(id.x)*0.5,0,float(id.y)*0.5)
	return p

static func clear_view(crowd: Crowd, from: Vector3,to: Vector3) -> bool:
	if not is_instance_valid(crowd.owner_game):
		return true
	var steps:=maxi(2,ceili(from.distance_to(to)/0.5))
	for j in range(1,steps):
		if crowd._path_blocked(from.lerp(to,float(j)/steps)):
			return false
	return true

static func face_point(crowd: Crowd, a: Dictionary,to: Vector3,dt: float) -> void:
	var diff:=to-Vector3(a.pos)
	diff.y=0.0
	if diff.length_squared()>0.003:
		a.yaw=lerp_angle(float(a.yaw),atan2(-diff.x,-diff.z),1.0-exp(-dt*5.0))

static func local_point(crowd: Crowd, i: int,alternate: bool=false) -> Vector3:
	var h:=Crowd.Life.home(crowd.profiles[i])
	var point:=crowd.home_point(i,alternate)
	if Crowd.District.zone_at(point)==h or h=="street":
		return point
	var anchor: Vector3=Crowd.District.ANCHORS.get(h,point)
	return crowd.safe_destination(anchor+Vector3(float(i%3)-1.0,0,float(i%5)-2.0))

static func stroll_point(crowd: Crowd, i: int) -> Vector3:
	var a: Dictionary=crowd.agents[i]
	var first:=crowd.local_point(i,false)
	var second:=crowd.local_point(i,true) if i>=5 else Crowd.GATE
	return second if Vector3(a.pos).distance_to(first)<Vector3(a.pos).distance_to(second) else first

static func build_training_spots(crowd: Crowd) -> void:
	crowd.training_spots.clear()
	for point in Crowd.TRAINING_SPOTS:
		var dest: Vector3=point
		var cell:=Vector2i(roundi(dest.x*2.0),roundi(dest.z*2.0))
		if not crowd.grid.region.has_point(cell) or crowd.grid.is_point_solid(cell):
			continue
		crowd.training_spots.append(dest)

static func floor_spot_index(crowd: Crowd, point: Vector3) -> int:
	for i in range(crowd.training_spots.size()):
		var spot: Vector3=crowd.training_spots[i]
		if Vector2(point.x-spot.x,point.z-spot.z).length()<=0.55:
			return i
	return -1

static func floor_spot_allowed(crowd: Crowd, point: Vector3) -> bool:
	return crowd.floor_spot_index(point)>=0

static func floor_training_point(crowd: Crowd, i: int) -> Variant:
	var a: Dictionary=crowd.agents[i]

	var best: Variant=null
	var score:=INF
	var options: Array=crowd.training_spots if crowd.navigation_ready else Crowd.TRAINING_SPOTS
	for point in options:
		var dest: Vector3=point
		var zone:=Crowd.District.zone_at(dest)
		if zone!="workout":
			continue
		var occupied:=false
		for human in crowd.human_points.values():
			if Vector3(human).distance_to(dest)<1.6:
				occupied=true
				break
		for j in range(crowd.agents.size()):
			if j==i:
				continue
			var other: Dictionary=crowd.agents[j]
			if int(other.station)>=0 or not Crowd.Train.is_floor(int(other.ex)) or str(other.phase) not in Crowd.FLOOR_RESERVATION_PHASES:
				continue
			var reserved: Vector3=other.pos
			if str(other.phase)=="walk" and not other.path.is_empty():
				reserved=other.path[-1]
			elif str(other.phase) in ["fall","exit"]:
				reserved=other.exit_from
			if Vector2(reserved.x-dest.x,reserved.z-dest.z).length()<1.4:
				occupied=true
				break
		if occupied:
			continue
		var distance:=Vector3(a.pos).distance_to(dest)
		if distance<score:
			score=distance
			best=dest
	return best

# Traffic steering is bounded and does not change training or station reservations.
static func near_walk_blocked(crowd: Crowd, from: Vector3,to: Vector3) -> bool:
	if not is_instance_valid(crowd.owner_game): return false
	var end:=from.move_toward(to,0.65)
	var count:=maxi(1,ceili(from.distance_to(end)/0.20))
	for step in range(1,count+1):
		if crowd._path_blocked(from.lerp(end,float(step)/float(count))):
			return true
	return false

# Walking contacts use the same closing-gap rule as the player.
static func pedestrian_clear(crowd: Crowd, i: int,from: Vector3,to: Vector3) -> bool:
	if not Crowd.District.contains_resident(to):return false
	const GAP:=0.64
	for j in range(crowd.agents.size()):
		if j==i:
			continue
		var other: Dictionary=crowd.agents[j]
		if bool(other.get("away",false)):
			continue
		var p: Vector3=other.pos
		# The exact rule requires the destination to be inside GAP. Reject
		# distant residents before computing both distances. Leave a margin
		# for conversion to Vector2 real_t at the contact boundary.
		if absf(to.x-p.x)>GAP+0.001 or absf(to.z-p.z)>GAP+0.001 or absf(p.y-from.y)>0.8:
			continue
		if Crowd.CharacterCollision.should_block_approach(Vector2(from.x-p.x,from.z-p.z).length_squared(),Vector2(to.x-p.x,to.z-p.z).length_squared(),GAP):
			return false
	# The widened contact shell belongs to the accepted local partner lane,
	# not arbitrary residents (e.g. actual rookie demonstration routes) or
	# online authority/guest paths. Ordinary NPC traffic keeps its proven gap.
	var paired:bool=not crowd.online and crowd.world_duel_active() and int(crowd.world_duel.get("id",-1))==i and str(crowd.world_duel.get("role",""))==crowd.role_key()
	for role in crowd.human_points:
		var p: Vector3=crowd.human_points[role]
		if absf(p.y-from.y)>0.8:
			continue
		var radius:float=Crowd.CharacterCollision.CONTACT_RADIUS if paired and str(role)==crowd.role_key() else GAP
		if Crowd.CharacterCollision.should_block_approach(Vector2(from.x-p.x,from.z-p.z).length_squared(),Vector2(to.x-p.x,to.z-p.z).length_squared(),radius):
			return false
	return true

static func abandon_walk(crowd: Crowd, i: int) -> void:
	Crowd.Meet.finalize(crowd,i)
	var a: Dictionary=crowd.agents[i]
	if str(a.social_kind) in ["chat","chat_wait"]:
		crowd.release_pair(i)
	a.path=[]
	a.station=-1
	a.seat=-1
	a.social_kind=""
	a.phase="rest"
	a.speed=0.0
	a.timer=1.5+float(i%5)*0.25
	a.erase("walk_stall")
	if crowd.world_duel_active() and int(crowd.world_duel.id)==i and str(crowd.world_duel.phase)=="npc":
		crowd.world_duel.phase="cancelled"
		crowd.world_duel.reason="Не удалось безопасно подойти к снаряду."
		a.challenge=false

static func advance_path(crowd: Crowd, i: int,dt: float,limit: float) -> bool:
	var a: Dictionary=crowd.agents[i]
	var points: Array=a.path
	var pos: Vector3=a.pos
	while not points.is_empty() and pos.distance_to(Vector3(points[0]))<0.035:
		points.pop_front()
	if points.is_empty():
		a.erase("walk_stall")
		return true
	var goal: Vector3=points[0]
	# A saved path may no longer fit the current scenery.
	if crowd.near_walk_blocked(pos,goal):
		a.path=crowd.route(pos,Vector3(points[-1]))
		points=a.path
		a.speed=0.0
		while not points.is_empty() and pos.distance_to(Vector3(points[0]))<0.035:
			points.pop_front()
		if points.is_empty() or crowd.near_walk_blocked(pos,Vector3(points[0])):
			crowd.abandon_walk(i)
			return false
		goal=points[0]
	# The first segment was just checked (including after a replan). Before
	# the budget loop, only numeric length/fatigue/traffic and speed are
	# computed; no scenery or position changes and no yield occur. Reuse that
	# exact answer once for the real static oracle, never the older owner
	# fallback which may expose a dynamic walk_blocked query.
	var first_static_checked:=is_instance_valid(crowd.owner_game) and crowd.owner_game.has_method(&"walk_static_blocked")
	var checked_from:=pos
	var checked_goal:=goal
	var remaining: float=pos.distance_to(Vector3(points[0]))
	# Above 5 m the braking and jogging decisions saturate; still compute
	# the exact tail below that threshold. Limit may be greater than walking speed.
	var needed: float=maxf(5.0,limit*limit/8.0)
	for k in range(1,points.size()):
		if remaining>needed:
			break
		remaining+=Vector3(points[k-1]).distance_to(Vector3(points[k]))
	var desired:=minf(limit,sqrt(2.0*4.0*remaining))
	# Only the authoritative simulation decides when to jog: open long
	# routes, sufficient recovery, and a straight next segment. Slow down
	# before a corner or the goal; nearby traffic prevents sprinting.
	if str(a.phase) in ["walk","social_walk"] and remaining>5.0 and pos.distance_to(goal)>3.2 and i<crowd.profiles.size():
		var fatigue_peak:=0.0
		for f in crowd.profiles[i].get("fatigue",[]):
			fatigue_peak=maxf(fatigue_peak,float(f))
		var clear:=i>=crowd.traffic.size() or crowd.traffic[i].length()<0.20
		if fatigue_peak<45.0 and clear and (not str(a.phase)=="social_walk" or i%3==0):
			var run_limit:=3.25+float(posmod(i*7,8))*0.075
			desired=maxf(desired,minf(run_limit,sqrt(2.0*2.7*maxf(0.0,pos.distance_to(goal)-1.0))))
	a.speed=move_toward(float(a.speed),desired,dt*(2.5 if desired>float(a.speed) else 4.5))
	var budget:=maxf(0.02,float(a.speed))*dt
	var blocked_by_body:=false
	while not points.is_empty() and budget>0.0:
		goal=points[0]
		var distance:=pos.distance_to(goal)
		if not (first_static_checked and pos==checked_from and goal==checked_goal) and crowd.near_walk_blocked(pos,goal):
			# Stop at a safe corner; replan on the next simulation step.
			break
		first_static_checked=false # Every new segment/next frame still queries actual scenery.
		var candidate:=pos.move_toward(goal,budget)
		if not crowd.pedestrian_clear(i,pos,candidate):
			blocked_by_body=true
			var forward: Vector3=(goal-pos).normalized()
			var lateral:=Vector3(-forward.z,0,forward.x)
			for sign_value in [1.0,-1.0]:
				var side_step: Vector3=pos+(-forward*0.12+lateral*float(sign_value)).normalized()*minf(budget,1.1*dt)
				if crowd.pedestrian_clear(i,pos,side_step) and crowd.clear_view(pos,side_step) and (not is_instance_valid(crowd.owner_game) or not crowd._path_blocked(side_step)):
					pos=side_step
					break
			break
		if distance<=budget:
			pos=goal
			budget-=distance
			points.pop_front()
		else:
			pos=candidate
			budget=0.0
	if i<crowd.traffic.size() and (remaining>1.1 or (Crowd.on_south_court(pos) and remaining>0.25 and int(a.get("seat",-1))<0)) and not points.is_empty() and is_instance_valid(crowd.owner_game):
		var adjusted:=pos+crowd.traffic[i]*dt
		if crowd.pedestrian_clear(i,pos,adjusted) and not crowd._path_blocked(adjusted) and crowd.clear_view(pos,adjusted):
			pos=adjusted
	var moved:=pos-Vector3(a.pos)
	if blocked_by_body:
		a.speed=minf(float(a.speed),moved.length()/maxf(dt,0.0001))
		a.walk_stall=float(a.get("walk_stall",0.0))+dt
	else:
		a.walk_stall=maxf(0.0,float(a.get("walk_stall",0.0))-dt*2.0)
	var stall_limit:=4.0
	if not crowd.online and crowd.world_duel.get("phase","")=="npc" and int(crowd.world_duel.get("id",-1))==i:
		var person:Vector3=crowd.human_points.get(crowd.role_key(),Vector3.INF)
		if person.is_finite() and person.distance_to(pos)<1.25:stall_limit=12.0
	if float(a.walk_stall)>stall_limit:
		a.pos=pos
		crowd.abandon_walk(i)
		return false
	if moved.length_squared()>0.0000001:
		a.yaw=lerp_angle(float(a.yaw),atan2(-moved.x,-moved.z),1.0-exp(-dt*10.0))
	a.pos=pos
	return false

static func update_traffic(crowd: Crowd) -> void:
	const AI=preload("res://npc_ai_workers.gd")
	var worker:=AI.new()
	# Only the read-only numeric fields needed by collision avoidance.
	var ids:Array[int]=[]
	for i in range(crowd.agents.size()):
		var a:Dictionary=crowd.agents[i]
		if bool(a.get("population_absent",false)):continue
		ids.append(i)
		worker.agents.append({"pos":a.pos,"phase":a.phase,"yaw":a.yaw})
	worker.humans=crowd.human_points.values()
	var moves:=worker.calculate(AI.enabled())
	crowd.traffic.resize(crowd.agents.size());crowd.traffic.fill(Vector3.ZERO)
	for k in range(ids.size()):crowd.traffic[ids[k]]=moves[k]

static func cell(crowd: Crowd, p: Vector3) -> Vector2i:
	return Vector2i(roundi(p.x*2.0),roundi(p.z*2.0))

static func court_clearance(crowd: Crowd, i: int,point: Vector3,reserve_goals: bool=false) -> float:
	var gap:=INF
	for j in range(crowd.agents.size()):
		if j==i or bool(crowd.agents[j].get("away",false)): continue
		var other: Dictionary=crowd.agents[j]
		gap=minf(gap,Vector2(point.x-Vector3(other.pos).x,point.z-Vector3(other.pos).z).length())
		if reserve_goals and not other.path.is_empty():
			var goal: Vector3=other.path[-1]
			gap=minf(gap,Vector2(point.x-goal.x,point.z-goal.z).length())
	for human in crowd.human_points.values():
		var p: Vector3=human
		gap=minf(gap,Vector2(point.x-p.x,point.z-p.z).length())
	return gap

static func open_court_destination(crowd: Crowd, i: int,desired: Vector3) -> Variant:
	# Prefer the requested point, then deterministic nearby alternatives.
	# Check both physical occupants and already assigned destinations.
	for shell in range(5):
		for step in range(1 if shell==0 else 16):
			var angle:=TAU*float((step+i*5)%16)/16.0
			var candidate:=desired+Vector3(cos(angle),0,sin(angle))*float(shell)*0.45
			if not crowd.cell_available(crowd.cell(candidate)) or crowd.owner_game.walk_blocked(candidate):
				continue
			if crowd.court_clearance(i,candidate,true)<Crowd.COURT_BODY_GAP: continue
			return candidate
	return null

static func court_spacing_priority(crowd: Crowd, a: Dictionary) -> int:
	if int(a.get("seat",-1))>=0 or not str(a.get("talk_role","")).is_empty():
		return 2
	return 0 if str(a.phase) in ["walk","social_walk"] else 1

static func resolve_court_crowding(crowd: Crowd) -> void:
	if not crowd.navigation_ready or not is_instance_valid(crowd.owner_game): return
	# Walkers yield before standing NPCs; seats and conversations yield last.
	# Only actual close contacts trigger repair, so normal NPC routines are untouched.
	for priority in range(3):
		for i in range(crowd.agents.size()):
			var a: Dictionary=crowd.agents[i]
			var pos: Vector3=a.pos
			if not Crowd.on_south_court(pos) or bool(a.get("away",false)) or crowd.court_spacing_priority(a)!=priority:
				continue
			if int(a.station)>=0 or str(a.phase) not in ["rest","social","social_walk","walk"]: continue
			var gap:=crowd.court_clearance(i,pos)
			if gap>=0.72: continue
			# Do not displace a seated NPC from its bench animation.
			if int(a.get("seat",-1))>=0 and str(a.social_kind)=="sit": continue
			# Resolve exact overlaps too; the per-ID angle avoids identical pushes.
			var found:=false
			for shell in range(1,7):
				for step in range(16):
					var angle:=TAU*float((step+i*5)%16)/16.0
					var candidate:=pos+Vector3(cos(angle),0,sin(angle))*float(shell)*0.30
					if not crowd.cell_available(crowd.cell(candidate)) or crowd.owner_game.walk_blocked(candidate):
						continue
					if not crowd.clear_view(pos,candidate):
						continue
					if crowd.court_clearance(i,candidate)<Crowd.COURT_BODY_GAP: continue
					# A physical neighbourhood trip must not inherit the court's
					# instantaneous 0.30–1.80 m separation repair. Reuse its
					# verified free direction as bounded steering instead. Every
					# actual step still checks wall and pedestrian clearance.
					if a.get("social_next","")!="" and preload("res://npc/neighborhood_rounds.gd").owns(a):
						if a.phase=="social_walk" and i<crowd.traffic.size():
							crowd.traffic[i]=pos.direction_to(candidate)*0.42
						found=true
						break
					# If the assigned endpoint is occupied, do not immediately walk back into it.
					if not a.path.is_empty() and candidate.distance_to(Vector3(a.path[-1]))<2.0 and crowd.court_clearance(i,Vector3(a.path[-1]))<0.72:
						if not Crowd.Events.reserved(crowd,i) and str(a.social_kind) not in ["chat","chat_wait"]:
							a.path=[]
							a.phase="rest"
							a.social_kind=""
							a.speed=0.0
							a.timer=2.0
					a.pos=candidate
					found=true
					break
				if found: break

static func cell_available(crowd: Crowd, id: Vector2i) -> bool:
	return crowd.grid.region.has_point(id) and not crowd.grid.is_point_solid(id)

static func open_cell(crowd: Crowd, p: Vector3) -> Vector2i:
	var id := crowd.cell(p)
	if crowd.cell_available(id):
		return id
	var best:=id
	var distance:=INF
	# Nearest valid cell rather than the first corner of a search square.
	for x in range(-8,9):
		for z in range(-8,9):
			var c:=id+Vector2i(x,z)
			if not crowd.cell_available(c):
				continue
			var d:=Vector2(float(c.x)*0.5-p.x,float(c.y)*0.5-p.z).length_squared()
			if d<distance:
				best=c
				distance=d
	return best

static func home_point(crowd: Crowd, i: int, alternate: bool) -> Vector3:
	if i<5:
		return Crowd.FLOOR[i]
	var points := crowd.rest_points if alternate else crowd.floor_points
	return points[i-5] if points.size()==Crowd.COUNT-5 else Crowd.DistrictPopulation.home(i,alternate)

static func build_home_points(crowd: Crowd) -> void:
	crowd.floor_points.clear()
	crowd.rest_points.clear()
	for i in range(5,Crowd.COUNT):
		var home := Crowd.DistrictPopulation.home(i,false)
		var alternate := Crowd.DistrictPopulation.home(i,true)
		var a := crowd.open_cell(home)
		var c := crowd.open_cell(alternate)
		var best := a
		var distance := INF
		for x in range(-5,6):
			for z in range(-5,6):
				var candidate := a+Vector2i(x,z)
				var clear := true
				for dx in range(-1,2):
					for dz in range(-2,3):
						var id := candidate+Vector2i(dx,dz)
						if not crowd.grid.region.has_point(id) or crowd.grid.is_point_solid(id):
							clear=false
				var p := Vector3(float(candidate.x)*0.5,0,float(candidate.y)*0.5)
				for other in crowd.floor_points:
					if p.distance_to(other)<1.9:
						clear=false
				if clear and p.distance_to(home)<distance:
					best=candidate
					distance=p.distance_to(home)
		crowd.floor_points.append(Vector3(float(best.x)*0.5,0,float(best.y)*0.5))
		crowd.rest_points.append(Vector3(float(c.x)*0.5,0,float(c.y)*0.5))

static func cached_route(crowd: Crowd, start: Vector2i,end: Vector2i) -> Array:
	var key:=Vector4i(start.x,start.y,end.x,end.y)
	if not crowd.route_cache.has(key):
		if crowd.route_cache.size()>=Crowd.ROUTE_CACHE_LIMIT:
			# Evict just the oldest entry, including fallback-route inserts.
			crowd.route_cache.erase(crowd.route_cache.keys()[0])
		crowd.route_cache[key]=crowd.compress_route(crowd.grid.get_id_path(start,end))
	return crowd.route_cache[key].duplicate()

static func route(crowd: Crowd, from: Vector3,to: Vector3) -> Array:
	# An exterior waypoint is invalid, not a detour to an arbitrary bit of fence.
	if not Crowd.District.contains_resident(to) or not Crowd.District.contains_resident(from):return []
	# Blocked targets must resolve to a reachable cell,
	# not simply the nearest free cell, which may be on an isolated island.
	var forbidden: bool=is_instance_valid(crowd.owner_game) and crowd._path_blocked(to)
	var start:=crowd.open_cell(from)
	var end:=crowd.open_cell(to)
	if not crowd.cell_available(start) or not crowd.cell_available(end): return []
	var start_point:=Vector3(float(start.x)*0.5,0,float(start.y)*0.5)
	if not crowd.clear_view(from,start_point):
		var origin:=crowd.cell(from)
		var best_distance:=INF
		for x in range(-4,5):
			for z in range(-4,5):
				var candidate:=origin+Vector2i(x,z)
				if not crowd.cell_available(candidate): continue
				var p:=Vector3(float(candidate.x)*0.5,0,float(candidate.y)*0.5)
				var d:=from.distance_squared_to(p)
				if d<best_distance and crowd.clear_view(from,p):
					best_distance=d
					start=candidate
		if best_distance==INF: return []
	var result: Array=crowd.cached_route(start,end)
	if result.is_empty() and forbidden:
		var candidates: Array=[]
		var goal:=crowd.cell(to)
		for x in range(-10,11):
			for z in range(-10,11):
				var candidate:=goal+Vector2i(x,z)
				if candidate!=end and crowd.cell_available(candidate):
					var score:=Vector2(float(candidate.x)*0.5-to.x,float(candidate.y)*0.5-to.z).length_squared()
					candidates.append([score,candidate])
		candidates.sort_custom(func(a,b): return float(a[0])<float(b[0]))
		for item in candidates.slice(0,32):
			var candidate: Vector2i=item[1]
			result=crowd.cached_route(start,candidate)
			if not result.is_empty():
				break
	# Never append a physical obstacle or an original forbidden goal.
	if not forbidden and not result.is_empty() and crowd.clear_view(Vector3(result[-1]),to):
		result.append(to)
	return result

static func compress_route(crowd: Crowd, ids: Array[Vector2i]) -> Array:
	var result: Array=[]
	var last_direction:=Vector2i.ZERO
	var previous:=Vector2i.ZERO
	for id in ids:
		var point:=Vector3(float(id.x)*0.5,0,float(id.y)*0.5)
		var direction: Vector2i=id-previous
		if result.size()>1 and direction==last_direction:
			result[result.size()-1]=point
		else:
			result.append(point)
		last_direction=direction
		previous=id
	return result
