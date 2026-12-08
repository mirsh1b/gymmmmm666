extends RefCounted
# Compact, presentation-only pose frames. A receiver never simulates another
# player's damage or writes their save. Nine joint targets, twist and pitches.
const CENTERS = [Vector3(0,0,44.5),Vector3(0,0,51.5)]
const RADIUS = 2.45
static func pack(actor: Node3D,id: int,fighter,profile: Dictionary) -> Array:
	var p: Dictionary=actor.last_pose
	if p.is_empty():
		p=actor.standing_targets()
	var pose: Array=[]
	for v in [p.hip,p.shoulder,p.head,p.knees[0],p.knees[1],p.ankles[0],p.ankles[1],p.hands[0],p.hands[1]]:
		var q: Vector3=v
		pose.append_array([q.x,q.y,q.z])
	pose.append_array([float(p.get("twist",0.0)),float(p.pitch[0]),float(p.pitch[1])])
	return [id,actor.global_position.x,actor.global_position.z,wrapf(actor.global_rotation.y,-PI,PI),clampf(fighter.health/maxf(1.0,fighter.max_health),0.0,1.0),pose,profile.get("growth",[0,0,0,0,0,0]),int(profile.get("hair",0)),profile.get("outfit",[0,0,0,0])]
static func vector(a: Array,i: int) -> Vector3:
	return Vector3(float(a[i]),float(a[i+1]),float(a[i+2]))
static func unpack(a: Array) -> Dictionary:
	return {"hip":vector(a,0),"shoulder":vector(a,3),"head":vector(a,6),"knees":[vector(a,9),vector(a,12)],"ankles":[vector(a,15),vector(a,18)],"hands":[vector(a,21),vector(a,24)],"twist":float(a[27]),"pitch":[float(a[28]),float(a[29])]}
