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
	var minimum_gap: float=INF
	var closest_time: float=0.0
	var max_speed: float=0.0
	var arm: int=0 if action==F.QUICK and side<0 else 1
	for frame in range(ceili(attacker.duration/dt)+2):
		var a:=C.snapshot(actor,false)
		var b:=C.snapshot(other,guard)
		var info:=C.action_info(attacker)
		attacker.tick(dt)
		var aim: Vector3=actor.to_local(other.to_global(Vector3(other.last_pose.shoulder).lerp(Vector3(other.last_pose.head),0.50)+Vector3(0,0,-0.10)))
		Pose.pose(actor,attacker,shape,0.0,0.0,dt,1.0,0.0,aim)
		var current:=C.snapshot(actor,false)
		var window:=C.active_window(action,attacker.contact,attacker.duration,dt)
		if attacker.age>=window.x-dt and attacker.age<=window.y+dt:
			var p: Vector3=current.fists[arm]
			max_speed=maxf(max_speed,p.distance_to(Vector3(a.fists[arm]))/dt)
			for volume in b.shapes:
				var gap: float=p.distance_to(C.closest(p,volume.a,volume.b))-float(volume.r)-float(current.fist_radius)
				if gap<minimum_gap:
					minimum_gap=gap
					closest_time=attacker.age
		var hits:=C.contacts(info,a,current,b,C.snapshot(other,guard),dt)
		if not hits.is_empty():
			result=hits[0]
			check(Vector3(result.point).is_finite(),"Finite collision point")
			check(float(result.t)>=0.0 and float(result.t)<=1.0,"Bounded collision time")
			check(int(result.side)==(0 if action==F.QUICK and side<0 else 1),"Correct striking arm")
			break
	if result.is_empty() and distance<1.0:
		print("MISSED CONTACT ex=",action," arm=",side," shape=",shape[0]," dt=",dt," gap=",minimum_gap," age=",closest_time," max_speed=",max_speed)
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
	print("Physical contact rig matrix: ",hits,"/",total," reachable contacts; ",failures," failures")
	actor.queue_free()
	other.queue_free()
	await process_frame
	quit(0 if failures==0 else 1)
