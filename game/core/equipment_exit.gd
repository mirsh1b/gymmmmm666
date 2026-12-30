extends RefCounted
## Short egress corridors only. No pathfinding, NPC commands, save fields or network messages.
const Stations=preload("res://station_layout.gd")
const Contact=preload("res://character_collision.gd")
const FRONT:=Vector3(0,0,1.25)
const SIDES:=[Vector3(.98,0,1.12),Vector3(-.98,0,1.12),Vector3(1.38,0,0),Vector3(-1.38,0,0),Vector3(.98,0,-1.12),Vector3(-.98,0,-1.12),Vector3(0,0,-1.25)]
const REMOTE_RADIUS:=.78 # Same shell as ordinary walking.
const RETRY_SECONDS:=.12

# Restrict the swept XZ segment to the part that shares standing height.
# This matters when an ordinary exit starts from an airborne trick.
static func person_blocks(a:Vector3,b:Vector3,p:Vector3,radius:float)->bool:
	var step:=Vector2(b.x-a.x,b.z-a.z)
	var ap:=Vector2(p.x-a.x,p.z-a.z)
	var end_gap:=Vector2(p.x-b.x,p.z-b.z)
	var r2:=radius*radius
	if absf(p.y-b.y)<.75 and end_gap.length_squared()<r2:return true
	var lo:=0.;var hi:=1.;var dy:=b.y-a.y
	if is_zero_approx(dy):
		if absf(p.y-a.y)>=.75:return false
	else:
		var lower:float=(p.y-.75-a.y)/dy
		var upper:float=(p.y+.75-a.y)/dy
		lo=maxf(0.,minf(lower,upper));hi=minf(1.,maxf(lower,upper))
		if lo>=hi:return false
	var len2:=step.length_squared()
	var toward:=ap.dot(step)
	# Only separating from an existing overlap to a clear end is exempt.
	if absf(p.y-a.y)<.75 and ap.length_squared()<r2 and toward<=0.:
		if len2>.000001 or (a.y-p.y)*dy>=0.:return false
	var t:=clampf(toward/len2,lo,hi) if len2>.000001 else lo
	return (ap-step*t).length_squared()<r2

static func people_clear(g,a:Vector3,b:Vector3)->bool:
	if is_instance_valid(g.npc_crowd):
		for who in g.npc_crowd.actors:
			if is_instance_valid(who) and who.visible and person_blocks(a,b,who.position,Contact.CONTACT_RADIUS):return false
	for id in g.remote_players:
		var who=g.remote_players[id]
		if is_instance_valid(who) and who.visible and person_blocks(a,b,who.position,REMOTE_RADIUS):return false
	return true

static func usable(g,a:Vector3,b:Vector3)->bool:
	if not g.yard.park.constrain(b).is_equal_approx(b) or g.walk_static_blocked(b):return false
	if not people_clear(g,a,b):return false
	# Some mounted origins are intentionally inside their own bench pad. Allow
	# departure from that initial overlap, never entering a new post/pad/scenery.
	var own_pad:bool=g.station in [6,23,24] and Stations.nearest(a)==g.station_id and Stations.blocked(a)
	var n:=maxi(1,ceili(a.distance_to(b)/.09))
	for i in range(1,n):
		var p:=a.lerp(b,float(i)/float(n))
		if not g.yard.park.constrain(p).is_equal_approx(p) or g.yard.park.blocked(p) or (absf(p.x-g.yard.locker_position.x)<.68 and absf(p.z-g.yard.locker_position.z)<.42):return false
		if Stations.blocked(p):
			if not own_pad:return false
		else:own_pad=false
	return true

static func choose(g,a:Vector3,cancel_entry:bool=false)->Vector3:
	var floor_set:bool=g.station==1
	var center:Vector3=g.floor_position if floor_set else Stations.center(g.station_id)
	var preferred:=center if floor_set else center+FRONT
	var origin:Vector3=g.mount_from
	var reach:=Vector2(origin.x-center.x,origin.z-center.z).length()
	var real_approach:=not floor_set and reach>=.85 and reach<=Stations.REACH
	# An immediate cancel before the mount finishes is not a completed workout.
	# Return to the entry side instead of hauling the athlete clear across the
	# rig to an exit that was beyond interaction distance from where E was pressed.
	if cancel_entry and real_approach and origin.distance_to(preferred)>Stations.REACH and usable(g,a,origin):return origin
	if usable(g,a,preferred):return preferred
	if real_approach and not origin.is_equal_approx(preferred) and usable(g,a,origin):return origin
	if floor_set and usable(g,a,center+FRONT):return center+FRONT
	for offset:Vector3 in SIDES:
		var dest:=center+offset
		if usable(g,a,dest):return dest
	return Vector3.INF
