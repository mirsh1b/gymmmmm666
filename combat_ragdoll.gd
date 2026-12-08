extends RefCounted
# Small position-based ragdoll for the procedural athlete. The park is
# rendered geometry, so explicitly solve floor contacts rather than relying
# on absent scene colliders. Fixed substeps work identically in web/headless.
const STEP=1.0/120.0
const Fighter=preload("res://combat_fighter.gd")
const HIP=0
const CHEST=1
const HEAD=2
const RADII=[0.17,0.19,0.15,0.105,0.105,0.12,0.12,0.075,0.075,0.09,0.09,0.085,0.085,0.09,0.09]
var points: Array[Vector3]=[]
var old: Array[Vector3]=[]
var links: Array=[]
var elapsed:=0.0
var accumulator:=0.0
var landed:=false
var model
var source: Dictionary={}
var final_pose: Dictionary={}
var goals: Array[Vector3]=[]
var driven:=false
var motor:=1.0
var frame: Transform3D=Transform3D.IDENTITY
var goal_gait: Dictionary={}
var goal_pitch: Array=[0.0,0.0]
var step_count:=0
var impulse_count:=0
var impact_heat:=0.0
var fallen:=false
var support_loss_time: float=0.0
# The desktop profile spends extra solver passes on passive bodies only.
# Keep the standing motor/contact timing identical across clients.
var premium:=OS.has_feature("pc_premium") or (not OS.has_feature("web") and DisplayServer.get_name()!="headless")
const MASS=[7.0,12.0,4.0,2.0,2.0,3.8,3.8,1.8,1.8,0.8,0.8,3.0,3.0,1.5,1.5]
var recent_impulse:=Vector3.ZERO
var recent_point:=Vector3(INF,INF,INF)
var ground_impacts:=0
var peak_ground_speed:=0.0
var settle_time:=0.0
var sleeping:=false

# Temporary contact plane for the striking hand, in world coordinates.
var hand_contacts: Array[Dictionary]=[{},{}]
var contact_count:=0
var ring_center:=Vector3.ZERO
var ring_half:=0.0
var ring_contact_count:=0
var ring_segments: Array=[]

func add_link(a: int,b: int,stiffness: float=1.0) -> void:
	links.append([a,b,points[a].distance_to(points[b]),stiffness])

func setup(actor,muscles: Array,impulse: Vector3=Vector3.ZERO,heavy: bool=false) -> void:
	model=actor.anatomical_model
	source=actor.last_pose.duplicate(true) if not actor.last_pose.is_empty() else actor.standing_targets()
	if not is_instance_valid(model) or not model.loaded:
		return
	model.update_growth(muscles)
	frame=actor.global_transform
	if actor.has_meta("boxing_arena_center"):
		set_ring(Vector3(actor.get_meta("boxing_arena_center")),3.2)
	points=sample(source)
	old=points.duplicate()
	goals=points.duplicate()
	links.clear()
	for i in [0,1,3,4,5,6]:
		for j in [0,1,3,4,5,6]:
			if j>i:
				add_link(i,j)
	add_link(CHEST,HEAD)
	add_link(3,HEAD,0.20)
	add_link(4,HEAD,0.20)
	for i in range(2):
		add_link(3+i,7+i)
		add_link(7+i,9+i)
		add_link(5+i,11+i)
		add_link(11+i,13+i)
	driven=true
	if impulse.length_squared()>0.0001:
		release(impulse,heavy)

# Motor targets are sampled into real anatomical joint positions. The
# persistent particle system, not the animation track, drives the skin.
func sample(target: Dictionary) -> Array[Vector3]:
	var hip: Vector3=target.hip
	var up: Vector3=(Vector3(target.shoulder)-hip).normalized()
	var chest: Vector3=hip+up*float(model.bone_length(0))
	var hd: Vector3=(Vector3(target.head)-Vector3(target.shoulder)).normalized()
	var right:=Vector3.RIGHT.rotated(up,float(target.twist))
	var back:=right.cross(up).normalized()
	right=up.cross(back).normalized()
	var g: Dictionary=target.get("gait",{})
	if g.has("ragdoll_right"):
		right=Vector3(g.ragdoll_right).normalized()
		back=right.cross(up).normalized()
		right=up.cross(back).normalized()
	var pelvis_right:=right
	if not g.is_empty():
		pelvis_right=Vector3.RIGHT.rotated(Vector3.UP,float(g.get("pelvis_yaw",0.0))).rotated(Vector3.BACK,float(g.get("pelvis_roll",0.0)))
	var q: Array[Vector3]=[]
	q.resize(15)
	if g.has("ragdoll_pelvis"):
		pelvis_right=Vector3(g.ragdoll_pelvis).normalized()
	q[HIP]=hip
	q[CHEST]=chest
	q[HEAD]=chest+hd*float(model.bone_length(1))
	for i in range(2):
		var side: float=-1.0 if i==0 else 1.0
		var n:=2+i*6
		q[3+i]=chest+right*side*absf(float(model.rest_a[n].x))
		q[5+i]=hip+pelvis_right*side*absf(float(model.rest_a[n+3].x))
		var hand: Vector3=target.hands[i]
		var axis: Vector3=(hand-q[3+i]).normalized() if g.is_empty() else Vector3(g.hand_axes[i]).normalized()
		var pole: Vector3=back*0.4+right*side*0.2 if g.is_empty() else Vector3(g.arm_poles[i])
		var arm: PackedVector3Array=model.solve_limb(q[3+i],hand-axis*float(model.bone_length(n+2))*0.52,pole,model.bone_length(n),model.bone_length(n+1))
		q[7+i]=arm[0]
		q[9+i]=arm[1]
		var leg: PackedVector3Array=model.solve_limb(q[5+i],Vector3(target.ankles[i]),Vector3(target.knees[i])-q[5+i],model.bone_length(n+3),model.bone_length(n+4))
		q[11+i]=leg[0]
		q[13+i]=leg[1]
	return q

func rebase(actor) -> void:
	var next: Transform3D=actor.global_transform
	if next.is_equal_approx(frame):
		return
	var change: Transform3D=next.affine_inverse()*frame
	if frame.origin.distance_to(next.origin)<=0.65:
		for i in range(points.size()):
			points[i]=change*points[i]
			old[i]=change*old[i]
	frame=next

func set_target(actor,target: Dictionary,strength: float) -> void:
	if points.size()!=15:
		return
	rebase(actor)
	driven=true
	fallen=false
	sleeping=false
	motor=clampf(strength,0.08,1.0)
	goal_gait=target.get("gait",{}).duplicate(true)
	goal_pitch=target.pitch.duplicate()
	goals=sample(target)
	for link in links:
		link[2]=goals[int(link[0])].distance_to(goals[int(link[1])])

func impact(direction: Vector3,amount: float,heavy: bool,blocked: bool=false,location: Vector3=Vector3(INF,INF,INF)) -> void:
	if points.size()!=15:
		return
	sleeping=false
	settle_time=0.0
	var d:=direction.normalized()
	if d.length_squared()<0.001:
		d=Vector3.BACK
	var force:=clampf(amount/22.0,0.15,2.0)*(1.7 if heavy else 1.05)*(0.35 if blocked else 1.0)
	if impact_heat<=0.05:
		support_loss_time=0.0
	for i in range(15):
		var weight:=0.18 if i in [13,14] else 0.35 if i in [5,6,11,12] else 0.65 if i==HIP else 1.0
		# Concentrate the visual impulse near the actual contact; distant
		# joints still receive a smaller shared momentum transfer.
		if location.is_finite():
			var nearby:=exp(-points[i].distance_squared_to(location)*9.0)
			weight=lerpf(weight*0.46,maxf(weight,0.82),nearby)
		var velocity:=d*force*weight
		if i in [7,8,9,10]:
			velocity+=Vector3.UP*force*0.12
		old[i]-=velocity*STEP
	recent_impulse=d*force
	recent_point=location
	impact_heat=minf(1.0,impact_heat+force*0.40)
	impulse_count+=1

# Contact constraint prevents the powered hand from continuing through
# the other mesh after a confirmed collision. Bounded and short-lived;
# it cannot attach actors or pull either root around.
func resist_hand(actor,side: int,center: Vector3,normal: Vector3,fist_world: Vector3,hit: Dictionary={}) -> void:
	if not driven or points.size()!=15 or side<0 or side>1 or not center.is_finite() or not normal.is_finite():
		return
	if normal.length_squared()<0.001:
		return
	rebase(actor)
	var n:=normal.normalized()
	var wrist_world:=frame*points[9+side]
	hand_contacts[side]={"point":center-(fist_world-wrist_world),"normal":n,"remaining":0.095}
	if hit.has("target_index"):
		hand_contacts[side].target_index=int(hit.target_index)
	if hit.has("shape") and hit.has("anchor"):
		hand_contacts[side].shape=int(hit.shape)
		hand_contacts[side].along=float(hit.along)
		hand_contacts[side].anchor=Vector3(hit.anchor)
		hand_contacts[side].basis=hit.target_basis
	contact_count+=1
	project_hand(side,1.0)

func has_active_contacts() -> bool:
	return not hand_contacts[0].is_empty() or not hand_contacts[1].is_empty()

# Track the original anatomical capsule rather than a fixed world point.
func follow_contacts(target: Dictionary) -> void:
	for side in range(2):
		follow_contact_side(side,target)

func follow_contact_side(side: int,target: Dictionary) -> void:
	if side<0 or side>1:
		return
	var contact: Dictionary=hand_contacts[side]
	if contact.is_empty() or not contact.has("shape"):
		return
	var index:=int(contact.shape)
	if target.is_empty() or index<0 or index>=target.shapes.size():
		hand_contacts[side]={}
		return
	var shape: Dictionary=target.shapes[index]
	var anchor:=Vector3(shape.a).lerp(Vector3(shape.b),float(contact.along))
	var old_anchor: Vector3=contact.anchor
	if anchor.distance_to(old_anchor)>0.20:
		hand_contacts[side]={}
		return
	var next_basis: Basis=target.get("basis",Basis.IDENTITY)
	var old_basis: Basis=contact.basis
	var rotation:=next_basis*old_basis.inverse()
	contact.point=anchor+rotation*(Vector3(contact.point)-old_anchor)
	contact.normal=(rotation*Vector3(contact.normal)).normalized()
	contact.anchor=anchor
	contact.basis=next_basis

# Each hand tracks its own contact partner even in a crowded group fight.
func follow_group_contacts(targets: Array) -> void:
	for side in range(2):
		var contact: Dictionary=hand_contacts[side]
		if contact.is_empty():
			continue
		var index: int=int(contact.get("target_index",-1))
		if index<0 or index>=targets.size() or not targets[index] is Dictionary:
			hand_contacts[side]={}
		else:
			follow_contact_side(side,targets[index])

func project_hand(side: int,strength: float) -> void:
	var contact: Dictionary=hand_contacts[side]
	if contact.is_empty():
		return
	var i:=9+side
	var normal: Vector3=(frame.basis.inverse()*Vector3(contact.normal)).normalized()
	var plane: Vector3=frame.affine_inverse()*Vector3(contact.point)
	var depth:=maxf(0.0,(plane-points[i]).dot(normal))
	if depth<=0.0:
		return
	var correction:=normal*minf(depth,0.11)*strength
	points[i]+=correction
	# Cancel inward momentum without freezing tangential motion.
	var velocity:=points[i]-old[i]
	var inward:=minf(0.0,velocity.dot(normal))
	old[i]=points[i]-(velocity-normal*inward)*0.82

func release(direction: Vector3,heavy: bool) -> void:
	if points.size()!=15 or fallen:
		return
	driven=false
	hand_contacts=[{},{}]
	fallen=true
	sleeping=false
	settle_time=0.0
	ground_impacts=0
	peak_ground_speed=0.0
	landed=false
	elapsed=0.0
	var d:=Vector3(direction.x,0,direction.z).normalized()
	if d.length_squared()<0.01:
		d=Vector3.BACK
	for i in range(points.size()):
		var h:=clampf(points[i].y,0.0,1.8)
		var velocity:=d*(0.25+h*(2.15 if heavy else 1.65))
		velocity.y=0.11 if i==CHEST else -0.10
		if i in [7,8,9,10]:
			velocity+=Vector3(-0.45 if i%2==1 else 0.45,0.15,0)
		# Retain incoming velocity and bounded torque on every platform.
		# Extra desktop iterations change quality, not these contact rules.
		var lever: Vector3=points[i]-points[HIP]
		var arm: Vector3=recent_point-points[HIP] if recent_point.is_finite() else Vector3(0,0.4,0)
		var spin:=arm.cross(recent_impulse).limit_length(2.4)
		velocity+=spin.cross(lever)*0.46+recent_impulse*0.16
		var incoming: Vector3=((points[i]-old[i])/STEP).limit_length(3.0)
		old[i]=points[i]-(incoming+velocity).limit_length(5.5)*STEP
	impulse_count+=1

func solve_link(link: Array) -> void:
	var a:=int(link[0])
	var b:=int(link[1])
	var delta:=points[b]-points[a]
	var length:=delta.length()
	if length<0.00001:
		return
	var correction:=delta*((length-float(link[2]))/length*0.5*float(link[3]))
	if not driven:
		var wa:=1.0/float(MASS[a])
		var wb:=1.0/float(MASS[b])
		points[a]+=correction*2.0*wa/(wa+wb)
		points[b]-=correction*2.0*wb/(wa+wb)
	else:
		points[a]+=correction
		points[b]-=correction

func floor_contact(i: int) -> void:
	var floor_y:=float(RADII[i])+0.025
	if driven and i in [13,14]:
		floor_y=minf(floor_y,float(model.rest_a[7+(i-13)*6].y))
	if points[i].y>=floor_y:
		return
	if not driven and i in [CHEST,HIP,HEAD]:
		landed=true
	var velocity:=points[i]-old[i]
	points[i].y=floor_y
	if not driven:
		var speed:=maxf(0.0,-velocity.y/STEP)
		if speed>0.85:
			ground_impacts+=1
			peak_ground_speed=maxf(peak_ground_speed,speed)
		# Soft ground restitution and stronger friction on trunk than hands.
		var friction:=0.48 if i in [HIP,CHEST,HEAD] else 0.72
		old[i]=points[i]-Vector3(velocity.x*friction,maxf(0.0,-velocity.y)*0.035,velocity.z*friction)
	else:
		old[i]=points[i]-Vector3(velocity.x*0.62,maxf(0.0,-velocity.y)*0.07,velocity.z*0.62)

# Rings are built from boxes, not Godot collision bodies. Reproduce the
# visible ropes/posts as world-space capsules for the physical particles.
# The two-meter entrances remain open; only fighters get these constraints.
func set_ring(center: Vector3,half: float) -> void:
	ring_center=center
	ring_half=half
	ring_segments.clear()
	for x in [-half,half]:
		for z in [-half,half]:
			var p:=center+Vector3(x,0,z)
			ring_segments.append([p,p+Vector3.UP*1.52,0.12])
		for h in [0.42,0.85,1.25]:
			ring_segments.append([center+Vector3(x,h,-half),center+Vector3(x,h,half),0.032])
	for z in [-half,half]:
		for sign_value in [-1.0,1.0]:
			for h in [0.42,0.85,1.25]:
				ring_segments.append([center+Vector3(sign_value,h,z),center+Vector3(sign_value*half,h,z),0.032])

func ring_contact(i: int) -> void:
	if ring_segments.is_empty():
		return
	var world: Vector3=frame*points[i]
	var prior: Vector3=frame*old[i]
	var relative:=world-ring_center
	if maxf(absf(relative.x),absf(relative.z))<ring_half-0.31 or world.y>1.82:
		return
	var radius: float=float(RADII[i])
	for segment in ring_segments:
		var a: Vector3=segment[0]
		var b: Vector3=segment[1]
		var limit: float=radius+float(segment[2])
		var nearest:=Geometry3D.get_closest_point_to_segment(world,a,b)
		var offset:=world-nearest
		var distance:=offset.length()
		if distance>=limit:
			continue
		var normal:=offset/distance if distance>0.00001 else (prior-nearest).normalized()
		if normal.length_squared()<0.001:
			normal=(ring_center-world).normalized()
		var velocity:=world-prior
		world=nearest+normal*limit
		var inward:=minf(0.0,velocity.dot(normal))
		prior=world-(velocity-normal*inward)*0.68
		ring_contact_count+=1
	points[i]=frame.affine_inverse()*world
	old[i]=frame.affine_inverse()*prior

# Passive joint limits avoid limbs folding through their own proximal bone.
# Distance bounds implement a broad anatomically plausible flexion range.
func hinge(a: int,b: int,c: int,minimum_angle: float) -> void:
	var l1:=points[a].distance_to(points[b])
	var l2:=points[b].distance_to(points[c])
	var minimum:=sqrt(maxf(0.0,l1*l1+l2*l2-2.0*l1*l2*cos(minimum_angle)))
	var delta:=points[c]-points[a]
	var length:=delta.length()
	if length<0.00001 or length>=minimum:
		return
	var correction:=delta/length*(minimum-length)*0.48
	var wa:=1.0/float(MASS[a])
	var wc:=1.0/float(MASS[c])
	points[a]-=correction*wa/(wa+wc)
	points[c]+=correction*wc/(wa+wc)

func capsule_contact(i: int,a: int,b: int,radius: float) -> void:
	var start:=points[a]
	var end:=points[b]
	var axis:=end-start
	var t:=clampf((points[i]-start).dot(axis)/maxf(0.00001,axis.length_squared()),0.0,1.0)
	var closest:=start+axis*t
	var delta:=points[i]-closest
	var distance:=delta.length()
	var limit:=float(RADII[i])+radius
	if distance>=limit:
		return
	var normal:=delta/distance if distance>0.00001 else Vector3.RIGHT if i%2==0 else Vector3.LEFT
	var wi:=1.0/float(MASS[i])
	var wa:=(1.0-t)/float(MASS[a])
	var wb:=t/float(MASS[b])
	var correction:=normal*(limit-distance)*0.72/maxf(0.0001,wi+wa+wb)
	points[i]+=correction*wi
	points[a]-=correction*wa
	points[b]-=correction*wb

func passive_contacts() -> void:
	for i in range(2):
		hinge(3+i,7+i,9+i,0.36)
		hinge(5+i,11+i,13+i,0.48)
		capsule_contact(9+i,HIP,CHEST,0.15)
		capsule_contact(7+i,HIP,CHEST,0.12)
		capsule_contact(13+i,HIP,CHEST,0.13)
		capsule_contact(9+i,5+(1-i),11+(1-i),0.075)
		capsule_contact(13+i,5+(1-i),11+(1-i),0.075)

func substep() -> void:
	if sleeping and not driven:
		return

	step_count+=1
	for side in range(2):
		if not hand_contacts[side].is_empty():
			hand_contacts[side].remaining=float(hand_contacts[side].remaining)-STEP
			if float(hand_contacts[side].remaining)<=0.0:
				hand_contacts[side]={}
	impact_heat=maxf(0.0,impact_heat-STEP*2.7)
	for i in range(points.size()):
		var pos:=points[i]
		# Preserve upper-body recoil briefly while planted ankles stay damped.
		var damping: float=0.993 if not driven else lerpf(0.82,0.93,impact_heat)
		if driven and i in [13,14] and goals[i].y<=0.115:
			damping=0.78
		var velocity: Vector3=(pos-old[i])*damping
		points[i]=pos+velocity.limit_length(0.12)+Vector3.DOWN*9.81*STEP*STEP
		old[i]=pos
	for iteration in range(20 if premium and not driven else 12):
		if driven:
			for i in range(points.size()):
				var strength:=motor*(0.24 if i in [7,8,9,10] else 0.29)*(1.0-impact_heat*0.68)
				# Grounded feet resist a recoil more than airborne limbs.
				if i in [13,14] and goals[i].y<=0.115:
					strength=maxf(strength,motor*0.38)
				points[i]=points[i].lerp(goals[i],strength)
		for link in links:
			solve_link(link)
		if driven:
			for side in range(2):
				project_hand(side,0.75)
		# Resist interpenetration of opposite limbs and torso. Structural
		# links preserve all bone lengths; collision response is damped.
		for pair in [[7,8],[9,10],[11,12],[13,14],[9,1],[10,1],[9,0],[10,0],[2,0]] if not driven else [[13,14],[11,12]]:
			var a:=int(pair[0])
			var b:=int(pair[1])
			var delta:=points[b]-points[a]
			var d:=delta.length()
			var limit:=float(RADII[a])+float(RADII[b])*0.75
			if d>0.0001 and d<limit:
				var correction:=delta*((limit-d)/d*0.35)
				points[a]-=correction
				points[b]+=correction
		if not driven:
			passive_contacts()
		# Bound horizontal drift to the clear sparring area around the actor.
		var flat:=Vector3(points[HIP].x,0,points[HIP].z)
		var correction:=flat.limit_length(1.05)-flat
		for i in range(points.size()):
			points[i]+=correction
			floor_contact(i)
	if driven:
		for iteration in range(6):
			for link in links:
				solve_link(link)
			for side in range(2):
				project_hand(side,0.35)
			for i in range(points.size()):
				floor_contact(i)

	# One cheap broad-phase contact pass after structural constraints.
	if not ring_segments.is_empty():
		for i in range(points.size()):
			ring_contact(i)
			floor_contact(i)
	if driven:
		support_loss_time=support_loss_time+STEP if support_unstable() else maxf(0.0,support_loss_time-STEP*2.0)
	else:
		support_loss_time=0.0
	if not driven and landed:
		var maximum:=0.0
		for i in range(points.size()):
			maximum=maxf(maximum,points[i].distance_to(old[i])/STEP)
		settle_time=settle_time+STEP if maximum<0.13 else 0.0
		if settle_time>0.32:
			sleeping=true
			old=points.duplicate()

func advance(dt: float) -> void:
	if points.size()!=15:
		return
	elapsed+=maxf(dt,0.0)
	accumulator+=minf(maxf(dt,0.0),0.15)
	while accumulator>=STEP:
		accumulator-=STEP
		substep()

func pose() -> Dictionary:
	if points.size()!=15:
		return source
	var up: Vector3=(points[CHEST]-points[HIP]).normalized()
	var right: Vector3=(points[4]-points[3]).normalized()
	var pelvis: Vector3=(points[6]-points[5]).normalized()
	var back: Vector3=right.cross(up).normalized()
	var hands: Array=[]
	var axes: Array=[]
	var poles: Array=[]
	var palms: Array=[]
	for i in range(2):
		var n:=2+i*6
		var axis: Vector3=(points[9+i]-points[7+i]).normalized()
		if driven and goal_gait.has("hand_axes"):
			axis=Vector3(goal_gait.hand_axes[i]).normalized()
		hands.append(points[9+i]+axis*float(model.bone_length(n+2))*0.52)
		axes.append(axis)
		poles.append(points[7+i]-points[3+i])
		palms.append(Vector3(goal_gait.hand_palms[i]) if driven and goal_gait.has("hand_palms") else back)
	var p: Dictionary={"hip":points[HIP],"shoulder":points[CHEST],"head":points[HEAD],
		"knees":[points[11],points[12]],"ankles":[points[13],points[14]],"hands":hands,
		"pitch":goal_pitch.duplicate() if driven else [-0.18,-0.18],"twist":0.0,
		"gait":{"pelvis_yaw":0.0,"pelvis_roll":0.0,"foot_yaws":goal_gait.get("foot_yaws",[0.0,0.0]).duplicate() if driven else [0.0,0.0],
		"arm_poles":poles,"hand_axes":axes,"hand_palms":palms,"curl":float(goal_gait.get("curl",0.98)) if driven else 0.15,"head_yaw":0.0,
		"ragdoll_right":right,"ragdoll_pelvis":pelvis,"ragdoll_back":back}}
	final_pose=p
	return p

func drive(actor,target: Dictionary,dt: float,strength: float) -> Dictionary:
	if points.size()!=15:
		return target
	set_target(actor,target,strength)
	advance(dt)
	var p:=pose()
	fit_output(p,model)
	return p

# Exact skin-length projection of the simulated joint positions; retains
# the body's physical orientation and prevents tiny residual IK stretching.
static func fit_output(p: Dictionary,m) -> void:
	var g: Dictionary=p.gait
	var up: Vector3=(Vector3(p.shoulder)-Vector3(p.hip)).normalized()
	var pelvis: Vector3=Vector3(g.ragdoll_pelvis).normalized()
	var right: Vector3=Vector3(g.ragdoll_right).normalized()
	var back: Vector3=right.cross(up).normalized()
	right=up.cross(back).normalized()
	var hip: Vector3=p.hip
	for i in range(2):
		var n:=2+i*6
		var side: float=-1.0 if i==0 else 1.0
		var socket:=pelvis*side*absf(float(m.rest_a[n+3].x))
		var ankle: Vector3=p.ankles[i]
		var reach: float=m.bone_length(n+3)+m.bone_length(n+4)-0.002
		var horizontal:=Vector2(ankle.x-hip.x-socket.x,ankle.z-hip.z-socket.z).length()
		hip.y=minf(hip.y,ankle.y+sqrt(maxf(0.0,reach*reach-horizontal*horizontal))-socket.y)
	var shift:=hip-Vector3(p.hip)
	p.hip=hip
	p.shoulder=Vector3(p.shoulder)+shift
	p.head=Vector3(p.head)+shift
	var shoulder:=hip+up*float(m.bone_length(0))
	for i in range(2):
		var n:=2+i*6
		var side: float=-1.0 if i==0 else 1.0
		var socket:=shoulder+right*side*absf(float(m.rest_a[n].x))
		var axis: Vector3=Vector3(g.hand_axes[i]).normalized()
		var palm: float=m.bone_length(n+2)*0.52
		var wrist: Vector3=Vector3(p.hands[i])-axis*palm
		var solved: PackedVector3Array=m.solve_limb(socket,wrist,Vector3(g.arm_poles[i]),m.bone_length(n),m.bone_length(n+1))
		p.hands[i]=solved[1]+axis*palm
		var thigh:=hip+pelvis*side*absf(float(m.rest_a[n+3].x))
		var leg: PackedVector3Array=m.solve_limb(thigh,Vector3(p.ankles[i]),Vector3(p.knees[i])-thigh,m.bone_length(n+3),m.bone_length(n+4))
		p.ankles[i]=leg[1]
		p.knees[i]=leg[0]

# Detect a body whose center of mass has moved beyond the current support
# segment. Use both pelvis height and tilt; never fall merely for stepping.
func center_of_mass(use_prior: bool=false) -> Vector3:
	var positions: Array[Vector3]=old if use_prior else points
	if positions.size()!=MASS.size():
		return Vector3.ZERO
	var weighted:=Vector3.ZERO
	var mass_sum:=0.0
	for i in range(positions.size()):
		weighted+=positions[i]*float(MASS[i])
		mass_sum+=float(MASS[i])
	return weighted/maxf(mass_sum,0.0001)

func support_unstable() -> bool:
	if points.size()!=15 or not driven:
		return false
	var up: Vector3=(points[1]-points[0]).normalized()
	return points[0].y<0.44 or (support_offset().length()>0.26 and up.y<0.76)

# Predict the horizontal center-of-mass offset from the planted support.
# Used by both the fall decision and the visual recovery step.
func support_offset() -> Vector3:
	if points.size()!=15 or not driven:
		return Vector3.ZERO
	var body: Vector3=center_of_mass()
	var prior: Vector3=center_of_mass(true)
	var drift: Vector3=((body-prior)/STEP).limit_length(2.0)*0.075
	var foot_a:=Vector2(points[13].x,points[13].z)
	var foot_b:=Vector2(points[14].x,points[14].z)
	# A lifted foot cannot provide the same support as a planted one.
	if points[13].y>0.15 and points[14].y<=0.15:
		foot_a=foot_b
	elif points[14].y>0.15 and points[13].y<=0.15:
		foot_b=foot_a
	var flat:=Vector2(body.x+drift.x,body.z+drift.z)
	var delta:=foot_b-foot_a
	var nearest:=foot_a+delta*clampf((flat-foot_a).dot(delta)/maxf(delta.length_squared(),0.0001),0.0,1.0)
	var offset: Vector2=flat-nearest
	return Vector3(offset.x,0,offset.y)

func lost_support() -> bool:
	# Require several consecutive solver samples, rather than one noisy frame.
	return driven and support_loss_time>=0.05

func try_support_fall(actor,fighter) -> bool:
	if fighter.state!=Fighter.STAGGER or fighter.balance>0.60 or not lost_support():
		return false
	fighter.ko_source=actor.last_pose.duplicate(true)
	fighter.knockdown(true)
	var direction: Vector3=points[1]-points[0]
	direction.y=0.0
	if direction.length_squared()<0.01:
		direction=Vector3.BACK
	release(direction,true)
	return true
