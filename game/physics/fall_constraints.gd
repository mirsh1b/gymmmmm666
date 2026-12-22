extends RefCounted
## Shared fall-rig state and position constraints; stepping remains in combat_ragdoll.gd.
const STEP=1.0/120.0
const BodyDynamics=preload("res://body_dynamics.gd")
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
# The desktop profile spends extra solver passes on passive bodies only.
# Keep the standing motor/contact timing identical across clients.
var premium:=OS.has_feature("pc_premium") or (not OS.has_feature("web") and DisplayServer.get_name()!="headless")
const MASS=[7.0,12.0,4.0,2.0,2.0,3.8,3.8,1.8,1.8,0.8,0.8,3.0,3.0,1.5,1.5]
var segment_mass:=PackedFloat32Array(MASS)
var body_mass_kg:=75.0
var center_of_mass:=Vector3.ZERO
var contact_radii:=PackedFloat32Array(RADII)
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

func solve_link(link: Array) -> void:
	var a:=int(link[0])
	var b:=int(link[1])
	var delta:=points[b]-points[a]
	var length:=delta.length()
	if length<0.00001:
		return
	var correction:=delta*((length-float(link[2]))/length*0.5*float(link[3]))
	if premium and not driven:
		var wa:=1.0/float(segment_mass[a])
		var wb:=1.0/float(segment_mass[b])
		points[a]+=correction*2.0*wa/(wa+wb)
		points[b]-=correction*2.0*wb/(wa+wb)
	else:
		points[a]+=correction
		points[b]-=correction

func floor_contact(i: int) -> void:
	var floor_y:=float(RADII[i] if driven else contact_radii[i])+0.025
	if driven and i in [13,14]:
		floor_y=minf(floor_y,float(model.rest_a[7+(i-13)*6].y))
	if points[i].y>=floor_y:
		return
	if not driven and i in [CHEST,HIP,HEAD]:
		landed=true
	var velocity:=points[i]-old[i]
	points[i].y=floor_y
	if premium and not driven:
		var speed:=maxf(0.0,-velocity.y/STEP)
		if speed>0.85:
			ground_impacts+=1
			peak_ground_speed=maxf(peak_ground_speed,speed)
		# Bounded Coulomb-style friction: a stronger normal impact removes
		# more tangential momentum. Static contacts retain a little damping.
		var tangent:=Vector2(velocity.x,velocity.z)
		var mu:=0.72 if i in [HIP,CHEST,HEAD] else 0.50
		var budget: float=mu*(maxf(0.0,-velocity.y)+9.81*STEP*STEP)
		var retained: Vector2=tangent.move_toward(Vector2.ZERO,budget)*0.90
		old[i]=points[i]-Vector3(retained.x,maxf(0.0,-velocity.y)*0.035,retained.y)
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
	var radius: float=float(RADII[i] if driven else contact_radii[i])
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
	var wa:=1.0/float(segment_mass[a])
	var wc:=1.0/float(segment_mass[c])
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
	var limit:=float(contact_radii[i])+radius
	if distance>=limit:
		return
	var normal:=delta/distance if distance>0.00001 else Vector3.RIGHT if i%2==0 else Vector3.LEFT
	var wi:=1.0/float(segment_mass[i])
	var wa:=(1.0-t)/float(segment_mass[a])
	var wb:=t/float(segment_mass[b])
	var correction:=normal*(limit-distance)*0.72/maxf(0.0001,wi+wa*(1.0-t)+wb*t)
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
