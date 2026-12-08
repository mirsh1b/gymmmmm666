extends SceneTree
const C = preload("res://combat_contact.gd")
const F = preload("res://combat_fighter.gd")
const Motion=preload("res://combat_motion.gd")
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
	if not hit.is_empty():
		var direction: Vector3=C.impact_direction(hit)
		check(direction.is_finite() and is_equal_approx(direction.length(),1.0),"Shared impulse direction is normalized")
		check(direction.dot(Vector3(hit.direction))>0.0,"Impulse follows incoming collision")
	check(trace(front+Vector3.RIGHT,back+Vector3.RIGHT,[torso],[torso]).is_empty(),"Root distance alone cannot hit")
	check(trace(front,back,[torso],[torso],0.0,0.05).is_empty(),"Windup never hits")
	check(trace(front,back,[torso],[torso],0.4,0.46).is_empty(),"Recovery never hits")
	check(trace(Vector3.ZERO,Vector3.ZERO,[torso],[torso]).is_empty(),"Idle fist cannot hurt")
	var guard:=C.capsule(Vector3(0,0.9,-0.30),Vector3(0,1.5,-0.30),0.07,"guard",true)
	var first:=trace(front,back,[torso,guard],[torso,guard])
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
	var quick:=C.query(sample(front,[]),sample(back,[]),before,after,0,F.QUICK,0.15,0.21,0.19,0.50,0.06)
	check(not quick.is_empty() and not quick.guard,"Late guard cannot block early collision")
	check(quick.has("anchor") and quick.has("shape") and quick.has("closing_speed"),"Anatomical contact anchor")
	var volumes: Array=[torso,torso,torso,torso,torso]
	var close_body:=C.capsule(Vector3(0.1,0.9,0),Vector3(0.1,1.5,0),0.14,"body")
	var near:=sample(Vector3.ZERO,[close_body,close_body,close_body,close_body,close_body])
	var far:=sample(Vector3.ZERO,[shifted,shifted,shifted,shifted,shifted])
	var correction:=C.trunk_separation(sample(Vector3.ZERO,volumes),near)
	check(correction.x<0.0 and correction.length()<=0.1001,"Overlapping trunks separate")
	check(C.trunk_separation(sample(Vector3.ZERO,volumes),far)==Vector3.ZERO,"Separated trunks do not push")
	# Scale-aware impact position uses the actual fist radius.
	var tall_before:=sample(front,[])
	var tall_after:=sample(back,[])
	tall_after.fist_radius=0.09
	var tall_hit:=C.query(tall_before,tall_after,sample(Vector3.ZERO,[torso]),sample(Vector3.ZERO,[torso]),0,F.QUICK,0.15,0.21,0.19,0.50,0.06)
	check(not tall_hit.is_empty(),"Tall fighter contact exists")
	if not tall_hit.is_empty():
		check(is_equal_approx(Vector3(tall_hit.point).distance_to(Vector3(tall_hit.center)),0.09),"Impact point uses scaled fist radius")
	check(C.query(tall_before,tall_after,sample(Vector3.ZERO,[torso]),sample(Vector3.ZERO,[]),0,F.QUICK,0.15,0.21,0.19,0.50,0.06).is_empty(),"Mismatched snapshots fail safely")
	var ordered:=C.ordered_events([[{"t":0.8}],[{"t":0.1}],[{"t":0.4}]],[1,2,0])
	check(int(ordered[0].from)==1 and int(ordered[2].from)==0,"Group collision ordering follows physical time")
	var prior: Array=[Vector3(-0.4,0,0),Vector3(0.4,0,0)]
	var wanted: Array=[Vector3(-0.32,0,0),Vector3(0.32,0,0)]
	var projected:=Motion.project_positions(prior,wanted,[true,true],[true,true],Vector3.ZERO,3.0,1.0/60.0)
	check(Vector3(projected[0]).distance_to(Vector3(projected[1]))>=Motion.GAP-0.0001,"Simultaneous approaches cannot overlap")
	check((Vector3(projected[0])+Vector3(projected[1])).length()<0.0001,"Symmetric root contact has no index bias")
	var fixed:=Motion.project_positions(prior,wanted,[true,false],[true,true],Vector3.ZERO,3.0,1.0/60.0)
	check(Vector3(fixed[1]).is_equal_approx(Vector3(wanted[1])),"Root projection never moves fixed actors")
	check(Motion.next_velocity(Vector3.ZERO,Vector3.RIGHT*2.0,false,1.0/60.0).length()<0.30,"Acceleration is gradual")
	check(Motion.next_velocity(Vector3.RIGHT,Vector3.ZERO,true,1.0/60.0).length()>0.90,"Stagger retains bounded inertia")
	var incoming: Array=[Vector3.RIGHT,Vector3.LEFT]
	var resolved:=Motion.project_velocities(projected,incoming,[true,true],[true,true],Vector3.ZERO,3.0)
	check(Vector3(resolved[0]).length()<0.001 and Vector3(resolved[1]).length()<0.001,"Equal inward velocities stop at contact")
	var outgoing: Array=[Vector3.LEFT,Vector3.RIGHT]
	var separate:=Motion.project_velocities(projected,outgoing,[true,true],[true,true],Vector3.ZERO,3.0)
	check(Vector3(separate[0]).is_equal_approx(Vector3.LEFT),"Separating velocity remains free")
	var edge:=Motion.project_velocities([Vector3.RIGHT*3.0],[Vector3(1,0,0.5)],[true],[true],Vector3.ZERO,3.0)
	check(absf(Vector3(edge[0]).x)<0.001 and absf(Vector3(edge[0]).z-0.5)<0.001,"Wall cancels radial motion but preserves tangential travel")
	var overlap: Array=[Vector3(2.26,0,0),Vector3(2.26,0,0)]
	for frame in range(60):
		overlap=Motion.project_positions(overlap,overlap,[true,true],[true,true],Vector3.ZERO,2.27,1.0/60.0)
	check(Vector3(overlap[0]).distance_to(Vector3(overlap[1]))>=0.70,"Exact overlap escapes the arena boundary")
	check(Vector3(overlap[0]).length()<=2.2701 and Vector3(overlap[1]).length()<=2.2701,"Overlap repair keeps both roots within the arena")
	print("Physical combat contact tests: ",failures," failures")
	quit(0 if failures==0 else 1)
