extends RefCounted
## A spectator taking part in a local pair set can give the incoming athlete
## room. Ordinary watch mode, human-controlled movement and mounted athletes
## are never moved by this helper. Every step uses the existing solid world.
const State=preload("res://core/session_state.gd")
const GAP:=1.0
const WALK_SPEED:=1.40
const MAX_YIELD_DISTANCE:=2.0

static func flat(p:Vector3)->Vector2:
	return Vector2(p.x,p.z)

static func route_distance(p:Vector3,points:Array)->float:
	var distance:=INF
	for j in range(1,points.size()):
		var a:=flat(points[j-1]);var b:=flat(points[j]);var q:=flat(p)
		var nearest:=a if a.is_equal_approx(b) else Geometry2D.get_closest_point_to_segment(q,a,b)
		distance=minf(distance,q.distance_to(nearest))
	return distance

static func clear_player_segment(g:State,from:Vector3,to:Vector3)->bool:
	var steps:=maxi(1,ceili(from.distance_to(to)/State.MovementGuard.MAX_STEP))
	var previous:=from
	for j in range(1,steps+1):
		var p:=from.lerp(to,float(j)/steps)
		if not g.yard.park.constrain(p).is_equal_approx(p) or g.walk_blocked(p):return false
		# Simulation positions are authoritative even if a visible actor has not
		# yet presented its latest sample. Retreat from a pre-existing overlap is OK.
		for a in g.npc_crowd.agents:
			if bool(a.get("away",false)) or absf(Vector3(a.pos).y-p.y)>=0.75:continue
			var actor:=flat(a.pos)
			if State.CharacterCollision.should_block_approach(flat(previous).distance_squared_to(actor),flat(p).distance_squared_to(actor)):return false
		previous=p
	return true

static func select_target(g:State,pos:Vector3,points:Array,station:int)->Vector3:
	var incoming:Vector3=Vector3(points[-1])-Vector3(points[-2]);incoming.y=0.
	if incoming.length_squared()<.001:incoming=Vector3.FORWARD
	incoming=incoming.normalized()
	var lateral:=Vector3(-incoming.z,0.,incoming.x)
	var choices:=[lateral,-lateral,(lateral+incoming).normalized(),(-lateral+incoming).normalized(),(lateral-incoming).normalized(),(-lateral-incoming).normalized(),incoming,-incoming]
	for distance in [1.35,1.65,2.0]:
		for direction in choices:
			var target:Vector3=pos+direction*float(distance)
			if route_distance(target,points)<GAP or flat(target).distance_to(flat(State.Stations.center(station)))<GAP:continue
			if clear_player_segment(g,pos,target):return target
	return Vector3.INF

static func step(g:State,dt:float)->bool:
	var c:=g.npc_crowd
	if not is_instance_valid(c) or c.online or not c.authority or g.mounted or g.dismounting or g.npc_dialogue.visible or g.watch_id<0 or g.athlete.motion_mode!=-1 or dt<=0.:
		g.partner_yield_target=Vector3.INF
		return false
	var d:Dictionary=c.duel
	if d.get("phase","")!="npc" or int(d.get("id",-1))!=g.watch_id or g.watch_id>=c.agents.size():
		g.partner_yield_target=Vector3.INF
		return false
	var a:Dictionary=c.agents[g.watch_id]
	var station:int=int(d.get("station",-1))
	if station<0 or station>=State.Stations.CENTERS.size() or str(a.phase)!="walk" or a.path.is_empty():
		g.partner_yield_target=Vector3.INF
		return false
	var pos:Vector3=g.athlete.position
	var points:Array=[a.pos];points.append_array(a.path)
	# Reserve the actual final mount lane as well as the walking path.
	points.append(State.Stations.center(station))
	if not g.partner_yield_target.is_finite():
		if g.partner_yield_distance>=MAX_YIELD_DISTANCE-.005:return false
		if route_distance(pos,points)>=.90 or absf(pos.y-Vector3(a.pos).y)>=.75:return false
		g.partner_yield_target=select_target(g,pos,points,station)
		if not g.partner_yield_target.is_finite():return false
		g.toast="Освобождаешь дорожку партнёру. V — взять управление."
		g.toast_time=3.0
	var target:Vector3=g.partner_yield_target
	var remaining:=maxf(0.,MAX_YIELD_DISTANCE-g.partner_yield_distance)
	var displacement:Vector3=(target-pos).limit_length(minf(WALK_SPEED*dt,remaining))
	if displacement.length_squared()<.000001:
		g.partner_yield_target=Vector3.INF
		return false
	if not clear_player_segment(g,pos,pos+displacement):
		g.partner_yield_target=Vector3.INF
		return false
	var next:=State.MovementGuard.move(pos,displacement,g.walk_blocked,g.yard.park.constrain)
	var motion:=next-pos
	if motion.length_squared()<.000001:
		g.partner_yield_target=Vector3.INF
		return false
	g.athlete.position=next
	g.walk_pos=next
	g.partner_yield_distance+=motion.length()
	g.resting=false
	g.walk_motion_direction=motion.normalized()
	var heading:=atan2(-motion.x,-motion.z)
	g.athlete.rotation.y=lerp_angle(g.athlete.rotation.y,heading,1.-exp(-dt*9.))
	var local:=g.walk_motion_direction.rotated(Vector3.UP,-g.athlete.rotation.y)
	g.walk_gait_direction=Vector2(local.x,local.z).normalized()
	g.walk_angular_velocity=0.
	g.athlete.set_gait_direction(g.walk_gait_direction)
	g.athlete.set_gait_intent(wrapf(heading-g.athlete.rotation.y,-PI,PI))
	g.net_walk_speed=motion.length()/dt
	g.athlete.walk(dt,g.net_walk_speed,g.growth)
	g.courtyard_audio.walk_pose(g.athlete,g.net_walk_speed,g.yard.park)
	if next.distance_to(target)<.005:g.partner_yield_target=Vector3.INF
	return true
