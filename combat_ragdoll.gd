extends RefCounted
# Small position-based ragdoll for the procedural athlete. The park is
# rendered geometry, so explicitly solve floor contacts rather than relying
# on absent scene colliders. Fixed substeps work identically in web/headless.
const STEP=1.0/120.0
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

func add_link(a: int,b: int,stiffness: float=1.0) -> void:
	links.append([a,b,points[a].distance_to(points[b]),stiffness])

func setup(actor,muscles: Array,impulse: Vector3,heavy: bool) -> void:
	model=actor.anatomical_model
	source=actor.last_pose.duplicate(true) if not actor.last_pose.is_empty() else actor.standing_targets()
	if not is_instance_valid(model) or not model.loaded:
		return
	model.update_growth(muscles)
	var hip: Vector3=source.hip
	var up: Vector3=(Vector3(source.shoulder)-hip).normalized()
	var chest: Vector3=hip+up*float(model.bone_length(0))
	var hd: Vector3=(Vector3(source.head)-Vector3(source.shoulder)).normalized()
	var right:=Vector3.RIGHT.rotated(up,float(source.twist))
	var back:=right.cross(up).normalized()
	right=up.cross(back).normalized()
	var g: Dictionary=source.get("gait",{})
	var pelvis_right:=right
	if not g.is_empty():
		pelvis_right=Vector3.RIGHT.rotated(Vector3.UP,float(g.get("pelvis_yaw",0.0))).rotated(Vector3.BACK,float(g.get("pelvis_roll",0.0)))
	points.resize(15)
	points[HIP]=hip
	points[CHEST]=chest
	points[HEAD]=chest+hd*float(model.bone_length(1))
	for i in range(2):
		var side: float=-1.0 if i==0 else 1.0
		var n:=2+i*6
		points[3+i]=chest+right*side*absf(float(model.rest_a[n].x))
		points[5+i]=hip+pelvis_right*side*absf(float(model.rest_a[n+3].x))
		var hand: Vector3=source.hands[i]
		var axis: Vector3=(hand-points[3+i]).normalized() if g.is_empty() else Vector3(g.hand_axes[i]).normalized()
		var pole: Vector3=back*0.4+right*side*0.2 if g.is_empty() else Vector3(g.arm_poles[i])
		var arm: PackedVector3Array=model.solve_limb(points[3+i],hand-axis*float(model.bone_length(n+2))*0.52,pole,model.bone_length(n),model.bone_length(n+1))
		points[7+i]=arm[0]
		points[9+i]=arm[1]
		var leg: PackedVector3Array=model.solve_limb(points[5+i],Vector3(source.ankles[i]),Vector3(source.knees[i])-points[5+i],model.bone_length(n+3),model.bone_length(n+4))
		points[11+i]=leg[0]
		points[13+i]=leg[1]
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
	var direction:=Vector3(impulse.x,0,impulse.z).normalized()
	if direction.length_squared()<0.01:
		direction=Vector3.BACK
	for i in range(points.size()):
		# A distributed impulse transfers momentum to the torso; feet lag.
		var height: float=points[i].y
		var velocity:=direction*(0.25+height*(2.15 if heavy else 1.65))
		velocity.y=0.11 if i==CHEST else -0.10
		if i in [7,8,9,10]:
			velocity+=Vector3(-0.45 if i%2==1 else 0.45,0.15,0)
		old.append(points[i]-velocity*STEP)

func solve_link(link: Array) -> void:
	var a:=int(link[0])
	var b:=int(link[1])
	var delta:=points[b]-points[a]
	var length:=delta.length()
	if length<0.00001:
		return
	var correction:=delta*((length-float(link[2]))/length*0.5*float(link[3]))
	points[a]+=correction
	points[b]-=correction

func floor_contact(i: int) -> void:
	var floor_y:=float(RADII[i])+0.025
	if points[i].y>=floor_y:
		return
	if i==CHEST or i==HIP or i==HEAD:
		landed=true
	var velocity:=points[i]-old[i]
	points[i].y=floor_y
	old[i]=points[i]-Vector3(velocity.x*0.62,maxf(0.0,-velocity.y)*0.07,velocity.z*0.62)

func substep() -> void:
	for i in range(points.size()):
		var pos:=points[i]
		var velocity: Vector3=(pos-old[i])*0.993
		points[i]=pos+velocity+Vector3.DOWN*9.81*STEP*STEP
		old[i]=pos
	for iteration in range(12):
		for link in links:
			solve_link(link)
		# Resist interpenetration of opposite limbs and torso. Structural
		# links preserve all bone lengths; collision response is damped.
		for pair in [[7,8],[9,10],[11,12],[13,14],[9,1],[10,1],[9,0],[10,0],[2,0]]:
			var a:=int(pair[0])
			var b:=int(pair[1])
			var delta:=points[b]-points[a]
			var d:=delta.length()
			var limit:=float(RADII[a])+float(RADII[b])*0.75
			if d>0.0001 and d<limit:
				var correction:=delta*((limit-d)/d*0.35)
				points[a]-=correction
				points[b]+=correction
		# Bound horizontal drift to the clear sparring area around the actor.
		var flat:=Vector3(points[HIP].x,0,points[HIP].z)
		var correction:=flat.limit_length(1.05)-flat
		for i in range(points.size()):
			points[i]+=correction
			floor_contact(i)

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
		hands.append(points[9+i]+axis*float(model.bone_length(n+2))*0.52)
		axes.append(axis)
		poles.append(points[7+i]-points[3+i])
		palms.append(back)
	var p: Dictionary={"hip":points[HIP],"shoulder":points[CHEST],"head":points[HEAD],
		"knees":[points[11],points[12]],"ankles":[points[13],points[14]],"hands":hands,
		"pitch":[-0.18,-0.18],"twist":0.0,
		"gait":{"pelvis_yaw":0.0,"pelvis_roll":0.0,"foot_yaws":[0.0,0.0],
		"arm_poles":poles,"hand_axes":axes,"hand_palms":palms,"curl":0.15,"head_yaw":0.0,
		"ragdoll_right":right,"ragdoll_pelvis":pelvis,"ragdoll_back":back}}
	final_pose=p
	return p
