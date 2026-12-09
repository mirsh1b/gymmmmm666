extends RefCounted

const CONTACT_RADIUS := 0.76
const MIN_CONTACT_SPEED := 0.65
const MIN_IMPACT_SPEED := 3.25
const MIN_BUMP_DOT := 0.35
const MIN_HEAD_ON_DOT := 0.72
const RESISTANCE_SPEED := 3.10
const FALL_RATIO := 1.12
const ATTACKER_FALL_RATIO := 0.82
const BUMP_RESTITUTION := 0.42
const MAX_BUMP_SPEED := 1.05

static func should_block_approach(current_distance_squared: float,candidate_distance_squared: float,radius: float=CONTACT_RADIUS) -> bool:
	return candidate_distance_squared<radius*radius and candidate_distance_squared+0.000001<current_distance_squared

static func contact_fraction(start: Vector3,displacement: Vector3,target: Vector3,radius: float=CONTACT_RADIUS,target_displacement: Vector3=Vector3.ZERO) -> float:
	var offset:=Vector2(start.x-target.x,start.z-target.z)
	var relative:=displacement-target_displacement
	var travel:=Vector2(relative.x,relative.z)
	var travel_sq:=travel.length_squared()
	if travel_sq<0.000001:
		return -1.0
	var closing:=(-offset).normalized().dot(travel.normalized()) if offset.length_squared()>0.000001 else 0.0
	if closing<MIN_BUMP_DOT:
		return -1.0
	var radius_sq:=radius*radius
	var c:=offset.length_squared()-radius_sq
	# Existing deep overlap is recovery, not a fresh impact. A character can
	# always step away without being repeatedly knocked down.
	if c<=0.0:
		return 0.0 if c>=-0.10 else -1.0
	var b:=2.0*offset.dot(travel)
	var discriminant:=b*b-4.0*travel_sq*c
	if discriminant<0.0:
		return -1.0
	var fraction:=(-b-sqrt(discriminant))/(2.0*travel_sq)
	return fraction if fraction>=0.0 and fraction<=1.0 else -1.0

static func body_rating(mass: float,power: float) -> float:
	var clean_mass:=clampf(mass,30.0,300.0)
	var clean_power:=clampf(power,1.0,1000.0)
	return clean_mass*sqrt(clampf(clean_power/35.0,0.65,1.80))

# The normal points from the charging character to the character being struck.
# Both velocities matter: equal head-on momentum rebounds, while a stationary
# target absorbs the full charge and a fleeing target reduces relative speed.
static func resolve_motion(attacker_mass: float,attacker_power: float,defender_mass: float,defender_power: float,attacker_velocity: Vector3,defender_velocity: Vector3,normal: Vector3,approach_dot: float=1.0) -> Dictionary:
	var n:=Vector3(normal.x,0.0,normal.z).normalized()
	if n.length_squared()<0.0001 or not attacker_velocity.is_finite() or not defender_velocity.is_finite():
		return {"result":"block","ratio":0.0,"heavy":false,"closing_speed":0.0,"attacker_recoil":0.0,"defender_recoil":0.0}
	var a_speed:=maxf(0.0,attacker_velocity.dot(n))
	var d_speed:=maxf(0.0,-defender_velocity.dot(n))
	var d_away:=maxf(0.0,defender_velocity.dot(n))
	var closing_speed:=maxf(0.0,a_speed+d_speed-d_away)
	var attacker:=body_rating(attacker_mass,attacker_power)
	var defender:=body_rating(defender_mass,defender_power)
	var net_drive:=attacker*a_speed-defender*d_speed
	var ratio:=net_drive/maxf(1.0,defender*RESISTANCE_SPEED)
	var balanced:=absf(net_drive)<=minf(attacker,defender)*closing_speed*0.12
	var result: String="block"
	var heavy:=false
	if closing_speed>=MIN_IMPACT_SPEED and approach_dot>=MIN_HEAD_ON_DOT and not balanced:
		if ratio>=FALL_RATIO:
			result="defender_falls"
			heavy=ratio>=1.55
		elif ratio<=-ATTACKER_FALL_RATIO or (attacker<=defender*ATTACKER_FALL_RATIO and ratio<=ATTACKER_FALL_RATIO):
			result="attacker_falls"
			heavy=ratio<=-1.55 or attacker<=defender*0.62
	var a_mass:=clampf(attacker_mass,30.0,300.0)
	var d_mass:=clampf(defender_mass,30.0,300.0)
	var effective_mass:=a_mass*d_mass/maxf(a_mass+d_mass,1.0)
	var impulse:=effective_mass*closing_speed*BUMP_RESTITUTION
	var attacker_recoil:=clampf(impulse/a_mass,0.0,MAX_BUMP_SPEED)
	var defender_recoil:=clampf(impulse/d_mass,0.0,MAX_BUMP_SPEED)
	if approach_dot<MIN_BUMP_DOT or closing_speed<MIN_CONTACT_SPEED:
		attacker_recoil=0.0
		defender_recoil=0.0
	return {
		"result":result,"ratio":ratio,"heavy":heavy,"closing_speed":closing_speed,
		"attacker_recoil":attacker_recoil,"defender_recoil":defender_recoil
	}

static func resolve(attacker_mass: float,attacker_power: float,defender_mass: float,defender_power: float,speed: float,approach_dot: float=1.0) -> Dictionary:
	return resolve_motion(attacker_mass,attacker_power,defender_mass,defender_power,Vector3.FORWARD*maxf(0.0,speed),Vector3.ZERO,Vector3.FORWARD,approach_dot)
