extends RefCounted
const Fighter = preload("res://combat_fighter.gd")
const Knockout = preload("res://combat_knockout.gd")
const Ragdoll = preload("res://combat_ragdoll.gd")
const Motion = preload("res://combat_mocap.gd")

# Authored pose tracks, sampled in combat time. All values are local to the
# character; -Z is forward. Channels: time, pelvis, chest, head, body angles
# (pelvis yaw, chest yaw, pelvis roll), striking palm, elbow pole, wrist axis,
# foot roll / rear-foot pivot / front-foot pivot. The impact key is at 0.45.
# These tracks are presentation only: combat_fighter owns every gameplay event.
const TIMES = [0.0,0.12,0.27,0.45,0.55,0.74,1.0]
const LEAD = [
	[Vector3.ZERO,Vector3.ZERO,Vector3.ZERO,Vector3.ZERO,Vector3(-0.15,1.48,-0.30),Vector3(-0.30,-0.92,0.32),Vector3(0,0.87,-0.49),Vector3.ZERO],
	[Vector3(-0.015,-0.012,0.018),Vector3(-0.012,-0.016,0.015),Vector3(-0.008,-0.012,0.008),Vector3(0.06,0.09,0.025),Vector3(-0.17,1.47,-0.25),Vector3(-0.25,-0.93,0.40),Vector3(0,0.82,-0.57),Vector3(-0.025,-0.02,0)],
	[Vector3(-0.024,-0.018,-0.022),Vector3(-0.018,-0.018,-0.045),Vector3(-0.012,-0.022,-0.023),Vector3(-0.07,-0.16,0.025),Vector3(-0.13,1.49,-0.46),Vector3(-0.48,-0.64,0.15),Vector3(0.10,0.31,-0.94),Vector3(-0.07,0.06,-0.03)],
	[Vector3(-0.045,-0.030,-0.070),Vector3(-0.032,0.015,-0.133),Vector3(-0.034,-0.025,-0.081),Vector3(-0.22,-0.43,0.045),Vector3(-0.065,1.51,-0.73),Vector3(-0.46,-0.62,0.16),Vector3(0.12,-0.025,-0.99),Vector3(-0.16,0.11,-0.09)],
	[Vector3(-0.047,-0.030,-0.076),Vector3(-0.038,0.009,-0.145),Vector3(-0.039,-0.028,-0.091),Vector3(-0.24,-0.48,0.045),Vector3(-0.052,1.49,-0.72),Vector3(-0.43,-0.65,0.15),Vector3(0.12,-0.05,-0.99),Vector3(-0.15,0.13,-0.10)],
	[Vector3(-0.017,-0.015,-0.032),Vector3(-0.018,-0.006,-0.04),Vector3(-0.012,-0.012,-0.025),Vector3(-0.08,-0.12,0.02),Vector3(-0.14,1.49,-0.40),Vector3(-0.30,-0.86,0.32),Vector3(0,0.68,-0.73),Vector3(-0.08,0.05,-0.03)],
	[Vector3.ZERO,Vector3.ZERO,Vector3.ZERO,Vector3.ZERO,Vector3(-0.15,1.48,-0.30),Vector3(-0.30,-0.92,0.32),Vector3(0,0.87,-0.49),Vector3.ZERO]]
const REAR = [
	[Vector3.ZERO,Vector3.ZERO,Vector3.ZERO,Vector3.ZERO,Vector3(0.15,1.46,-0.255),Vector3(0.30,-0.92,0.32),Vector3(0,0.87,-0.49),Vector3.ZERO],
	[Vector3(0.038,-0.026,0.040),Vector3(0.042,-0.037,0.032),Vector3(0.025,-0.025,0.020),Vector3(-0.13,-0.19,-0.035),Vector3(0.20,1.43,-0.20),Vector3(0.35,-0.85,0.42),Vector3(0,0.84,-0.54),Vector3(0.02,-0.10,0)],
	[Vector3(0.014,-0.036,-0.035),Vector3(0.012,-0.018,-0.042),Vector3(0.005,-0.028,-0.030),Vector3(0.16,0.19,-0.015),Vector3(0.15,1.44,-0.45),Vector3(0.47,-0.62,0.20),Vector3(-0.15,0.40,-0.90),Vector3(-0.15,0.23,0.04)],
	[Vector3(-0.060,-0.042,-0.098),Vector3(-0.048,0.010,-0.169),Vector3(-0.045,-0.031,-0.105),Vector3(0.48,0.74,-0.055),Vector3(0.035,1.50,-0.79),Vector3(0.40,-0.60,0.22),Vector3(-0.18,-0.02,-0.98),Vector3(-0.38,0.64,0.13)],
	[Vector3(-0.065,-0.038,-0.105),Vector3(-0.055,0.0,-0.181),Vector3(-0.048,-0.033,-0.110),Vector3(0.53,0.80,-0.05),Vector3(0.005,1.47,-0.77),Vector3(0.40,-0.63,0.20),Vector3(-0.20,-0.07,-0.98),Vector3(-0.35,0.68,0.14)],
	[Vector3(-0.025,-0.015,-0.038),Vector3(-0.020,-0.012,-0.055),Vector3(-0.018,-0.018,-0.033),Vector3(0.17,0.22,-0.025),Vector3(0.125,1.48,-0.42),Vector3(0.32,-0.82,0.31),Vector3(-0.05,0.62,-0.78),Vector3(-0.12,0.23,0.05)],
	[Vector3.ZERO,Vector3.ZERO,Vector3.ZERO,Vector3.ZERO,Vector3(0.15,1.46,-0.255),Vector3(0.30,-0.92,0.32),Vector3(0,0.87,-0.49),Vector3.ZERO]]
const HOOK = [
	[Vector3.ZERO,Vector3.ZERO,Vector3.ZERO,Vector3.ZERO,Vector3(0.15,1.46,-0.255),Vector3(0.30,-0.92,0.32),Vector3(0,0.87,-0.49),Vector3.ZERO],
	[Vector3(0.050,-0.047,0.045),Vector3(0.062,-0.052,0.055),Vector3(0.035,-0.040,0.021),Vector3(-0.24,-0.35,-0.05),Vector3(0.26,1.39,-0.10),Vector3(0.75,-0.49,0.35),Vector3(0.12,0.82,-0.55),Vector3(0.04,-0.22,0)],
	[Vector3(0.035,-0.070,-0.012),Vector3(0.075,-0.034,-0.015),Vector3(0.025,-0.053,-0.025),Vector3(-0.10,-0.19,-0.08),Vector3(0.49,1.42,-0.25),Vector3(0.98,-0.23,0.18),Vector3(-0.45,0.20,-0.87),Vector3(-0.12,0.10,0.02)],
	[Vector3(-0.082,-0.052,-0.090),Vector3(-0.068,0.015,-0.165),Vector3(-0.060,-0.037,-0.090),Vector3(0.63,1.06,-0.07),Vector3(0.035,1.47,-0.69),Vector3(0.98,-0.18,0.18),Vector3(-0.70,0.06,-0.72),Vector3(-0.46,0.84,0.17)],
	[Vector3(-0.085,-0.045,-0.089),Vector3(-0.080,0.008,-0.165),Vector3(-0.072,-0.033,-0.083),Vector3(0.70,1.22,-0.045),Vector3(-0.21,1.43,-0.58),Vector3(0.78,-0.22,0.20),Vector3(-0.94,0.02,-0.34),Vector3(-0.43,0.93,0.19)],
	[Vector3(-0.023,-0.030,-0.032),Vector3(-0.035,-0.025,-0.045),Vector3(-0.030,-0.024,-0.029),Vector3(0.25,0.38,-0.03),Vector3(0.10,1.39,-0.39),Vector3(0.52,-0.67,0.29),Vector3(-0.22,0.69,-0.69),Vector3(-0.17,0.32,0.07)],
	[Vector3.ZERO,Vector3.ZERO,Vector3.ZERO,Vector3.ZERO,Vector3(0.15,1.46,-0.255),Vector3(0.30,-0.92,0.32),Vector3(0,0.87,-0.49),Vector3.ZERO]]

const UPPERCUT = [
	[Vector3.ZERO,Vector3.ZERO,Vector3.ZERO,Vector3.ZERO,Vector3(0.15,1.46,-0.255),Vector3(0.30,-0.92,0.32),Vector3(0,0.87,-0.49),Vector3.ZERO],
	[Vector3(0.018,-0.030,0.028),Vector3(0.025,-0.038,0.035),Vector3(0.014,-0.026,0.020),Vector3(-0.16,-0.24,-0.025),Vector3(0.23,1.38,-0.20),Vector3(0.74,-0.44,0.32),Vector3(0.08,0.82,-0.56),Vector3(0.02,-0.10,0.02)],
	[Vector3(0.008,-0.064,-0.020),Vector3(0.018,-0.070,-0.040),Vector3(0.010,-0.050,-0.030),Vector3(-0.06,-0.12,-0.02),Vector3(0.28,1.22,-0.34),Vector3(0.90,-0.35,0.25),Vector3(0.08,0.26,-0.96),Vector3(-0.10,0.28,0.05)],
	[Vector3(-0.018,-0.026,-0.105),Vector3(-0.012,0.038,-0.145),Vector3(-0.008,-0.012,-0.080),Vector3(0.18,0.68,-0.055),Vector3(0.16,1.72,-0.54),Vector3(0.78,-0.32,0.26),Vector3(-0.08,0.94,-0.34),Vector3(-0.20,0.48,0.10)],
	[Vector3(-0.022,-0.020,-0.115),Vector3(-0.018,0.046,-0.160),Vector3(-0.012,-0.008,-0.092),Vector3(0.22,0.76,-0.05),Vector3(0.14,1.76,-0.57),Vector3(0.74,-0.36,0.25),Vector3(-0.06,0.95,-0.31),Vector3(-0.18,0.50,0.10)],
	[Vector3(-0.008,-0.012,-0.038),Vector3(-0.008,0.010,-0.052),Vector3(-0.004,-0.008,-0.030),Vector3(0.10,0.28,-0.02),Vector3(0.16,1.59,-0.39),Vector3(0.46,-0.70,0.30),Vector3(-0.02,0.70,-0.71),Vector3(-0.08,0.16,0.03)],
	[Vector3.ZERO,Vector3.ZERO,Vector3.ZERO,Vector3.ZERO,Vector3(0.15,1.46,-0.255),Vector3(0.30,-0.92,0.32),Vector3(0,0.87,-0.49),Vector3.ZERO]]

const BODY_HOOK = [
	[Vector3.ZERO,Vector3.ZERO,Vector3.ZERO,Vector3.ZERO,Vector3(0.15,1.46,-0.255),Vector3(0.30,-0.92,0.32),Vector3(0,0.87,-0.49),Vector3.ZERO],
	[Vector3(0.045,-0.035,0.035),Vector3(0.050,-0.040,0.040),Vector3(0.020,-0.030,0.020),Vector3(-0.22,-0.32,-0.05),Vector3(0.28,1.38,-0.16),Vector3(0.76,-0.48,0.35),Vector3(0.12,0.78,-0.61),Vector3(0.04,-0.18,0.01)],
	[Vector3(0.045,-0.060,-0.020),Vector3(0.075,-0.040,-0.035),Vector3(0.025,-0.050,-0.040),Vector3(-0.12,-0.12,-0.08),Vector3(0.48,1.30,-0.34),Vector3(0.95,-0.22,0.18),Vector3(-0.45,0.20,-0.87),Vector3(-0.12,0.16,0.03)],
	[Vector3(-0.060,-0.060,-0.080),Vector3(-0.050,0.000,-0.150),Vector3(-0.030,-0.030,-0.090),Vector3(0.58,0.92,-0.06),Vector3(0.17,1.16,-0.62),Vector3(0.95,-0.16,0.22),Vector3(-0.70,0.05,-0.71),Vector3(-0.42,0.70,0.16)],
	[Vector3(-0.065,-0.055,-0.085),Vector3(-0.055,0.005,-0.160),Vector3(-0.035,-0.030,-0.095),Vector3(0.64,1.00,-0.05),Vector3(0.13,1.14,-0.66),Vector3(0.92,-0.20,0.20),Vector3(-0.72,0.02,-0.69),Vector3(-0.40,0.72,0.16)],
	[Vector3(-0.020,-0.020,-0.035),Vector3(-0.020,-0.010,-0.050),Vector3(-0.010,-0.015,-0.030),Vector3(0.22,0.35,-0.03),Vector3(0.17,1.34,-0.40),Vector3(0.50,-0.68,0.30),Vector3(-0.20,0.68,-0.70),Vector3(-0.12,0.22,0.04)],
	[Vector3.ZERO,Vector3.ZERO,Vector3.ZERO,Vector3.ZERO,Vector3(0.15,1.46,-0.255),Vector3(0.30,-0.92,0.32),Vector3(0,0.87,-0.49),Vector3.ZERO]]

static func heavy_style(fighter) -> int:
	return Motion.heavy_style(fighter)

static func clip_for(fighter) -> Array:
	if fighter.state==Fighter.HEAVY:
		match heavy_style(fighter):
			1: return UPPERCUT
			2: return BODY_HOOK
		return HOOK
	return LEAD if fighter.side<0 else REAR

static func clip_time(fighter) -> float:
	var t: float=clampf(fighter.age/maxf(fighter.duration,0.001),0.0,1.0)
	var hit: float=clampf(fighter.contact/maxf(fighter.duration,0.001),0.08,0.88)
	return 0.45*t/hit if t<=hit else 0.45+0.55*(t-hit)/(1.0-hit)

# Nonuniform cubic interpolation keeps velocity continuous across authored
# keys; endpoint tangents are zero so the strike settles into guard.
static func track(clip: Array,t: float,channel: int) -> Vector3:
	var i := 0
	while i<TIMES.size()-2 and t>float(TIMES[i+1]):
		i+=1
	var a: Vector3=clip[i][channel]
	var b: Vector3=clip[i+1][channel]
	var width := float(TIMES[i+1])-float(TIMES[i])
	var u := clampf((t-float(TIMES[i]))/width,0.0,1.0)
	var m0:=Vector3.ZERO
	var m1:=Vector3.ZERO
	if i>0:
		m0=(b-Vector3(clip[i-1][channel]))*(width/(float(TIMES[i+1])-float(TIMES[i-1])))
	if i+2<TIMES.size():
		m1=(Vector3(clip[i+2][channel])-a)*(width/(float(TIMES[i+2])-float(TIMES[i])))
	var u2:=u*u
	var u3:=u2*u
	return a*(2.0*u3-3.0*u2+1.0)+m0*(u3-2.0*u2+u)+b*(-2.0*u3+3.0*u2)+m1*(u3-u2)

# Small, non-repeating weight transfers: soles stay planted at rest.
# All upper-body targets follow the same breathing / balance channels.
static func stance(clock: float,movement: float,travel: Vector3,phase: float) -> Dictionary:
	var moving := smoothstep(0.02,1.55,movement)
	var direction := travel.limit_length(1.0)
	var breath := sin(clock*2.7)*0.009
	var weight := (sin(clock*1.35)*0.65+sin(clock*0.83)*0.35)*(1.0-moving)
	var bounce := sin(phase*TAU*2.0-0.60)*moving
	var step_weight := sin(phase*TAU)*moving
	var hips := Vector3(weight*0.024+step_weight*0.012+direction.x*0.030*moving,0.884+breath-0.023*moving+0.009*bounce,0.016-weight*0.014+direction.z*0.032*moving)
	var shoulders := hips+Vector3(-weight*0.012-direction.x*0.012*moving,0.47+breath*0.20,-0.060+direction.z*0.012*moving)
	var head := shoulders+Vector3(-weight*0.008-direction.x*0.012*moving,0.274-breath*0.35,-0.032)
	var upper_offset := shoulders-Vector3(0,1.354,-0.044)
	var ankles: Array=[]
	var knees: Array=[]
	var pitches: Array=[]
	for i in range(2):
		var side := -1.0 if i==0 else 1.0
		var cycle := fposmod(phase+float(i)*0.5,1.0)
		var swing := clampf((cycle-0.61)/0.39,0.0,1.0)
		var stride := lerpf(0.14,0.25,moving)*moving*(1.0-0.58*absf(direction.x))
		# Smooth endpoints avoid the hard reversal between support and swing.
		var displacement := lerpf(stride,-stride,smoothstep(0.0,0.61,cycle)) if cycle<0.61 else lerpf(-stride,stride,smoothstep(0.0,1.0,swing))
		var arc := sin(PI*swing)
		var lift := arc*arc*lerpf(0.046,0.067,absf(direction.z))*moving
		var pitch := (-0.19*sin(PI*clampf(cycle/0.61,0.0,1.0)) if cycle<0.61 else 0.12*arc)*moving
		var foot := Vector3(side*0.165,0.074+lift,-0.23 if i==0 else 0.18)+direction*displacement
		foot.x=side*maxf(0.095,foot.x*side)
		ankles.append(foot)
		knees.append(Vector3(side*0.145+weight*0.012,0.47+breath*0.35-side*weight*0.008,-0.19 if i==0 else -0.015)+direction*displacement*0.42)
		pitches.append(pitch+(-0.08 if i==1 else 0.0))
	return {"hip":hips,"shoulder":shoulders,"head":head,"knees":knees,"ankles":ankles,
		"hands":[Vector3(-0.15,1.48,-0.30)+upper_offset+Vector3(0,sin(clock*3.1)*0.004,0),Vector3(0.15,1.46,-0.255)+upper_offset+Vector3(0,sin(clock*2.2)*0.004,0)],
		"pitch":pitches,"twist":-0.18+weight*0.045-step_weight*0.022,
		"gait":{"pelvis_yaw":-0.13+weight*0.035+0.035*direction.x*moving,"pelvis_roll":-weight*0.018-0.025*direction.x*moving,"foot_yaws":[0.09,-0.30],
		"arm_poles":[Vector3(-0.30,-0.92,0.32),Vector3(0.30,-0.92,0.32)],
		"hand_axes":[Vector3(0,0.87,-0.49).normalized(),Vector3(0,0.87,-0.49).normalized()],
		"hand_palms":[Vector3(0.8,0.0,0.5),Vector3(-0.8,0.0,0.5)],
		"curl":0.98,"head_yaw":0.025-weight*0.025}}

# Guard is an additive layer, not a separate full-body animation.
# Toggling it never resets foot contacts, step phase or the attack timeline.
static func guard_layer(p: Dictionary,weight: float) -> void:
	var w := clampf(weight,0.0,1.0)
	p.hip+=Vector3(0,-0.027,0.018)*w
	p.shoulder+=Vector3(0,-0.038,-0.015)*w
	p.head+=Vector3(0,-0.064,-0.040)*w
	p.twist-=0.075*w
	var gait: Dictionary=p.gait
	for i in range(2):
		var side := -1.0 if i==0 else 1.0
		p.hands[i]=Vector3(p.hands[i])+Vector3(-side*0.025,0.06 if i==0 else 0.07,0.04 if i==0 else 0.01)*w
		gait.arm_poles[i]=Vector3(gait.arm_poles[i]).lerp(Vector3(side*0.10,-0.98,0.25),w)
		gait.hand_axes[i]=Vector3(gait.hand_axes[i]).lerp(Vector3(-side*0.10,0.96,-0.26).normalized(),w).normalized()
		gait.hand_palms[i]=Vector3(gait.hand_palms[i]).lerp(Vector3(-side*0.95,0.0,0.20),w).normalized()

static func finish_pulse(t: float,peak: float) -> float:
	return smoothstep(peak-0.043,peak,t)*(1.0-smoothstep(peak+0.006,peak+0.045,t))

static func blend_pose_targets(a: Dictionary,b: Dictionary,w: float) -> Dictionary:
	for key in ["hip","shoulder","head"]:
		a[key]=Vector3(a[key]).lerp(Vector3(b[key]),w)
	for key in ["knees","ankles","hands"]:
		for n in range(2):
			a[key][n]=Vector3(a[key][n]).lerp(Vector3(b[key][n]),w)
	for n in range(2):
		a.pitch[n]=lerpf(float(a.pitch[n]),float(b.pitch[n]),w)
	a.twist=lerpf(float(a.twist),float(b.twist),w)
	a.gait=blend_gait(a.gait,b.gait,w)
	return a

static func targets(fighter,clock: float,movement: float,travel: Vector3=Vector3.FORWARD,phase: float=0.0,guard_weight: float=-1.0,reaction_zone: String="head") -> Dictionary:
	var action: int=fighter.state
	var p:=stance(clock,movement if action in [Fighter.IDLE,Fighter.DODGE] else 0.0,travel,phase)
	var gait: Dictionary=p.gait
	var guard := float(fighter.guarding) if guard_weight<0.0 else clampf(guard_weight,0.0,1.0)
	if action==Fighter.IDLE:
		guard_layer(p,guard)
	elif action in [Fighter.QUICK,Fighter.HEAVY]:
		var clip:=clip_for(fighter)
		var t:=clip_time(fighter)
		var arm:=0 if fighter.side<0 and action==Fighter.QUICK else 1
		var other:=1-arm
		var side: float=-1.0 if arm==0 else 1.0
		var envelope:=smoothstep(0.0,0.22,t)*(1.0-smoothstep(0.57,1.0,t))
		p.hip+=track(clip,t,0)
		p.shoulder+=track(clip,t,1)
		p.head+=track(clip,t,2)
		var angles:=track(clip,t,3)
		gait.pelvis_yaw+=angles.x
		p.twist+=angles.y
		gait.pelvis_roll=angles.z
		gait.head_yaw=-float(p.twist)*0.12
		p.hands[arm]=Vector3(p.hands[arm])+track(clip,t,4)-Vector3(clip[0][4])
		gait.arm_poles[arm]=track(clip,t,5)
		gait.hand_axes[arm]=track(clip,t,6).normalized()
		gait.hand_palms[arm]=Vector3(gait.hand_palms[arm]).lerp(Vector3(-side*0.18,-0.97,0.12),envelope).normalized()
		p.hands[other]=Vector3(p.hands[other]).lerp(Vector3(p.hands[other])+Vector3(side*0.025,0.06,0.035),envelope)
		gait.arm_poles[other]=Vector3(gait.arm_poles[other]).lerp(Vector3(-side*0.12,-0.96,0.28),envelope)
		gait.hand_axes[other]=Vector3(gait.hand_axes[other]).lerp(Vector3(0,0.97,-0.24),envelope).normalized()
		var foot:=track(clip,t,7)
		p.pitch[1]=float(p.pitch[1])+foot.x
		gait.foot_yaws[1]=float(gait.foot_yaws[1])+foot.y
		gait.foot_yaws[0]=float(gait.foot_yaws[0])+foot.z
		p.knees[0]=Vector3(p.knees[0])+Vector3(-0.025,-0.035,-0.065)*envelope
		p.knees[1]=Vector3(p.knees[1])+Vector3(0.035,-0.035,-0.06)*envelope
	elif action==Fighter.FINISH:
		var t: float=clampf(fighter.age/maxf(fighter.duration,0.001),0.0,1.0)
		var variant: int=fighter.finish_variant
		var style: Array=Fighter.FinishStyles.family(variant)
		var entry: float=float(style[5])
		var exit: float=float(style[6])
		var mount: float=smoothstep(0.19+entry,0.34,t)*(1.0-smoothstep(0.84+exit,0.99,t))
		var stepping: float=1.0-smoothstep(0.19+entry,0.34,t) if t<0.34 else smoothstep(0.85+exit,1.0,t)
		var step_pose:=stance(clock,movement,travel,phase)
		p=blend_pose_targets(p,step_pose,stepping)
		gait=p.gait
		# Six distinct mount families. Keep the torso low, then solve both arms
		# from reachable support points instead of folding the wrists into the
		# shoulder sockets (the old pose made the elbows collapse inward).
		var hip_offset: Vector3=style[0]
		var shoulder_offset: Vector3=style[1]
		var support_offset: Vector3=Fighter.FinishStyles.support_offset(variant)
		var chamber_offset: Vector3=Fighter.FinishStyles.chamber_offset(variant)
		var impact_offset: Vector3=Fighter.FinishStyles.impact_offset(variant)
		var elbow_bias: Vector3=Fighter.FinishStyles.elbow_bias(variant)
		p.hip=Vector3(p.hip).lerp(Vector3(0,0.43,0.11)+hip_offset,mount)
		p.shoulder=Vector3(p.shoulder).lerp(Vector3(0,0.74,-0.23)+shoulder_offset,mount)
		p.head=Vector3(p.head).lerp(Vector3(0,0.93,-0.43)+shoulder_offset,mount)
		p.twist+=hip_offset.x*1.6*mount
		gait.pelvis_yaw+=hip_offset.x*0.9*mount
		var support_hands: Array=[]
		var support_poles: Array=[]
		for hand in range(2):
			var side: float=-1.0 if hand==0 else 1.0
			var spread: float=float(style[2])
			var step: float=float(style[3])
			p.knees[hand]=Vector3(p.knees[hand]).lerp(Vector3(side*(0.30+spread),0.15,-0.07+step),mount)
			p.ankles[hand]=Vector3(p.ankles[hand]).lerp(Vector3(side*(0.29+spread),0.09,0.37+step),mount)
			p.pitch[hand]=lerpf(float(p.pitch[hand]),-0.18,mount)
			gait.foot_yaws[hand]=lerpf(float(gait.foot_yaws[hand]),-side*0.18,mount)
			var support_hand:=Vector3(side*(0.35+spread*0.18+support_offset.x),0.46+support_offset.y,-0.18+step*0.30+support_offset.z)
			var support_pole:=Vector3(side*(0.92+elbow_bias.x*0.28),-0.12+elbow_bias.y*0.25,0.34+elbow_bias.z*0.25).normalized()
			support_hands.append(support_hand)
			support_poles.append(support_pole)
			p.hands[hand]=Vector3(p.hands[hand]).lerp(support_hand,mount)
			gait.arm_poles[hand]=Vector3(gait.arm_poles[hand]).lerp(support_pole,mount).normalized()
			gait.hand_axes[hand]=Vector3(gait.hand_axes[hand]).lerp(Vector3(0,-0.88,-0.47).normalized(),mount).normalized()
			gait.hand_palms[hand]=Vector3(gait.hand_palms[hand]).lerp(Vector3(0,0.96,0.28).normalized(),mount).normalized()
		# Each strike lifts from a supported hand, chambers beside the shoulder,
		# drives toward the live target and recoils before the next contact cue.
		var chamber_axis:=Vector3(0,0.94,-0.34).normalized()
		var impact_axis:=Vector3(0,-0.98,-0.18).normalized()
		var support_axis:=Vector3(0,-0.96,-0.28).normalized()
		var chamber_palm:=Vector3(0,0.08,1.0).normalized()
		var impact_palm:=Vector3(0,0.02,1.0).normalized()
		var support_palm:=Vector3(0,1.0,0.12).normalized()
		for strike in range(Fighter.FINISH_CUES.size()):
			var peak: float=float(Fighter.FINISH_CUES[strike])
			var arm: int=Fighter.FinishStyles.arm(variant,strike)
			var side: float=-1.0 if arm==0 else 1.0
			var lead: float=Fighter.FinishStyles.chamber_lead(variant)
			var recovery_time: float=Fighter.FinishStyles.recovery_time(variant)
			if strike+1<Fighter.FINISH_CUES.size() and Fighter.FinishStyles.arm(variant,strike+1)==arm:
				recovery_time=minf(recovery_time,0.030)
			var chamber: float=smoothstep(peak-lead,peak-0.035,t)*(1.0-smoothstep(peak+0.012,peak+recovery_time,t))
			var impact: float=finish_pulse(t,peak)
			# Later inactive cues may reuse this arm. Do not reset a live strike
			# to its support pose when this cue has no blend weight.
			if chamber<=0.0001 and impact<=0.0001:
				continue
			var chamber_hand:=Vector3(side*(0.43+chamber_offset.x*0.55),0.84+chamber_offset.y*0.55,0.015+chamber_offset.z*0.55)+shoulder_offset*0.08
			var impact_hand:=Vector3(side*(0.10+impact_offset.x*0.55),0.34+impact_offset.y*0.55,-0.43+impact_offset.z*0.55)
			var chamber_pole:=Vector3(side*(0.96+elbow_bias.x*0.25),-0.10+elbow_bias.y*0.20,0.28+elbow_bias.z*0.20).normalized()
			var impact_pole:=Vector3(side*(0.91+elbow_bias.x*0.25),-0.26+elbow_bias.y*0.20,0.30+elbow_bias.z*0.20).normalized()
			p.hands[arm]=Vector3(support_hands[arm]).lerp(chamber_hand,chamber*mount)
			p.hands[arm]=Vector3(p.hands[arm]).lerp(impact_hand,impact*mount)
			gait.arm_poles[arm]=Vector3(support_poles[arm]).lerp(chamber_pole,chamber*mount).lerp(impact_pole,impact*mount).normalized()
			gait.hand_axes[arm]=support_axis.lerp(chamber_axis,chamber*mount).lerp(impact_axis,impact*mount).normalized()
			gait.hand_palms[arm]=support_palm.lerp(chamber_palm,chamber*mount).lerp(impact_palm,impact*mount).normalized()
			p.shoulder+=Vector3(-side*0.028,-0.040,-0.040)*impact*mount
			p.head+=Vector3(-side*0.020,-0.045,-0.025)*impact*mount
			p.hip+=Vector3(-side*0.012,-0.018,-0.022)*impact*mount
			p.twist+=side*0.18*impact*mount
			gait.pelvis_yaw+=side*0.08*impact*mount
	elif action==Fighter.DODGE:
		var t: float=clampf(fighter.age/maxf(fighter.duration,0.001),0.0,1.0)
		var dip: float=smoothstep(0.0,0.19,t)*(1.0-smoothstep(0.58,1.0,t))
		var lateral: float=clampf(travel.x,-1.0,1.0)
		var backward: float=maxf(0.0,travel.z)
		var forward: float=maxf(0.0,-travel.z)
		# Side slips, backward pulls and forward weaves are separate poses.
		# The hands follow the head rather than dropping out of guard.
		var crouch: float = (0.105+0.055*forward-0.070*backward)*dip
		p.hip+=Vector3(lateral*0.070,-crouch,backward*0.075-forward*0.040)*dip
		p.shoulder+=Vector3(lateral*0.135,-crouch-0.030,backward*0.15-forward*0.07)*dip
		p.head+=Vector3(lateral*0.185,-crouch-0.045,backward*0.22-forward*0.085)*dip
		p.twist+=lateral*0.29*dip
		gait.pelvis_yaw+=lateral*0.12*dip
		gait.pelvis_roll-=lateral*0.055*dip
		for hand in range(2):
			var side: float=-1.0 if hand==0 else 1.0
			p.hands[hand]=Vector3(p.hands[hand])+Vector3(lateral*0.13,-crouch-0.015,backward*0.13-forward*0.035)*dip
			gait.arm_poles[hand]=Vector3(side*0.18,-0.95,0.27)
			p.knees[hand]=Vector3(p.knees[hand])+Vector3(lateral*0.04,-0.04,-0.025)*dip
	elif action==Fighter.STAGGER:
		var t: float=clampf(fighter.age/maxf(fighter.duration,0.001),0.0,1.0)
		var recoil:=smoothstep(0.0,0.18,t)*(1.0-smoothstep(0.32,1.0,t))
		var heavy: bool=fighter.duration>0.27
		var amount: float=1.0 if heavy else 0.66
		if reaction_zone in ["body","chest","hips"]:
			# Body shots fold the midsection and pull the elbows toward the ribs.
			p.hip+=Vector3(0,-0.075,0.085)*recoil*amount
			p.shoulder+=Vector3(0,-0.055,0.075)*recoil*amount
			p.head+=Vector3(0,-0.010,0.025)*recoil*amount
			for i in range(2):
				var side: float=-1.0 if i==0 else 1.0
				p.hands[i]=Vector3(p.hands[i]).lerp(Vector3(side*0.14,1.30,-0.12),recoil*amount*0.58)
				gait.arm_poles[i]=Vector3(gait.arm_poles[i]).lerp(Vector3(side*0.16,-0.96,0.20),recoil*amount*0.45)
		elif reaction_zone=="arm":
			# A forearm hit turns the shoulder without a full head snap.
			p.hip+=Vector3(0,-0.020,0.030)*recoil*amount
			p.shoulder+=Vector3(0.025,-0.020,0.075)*recoil*amount
			p.head+=Vector3(0,0.005,0.035)*recoil*amount
			p.hands[0]=Vector3(p.hands[0]).lerp(Vector3(-0.22,1.42,-0.10),recoil*amount*0.35)
			p.hands[1]=Vector3(p.hands[1]).lerp(Vector3(0.22,1.42,-0.10),recoil*amount*0.35)
		else:
			# Head and neck shots snap the head first; the torso follows late.
			p.hip+=Vector3(0,-0.047,0.042)*recoil*amount
			p.shoulder+=Vector3(0,-0.014,0.13)*recoil*amount
			p.head+=Vector3(0,0.015,0.17)*recoil*amount
			p.twist+=0.12*recoil*amount
			p.hands[0]=Vector3(p.hands[0]).lerp(Vector3(-0.19,1.40,-0.13),recoil*amount)
			p.hands[1]=Vector3(p.hands[1]).lerp(Vector3(0.19,1.40,-0.13),recoil*amount)
	# A tired guard settles slightly, without changing any strike timing.
	var tired:=1.0-smoothstep(0.12,0.68,float(fighter.stamina)/maxf(float(fighter.max_stamina),1.0))
	if action==Fighter.IDLE:
		var slump:=tired*(0.78+0.22*sin(clock*4.2))*(1.0-guard)
		var breathing:=tired*sin(clock*4.2)*(1.0-smoothstep(0.1,1.5,movement))
		p.shoulder.y-=0.025*slump
		p.shoulder.z+=0.008*breathing
		p.head.y-=0.022*slump
		p.head.z+=0.004*breathing
		for i in range(2):
			var side: float=-1.0 if i==0 else 1.0
			p.hands[i]=Vector3(p.hands[i])+Vector3(side*0.008*tired*guard,-0.085*slump,0.035*slump+0.006*breathing)
			# A tired guard still protects the face, rather than dropping
			# both hands merely because the character is exhausted.
			gait.arm_poles[i]=Vector3(gait.arm_poles[i])+Vector3(side*0.045*tired*guard,0,0)
	return p

static func blend_gait(from: Dictionary,to: Dictionary,w: float) -> Dictionary:
	var g:=to.duplicate(true)
	if from.is_empty():
		g.curl=lerpf(0.14,float(to.curl),w)
		return g
	for key in ["pelvis_yaw","pelvis_roll","head_yaw","curl"]:
		g[key]=lerpf(float(from.get(key,to[key])),float(to[key]),w)
	# Exercise poses contain only effort channels, while recovery poses
	# can omit arm or foot data. Use neutral destination fields for any
	# absent arrays instead of indexing nonexistent keys on combat entry.
	var from_feet: Array=from.get("foot_yaws",to.foot_yaws)
	var from_poles: Array=from.get("arm_poles",to.arm_poles)
	var from_axes: Array=from.get("hand_axes",to.hand_axes)
	if from_feet.size()!=2:
		from_feet=to.foot_yaws
	if from_poles.size()!=2:
		from_poles=to.arm_poles
	if from_axes.size()!=2:
		from_axes=to.hand_axes
	for i in range(2):
		g.foot_yaws[i]=lerp_angle(float(from_feet[i]),float(to.foot_yaws[i]),w)
		g.arm_poles[i]=Vector3(from_poles[i]).lerp(Vector3(to.arm_poles[i]),w)
		var axis:=Vector3(from_axes[i]).lerp(Vector3(to.hand_axes[i]),w)
		g.hand_axes[i]=axis.normalized() if axis.length_squared()>0.0001 else to.hand_axes[i]
		var palms: Array=from.get("hand_palms",to.hand_palms)
		if palms.size()!=2:
			palms=to.hand_palms
		var palm:=Vector3(palms[i]).lerp(Vector3(to.hand_palms[i]),w)
		g.hand_palms[i]=palm.normalized() if palm.length_squared()>0.0001 else to.hand_palms[i]
	return g
