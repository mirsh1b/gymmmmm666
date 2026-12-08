extends RefCounted
# Reduced-order musculotendon simulation, NOT a calibrated medical model.
# 27 separately stateful superficial/functional bundles on each side.
# Origin/insertion excursion is approximated using solved joint angles and
# moment-arm coefficients; elastic tendon and fiber states are integrated.
const NAMES=["pectoralis_clavicular","pectoralis_sternal","latissimus_upper","latissimus_lower","trapezius_upper","trapezius_lower","rectus_upper","rectus_lower","oblique","serratus","gluteus","rectus_femoris","vasti","hamstrings","gastrocnemius","soleus","deltoid_anterior","deltoid_lateral","deltoid_posterior","biceps_long","biceps_short","brachialis","triceps_long","triceps_lateral","triceps_medial","forearm_flexors","forearm_extensors"]
const PER_SIDE=27
const COUNT=54
# Legacy group (paired channels mapped per side below), optimal-length
# excursion coefficients: elbow, elevation, shoulder forward, abduction,
# knee, hip forward, ankle plantarflexion, torso flexion, axial twist.
# Dimensionless, tuned for the game's skeleton rather than patient data.
const GROUP=[0,0,1,1,2,2,3,3,4,1,5,6,6,7,8,8,9,9,9,11,11,11,13,13,13,15,15]
const EXCURSION=[
	[0,-0.09,-0.18,0.12,0,0,0,0.04,0.06],
	[0,-0.15,-0.12,0.16,0,0,0,0.03,0.08],
	[0,0.25,0.13,0.08,0,0,0,0.05,0.08],
	[0,0.29,0.10,0.07,0,0,0,0.08,0.07],
	[0,-0.10,0.04,-0.09,0,0,0,0.02,0.03],
	[0,0.11,0.08,-0.07,0,0,0,0.05,0.04],
	[0,0,0,0,0,0.04,0,-0.18,0.04],
	[0,0,0,0,0,0.09,0,-0.21,0.03],
	[0,0,0,0,0,0.04,0,-0.10,-0.16],
	[0,-0.13,-0.17,0.04,0,0,0,0.03,0.04],
	[0,0,0,0,0,0.26,0,0.04,0],
	[0,0,0,0,0.23,-0.16,0,0,0],
	[0,0,0,0,0.28,0,0,0,0],
	[0,0,0,0,-0.24,0.22,0,0,0],
	[0,0,0,0,-0.10,0,-0.19,0,0],
	[0,0,0,0,0,0,-0.24,0,0],
	[0,-0.12,-0.22,0.06,0,0,0,0,0],
	[0,-0.14,0,-0.23,0,0,0,0,0],
	[0,0.08,0.22,-0.12,0,0,0,0,0],
	[-0.30,-0.08,-0.12,0,0,0,0,0,0],
	[-0.28,-0.04,-0.08,0,0,0,0,0,0],
	[-0.34,0,0,0,0,0,0,0,0],
	[0.29,0.14,0.12,0,0,0,0,0,0],
	[0.32,0,0,0,0,0,0,0,0],
	[0.27,0,0,0,0,0,0,0,0],
	[-0.08,0,0,0,0,0,0,0,0],
	[0.06,0,0,0,0,0,0,0,0]]
var excursion_coefficients:=PackedFloat32Array()
var activation:=PackedFloat32Array()
var fiber:=PackedFloat32Array()
var path_length:=PackedFloat32Array()
var path_velocity:=PackedFloat32Array()
var velocity:=PackedFloat32Array()
var tendon:=PackedFloat32Array()
var force:=PackedFloat32Array()
var passive:=PackedFloat32Array()
var fatigue:=PackedFloat32Array()
var radius:=PackedFloat32Array()
var surface_radius:=PackedFloat32Array()
var surface_velocity:=PackedFloat32Array()
var pump:=PackedFloat32Array()

func _init() -> void:
	# Flatten nested constant arrays on the owning thread before worker tasks.
	for row in EXCURSION:
		for coefficient in row:
			excursion_coefficients.append(float(coefficient))
	activation.resize(COUNT)
	fiber.resize(COUNT); fiber.fill(1.0)
	path_length.resize(COUNT); path_length.fill(1.0)
	path_velocity.resize(COUNT)
	velocity.resize(COUNT)
	tendon.resize(COUNT)
	force.resize(COUNT)
	passive.resize(COUNT)
	fatigue.resize(COUNT)
	radius.resize(COUNT); radius.fill(1.0)
	surface_radius.resize(COUNT); surface_radius.fill(1.0)
	surface_velocity.resize(COUNT)
	pump.resize(COUNT)

static func channel(bundle: int,side: int) -> int:
	var g: int=GROUP[bundle]
	return g+side if g in [9,11,13] else g

# Normalized Hill-inspired force curves. Force is dimensionless, not N.
static func active_curve(length: float) -> float:
	var x: float=(length-1.0)/0.38
	return exp(-x*x)
static func passive_curve(length: float) -> float:
	var x:=maxf(0.0,length-1.04)/0.38
	return minf(1.8,x*x*0.55)
static func velocity_curve(v: float) -> float:
	return clampf(1.0+v*0.13,0.30,1.45)
static func area_for_length(length: float) -> float:
	return 1.0/maxf(0.50,length)
static func radius_for_length(length: float) -> float:
	return sqrt(area_for_length(length))

func step_bundle(index: int,dt: float,excitation: float,geometry: float,local_pump: float,grip: float=0.0) -> void:
	dt=clampf(dt,0.0,0.125)
	if dt<=0.0:
		return
	var a:=clampf(excitation,0.0,1.0)
	var slow_fiber:=0.8 if index%PER_SIDE in [5,7,10,15] else (0.55 if index%PER_SIDE in [2,3,6,8,13,14] else 0.38)
	var tau:=lerpf(0.026,0.050,slow_fiber) if a>activation[index] else lerpf(0.055,0.10,slow_fiber)
	activation[index]=lerpf(activation[index],a,1.0-exp(-dt/tau))
	var goal:=clampf(geometry,0.68,1.34)
	# Exact exponential update for the musculotendon path and velocity.
	var previous:=float(path_length[index])
	path_length[index]=lerpf(previous,goal,1.0-exp(-dt/0.028))
	var v_goal: float=(float(path_length[index])-previous)/dt
	path_velocity[index]=lerpf(path_velocity[index],clampf(v_goal,-8.0,8.0),1.0-exp(-dt/0.035))
	var act:=float(activation[index])
	var old_fiber:=float(fiber[index])
	var passive_force:=passive_curve(old_fiber)
	var active_force:=act*active_curve(old_fiber)*velocity_curve(velocity[index])*(1.0-0.58*float(fatigue[index]))
	var total:=active_force+passive_force
	var stiffness:=24.0 if index%PER_SIDE in [14,15,25,26] else 16.0
	var slack_ratio:=1.65 if index%PER_SIDE in [14,15,25,26] else (1.15 if index%PER_SIDE in [19,20,21,22,23,24] else 0.82)
	# Compliant series element: length is shared between fiber and tendon.
	# Slack ratio is tendon rest length / optimal fiber length. Tendon
	# tension is approximated by a bounded linear spring, not an arbitrary
	# contraction offset. Fiber velocity is measured from the actual state.
	tendon[index]=lerpf(tendon[index],clampf(total/stiffness,0.0,0.09),1.0-exp(-dt/0.028))
	var fiber_goal:=clampf(float(path_length[index])-float(tendon[index])*slack_ratio,0.58,1.40)
	fiber[index]=lerpf(old_fiber,fiber_goal,1.0-exp(-dt/0.045))
	velocity[index]=lerpf(velocity[index],clampf((float(fiber[index])-old_fiber)/dt,-8.0,8.0),1.0-exp(-dt/0.035))
	passive[index]=passive_curve(fiber[index])
	force[index]=act*active_curve(fiber[index])*velocity_curve(velocity[index])*(1.0-0.58*float(fatigue[index]))+passive[index]
	var work:=act*(0.6+0.4*minf(1.0,absf(velocity[index])))
	fatigue[index]=clampf(float(fatigue[index])+dt*(work*lerpf(0.032,0.012,slow_fiber)-(1.0-act)*float(fatigue[index])*lerpf(0.024,0.040,slow_fiber)),0.0,1.0)
	var blood_goal:=clampf(local_pump*(0.25+0.75*act)+grip*0.08,0.0,1.0)
	pump[index]=lerpf(pump[index],blood_goal,1.0-exp(-dt/(1.6 if blood_goal>pump[index] else 32.0)))
	# Preserve fiber volume before transient blood volume is added.
	radius[index]=radius_for_length(fiber[index])*sqrt(1.0+0.12*float(pump[index]))
	step_surface(index,dt,float(radius[index]),act)

# A second elastic layer models the visible tissue/fascia response.
# Closed-form critically damped integration is stable for large render
# intervals and does not inject energy or generate permanent jiggle.
func step_surface(index: int,dt: float,goal: float,activation_level: float) -> void:
	var omega:=TAU*lerpf(4.0,9.0,clampf(activation_level,0.0,1.0))
	var error: float=float(surface_radius[index])-goal
	var old_speed: float=surface_velocity[index]
	var blend: float=old_speed+omega*error
	var decay: float=exp(-omega*dt)
	var offset: float=(error+blend*dt)*decay
	var next: float=goal+offset
	surface_radius[index]=clampf(next,maxf(0.65,goal-0.09),minf(1.48,goal+0.09))
	surface_velocity[index]=clampf((old_speed-omega*blend*dt)*decay,-4.0,4.0) if is_equal_approx(next,float(surface_radius[index])) else 0.0

func step(dt: float,drives: PackedFloat32Array,motions: Array,groups_pump: Array,sources: Array,grip_contact: float,relaxed: bool) -> void:
	for side in range(2):
		var m: Array=motions[side]
		for b in range(PER_SIDE):
			var idx:=side*PER_SIDE+b
			var g:=channel(b,side)
			var length:=1.0
			for axis in range(9):
				length+=float(excursion_coefficients[b*9+axis])*float(m[axis])
			var excitation: float=drives[g]
			match b:
				0,1: excitation*=0.65+0.35*maxf(0.0,float(m[2]))
				2,3: excitation*=0.70+0.30*float(m[1])
				9: excitation=maxf(excitation*0.6,float(drives[0])*0.45)
				11: excitation*=0.85+0.15*maxf(0.0,float(m[5]))
				12: excitation*=0.85+0.15*float(m[4])
				14,15: excitation=maxf(excitation,absf(float(m[6]))*0.28)
				16: excitation*=0.45+0.55*maxf(0.0,float(m[2]))
				17: excitation*=0.45+0.55*float(m[3])
				18: excitation*=0.45+0.55*maxf(0.0,-float(m[2]))
				19: excitation*=0.82
				20: excitation*=0.93
				21: excitation=maxf(excitation*0.72,float(drives[g])*float(m[0])*0.50)
				22: excitation*=0.78+0.22*float(m[1])
				23: excitation*=0.92
				24: excitation*=0.72
				25: excitation=maxf(excitation,grip_contact*0.55)
				26: excitation=maxf(excitation*0.65,grip_contact*0.18)
			if relaxed:
				excitation*=0.12
			step_bundle(idx,dt,excitation,length,float(groups_pump[sources[g]]),grip_contact if b>=25 and not relaxed else 0.0)

func displacement(side: int,bundle: int,growth: float,density: float) -> float:
	var idx:=side*PER_SIDE+bundle
	# Radius of a representative belly, not the athlete's full limb radius.
	var base:=0.019+clampf(growth,0.0,1.6)*0.024*density
	return clampf(base*(float(surface_radius[idx])-1.0)+float(activation[idx])*0.0015,-0.009,0.022)

func packed_side(side: int,groups: Array,density: float) -> PackedVector4Array:
	var values:=PackedFloat32Array()
	values.resize(28)
	for i in range(PER_SIDE):
		values[i]=displacement(side,i,float(groups[channel(i,side)]),density)
	var output:=PackedVector4Array()
	for i in range(7):
		output.append(Vector4(values[i*4],values[i*4+1],values[i*4+2],values[i*4+3]))
	return output
