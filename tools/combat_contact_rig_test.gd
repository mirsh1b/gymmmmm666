extends SceneTree
# Integration on actual skinned skeletons (not synthetic capsule fixtures).
const Athlete=preload("res://athlete.gd")
const F=preload("res://combat_fighter.gd")
const Pose=preload("res://combat_animation.gd")
const C=preload("res://combat_contact.gd")
var failures:=0
var actor: Athlete
var other: Athlete
var attacker:=F.new()
var defender:=F.new()

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool,msg: String) -> void:
	if not ok:
		failures+=1
		push_error(msg)

func reset_pair(shape: Array,target_shape: Array,distance: float,guard: bool) -> void:
	for node in [actor,other]:
		if node.has_meta("combat_ragdoll"):
			node.remove_meta("combat_ragdoll")
		node.motion_mode=-1
	actor.position=Vector3.ZERO
	other.position=Vector3(0,0,-distance)
	actor.rotation.y=0.0
	other.rotation.y=PI
	attacker.configure({})
	defender.configure({})
	defender.set_guard(guard)
	actor.walk(0.0,0.0,shape)
	other.walk(0.0,0.0,target_shape)
	for i in range(24):
		Pose.pose(actor,attacker,shape,0.0,0.0,1.0/60.0,1.0,0.0)
		Pose.pose(other,defender,target_shape,0.0,0.0,1.0/60.0,1.0,0.0)

func attempt(shape: Array,target_shape: Array,distance: float,action: int,side: int,dt: float,guard: bool=false) -> Dictionary:
	reset_pair(shape,target_shape,distance,guard)
	attacker.begin(action)
	attacker.side=side
	var result: Dictionary={}
	for frame in range(ceili(attacker.duration/dt)+2):
		var a:=C.snapshot(actor,false)
		var b:=C.snapshot(other,guard)
		var info:=C.action_info(attacker)
		attacker.tick(dt)
		var aim: Vector3=actor.to_local(other.to_global(Vector3(other.last_pose.shoulder).lerp(Vector3(other.last_pose.head),0.50)+Vector3(0,0,-0.10)))
		Pose.pose(actor,attacker,shape,0.0,0.0,dt,1.0,0.0,aim)
		var hits:=C.contacts(info,a,C.snapshot(actor,false),b,C.snapshot(other,guard),dt)
		if not hits.is_empty():
			result=hits[0]
			check(Vector3(result.point).is_finite(),"Finite collision point")
			check(float(result.t)>=0.0 and float(result.t)<=1.0,"Bounded collision time")
			check(int(result.side)==(0 if action==F.QUICK and side<0 else 1),"Correct striking arm")
			break
	return result

func _run() -> void:
	actor=Athlete.new()
	other=Athlete.new()
	root.add_child(actor)
	root.add_child(other)
	check(actor.anatomical_model.loaded and other.anatomical_model.loaded,"Actual rig is available")
	var total:=0
	var hits:=0
	var thin: Array=[0.0,0.0,0.0,0.0,0.0,0.0]
	for growth in [0.0,0.5,1.0]:
		var shape: Array=[growth,growth,growth,growth,growth,growth]
		for move in [[F.QUICK,-1],[F.QUICK,1],[F.HEAVY,1]]:
			var hits_for_move:=0
			for dt in [1.0/30.0,1.0/60.0,1.0/120.0]:
				var close:=attempt(shape,thin,0.76,int(move[0]),int(move[1]),float(dt))
				total+=1
				if not close.is_empty():
					hits+=1
					hits_for_move+=1
				var far:=attempt(shape,thin,2.4,int(move[0]),int(move[1]),float(dt))
				check(far.is_empty(),"No phantom hits at long range, growth %.1f, move %s, dt %.4f" % [growth,str(move),dt])
			check(hits_for_move>0,"Reachable strike contacts at least one sampled rate: %.1f %s" % [growth,str(move)])
	# Both target sizes and guard snapshots are genuinely derived from skin.
	for growth in [0.0,1.0]:
		var shape: Array=[growth,growth,growth,growth,growth,growth]
		reset_pair(thin,shape,0.76,true)
		var target:=C.snapshot(other,true)
		check(target.shapes.size()==11,"Anatomical volumes exist for every body type")
		var guarded:=0
		for volume in target.shapes:
			if volume.guard:
				guarded+=1
		check(guarded==4,"Raised guard has four actual hand/forearm volumes")
		check(C.snapshot(other,false).shapes.size()==target.shapes.size(),"Guard toggle preserves geometric volumes")
	# Actual tall/short athletes have distinct radii and finite joint snapshots.
	actor.set_height_cm(195)
	other.set_height_cm(165)
	reset_pair(thin,thin,0.76,false)
	var tall:=C.snapshot(actor,false)
	var short_actor:=C.snapshot(other,false)
	check(float(tall.fist_radius)>float(short_actor.fist_radius),"Physical fist radius follows stature")
	var rig=actor.get_meta("combat_ragdoll",null)
	check(rig!=null and rig.center_of_mass().is_finite(),"Actual active rig has finite weighted center of mass")
	if rig!=null:
		var hand: Vector3=rig.frame*rig.points[9]
		var target_a: Dictionary=C.snapshot(other,false)
		var target_b: Dictionary=target_a.duplicate(true)
		var cap: Dictionary=target_b.shapes[2]
		cap.a=Vector3(cap.a)+Vector3.RIGHT*0.05
		cap.b=Vector3(cap.b)+Vector3.RIGHT*0.05
		var anchor_a: Vector3=Vector3(target_a.shapes[2].a).lerp(Vector3(target_a.shapes[2].b),0.5)
		var contact: Dictionary={"shape":2,"along":0.5,"anchor":anchor_a,"target_basis":target_a.basis,"target_index":0}
		rig.resist_hand(actor,0,hand,Vector3.BACK,hand,contact)
		contact=contact.duplicate()
		contact.target_index=1
		var right_hand: Vector3=rig.frame*rig.points[10]
		rig.resist_hand(actor,1,right_hand,Vector3.BACK,right_hand,contact)
		var left_prior: Vector3=rig.hand_contacts[0].point
		var right_prior: Vector3=rig.hand_contacts[1].point
		rig.follow_group_contacts([target_a,target_b])
		check(Vector3(rig.hand_contacts[0].point).distance_to(left_prior)<0.001,"Left hand follows original opponent")
		check(Vector3(rig.hand_contacts[1].point).distance_to(right_prior)>0.03,"Right hand independently follows second opponent")
	print("Physical contact rig matrix: ",hits,"/",total," reachable contacts; ",failures," failures")
	actor.queue_free()
	other.queue_free()
	await process_frame
	quit(0 if failures==0 else 1)
