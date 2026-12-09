extends SceneTree
const Collision=preload("res://character_collision.gd")
var failures:=0

func check(ok: bool,message: String) -> void:
	if not ok:
		failures+=1
		push_error(message)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	check(Collision.should_block_approach(1.0,0.50),"Approaching resident is blocked")
	check(not Collision.should_block_approach(0.50,0.80),"Moving away from resident is always allowed")
	check(not Collision.should_block_approach(1.0,0.80),"Clearance outside the contact radius stays open")

	var fraction:=Collision.contact_fraction(Vector3.ZERO,Vector3(0,0,-0.5),Vector3(0,0,-1.0))
	check(fraction>=0.0 and fraction<=1.0 and is_equal_approx(fraction,0.48),"Swept contact finds the first body-shell crossing")
	check(Collision.contact_fraction(Vector3.ZERO,Vector3(0,0,0.5),Vector3(0,0,-1.0))<0.0,"Moving away cannot create an impact")
	var moving_into:=Collision.contact_fraction(Vector3.ZERO,Vector3.ZERO,Vector3(0,0,-1.0),Collision.CONTACT_RADIUS,Vector3.BACK*0.5)
	check(moving_into>=0.0 and is_equal_approx(moving_into,0.48),"A moving resident can hit a stationary player")
	var moving_away:=Collision.contact_fraction(Vector3.ZERO,Vector3.ZERO,Vector3(0,0,-1.0),Collision.CONTACT_RADIUS,Vector3.FORWARD*0.5)
	check(moving_away<0.0,"A resident moving away cannot create a collision")
	var glancing_contact:=Collision.contact_fraction(Vector3.ZERO,Vector3(0.5,0,-0.5),Vector3(0,0,-1.0))
	check(glancing_contact>=0.0,"A glancing shoulder contact still has a physical sweep")

	var equal:=Collision.resolve(75.0,35.0,75.0,35.0,3.9,1.0)
	check(equal.result=="defender_falls","A full-speed head-on run knocks down an equally built stationary character")
	var stronger_defender:=Collision.resolve(55.0,32.0,110.0,60.0,3.9,1.0)
	check(stronger_defender.result=="attacker_falls","A much heavier and stronger defender can knock down the charging player")
	var light_bump:=Collision.resolve(75.0,35.0,75.0,35.0,2.6,1.0)
	check(light_bump.result=="block","A normal shoulder bump never causes a ragdoll fall")
	check(float(light_bump.attacker_recoil)>0.0 and float(light_bump.defender_recoil)>0.0,"Light contact transfers a small physical impulse")
	var glancing:=Collision.resolve(90.0,70.0,60.0,35.0,3.9,0.45)
	check(glancing.result=="block","A fast glancing shoulder brush never causes a ragdoll fall")
	var glancing_motion:=Collision.resolve_motion(90.0,70.0,60.0,35.0,Vector3.FORWARD*2.6,Vector3.ZERO,Vector3.FORWARD,0.45)
	check(glancing_motion.result=="block" and float(glancing_motion.attacker_recoil)>0.0,"Glancing contact nudges but cannot knock down")

	var normal:=Vector3.FORWARD
	var charge:=Vector3.FORWARD*3.9
	var equal_head_on:=Collision.resolve_motion(75.0,35.0,75.0,35.0,charge,Vector3.BACK*3.9,normal,1.0)
	check(equal_head_on.result=="block","Equal opposing momentum rebounds instead of causing a random fall")
	check(float(equal_head_on.attacker_recoil)>0.1 and float(equal_head_on.defender_recoil)>0.1,"Both bodies receive a mass-weighted rebound")
	var slower_charge:=Collision.resolve_motion(75.0,35.0,75.0,35.0,charge,Vector3.BACK*2.0,normal,1.0)
	check(slower_charge.result=="block","A moving defender contributes counter-momentum")
	var target_escaping:=Collision.resolve_motion(75.0,35.0,75.0,35.0,charge,Vector3.FORWARD*2.0,normal,1.0)
	check(target_escaping.result=="block" and float(target_escaping.closing_speed)<Collision.MIN_IMPACT_SPEED,"A fleeing target reduces relative impact speed")
	var resident_charge:=Collision.resolve_motion(75.0,35.0,75.0,35.0,Vector3.ZERO,Vector3.BACK*3.9,normal,1.0)
	check(resident_charge.result=="attacker_falls","A moving heavier target can knock down a stationary player")
	print("Character collision failures=",failures)
	quit(0 if failures==0 else 1)
