extends SceneTree
const C = preload("res://combat_contact.gd")
const F = preload("res://combat_fighter.gd")
var failures:=0
func check(ok: bool,msg: String) -> void:
	if not ok:
		failures+=1
		push_error(msg)
func sample(p: Vector3,shapes: Array) -> Dictionary:
	return {"origin":Vector3.ZERO,"fists":[p,p],"shapes":shapes}
func trace(p0: Vector3,p1: Vector3,shapes0: Array,shapes1: Array,age0: float=0.15,age1: float=0.21) -> Dictionary:
	return C.query(sample(p0,[]),sample(p1,[]),sample(Vector3.ZERO,shapes0),sample(Vector3.ZERO,shapes1),0,F.QUICK,age0,age1,0.19,0.50,age1-age0)
func _initialize() -> void:
	var torso:=C.capsule(Vector3(0,0.9,0),Vector3(0,1.5,0),0.14,"body")
	var front:=Vector3(0,1.2,-0.5)
	var back:=Vector3(0,1.2,0.5)
	var hit:=trace(front,back,[torso],[torso])
	check(not hit.is_empty() and float(hit.t)>0.0 and float(hit.t)<1.0,"Fast crossing between frames")
	check(trace(front+Vector3.RIGHT,back+Vector3.RIGHT,[torso],[torso]).is_empty(),"Root distance alone cannot hit")
	check(trace(front,back,[torso],[torso],0.0,0.05).is_empty(),"Windup never hits")
	check(trace(front,back,[torso],[torso],0.10,0.14).is_empty(),"The fist cannot damage before its authored impact key")
	check(trace(front,back,[torso],[torso],0.24,0.28).is_empty(),"The fist cannot damage after its short impact cue")
	var cue:=C.active_window(F.QUICK,0.19,0.50,1.0/60.0)
	check(cue.x>=0.178 and cue.y<=0.202 and cue.y-cue.x<=0.0241,"Quick impact window stays aligned to the authored key")
	var finish_cue:=C.active_window(F.FINISH,1.368,3.8,1.0/60.0)
	check(finish_cue.y-finish_cue.x<=0.0241,"Finisher impacts use the same precise contact tolerance")
	check(C.upright_for_separation(F.QUICK) and C.upright_for_separation(F.HEAVY) and C.upright_for_separation(F.STAGGER),"Attacking and staggered fighters remain physically separated")
	check(not C.upright_for_separation(F.DOWN) and not C.upright_for_separation(F.GETUP) and not C.upright_for_separation(F.KO) and not C.upright_for_separation(F.FINISH),"Grounded and finisher states do not receive upright separation")
	check(trace(Vector3.ZERO,Vector3.ZERO,[torso],[torso]).is_empty(),"Idle fist cannot hurt")
	var guard:=C.capsule(Vector3(0,0.9,-0.30),Vector3(0,1.5,-0.30),0.07,"guard",true)
	# Put the guard crossing inside the authored impact window, not in windup.
	var first:=trace(Vector3(0,1.2,-1.0),Vector3(0,1.2,0.4),[torso,guard],[torso,guard])
	check(not first.is_empty() and bool(first.guard),"Forearm intercepts before torso")
	var off:=C.capsule(Vector3(0.6,0.9,-0.30),Vector3(0.6,1.5,-0.30),0.07,"guard",true)
	var bypass:=trace(front,back,[torso,off],[torso,off])
	check(not bypass.is_empty() and not bool(bypass.guard),"Guard protects only its actual volume")
	var shifted:=C.capsule(Vector3(1,0.9,0),Vector3(1,1.5,0),0.14,"body")
	check(trace(front,back,[shifted],[shifted]).is_empty(),"Physical sidestep avoids contact")
	var moving:=C.capsule(Vector3(-0.5,0.9,0),Vector3(-0.5,1.5,0),0.14,"body")
	var moving2:=C.capsule(Vector3(0.5,0.9,0),Vector3(0.5,1.5,0),0.14,"body")
	check(not trace(front,back,[moving],[moving2]).is_empty(),"Moving target is swept too")
	var grazing:=C.sweep(Vector3(0.205,1.2,-1.0),Vector3(0.205,1.2,1.0),Vector3(0,0.9,0),Vector3(0,0.9,0),Vector3(0,1.5,0),Vector3(0,1.5,0),0.205)
	check(not grazing.is_empty(),"Grazing contact is not lost")
	var retreat:=trace(Vector3(0,1.2,-0.1),front,[torso],[torso])
	check(retreat.is_empty(),"Withdrawing from an existing overlap does not hit")
	var f:=F.new()
	f.configure({})
	f.begin(F.QUICK)
	check(not C.action_info(f).is_empty(),"New action can collide")
	f.physical_resolved=true
	check(C.action_info(f).is_empty(),"Resolved action cannot collide again")
	f.tick(1.0)
	f.begin(F.QUICK)
	check(not f.physical_resolved and f.physical_hits==0,"New action clears collision latch")
	var early:=guard.duplicate()
	early.guard=false
	early.guardable=true
	var late:=guard.duplicate()
	late.guardable=true
	var before:=sample(Vector3.ZERO,[torso,early])
	var after:=sample(Vector3.ZERO,[torso,late])
	before.guard_weight=0.0
	after.guard_weight=1.0
	var quick:=C.query(sample(front,[]),sample(back,[]),before,after,0,F.QUICK,0.18,0.21,0.19,0.50,0.03)
	check(not quick.is_empty() and not quick.guard,"Late guard cannot block early collision")
	check(quick.has("anchor") and quick.has("shape") and quick.has("closing_speed"),"Anatomical contact anchor")
	var volumes: Array=[torso,torso,torso,torso,torso]
	var close_body:=C.capsule(Vector3(0.1,0.9,0),Vector3(0.1,1.5,0),0.14,"body")
	var near:=sample(Vector3.ZERO,[close_body,close_body,close_body,close_body,close_body])
	var far:=sample(Vector3.ZERO,[shifted,shifted,shifted,shifted,shifted])
	var correction:=C.trunk_separation(sample(Vector3.ZERO,volumes),near)
	check(correction.x<0.0 and correction.length()<=0.1001,"Overlapping trunks separate")
	check(C.trunk_separation(sample(Vector3.ZERO,volumes),far)==Vector3.ZERO,"Separated trunks do not push")
	check_finish_contact_arms()
	print("Physical combat contact tests: ",failures," failures")
	quit(0 if failures==0 else 1)

func check_finish_contact_arms() -> void:
	var f:=F.new()
	var shape:=C.capsule(Vector3(0,0.20,0),Vector3(0,0.45,0),0.14,"body")
	var target:=sample(Vector3.ZERO,[shape])
	for variant in range(F.FinishStyles.COUNT):
		f.configure({})
		f.begin(F.FINISH)
		f.finish_variant=variant
		for i in range(F.FINISH_CUES.size()):
			var arm: int=F.FinishStyles.arm(variant,i)
			var cue: float=f.duration*float(F.FINISH_CUES[i])
			f.age=cue-0.02
			var info:=C.action_info(f)
			check(int(info.variant)==variant,"Stable finisher variant in contact state")
			var old:=sample(Vector3(2,2,2),[])
			var now:=sample(Vector3(2,2,2),[])
			old.fists[arm]=Vector3(0,0.30,-0.4)
			now.fists[arm]=Vector3(0,0.30,0.4)
			var found:=C.contacts(info,old,now,target,target,0.04)
			check(found.size()==1,"Selected arm uses matching swept window")
			if found.size()==1:
				check(int(found[0].index)==i and int(found[0].side)==arm,"Variant hit index and arm agree")
			info.mask=1<<i
			check(C.contacts(info,old,now,target,target,0.04).is_empty(),"Finisher collision latch")
