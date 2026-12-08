extends RefCounted
const Fighter = preload("res://combat_fighter.gd")
const Knockout = preload("res://combat_knockout.gd")

# Uses the existing procedural skeleton and all six muscle morph channels.
# No changes to the walk/exercise animator are required.
static func pose(actor, fighter, muscles: Array, clock: float, movement: float, dt: float, blend: float, fall: float) -> void:
	if fighter.state==Fighter.KO:
		Knockout.pose(actor,fighter,muscles,fall)
		return
	actor.motion_mode = -4
	var b := sin(clock*3.1)*0.012
	var phase := clock*8.0
	var stride := clampf(movement/2.5,0.0,1.0)*0.12
	var p: Dictionary = {
		"hip":Vector3(0,0.90+b,0.025),
		"shoulder":Vector3(0,1.36+b,-0.05),
		"head":Vector3(0,1.63+b,-0.075),
		"knees":[Vector3(-0.15,0.49,-0.16+sin(phase)*stride),Vector3(0.15,0.49,0.07-sin(phase)*stride)],
		"ankles":[Vector3(-0.17,0.085+maxf(0.0,sin(phase))*stride*0.30,-0.20+sin(phase)*stride),Vector3(0.17,0.085+maxf(0.0,-sin(phase))*stride*0.30,0.16-sin(phase)*stride)],
		"hands":[Vector3(-0.16,1.40+b,-0.29),Vector3(0.16,1.36+b,-0.29)],
		"pitch":[0.0,0.0],"twist":-0.10}
	if fighter.guarding:
		p.hands = [Vector3(-0.13,1.53,-0.27),Vector3(0.13,1.53,-0.27)]
		p.head.y -= 0.045
	if fighter.state in [Fighter.QUICK,Fighter.HEAVY]:
		var t := clampf(fighter.age/maxf(fighter.duration,0.01),0.0,1.0)
		var c: float = fighter.contact/maxf(fighter.duration,0.01)
		var extension := smoothstep(c*0.48,c,t)*(1.0-smoothstep(c,minf(1.0,c+0.44),t))
		var windup := sin(PI*clampf(t/maxf(c*0.48,0.01),0.0,1.0))
		var side := float(fighter.side)
		var index := 0 if side<0.0 else 1
		p.twist = side*(extension*0.32-windup*0.20)
		p.shoulder.z -= extension*0.11
		p.hip.z -= extension*0.035
		p.hands[index] = Vector3(side*(0.16-0.10*extension+0.08*windup),1.37+0.05*extension,-0.29-0.32*extension+0.12*windup)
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
		p.hands = [Vector3(-0.23,1.21,-0.14),Vector3(0.23,1.24,-0.14)]
	var target: Dictionary = actor.blend_targets(actor.last_pose,p,clampf(1.0-exp(-dt*24.0),0.0,1.0)*blend)
	actor.draw_targets(target,muscles,-1,0,0.0)
	actor.show_weights(-1,0.0,Vector3.ZERO,Vector3.ZERO,false)
