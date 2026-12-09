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
	check(Collision.contact_fraction(Vector3.ZERO,Vector3(0.5,0,-0.5),Vector3(0,0,-1.0))<0.0,"Glancing contact is not treated as a head-on charge")

	var equal:=Collision.resolve(75.0,35.0,75.0,35.0,3.9,1.0)
	check(equal.result=="defender_falls","A full-speed head-on run knocks down an equally built stationary character")
	var stronger_defender:=Collision.resolve(55.0,32.0,110.0,60.0,3.9,1.0)
	check(stronger_defender.result=="attacker_falls","A much heavier and stronger defender can knock down the charging player")
	var light_bump:=Collision.resolve(75.0,35.0,75.0,35.0,2.6,1.0)
	check(light_bump.result=="block","A normal shoulder bump never causes a ragdoll fall")
	var glancing:=Collision.resolve(90.0,70.0,60.0,35.0,3.9,0.45)
	check(glancing.result=="block","A fast glancing shoulder brush never causes a ragdoll fall")
	print("Character collision failures=",failures)
	quit(0 if failures==0 else 1)
