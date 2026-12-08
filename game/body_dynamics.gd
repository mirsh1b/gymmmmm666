extends RefCounted
# Reduced-order body dynamics, in local anatomical coordinates. The player
# controller remains authoritative; fixed contacts are solved by the IK rig.
const Balance=preload("res://training_balance.gd")
const STEP=1.0/120.0
# Mass distributed to the 15 ragdoll joint particles. Fractions are
# approximations for a human body, not calibrated biomechanics.
const BASE=[0.166,0.235,0.075,0.027,0.027,0.068,0.068,0.028,0.028,0.010,0.010,0.087,0.087,0.042,0.042]
const MIN_MASS=0.25
var angle:=Vector3.ZERO
var angular_velocity:=Vector3.ZERO
var accumulator:=0.0
var mass_kg:=75.0
var trunk_factor:=1.0
var leg_factor:=1.0
var arm_factor:=1.0
var shape_key: Array=[]

static func growth_at(g: Array,i: int) -> float:
	if i>=g.size() or not (g[i] is int or g[i] is float) or not is_finite(float(g[i])):
		return 0.0
	return clampf(float(g[i]),0.0,1.6)

static func segment_masses(g: Array) -> PackedFloat32Array:
	var clean: Array=[]
	for i in range(6):
		clean.append(growth_at(g,i))
	var total: float=Balance.body_mass(clean)
	var raw:=PackedFloat32Array()
	raw.resize(15)
	var sum:=0.0
	for i in range(15):
		var gain:=0.0
		match i:
			0: gain=0.40*float(clean[5])
			1: gain=0.32*float(clean[0])+0.32*float(clean[1])+0.15*float(clean[2])
			3,4: gain=0.40*float(clean[2])
			7,8: gain=0.26*float(clean[3])+0.32*float(clean[4])
			5,6,11,12: gain=0.32*float(clean[5])
			13,14: gain=0.14*float(clean[5])
		raw[i]=float(BASE[i])*(1.0+gain)
		sum+=raw[i]
	for i in range(15):
		raw[i]=float(raw[i])*total/sum
	return raw

static func center_of_mass(points: Array[Vector3],masses: PackedFloat32Array) -> Vector3:
	if points.size()!=masses.size() or points.is_empty():
		return Vector3.ZERO
	var center:=Vector3.ZERO
	var total:=0.0
	for i in range(points.size()):
		center+=points[i]*masses[i]
		total+=masses[i]
	return center/maxf(total,MIN_MASS)

func configure(g: Array) -> void:
	if shape_key==g:
		return
	shape_key=g.duplicate()
	var m:=segment_masses(g)
	mass_kg=0.0
	for v in m:
		mass_kg+=v
	trunk_factor=clampf((m[0]+m[1]+m[2])/35.0,0.55,1.9)
	leg_factor=clampf((m[5]+m[6]+m[11]+m[12]+m[13]+m[14])/30.0,0.55,1.9)
	arm_factor=clampf((m[3]+m[4]+m[7]+m[8]+m[9]+m[10])/11.0,0.55,1.9)

func reset() -> void:
	angle=Vector3.ZERO
	angular_velocity=Vector3.ZERO
	accumulator=0.0

# Damped second-order angular system. Higher segment inertia gives a slower
# response to the same acceleration; bracing increases damping.
func integrate(dt: float,goal: Vector3,frequency: float,damping: float,inertia: float) -> Vector3:
	if not is_finite(dt) or dt<=0.0 or not goal.is_finite():
		reset()
		return angle
	var target:=goal.limit_length(0.13)
	var omega:=TAU*frequency/sqrt(maxf(inertia,0.5))
	accumulator+=minf(dt,0.125)
	while accumulator+0.00000001>=STEP:
		accumulator=maxf(0.0,accumulator-STEP)
		var acceleration: Vector3=(target-angle)*omega*omega-angular_velocity*(2.0*damping*omega)
		angular_velocity=(angular_velocity+acceleration*STEP).limit_length(2.4)
		angle=(angle+angular_velocity*STEP).limit_length(0.14)
	return angle

func gait_response(dt: float,speed: float,accel: float,yaw_rate: float,fatigue: float,support_load: float) -> Vector3:
	var moving:=smoothstep(0.05,1.3,speed)
	var tired:=clampf(fatigue,0.0,1.0)
	var goal:=Vector3(clampf(-accel*0.0038,-0.052,0.052),clampf(-yaw_rate*0.0045,-0.032,0.032),clampf(speed*yaw_rate*0.003,-0.038,0.038))
	goal*=moving*(0.75+0.25*support_load)
	return integrate(dt,goal,3.8,lerpf(0.86,0.66,tired),trunk_factor)

func hanging_response(dt: float,phase: float,rate: float,acceleration: float,load_kg: float,brace: float,sway: float) -> Vector3:
	var external:=clampf(load_kg/maxf(mass_kg,1.0),0.0,1.5)
	var goal:=Vector3(clampf(-rate*0.035-acceleration*0.0035,-0.07,0.07),0.0,clampf(sway*0.022,-0.025,0.025))
	goal*=1.0+external*0.22
	return integrate(dt,goal,2.7+brace*1.1,0.70+brace*0.22,leg_factor+external*0.45)

# Pivot around the actual shoulder. Both palms and the shoulder remain
# unchanged, so the existing contact and fixed-length IK constraints hold.
func hanging_overlay(target: Dictionary,dt: float,phase: float,rate: float,acceleration: float,load_kg: float,brace: float,sway: float) -> void:
	var response:=hanging_response(dt,phase,rate,acceleration,load_kg,brace,sway)
	var envelope:=sin(PI*clampf(phase,0.0,1.0))
	var rotation:=Quaternion(Vector3.RIGHT,response.x*envelope)*Quaternion(Vector3.BACK,response.z*envelope)
	var shoulder: Vector3=target.shoulder
	target.hip=shoulder+rotation*(Vector3(target.hip)-shoulder)
	for key in ["knees","ankles"]:
		for side in range(2):
			target[key][side]=shoulder+rotation*(Vector3(target[key][side])-shoulder)
	# Head compensates, rather than rigidly following the pelvis swing.
	target.head=shoulder+Quaternion(Vector3.RIGHT,response.x*envelope*0.22)*(Vector3(target.head)-shoulder)
