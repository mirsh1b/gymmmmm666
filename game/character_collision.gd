extends RefCounted
# Shared, deterministic character-contact rules. Gameplay and regression tests
# use the same sweep, clearance and momentum thresholds.
const CONTACT_RADIUS := 0.76
const MIN_IMPACT_SPEED := 3.25
const MIN_HEAD_ON_DOT := 0.72
const RESISTANCE_SPEED := 3.10
const FALL_RATIO := 1.12
const ATTACKER_FALL_RATIO := 0.82

static func should_block_approach(current_distance_squared: float,candidate_distance_squared: float,radius: float=CONTACT_RADIUS) -> bool:
	# Stop only movement that closes the gap. A character must always be able
	# to back away after a spawn overlap or a shoulder-to-shoulder contact.
	return candidate_distance_squared<radius*radius and candidate_distance_squared+0.000001<current_distance_squared

static func contact_fraction(start: Vector3,displacement: Vector3,target: Vector3,radius: float=CONTACT_RADIUS) -> float:
	var offset:=Vector2(start.x-target.x,start.z-target.z)
	var travel:=Vector2(displacement.x,displacement.z)
	var travel_sq:=travel.length_squared()
	if travel_sq<0.000001:
		return -1.0
	var closing:=(-offset).normalized().dot(travel.normalized()) if offset.length_squared()>0.000001 else 0.0
	if closing<MIN_HEAD_ON_DOT:
		return -1.0
	var radius_sq:=radius*radius
	var c:=offset.length_squared()-radius_sq
	# A player who is already deeply inside another body must not trigger a
	# fresh knockdown just by moving. At the contact shell, a sprint may land.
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

static func resolve(attacker_mass: float,attacker_power: float,defender_mass: float,defender_power: float,speed: float,approach_dot: float=1.0) -> Dictionary:
	if speed<MIN_IMPACT_SPEED or approach_dot<MIN_HEAD_ON_DOT:
		return {"result":"block","ratio":0.0,"heavy":false}
	var attacker:=body_rating(attacker_mass,attacker_power)
	var defender:=body_rating(defender_mass,defender_power)
	var ratio:=attacker*speed/maxf(1.0,defender*RESISTANCE_SPEED)
	if ratio>=FALL_RATIO:
		return {"result":"defender_falls","ratio":ratio,"heavy":ratio>=1.55}
	if ratio<=ATTACKER_FALL_RATIO:
		return {"result":"attacker_falls","ratio":ratio,"heavy":ratio<=0.62}
	return {"result":"block","ratio":ratio,"heavy":false}
