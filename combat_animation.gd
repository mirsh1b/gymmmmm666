extends RefCounted
const Fighter = preload("res://combat_fighter.gd")
const Knockout = preload("res://combat_knockout.gd")

# Uses the existing procedural skeleton and all six muscle morph channels.
# No changes to the walk/exercise animator are required.
static func targets(fighter, clock: float, movement: float) -> Dictionary:
	var b := sin(clock*3.1)*0.012
	var phase := clock*8.0
	var stride := clampf(movement/2.5,0.0,1.0)*0.11 if fighter.state in [Fighter.IDLE,Fighter.DODGE] else 0.0
	var p: Dictionary = {
		"hip":Vector3(0,0.90+b,0.025),
		"shoulder":Vector3(0,1.36+b,-0.05),
		"head":Vector3(0,1.63+b,-0.075),
		"knees":[Vector3(-0.15,0.49,-0.16+sin(phase)*stride),Vector3(0.15,0.49,0.07-sin(phase)*stride)],
		"ankles":[Vector3(-0.17,0.085+maxf(0.0,sin(phase))*stride*0.30,-0.20+sin(phase)*stride),Vector3(0.17,0.085+maxf(0.0,-sin(phase))*stride*0.30,0.16-sin(phase)*stride)],
		"hands":[Vector3(-0.155,1.48+b,-0.30),Vector3(0.155,1.46+b,-0.255)],
		"pitch":[0.0,-0.08],"twist":-0.10,
		"gait":{"pelvis_yaw":-0.10,"pelvis_roll":0.0,"foot_yaws":[0.08,-0.30],
		"arm_poles":[Vector3(-0.28,-0.92,0.34),Vector3(0.28,-0.92,0.34)],
		"hand_axes":[Vector3(0,0.84,-0.54).normalized(),Vector3(0,0.84,-0.54).normalized()],
		"curl":0.98,"head_yaw":0.0}}
	var gait: Dictionary=p.gait
	if fighter.guarding:
		p.hands = [Vector3(-0.13,1.53,-0.27),Vector3(0.13,1.53,-0.27)]
		p.head.y -= 0.045
	if fighter.state in [Fighter.QUICK,Fighter.HEAVY]:
		var heavy: bool=fighter.state==Fighter.HEAVY
		var t := clampf(fighter.age/maxf(fighter.duration,0.01),0.0,1.0)
		var c: float = clampf(fighter.contact/maxf(fighter.duration,0.01),0.08,0.82)
		var load_end := c*(0.54 if heavy else 0.38)
		var release := minf(1.0,c+(1.0-c)*0.14)
		var extension := smoothstep(load_end,c,t)*(1.0-smoothstep(release,1.0,t))
		var windup := smoothstep(0.0,load_end,t)*(1.0-smoothstep(load_end,c,t))
		var follow := smoothstep(c,release,t)*(1.0-smoothstep(release,1.0,t))
		var side := float(fighter.side)
		var index := 0 if side<0.0 else 1
		var other := 1-index
		p.twist=float(p.twist)*(1.0-extension)+side*((0.72 if heavy else 0.42)*extension-(0.43 if heavy else 0.13)*windup)
		gait.pelvis_yaw=-0.10+side*((0.42 if heavy else 0.19)*extension-0.23*windup)
		gait.pelvis_roll=side*(0.045*windup-0.065*extension)
		p.hip+=Vector3(side*(0.035*windup-0.045*extension),-0.035*windup-0.025*extension,0.065*windup-(0.105 if heavy else 0.055)*extension)
		p.shoulder+=Vector3(side*(0.075*windup-0.055*extension),-0.055*windup+0.025*extension,0.065*windup-(0.175 if heavy else 0.115)*extension)
		p.head+=Vector3(side*(0.045*windup-0.055*extension),-0.05*windup-0.018*extension,0.035*windup-0.085*extension)
		var ready: Vector3=p.hands[index]
		var chamber := Vector3(side*(0.32 if heavy else 0.22),1.35,0.055 if heavy else -0.12)
		var impact := Vector3(side*(0.035 if heavy else 0.085),1.45 if heavy else 1.49,-0.79 if heavy else -0.70)
		var end := impact+Vector3(-side*(0.19 if heavy else 0.025),-0.055,0.035)
		p.hands[index]=ready.lerp(chamber,windup).lerp(impact.lerp(end,follow),extension)
		p.hands[other]=Vector3(p.hands[other]).lerp(Vector3(-side*0.15,1.53,-0.24),maxf(windup,extension))
		gait.arm_poles[index]=Vector3(side*0.28,-0.92,0.34).lerp(Vector3(side*(0.92 if heavy else 0.38),-0.43,0.22),maxf(windup,extension))
		gait.hand_axes[index]=Vector3(gait.hand_axes[index]).lerp(Vector3(-side*0.18,-0.06,-0.98),extension).normalized()
		gait.foot_yaws[1]=float(gait.foot_yaws[1])+0.44*extension-0.12*windup
		gait.foot_yaws[0]=float(gait.foot_yaws[0])+0.14*side*extension
		p.pitch[1]=-0.08-0.34*extension
		p.ankles[1]=Vector3(p.ankles[1])+Vector3(0,0.035*extension,-0.025*extension)
		p.knees[0]=Vector3(p.knees[0])+Vector3(-0.025*extension,-0.025*extension,-0.07*extension)
		p.knees[1]=Vector3(p.knees[1])+Vector3(0.035*extension,-0.025*windup,-0.055*extension)
	elif fighter.state==Fighter.DODGE:
		var dip := sin(PI*clampf(fighter.age/maxf(fighter.duration,0.01),0.0,1.0))
		p.hip.y -= 0.11*dip
		p.shoulder.y -= 0.15*dip
		p.head.y -= 0.18*dip
		p.head.x += 0.12*dip
	elif fighter.state==Fighter.STAGGER:
		var recoil := sin(PI*clampf(fighter.age/maxf(fighter.duration,0.01),0.0,1.0))
		p.shoulder.z += 0.18*recoil
		p.head.z += 0.24*recoil
		p.hands[0]=Vector3(p.hands[0]).lerp(Vector3(-0.23,1.21,-0.14),recoil)
		p.hands[1]=Vector3(p.hands[1]).lerp(Vector3(0.23,1.24,-0.14),recoil)
	return p

static func blend_gait(from: Dictionary,to: Dictionary,w: float) -> Dictionary:
	var g := to.duplicate(true)
	if from.is_empty():
		g.curl=lerpf(0.14,float(to.curl),w)
		return g
	for key in ["pelvis_yaw","pelvis_roll","head_yaw","curl"]:
		g[key]=lerpf(float(from.get(key,to[key])),float(to[key]),w)
	for i in range(2):
		g.foot_yaws[i]=lerp_angle(float(from.foot_yaws[i]),float(to.foot_yaws[i]),w)
		g.arm_poles[i]=Vector3(from.arm_poles[i]).lerp(Vector3(to.arm_poles[i]),w)
		var axis := Vector3(from.hand_axes[i]).lerp(Vector3(to.hand_axes[i]),w)
		g.hand_axes[i]=axis.normalized() if axis.length_squared()>0.0001 else to.hand_axes[i]
	return g

static func pose(actor, fighter, muscles: Array, clock: float, movement: float, dt: float, blend: float, fall: float) -> void:
	if fighter.state==Fighter.KO:
		if actor.has_meta("combat_pose_state"):
			actor.remove_meta("combat_pose_state")
		Knockout.pose(actor,fighter,muscles,fall)
		return
	var entering: bool=actor.motion_mode!=-4
	var key: int=int(fighter.state)*2+int(fighter.guarding)
	if entering or int(actor.get_meta("combat_pose_state",-1))!=key:
		actor.set_meta("combat_pose_state",key)
		actor.set_meta("combat_pose_from",actor.last_pose.duplicate(true))
		actor.set_meta("combat_pose_time",0.0)
	actor.motion_mode=-4
	var target := targets(fighter,clock,movement)
	var elapsed: float=float(actor.get_meta("combat_pose_time",0.0))+maxf(dt,0.0)
	actor.set_meta("combat_pose_time",elapsed)
	# Blend state transitions only; don't delay impact with a per-frame filter.
	var transition := 0.16 if entering else 0.065
	if elapsed<transition:
		var start: Dictionary=actor.get_meta("combat_pose_from",{})
		var w := smoothstep(0.0,transition,elapsed)*clampf(blend,0.0,1.0)
		var gait := blend_gait(start.get("gait",{}),target.gait,w)
		target=actor.blend_targets(start,target,w)
		target.gait=gait
	actor.draw_targets(target,muscles,-1,0,0.0)
	actor.show_weights(-1,0.0,Vector3.ZERO,Vector3.ZERO,false)
