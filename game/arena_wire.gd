extends RefCounted
# Compact, presentation-only pose frames. A receiver never simulates another
# player's damage or writes their save. Nine joint targets, twist and pitches.
const CENTERS = [Vector3(0,0,44.5),Vector3(0,0,51.5)]
const RADIUS = 2.45
const POSE_SIZES = [30,54,63]
static func pack(actor: Node3D,id: int,fighter,profile: Dictionary) -> Array:
	var p: Dictionary=actor.last_pose
	if p.is_empty():
		p=actor.standing_targets()
	var pose: Array=[]
	for v in [p.hip,p.shoulder,p.head,p.knees[0],p.knees[1],p.ankles[0],p.ankles[1],p.hands[0],p.hands[1]]:
		var q: Vector3=v
		pose.append_array([q.x,q.y,q.z])
	pose.append_array([float(p.get("twist",0.0)),float(p.pitch[0]),float(p.pitch[1])])
	var g: Dictionary=p.get("gait",{})
	if g.has("arm_poles") and g.has("hand_axes") and g.has("hand_palms"):
		pose.append_array([float(g.get("pelvis_yaw",0.0)),float(g.get("pelvis_roll",0.0)),float(g.foot_yaws[0]),float(g.foot_yaws[1]),float(g.get("curl",0.98)),float(g.get("head_yaw",0.0))])
		for channel in ["arm_poles","hand_axes","hand_palms"]:
			for v in g[channel]:
				var q: Vector3=v
				pose.append_array([q.x,q.y,q.z])
		if g.has("ragdoll_right") and g.has("ragdoll_pelvis") and g.has("ragdoll_back"):
			for channel in ["ragdoll_right","ragdoll_pelvis","ragdoll_back"]:
				var q: Vector3=g[channel]
				pose.append_array([q.x,q.y,q.z])
	return [id,actor.global_position.x,actor.global_position.z,wrapf(actor.global_rotation.y,-PI,PI),clampf(fighter.health/maxf(1.0,fighter.max_health),0.0,1.0),pose,profile.get("growth",[0,0,0,0,0,0]),int(profile.get("hair",0)),profile.get("outfit",[0,0,0,0]),actor.anatomical_model.face_damage.duplicate(),int(actor.height_cm),actor.anatomical_model.physique_packet()]
static func vector(a: Array,i: int) -> Vector3:
	return Vector3(float(a[i]),float(a[i+1]),float(a[i+2]))
static func unpack(a: Array) -> Dictionary:
	var p := {"hip":vector(a,0),"shoulder":vector(a,3),"head":vector(a,6),"knees":[vector(a,9),vector(a,12)],"ankles":[vector(a,15),vector(a,18)],"hands":[vector(a,21),vector(a,24)],"twist":float(a[27]),"pitch":[float(a[28]),float(a[29])]}

	if a.size()>=54:
		p.gait={"pelvis_yaw":float(a[30]),"pelvis_roll":float(a[31]),"foot_yaws":[float(a[32]),float(a[33])],"curl":float(a[34]),"head_yaw":float(a[35]),"arm_poles":[vector(a,36),vector(a,39)],"hand_axes":[vector(a,42),vector(a,45)],"hand_palms":[vector(a,48),vector(a,51)]}
		if a.size()==63:
			p.gait.ragdoll_right=vector(a,54)
			p.gait.ragdoll_pelvis=vector(a,57)
			p.gait.ragdoll_back=vector(a,60)
	return p

static func direction_mix(a: Vector3,b: Vector3,w: float) -> Vector3:
	var value:=a.lerp(b,w)
	return value.normalized() if value.length_squared()>0.0001 else b.normalized()

static func blend_gait(from: Dictionary,to: Dictionary,w: float) -> Dictionary:
	if from.is_empty() or to.is_empty() or not from.has("hand_axes") or not from.has("arm_poles") or not from.has("hand_palms") or not from.has("foot_yaws"):
		return to
	var g:=to.duplicate(true)
	for key in ["pelvis_yaw","pelvis_roll","head_yaw","curl"]:
		g[key]=lerpf(float(from.get(key,to[key])),float(to[key]),w)
	for i in range(2):
		g.foot_yaws[i]=lerp_angle(float(from.foot_yaws[i]),float(to.foot_yaws[i]),w)
		g.arm_poles[i]=Vector3(from.arm_poles[i]).lerp(Vector3(to.arm_poles[i]),w)
		for key in ["hand_axes","hand_palms"]:
			g[key][i]=direction_mix(Vector3(from[key][i]),Vector3(to[key][i]),w)
	for key in ["ragdoll_right","ragdoll_pelvis","ragdoll_back"]:
		if from.has(key) and to.has(key):
			g[key]=direction_mix(Vector3(from[key]),Vector3(to[key]),w)
	return g
