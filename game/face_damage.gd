extends RefCounted
# Four anatomical zones (left brow/cheek, right brow/cheek, nose, lips).
# Two layers: bruising and surface blood. No geometry changes or wounds.
const SIZE=8
static func clean(raw: Variant) -> Array:
	var result: Array=[0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0]
	if raw is Array and raw.size()==SIZE:
		for i in range(SIZE):
			if (raw[i] is int or raw[i] is float) and is_finite(float(raw[i])):
				result[i]=clampf(float(raw[i]),0.0,1.0)
	return result

static func severity(raw: Array) -> float:
	var peak:=0.0
	for v in raw:
		peak=maxf(peak,float(v))
	return peak

static func recover(raw: Array,dt: float) -> Array:
	var next:=clean(raw)
	for i in range(SIZE):
		next[i]=maxf(0.0,float(next[i])-maxf(dt,0.0)*(0.0025 if i<4 else 0.006))
	return next

static func contact_region(actor: Node3D,point: Vector3) -> int:
	var model=actor.anatomical_model
	if not is_instance_valid(model) or not model.loaded:
		return 2
	var local: Vector3=model.rig.to_local(point)
	var current: Transform3D=model.rig.get_bone_global_pose(1)
	var rest: Transform3D=model.rig.get_bone_rest(1)
	var p: Vector3=rest*(current.affine_inverse()*local)
	if absf(p.x)>0.033:
		return 0 if p.x<0.0 else 1
	return 2 if p.y>1.635 else 3

static func hit(raw: Array,region: int,amount: float,outcome: String) -> Array:
	var next:=clean(raw)
	if region<0 or region>=4 or amount<=0.0 or outcome not in ["hit","down","ko","ground_hit"]:
		return next
	var force:=clampf(amount/22.0,0.1,2.0)
	next[region]=minf(1.0,float(next[region])+0.39*force)
	next[region+4]=minf(1.0,float(next[region+4])+maxf(0.0,force-0.16)*0.56)
	if outcome in ["down","ko"]:
		var minimum:=0.84 if outcome=="ko" else 0.40
		next[region]=maxf(float(next[region]),minimum+0.22)
		next[region+4]=maxf(float(next[region+4]),minimum)
		# Nearby bruises accumulate from a major facial impact, not body hits.
		var adjacent:=2 if region<2 else (0 if region==3 else 3)
		next[adjacent]=maxf(float(next[adjacent]),minimum*0.85)
		if outcome=="ko":
			next[adjacent+4]=maxf(float(next[adjacent+4]),minimum*0.58)
			# Severe impact darkens the surrounding complexion without creating wounds.
			for i in range(4):
				next[i]=maxf(float(next[i]),0.25)
	elif force>=0.9:
		var adjacent:=2 if region<2 else (0 if region==3 else 3)
		next[adjacent]=minf(1.0,float(next[adjacent])+0.07*force)
	return next

static func apply_contact(actor: Node3D,collision: Dictionary,amount: float,outcome: String) -> void:
	if str(collision.get("zone",""))!="head" or bool(collision.get("guard",false)) or outcome not in ["hit","down","ko","ground_hit"]:
		return
	var model=actor.anatomical_model
	if not is_instance_valid(model):
		return
	var region:=contact_region(actor,Vector3(collision.point))
	model.set_face_damage(hit(model.face_damage,region,amount,outcome))
