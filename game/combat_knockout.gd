extends RefCounted
# Combat-specific keyed collapse, independent of exercise fall and locomotion.
# Local +Z is behind the fighter. Each key maintains a bent, asymmetric body.
const DURATION = 1.32
const LANDING = 0.76

static func key(hip: Vector3, shoulder: Vector3, head: Vector3, knees: Array, ankles: Array, hands: Array, twist: float, pitch: Array) -> Dictionary:
	return {"hip":hip,"shoulder":shoulder,"head":head,"knees":knees,"ankles":ankles,"hands":hands,"twist":twist,"pitch":pitch}

static func mirrored(p: Dictionary, side: float) -> Dictionary:
	if side>0.0:
		return p
	for k in ["hip","shoulder","head"]:
		var v: Vector3 = p[k]
		v.x = -v.x
		p[k] = v
	for k in ["knees","ankles","hands"]:
		var a: Vector3 = p[k][1]
		var b: Vector3 = p[k][0]
		a.x = -a.x
		b.x = -b.x
		p[k] = [a,b]
	p.twist = -float(p.twist)
	p.pitch.reverse()
	return p

static func targets(actor, fighter, elapsed: float) -> Dictionary:
	var source: Dictionary = fighter.ko_source
	if source.is_empty():
		source = actor.standing_targets()
	var side: float = fighter.ko_side
	var heavy: bool = fighter.ko_heavy
	var recoil := mirrored(key(Vector3(0.025,0.87,0.11),Vector3(0.10,1.31,0.18),Vector3(0.16,1.53,0.29),[Vector3(-0.15,0.48,-0.13),Vector3(0.20,0.43,0.22)],[Vector3(-0.17,0.085,-0.20),Vector3(0.23,0.09,0.31)],[Vector3(-0.30,1.23,-0.06),Vector3(0.37,1.12,0.12)],0.22,[0.0,-0.14]),side)
	var buckle := mirrored(key(Vector3(0.10,0.57,0.13),Vector3(0.17,0.97,0.31),Vector3(0.20,1.15,0.42),[Vector3(-0.15,0.40,-0.19),Vector3(0.26,0.31,0.36)],[Vector3(-0.18,0.085,-0.33),Vector3(0.28,0.085,0.37)],[Vector3(-0.32,0.77,-0.04),Vector3(0.49,0.65,0.38)],0.35,[0.02,-0.20]),side)
	var descend := mirrored(key(Vector3(0.13,0.24,0.14),Vector3(0.23,0.47,0.53),Vector3(0.31,0.58,0.77),[Vector3(-0.15,0.31,-0.21),Vector3(0.33,0.28,-0.02)],[Vector3(-0.22,0.09,-0.58),Vector3(0.38,0.10,-0.38)],[Vector3(-0.29,0.21,0.27),Vector3(0.61,0.25,0.45)],0.40,[0.10,0.28]),side)
	var landed := mirrored(key(Vector3(0.14,0.16,0.16),Vector3(0.25,0.18,0.61),Vector3(0.32,0.15,0.84),[Vector3(-0.12,0.20,-0.27),Vector3(0.35,0.25,-0.16)],[Vector3(-0.22,0.075,-0.68),Vector3(0.42,0.08,-0.51)],[Vector3(-0.31,0.11,0.27),Vector3(0.62,0.13,0.57)],0.34,[0.22,0.36]),side)
	var settle := mirrored(key(Vector3(0.14,0.15,0.17),Vector3(0.25,0.19,0.62),Vector3(0.33,0.16,0.85),[Vector3(-0.13,0.13,-0.28),Vector3(0.37,0.20,-0.19)],[Vector3(-0.23,0.075,-0.70),Vector3(0.44,0.075,-0.56)],[Vector3(-0.35,0.10,0.29),Vector3(0.62,0.11,0.58)],0.29,[0.29,0.40]),side)
	if not heavy:
		# A lighter knockout buckles sideways instead of copying the big
		# backward collapse. Keep the same landing cue and mirror the side.
		for frame in [buckle,descend,landed,settle]:
			var amount: float=1.0-smoothstep(0.15,0.65,float(frame.hip.y))
			frame.hip.x+=side*0.13*amount
			frame.shoulder.x+=side*0.29*amount
			frame.shoulder.z-=0.14*amount
			frame.head.x+=side*0.36*amount
			frame.head.z-=0.18*amount
			frame.twist+=side*0.38*amount
			var bracing: int=1 if side>0.0 else 0
			frame.hands[bracing]=Vector3(frame.hands[bracing])+Vector3(side*0.08,-0.015,-0.10)*amount
			frame.knees[bracing]=Vector3(frame.knees[bracing])+Vector3(side*0.05,0.015,-0.02)*amount
	var t := clampf(elapsed,0.0,DURATION)
	var recoil_end := 0.14 if heavy else 0.10
	if t<recoil_end:
		return actor.blend_targets(source,recoil,smoothstep(0.0,recoil_end,t))
	if t<0.37:
		return actor.blend_targets(recoil,buckle,smoothstep(recoil_end,0.37,t))
	if t<0.58:
		return actor.blend_targets(buckle,descend,pow(clampf((t-0.37)/0.21,0.0,1.0),1.25))
	if t<LANDING:
		return actor.blend_targets(descend,landed,pow(clampf((t-0.58)/(LANDING-0.58),0.0,1.0),1.45))
	if t<0.91:
		var rebound: Dictionary = landed.duplicate(true)
		var bounce := sin(PI*clampf((t-LANDING)/0.15,0.0,1.0))*0.045
		rebound.shoulder.y += bounce
		rebound.head.y += bounce*0.7
		rebound.hands[1 if side>0.0 else 0].y += bounce*0.5
		return rebound
	return actor.blend_targets(landed,settle,smoothstep(0.91,DURATION,t))

static func pose(actor, fighter, muscles: Array, elapsed: float) -> void:
	if fighter.ko_source.is_empty():
		fighter.ko_source = actor.last_pose.duplicate(true) if not actor.last_pose.is_empty() else actor.standing_targets()
	actor.motion_mode = -5
	var p := targets(actor,fighter,elapsed)
	actor.draw_targets(p,muscles,-1,0,0.0)
	actor.show_weights(-1,0.0,Vector3.ZERO,Vector3.ZERO,false)
