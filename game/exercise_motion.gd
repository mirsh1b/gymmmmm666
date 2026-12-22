extends RefCounted
const Rep = preload("res://repetition_biomechanics.gd")
var fatigue_hint:=0.0 # normalized local fatigue, also supplied by existing remote snapshots
var authority_phase := -1 # Player only; remote/NPC infer motion from existing snapshots.
var visual_rep_phase:=Rep.Phase.PREPARE
var phase_brace:=0.0
const PullupMocap=preload("res://pullup_mocap.gd")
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
var lateral_weight_angle:=0.0
var lateral_weight_velocity:=0.0
var lateral_anchor_velocity:=0.0
var anchor_velocity: float=0.0
var prior_anchor: Vector3=Vector3.ZERO
var weight_ready:=false
# Shared clean / near-limit motion blend for every athlete.
# Input is current usable capacity divided by required force, not identity,
# absolute strength or body size. This channel never changes rep physics.
var strength_ratio: float=1.65
var strain_blend: float=0.0
var breath_phase: float=0.0
var breath_level: float=0.0
var drive_blend: float=0.0
var shake_gain: float=0.0
var grip_tension: float=0.0
var capture_descent: float=0.0

static func clean_ratio(value: float) -> float:
	return clampf(value,0.0,4.0) if is_finite(value) else 1.65

static func strain_for_ratio(value: float) -> float:
	return 1.0-smoothstep(0.90,1.65,clean_ratio(value))

static func sticking_window(p: float) -> float:
	return smoothstep(0.08,0.36,p)*(1.0-smoothstep(0.48,0.92,p))

func bench_shake(p: float) -> Vector2:
	# One common displacement for the bar and both hands. Never rotate or
	# independently jitter the hands, and leave the chest/lockout exact.
	var envelope:=sin(PI*clampf(p,0.0,1.0))
	var amount:=shake_gain*envelope*envelope*0.0035
	return Vector2(sin(clock*TAU*4.3),sin(clock*TAU*5.7+0.4))*amount

func bench_path(p: float) -> float:
	# A near-limit press drifts slightly toward the rack through the sticking
	# region. The same bar and both hands share the same exact path.
	var envelope:=sin(PI*clampf(p,0.0,1.0))
	return -0.024*strain_blend*envelope*envelope

func apply_strength_style(out: Dictionary,p: float) -> void:
	if strain_blend<=0.00001:
		return
	var envelope:=sin(PI*clampf(p,0.0,1.0))
	var sticking:=sticking_window(p)
	var grind:=strain_blend*envelope
	# Visible effort builds around the sticking point, settles at lockout,
	# and is deterministic even when pose updates are throttled.
	var drive:=strain_blend*sticking*lerpf(0.30,1.0,drive_blend)
	var shoulder: Vector3=out.shoulder
	var hip: Vector3=out.hip
	var angle:=0.0
	var knee_angle:=0.0
	match kind:
		0:
			# Pull-up: chest leads, pelvis trails, knees flex under high effort.
			angle=-0.065*grind-0.025*drive
			knee_angle=0.14*grind
		5:
			# Dips stay stacked over the bars. A large chest-led pitch makes
			# the shoulder line rotate while the hands remain pinned to the rails.
			# Keep the torso correction subtle; the IK solver handles the arm path.
			angle=0.032*grind+0.010*drive
			knee_angle=0.075*grind
		1:
			# The loaded chest lags through the sticking region. A forward
			# translation alone vanishes when the planted-toe plank is fitted
			# to the fixed arm reach. Lowering its pitch preserves both supports.
			# The offset fades at full depth and lockout.
			var shift:=Vector3(0,-0.010*grind-0.008*drive,-0.020*drive)
			shoulder+=shift
			var support: Vector3=(Vector3(out.ankles[0])+Vector3(out.ankles[1]))*0.5
			hip=shoulder+(support-shoulder).normalized()*0.475486
			out.head=Vector3(out.head)+shift
			for i in range(2):
				var side: float=-1.0 if i==0 else 1.0
				out.knees[i]=hip.lerp(Vector3(out.ankles[i]),0.5)+Vector3(side*0.056,-0.01,0)
		2,17,18,19:
			# Do not change the required turnover or introduce a kip into strict reps.
			angle=-0.025*drive
			knee_angle=0.035*grind
		3,4,10,11,12,13,20,21:
			angle=0.012*strain_blend*smoothstep(0.7,1.0,p)
		6,7,8,9,14,15,16:
			# Bench supports, trick catches and planted floor holds stay fixed.
			pass
	if absf(angle)>0.00001:
		var rotation:=Quaternion(Vector3.RIGHT,angle)
		hip=shoulder+rotation*(hip-shoulder)
		for i in range(2):
			out.knees[i]=shoulder+rotation*(Vector3(out.knees[i])-shoulder)
			out.ankles[i]=shoulder+rotation*(Vector3(out.ankles[i])-shoulder)
		out.head=shoulder+rotation*(Vector3(out.head)-shoulder)
	if absf(knee_angle)>0.00001:
		var flex:=Quaternion(Vector3.RIGHT,knee_angle)
		for i in range(2):
			var knee: Vector3=out.knees[i]
			out.ankles[i]=knee+flex*(Vector3(out.ankles[i])-knee)
	if kind in [0,1,5]:
		# Neck remains the same length; the gaze follows the effort.
		out.head=shoulder+Quaternion(Vector3.RIGHT,-0.055*drive)*(Vector3(out.head)-shoulder)
	out.hip=hip
	out.shoulder=shoulder

func reset(ex: int,p: float) -> void:
	kind=ex
	visual_rep_phase=Rep.Phase.PREPARE
	phase_brace=0.0
	previous=p
	speed=0.0
	acceleration=0.0
	brace=0.0
	strain_blend=strain_for_ratio(strength_ratio)
	breath_phase=0.0
	breath_level=0.0
	drive_blend=0.0
	shake_gain=0.0
	grip_tension=0.0
	capture_descent=0.0
	clock=0.0
	weight_angle=0.0
	weight_velocity=0.0
	lateral_weight_angle=0.0
	lateral_weight_velocity=0.0
	lateral_anchor_velocity=0.0
	anchor_velocity=0.0
	weight_ready=false

func step(ex: int,p: float,dt: float,form: float,sway: float,mass: float,mounted: float,failed: bool) -> void:
	if kind!=ex or dt<=0.0 or mounted<0.999:
		reset(ex,p)
		return
	dt=clampf(dt,0.001,0.125)
	clock=fposmod(clock+dt,120.0)
	strain_blend=lerpf(strain_blend,strain_for_ratio(strength_ratio),1.0-exp(-dt*7.0))
	var old_speed:=speed
	var raw:=clampf((p-previous)/dt,-3.0,3.0)
	speed=lerpf(speed,raw,1.0-exp(-dt*17.0))
	acceleration=lerpf(acceleration,clampf((speed-old_speed)/dt,-14.0,14.0),1.0-exp(-dt*10.0))
	if authority_phase >= 0:
		visual_rep_phase=authority_phase
	elif absf(raw)>0.01 or p<0.004 or p>=0.995:
		# A repeated or interpolated snapshot must not flicker from drive to return.
		visual_rep_phase=Rep.stage_for(p,raw>0.01,p>=0.995 and raw>=-0.01,p<0.004 and previous>=0.004 and raw<0.0)
	previous=p
	var tired:=smoothstep(0.25,0.95,clampf(fatigue_hint,0.0,1.0))
	var desired_brace:=0.0
	match visual_rep_phase:
		Rep.Phase.INITIATE:desired_brace=0.38
		Rep.Phase.DRIVE:desired_brace=1.0
		Rep.Phase.PEAK:desired_brace=0.62
		Rep.Phase.RETURN:desired_brace=0.24
	phase_brace=lerpf(phase_brace,desired_brace,1.0-exp(-dt*11.0))
	var difficulty:=clampf((1.0-form)*0.75+absf(sway)*0.32+mass/180.0+strain_blend*0.45,0.0,1.0)
	var moving:=smoothstep(0.01,0.65,absf(speed))
	# Smooth phase direction through pauses/reversals. Ascending effort braces
	# the trunk, eccentric motion restores breath; statics breathe continuously.
	var ascent:=smoothstep(0.025,0.30,speed)
	var descent:=smoothstep(0.025,0.30,-speed)
	if absf(speed)>0.025:
		capture_descent=lerpf(capture_descent,1.0 if speed<0.0 else 0.0,1.0-exp(-dt*12.0))
	drive_blend=lerpf(drive_blend,ascent,1.0-exp(-dt*9.0))
	breath_phase=fposmod(breath_phase+dt*TAU*(lerpf(0.26,0.47,strain_blend)+0.13*tired),TAU)
	var breathing:=sin(breath_phase)
	if ex in [0,1,2,5,6,17,18,19,21,22]:
		var inhale:=sin(PI*clampf(p,0.0,1.0))
		breathing=lerpf(breathing,inhale,descent*0.82)
		breathing*=1.0-ascent*lerpf(0.40,0.82,strain_blend)
		# Under heavy load, retain the thoracic brace briefly across lockout.
		breathing*=1.0-0.12*phase_brace*strain_blend
	breath_level=lerpf(breath_level,breathing,1.0-exp(-dt*8.0))
	var tension:=strain_blend*maxf(sticking_window(p)*drive_blend,0.16*moving)
	tension=maxf(tension,tired*(0.14+0.58*strain_blend)*sticking_window(p)*maxf(0.18,drive_blend))
	if ex in [3,4,10,11,12,13,14,15,16,20,21]:
		tension=maxf(tension,strain_blend*smoothstep(0.72,1.0,p)*0.55)
	shake_gain=lerpf(shake_gain,tension,1.0-exp(-dt*10.0))
	var effort:=clampf(0.34+0.34*moving+0.23*difficulty+0.16*smoothstep(0.05,0.75,speed),0.0,1.0)
	if ex in [3,4,10,11,12,13,14,15,16,20,21]:
		effort=maxf(effort,0.30+0.59*p+0.10*difficulty)
	if ex==9:
		effort=0.24+0.40*difficulty
	if failed:
		effort=maxf(effort,0.86)
	brace=lerpf(brace,effort,1.0-exp(-dt*(13.0 if effort>brace else 6.0)))
	var grip_load:=strain_blend*lerpf(0.48,1.0,maxf(ascent,descent*0.55))
	grip_load=maxf(grip_load,clampf(absf(sway)*0.18,0.0,0.18))
	if failed:
		grip_load=maxf(grip_load,0.85)
	grip_tension=lerpf(grip_tension,clampf(grip_load,0.0,1.0),1.0-exp(-dt*12.0))

func breath() -> float:
	return breath_level*(1.0-brace*0.62)

func lag() -> float:
	return clampf(speed/2.0+acceleration/32.0,-1.0,1.0)

func tremor(form: float,sway: float) -> float:
	var strain:=clampf((1.0-form)*1.3+absf(sway)*0.42+shake_gain*0.50,0.0,1.0)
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
			# Depress/retract the scapulae before the pull. Translate the
			# thorax/cervical chain together; wrists stay on their bar targets.
			var engagement:=smoothstep(0.0,0.19,p)*(1.0-smoothstep(0.60,1.0,p))*lerpf(0.62,1.0,phase_brace)
			var glide:=Vector3(0,-0.0065*engagement,0.0040*engagement)
			shoulder+=glide
			out.head=Vector3(out.head)+glide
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
		5: # dips: keep the shoulder girdle stable above fixed parallel bars
			tilt=0.018*inertia*envelope+0.006*breathe+0.003*shake
			foot=0.035*inertia*envelope
		6: # bench: planted pelvis, head and feet stay stable
			out.head=Vector3(out.head)+Vector3(0,0.006*breathe,0.005*inertia*envelope)
			# Keep both hands on the bar: strain is expressed in breathing and bracing,
			# not by independently shaking the wrists or lifting the feet.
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
	apply_strength_style(out,p)
	# The eyes/head lead the press or clear the bar during a repetition,
	# rather than moving rigidly with the torso. Pivot around shoulder,
	# preserve head/neck length, never move either equipment anchor.
	var gaze: float=0.0
	var guide: float=envelope*envelope
	match kind:
		0,2,17,18,19: gaze=-guide*(0.095+0.050*drive_blend)
		5: gaze=guide*(0.062+0.040*drive_blend)
		1: gaze=-guide*(0.066+0.024*drive_blend)
		3,4,10,11,12,13,20,21: gaze=0.040*smoothstep(0.28,0.95,p)
		14,15,16: gaze=-0.065*smoothstep(0.35,0.92,p)
	if not is_zero_approx(gaze):
		out.head=Vector3(out.shoulder)+(Vector3(out.head)-Vector3(out.shoulder)).rotated(Vector3.RIGHT,gaze)
	# The IK solver still owns all limb lengths and palm contact constraints.
	out.gait={"exercise_rep_stage":visual_rep_phase,"exercise_drive":brace,"exercise_speed":speed,"exercise_phase":p,"exercise_strain":strain_blend,"exercise_ascent":drive_blend,"exercise_grip":grip_tension}
	if kind==0:
		var captured_poles:=PullupMocap.apply(out,p,capture_descent,strain_blend)
		if captured_poles.size()==2:
			out.gait["exercise_capture_poles"]=captured_poles
	return out

func pendulum(anchor: Vector3,dt: float,mass: float) -> float:
	if not weight_ready or dt<=0.0:
		weight_ready=true
		prior_anchor=anchor
		anchor_velocity=0.0
		weight_angle=0.0
		weight_velocity=0.0
		lateral_weight_angle=0.0
		lateral_weight_velocity=0.0
		lateral_anchor_velocity=0.0
		return 0.0
	dt=clampf(dt,0.001,0.125)
	var raw:=clampf((anchor.z-prior_anchor.z)/dt,-3.0,3.0)
	var old:=anchor_velocity
	anchor_velocity=lerpf(old,raw,1.0-exp(-dt*14.0))
	var force:=clampf((anchor_velocity-old)/dt,-12.0,12.0)
	var lateral_raw:=clampf((anchor.x-prior_anchor.x)/dt,-3.0,3.0)
	var old_lateral:=lateral_anchor_velocity
	lateral_anchor_velocity=lerpf(old_lateral,lateral_raw,1.0-exp(-dt*14.0))
	var lateral_force:=clampf((lateral_anchor_velocity-old_lateral)/dt,-12.0,12.0)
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
		var side_torque: float=-9.81/length*sin(lateral_weight_angle)+lateral_force*cos(lateral_weight_angle)/length-4.1*lateral_weight_velocity
		lateral_weight_velocity=clampf(lateral_weight_velocity+side_torque*h,-2.5,2.5)
		lateral_weight_angle=clampf(lateral_weight_angle+lateral_weight_velocity*h,-0.20,0.20)
		# Limit combined swing so a diagonal impulse cannot exceed the belt envelope.
		var combined:=Vector2(weight_angle,lateral_weight_angle).limit_length(0.36)
		weight_angle=combined.x
		lateral_weight_angle=combined.y
	return weight_angle
