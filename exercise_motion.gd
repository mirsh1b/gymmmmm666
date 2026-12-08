extends RefCounted
# Secondary exercise motion is strictly presentation. Rep progress, contacts,
# strength, stamina and timing are never modified by this controller.
var kind: int=-1
var previous: float=0.0
var speed: float=0.0
var acceleration: float=0.0
var brace: float=0.0
var clock: float=0.0
var weight_angle: float=0.0
var weight_velocity: float=0.0
var anchor_velocity: float=0.0
var prior_anchor: Vector3=Vector3.ZERO
var weight_ready:=false
# Roster identity is stable across saves and network peers. -1 is a human.
var npc_identity: int=-1

# Independent, deterministic axes (31 is prime; all 30 roster slots differ).
# No random calls, allocations or per-frame noise; player motion is unchanged.
static func style_axis(identity: int, multiplier: int, offset: int) -> float:
	if identity<0:
		return 0.0
	return float(posmod(identity*multiplier+offset,31))/15.0-1.0

static func descent_scale(identity: int) -> float:
	return 1.0+0.12*style_axis(identity,7,3)

func bench_path(p: float) -> float:
	# Mid-range bar path only: the chest and lockout endpoints stay identical.
	return 0.018*style_axis(npc_identity,11,8)*sin(PI*clampf(p,0.0,1.0))

func apply_npc_style(out: Dictionary,p: float,form: float) -> void:
	if npc_identity<0:
		return
	var envelope:=sin(PI*clampf(p,0.0,1.0))
	var lean:=style_axis(npc_identity,13,5)
	var knee_bias:=style_axis(npc_identity,17,9)
	var head_bias:=style_axis(npc_identity,19,12)
	var shoulder: Vector3=out.shoulder
	var hip: Vector3=out.hip
	var angle:=0.0
	var knee_angle:=0.0
	match kind:
		0,5:
			# Strict full range with individual torso lean and tucked/trailing legs.
			angle=lean*(0.075+0.035*envelope)*envelope
			knee_angle=knee_bias*0.13*envelope
		2,17,18,19:
			# Preserve the prescribed turnover, grip and one-arm balance.
			angle=lean*0.045*envelope
			knee_angle=knee_bias*0.07*envelope
		1:
			# Different chest travel over the palms, but no sliding toes or hands.
			var shift:=Vector3(0,0,lean*0.018*envelope)
			shoulder+=shift
			var support: Vector3=(Vector3(out.ankles[0])+Vector3(out.ankles[1]))*0.5
			hip=shoulder+(support-shoulder).normalized()*0.475486
			out.head=Vector3(out.head)+shift
			for i in range(2):
				var side: float=-1.0 if i==0 else 1.0
				out.knees[i]=hip.lerp(Vector3(out.ankles[i]),0.5)+Vector3(side*0.056,-0.01,0)
		3,4,10,11,12,13,20,21:
			# Holds stay recognisable; only small individual balance adjustments.
			angle=lean*0.018*smoothstep(0.7,1.0,p)*clampf(form,0.0,1.0)
		9:
			angle=lean*0.018
			knee_angle=knee_bias*0.04
		7,8:
			# Never alter the airborne trick/catch; only its preparation pose.
			angle=lean*0.035*envelope
		14,15,16,6:
			# Planted feet and bench supports are not moved by the style layer.
			pass
	if absf(angle)>0.00001:
		var rotation:=Quaternion(Vector3.RIGHT,angle)
		hip=shoulder+rotation*(hip-shoulder)
		for i in range(2):
			out.knees[i]=shoulder+rotation*(Vector3(out.knees[i])-shoulder)
			out.ankles[i]=shoulder+rotation*(Vector3(out.ankles[i])-shoulder)
	if absf(knee_angle)>0.00001:
		var flex:=Quaternion(Vector3.RIGHT,knee_angle)
		for i in range(2):
			var knee: Vector3=out.knees[i]
			out.ankles[i]=knee+flex*(Vector3(out.ankles[i])-knee)
	# Mild, constant personal gaze habit; no head translation or neck scaling.
	var gaze: float=head_bias*0.045*(0.3+0.7*envelope)
	out.head=shoulder+Quaternion(Vector3.RIGHT,gaze)*(Vector3(out.head)-shoulder)
	out.hip=hip
	out.shoulder=shoulder

func reset(ex: int,p: float) -> void:
	kind=ex
	previous=p
	speed=0.0
	acceleration=0.0
	brace=0.0
	clock=0.0
	weight_angle=0.0
	weight_velocity=0.0
	anchor_velocity=0.0
	weight_ready=false

func step(ex: int,p: float,dt: float,form: float,sway: float,mass: float,mounted: float,failed: bool) -> void:
	if kind!=ex or dt<=0.0 or mounted<0.999:
		reset(ex,p)
		return
	dt=clampf(dt,0.001,0.125)
	clock=fposmod(clock+dt,120.0)
	var old_speed:=speed
	var raw:=clampf((p-previous)/dt,-3.0,3.0)
	speed=lerpf(speed,raw,1.0-exp(-dt*17.0))
	acceleration=lerpf(acceleration,clampf((speed-old_speed)/dt,-14.0,14.0),1.0-exp(-dt*10.0))
	previous=p
	var difficulty:=clampf((1.0-form)*0.75+absf(sway)*0.32+mass/180.0,0.0,1.0)
	var moving:=smoothstep(0.01,0.65,absf(speed))
	var effort:=clampf(0.34+0.34*moving+0.23*difficulty+0.16*smoothstep(0.05,0.75,speed),0.0,1.0)
	if ex in [3,4,10,11,12,13,14,15,16,20,21]:
		effort=maxf(effort,0.30+0.59*p+0.10*difficulty)
	if ex==9:
		effort=0.24+0.40*difficulty
	if failed:
		effort=maxf(effort,0.86)
	brace=lerpf(brace,effort,1.0-exp(-dt*(13.0 if effort>brace else 6.0)))

func breath() -> float:
	return sin(clock*TAU/3.5)*(1.0-brace*0.62)

func lag() -> float:
	return clampf(speed/2.0+acceleration/32.0,-1.0,1.0)

func tremor(form: float,sway: float) -> float:
	var strain:=clampf((1.0-form)*1.3+absf(sway)*0.42,0.0,1.0)
	# Two low-amplitude oscillations, no arbitrary per-frame random noise.
	return (0.65*sin(clock*TAU*4.3)+0.35*sin(clock*TAU*6.7+0.6))*strain

func pose_overlay(target: Dictionary,p: float,form: float,sway: float) -> Dictionary:
	var out: Dictionary=target.duplicate(true)
	var shoulder: Vector3=out.shoulder
	var hip: Vector3=out.hip
	var envelope:=sin(PI*p)
	var breathe:=breath()
	var shake:=tremor(form,sway)
	var inertia:=lag()
	var tilt:=0.0
	var foot:=0.0
	match kind:
		0: # pull-ups: trailing pelvis/legs, then re-centre under bar
			tilt=0.035*inertia*envelope+0.012*breathe+0.009*shake
			foot=0.07*inertia*envelope
		1: # push-up: elbows drive; shoulder advances slightly over palms
			var delta:=Vector3(0,0,0.016*inertia*envelope)
			shoulder+=delta
			var ankles: Array=out.ankles
			var support: Vector3=(Vector3(ankles[0])+Vector3(ankles[1]))*0.5
			hip=shoulder+(support-shoulder).normalized()*0.475486
			out.head=Vector3(out.head)+delta+Vector3(0,0.008*breathe*envelope,0)
			for i in range(2):
				var side: float=-1.0 if i==0 else 1.0
				out.knees[i]=hip.lerp(Vector3(ankles[i]),0.5)+Vector3(side*0.056,-0.01,0)
		2,17,18,19: # strict, crossover, kip, one arm
			var amplitude: float=0.065 if kind==18 else (0.044 if kind==17 else 0.028)
			tilt=amplitude*inertia*envelope+0.009*breathe*envelope
			foot=(0.13 if kind==18 else 0.055)*inertia*envelope
		3: # L-sit: tiny hip balance with locked arms
			tilt=0.010*breathe*p+0.005*shake*p
			foot=0.035*breathe*p
		4,10,11,12,13,21: # front lever variations
			tilt=0.006*breathe*p+0.005*shake*p+0.012*inertia*envelope
			foot=0.025*breathe*p
		5: # dips: pelvis follows shoulder drive; no rail movement
			tilt=0.040*inertia*envelope+0.009*breathe+0.005*shake
			foot=0.055*inertia*envelope
		6: # bench: planted pelvis, head and feet stay stable
			out.head=Vector3(out.head)+Vector3(0,0.006*breathe,0.005*inertia*envelope)
		7,8: # trick preparation: load legs behind before release
			tilt=0.055*inertia*envelope+0.016*clampf(sway,-1.0,1.0)*envelope
			foot=0.10*inertia*envelope
		9: # passive hang: breathing and small natural pendular sway
			tilt=0.015*breathe+0.012*clampf(sway,-1.0,1.0)
			foot=0.04*breathe
		14,15,16: # fixed palms; only correct balance once feet are airborne
			var hold:=smoothstep(0.70,0.98,p)
			if minf(Vector3(out.ankles[0]).y,Vector3(out.ankles[1]).y)<0.14:
				hold=0.0
			tilt=(0.007*breathe+0.006*shake)*hold
			foot=0.022*breathe*hold
		20: # flag: no extra twist on the two opposite hand grips
			tilt=0.005*breathe*p+0.004*shake*p
			foot=0.025*breathe*p
	if absf(tilt)>0.00001:
		var rot:=Quaternion(Vector3.RIGHT,tilt)
		hip=shoulder+rot*(hip-shoulder)
		for i in range(2):
			out.knees[i]=shoulder+rot*(Vector3(out.knees[i])-shoulder)
			out.ankles[i]=shoulder+rot*(Vector3(out.ankles[i])-shoulder)
		out.head=shoulder+rot*(Vector3(out.head)-shoulder)
	out.hip=hip
	out.shoulder=shoulder
	out.pitch=[foot,foot]
	apply_npc_style(out,p,form)
	# The IK solver still owns all limb lengths and palm contact constraints.
	out.gait={"exercise_drive":brace,"exercise_speed":speed,"exercise_phase":p}
	return out

func pendulum(anchor: Vector3,dt: float,mass: float) -> float:
	if not weight_ready or dt<=0.0:
		weight_ready=true
		prior_anchor=anchor
		anchor_velocity=0.0
		weight_angle=0.0
		weight_velocity=0.0
		return 0.0
	dt=clampf(dt,0.001,0.125)
	var raw:=clampf((anchor.z-prior_anchor.z)/dt,-3.0,3.0)
	var old:=anchor_velocity
	anchor_velocity=lerpf(old,raw,1.0-exp(-dt*14.0))
	var force:=clampf((anchor_velocity-old)/dt,-12.0,12.0)
	prior_anchor=anchor
	# Damped driven pendulum; length and damping are visual approximations.
	# Fixed small substeps prevent instability at a low or variable FPS.
	var steps:=maxi(1,ceili(dt*120.0))
	var h:=dt/float(steps)
	var length:=0.30+0.08*clampf(mass/80.0,0.0,1.0)
	for i in range(steps):
		var torque: float=-9.81/length*sin(weight_angle)-force*cos(weight_angle)/length-4.1*weight_velocity
		weight_velocity=clampf(weight_velocity+torque*h,-2.5,2.5)
		weight_angle=clampf(weight_angle+weight_velocity*h,-0.36,0.36)
	return weight_angle
