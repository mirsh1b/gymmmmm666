extends RefCounted
# Swept anatomical capsules on the actual rendered skeleton, not root range.
const F = preload("res://combat_fighter.gd")
const FIST_RADIUS = 0.065
const EPS = 0.0004
const MIN_SWING_SPEED = 0.24

static func joint(model,index: int) -> Vector3:
	return model.rig.to_global(model.rig.get_bone_pose_position(index))

static func fist(model,side: int) -> Vector3:
	var wrist:=joint(model,4+side*6)
	var knuckles:=Vector3.ZERO
	for digit in range(1,5):
		knuckles+=joint(model,14+side*15+digit*3+1)*0.25
	return wrist.lerp(knuckles,0.72)

static func capsule(a: Vector3,b: Vector3,r: float,zone: String,guard: bool=false) -> Dictionary:
	return {"a":a,"b":b,"r":r,"zone":zone,"guard":guard}

static func snapshot(actor: Node3D,guarding: bool) -> Dictionary:
	var model=actor.anatomical_model
	# The old pose can still be raising its hands. Do not grant a block
	# before the animated guard has actually arrived.
	guarding=guarding and float(actor.get_meta("boxing_guard_weight",0.0))>=0.45
	if not is_instance_valid(model) or not model.loaded or not is_instance_valid(model.rig):
		return {}
	var hip:=joint(model,0)
	var chest:=joint(model,1)
	var head_up: Vector3=model.rig.get_bone_pose_rotation(1)*Vector3.UP
	head_up=(model.rig.global_basis*head_up).normalized()
	var left:=joint(model,2)
	var right:=joint(model,8)
	var width:=left.distance_to(right)
	var hands: Array=[fist(model,0),fist(model,1)]
	var shapes: Array=[]
	shapes.append(capsule(chest+head_up*0.16,chest+head_up*0.24,0.116,"head"))
	shapes.append(capsule(chest+head_up*0.035,chest+head_up*0.13,0.075,"neck"))
	shapes.append(capsule(left.lerp(right,0.14),right.lerp(left,0.14),0.105+width*0.075,"chest"))
	shapes.append(capsule(hip.lerp(chest,0.25),hip.lerp(chest,0.84),0.125+width*0.08,"body"))
	shapes.append(capsule(joint(model,5),joint(model,11),0.105,"hips"))
	for side in range(2):
		var n:=2+side*6
		var elbow:=joint(model,n+1)
		var wrist:=joint(model,n+2)
		var radius:=0.048+width*0.035
		shapes.append(capsule(joint(model,n),elbow,radius+0.013,"arm"))
		shapes.append(capsule(elbow,wrist,radius,"guard" if guarding else "arm",guarding))
		shapes.append(capsule(wrist,hands[side],FIST_RADIUS,"guard" if guarding else "arm",guarding))
	return {"origin":actor.global_position,"fists":hands,"shapes":shapes}

static func closest(p: Vector3,a: Vector3,b: Vector3) -> Vector3:
	var delta:=b-a
	return a+delta*clampf((p-a).dot(delta)/maxf(delta.length_squared(),0.0000001),0.0,1.0)

# Conservative advancement with a relative endpoint speed bound.
static func sweep(p0: Vector3,p1: Vector3,a0: Vector3,a1: Vector3,b0: Vector3,b1: Vector3,radius: float) -> Dictionary:
	var velocity:=p1-p0
	var bound:=maxf((velocity-(a1-a0)).length(),(velocity-(b1-b0)).length())
	var t:=0.0
	for iteration in range(64):
		var p:=p0.lerp(p1,t)
		var q:=closest(p,a0.lerp(a1,t),b0.lerp(b1,t))
		var delta:=p-q
		var d:=delta.length()
		if d<=radius+EPS:
			var normal:=delta.normalized()
			if normal.length_squared()<0.001:
				normal=-velocity.normalized()
			return {"t":t,"point":p-normal*FIST_RADIUS,"center":p,"normal":normal}
		if bound<=0.000001:
			return {}
		t+=maxf((d-radius-EPS*0.5)/bound,0.000001)
		if t>1.0:
			return {}
	return {}

static func active_window(action: int,contact: float,duration: float) -> Vector2:
	if action==F.FINISH:
		return Vector2(contact-duration*0.045,contact+duration*0.045)
	return Vector2(contact*0.57,contact+(duration-contact)*0.21)

static func query(before: Dictionary,after: Dictionary,def_before: Dictionary,def_after: Dictionary,side: int,action: int,age0: float,age1: float,contact: float,duration: float,dt: float) -> Dictionary:
	if before.is_empty() or after.is_empty() or def_before.is_empty() or def_after.is_empty() or dt<=0.0 or age1<=age0:
		return {}
	var window:=active_window(action,contact,duration)
	if age1<window.x or age0>window.y:
		return {}
	var lo:=clampf((window.x-age0)/(age1-age0),0.0,1.0)
	var hi:=clampf((window.y-age0)/(age1-age0),0.0,1.0)
	if hi<=lo:
		return {}
	var first: Vector3=before.fists[side]
	var last: Vector3=after.fists[side]
	var arm_travel:=last-first-(Vector3(after.origin)-Vector3(before.origin))
	if arm_travel.length()/dt<MIN_SWING_SPEED:
		return {}
	var p0:=first.lerp(last,lo)
	var p1:=first.lerp(last,hi)
	var best: Dictionary={}
	for i in range(def_after.shapes.size()):
		var end: Dictionary=def_after.shapes[i]
		var start: Dictionary=def_before.shapes[i]
		var a0:=Vector3(start.a).lerp(Vector3(end.a),lo)
		var a1:=Vector3(start.a).lerp(Vector3(end.a),hi)
		var b0:=Vector3(start.b).lerp(Vector3(end.b),lo)
		var b1:=Vector3(start.b).lerp(Vector3(end.b),hi)
		var radius:=FIST_RADIUS+maxf(float(start.r),float(end.r))
		# Broad phase over the entire interval, including target motion.
		var low:=a0.min(a1).min(b0).min(b1)-Vector3.ONE*radius
		var high:=a0.max(a1).max(b0).max(b1)+Vector3.ONE*radius
		var p_low:=p0.min(p1)
		var p_high:=p0.max(p1)
		if p_high.x<low.x or p_low.x>high.x or p_high.y<low.y or p_low.y>high.y or p_high.z<low.z or p_low.z>high.z:
			continue
		var found:=sweep(p0,p1,a0,a1,b0,b1,radius)
		if found.is_empty():
			continue
		var normal: Vector3=found.normal
		var relative: Vector3=(p1-p0)-(closest(p1,a1,b1)-closest(p0,a0,b0))
		if float(found.t)<=0.00001 and relative.dot(normal)>=-0.0001:
			continue
		found.t=lerpf(lo,hi,float(found.t))
		found.zone=end.zone
		found.guard=bool(start.guard) if float(found.t)<0.5 else bool(end.guard)
		found.direction=arm_travel.normalized()
		found.side=side
		found.speed=arm_travel.length()/dt
		if best.is_empty() or float(found.t)<float(best.t)-0.002 or (absf(float(found.t)-float(best.t))<=0.002 and bool(found.guard) and not bool(best.guard)):
			best=found
	return best

static func action_info(fighter) -> Dictionary:
	if fighter.state not in [F.QUICK,F.HEAVY,F.FINISH] or fighter.physical_resolved:
		return {}
	return {"action":fighter.state,"age":fighter.age,"contact":fighter.contact,"duration":fighter.duration,"mask":fighter.physical_hits,"side":0 if fighter.state==F.QUICK and fighter.side<0 else 1}

static func contacts(info: Dictionary,old: Dictionary,current: Dictionary,target_old: Dictionary,target: Dictionary,dt: float) -> Array:
	var result: Array=[]
	if info.is_empty():
		return result
	var action:=int(info.action)
	var count:=F.FINISH_CUES.size() if action==F.FINISH else 1
	for i in range(count):
		if (int(info.mask)&(1<<i))!=0:
			continue
		var cue:=float(info.duration)*float(F.FINISH_CUES[i]) if action==F.FINISH else float(info.contact)
		var side:=1-i%2 if action==F.FINISH else int(info.side)
		var found:=query(old,current,target_old,target,side,action,float(info.age),float(info.age)+dt,cue,float(info.duration),dt)
		if not found.is_empty():
			found.index=i
			result.append(found)
	return result
