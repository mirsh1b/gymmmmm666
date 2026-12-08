extends SceneTree
const Athlete=preload("res://athlete.gd")
const Motion=preload("res://exercise_motion.gd")
const Balance=preload("res://training_balance.gd")
var failures:=0
var max_contact:=0.0
var max_step:=0.0
func _initialize() -> void:
	call_deferred("_run")
func check(ok: bool,msg: String) -> void:
	if not ok:
		failures+=1
		if failures<=20:
			push_error(msg)
func _run() -> void:
	var a:=Athlete.new()
	root.add_child(a)
	var model=a.anatomical_model
	var total:=0
	for profile in [[167,0.0,1.0/60.0],[178,0.7,1.0/30.0],[195,1.3,1.0/120.0]]:
		a.set_height_cm(profile[0])
		var growth: Array=[]
		for group in range(6):
			growth.append(float(profile[1]))
		var dt: float=profile[2]
		for ex in range(Balance.EXERCISE_COUNT):
			a.walk(0.0,0.0,growth)
			var pose_ex: int=0 if ex in [7,8,9] else ex
			var weight: float=80.0 if ex==6 else (15.0 if ex in [0,1,2,5] else 0.0)
			var base: Array=[]
			var prior: Vector3=Vector3.ZERO
			for frame in range(61):
				var t: float=float(frame)/60.0
				var p: float=0.5-0.5*cos(t*TAU) if ex not in Balance.STATICS else smoothstep(0.0,0.5,t)
				if ex in [7,8]:
					p*=0.4
				elif ex==9:
					p=0.0
				a.pose(pose_ex,p,0.15*sin(t*TAU),0.94,weight,growth,0,false,1.0,dt,ex)
				total+=1
				var pose: Dictionary=a.last_pose
				check(Vector3(pose.hip).is_finite() and Vector3(pose.shoulder).is_finite(),"Finite exercise pose %d"%ex)
				if frame>0:
					max_step=maxf(max_step,prior.distance_to(Vector3(pose.hip)))
				prior=pose.hip
				if ex!=6:
					if base.is_empty():
						base=pose.hands.duplicate()
					for side in range(2):
						if ex!=19 or side==1:
							check(Vector3(base[side]).distance_to(Vector3(pose.hands[side]))<0.0001,"Fixed equipment anchor moved: %d"%ex)
				else:
					check(absf(Vector3(pose.hands[0]).y-a.bar.position.y)<0.001,"Bench follows bar")
				for side in range(2):
					if ex==19 and side==0:
						continue
					var error: float=model.last_target_errors[side]*a.stature_scale
					max_contact=maxf(max_contact,error)
					check(error<0.035,"Live grip %.4f, ex=%d height=%d frame=%d"%[error,ex,profile[0],frame])
				for bone in range(14):
					check(model.rig.get_bone_pose_rotation(bone).is_finite(),"Finite joint")
					check(model.rig.get_bone_pose_scale(bone).is_equal_approx(Vector3.ONE),"Rigid bone")
				if a.hanging.visible:
					var top: Vector3=a.hanging.transform*(a.chain.position+Vector3.UP*0.115)
					var anchor: Vector3=Vector3(pose.hip)+Vector3(0,-0.025,-0.20)
					check(top.distance_to(anchor)<0.0001,"Weight chain detaches")
					check(absf(a.hanging.rotation.x)<=0.361,"Pendulum exceeds safety envelope")
			if ex in [7,8]:
				a.pose(0,0.0,0.0,1.0,0.0,growth)
				var catch_pose: Dictionary=a.last_pose.duplicate(true)
				for frame in range(31):
					a.airborne_pose(float(frame)/30.0,growth,ex==8)
				check(Vector3(a.last_pose.hip).distance_to(Vector3(catch_pose.hip))<0.001,"Trick lands at catch")
			await process_frame
	var motion:=Motion.new()
	motion.reset(0,0.0)
	for i in range(60):
		motion.step(0,float(i)/60.0,1.0/60.0,0.92,0.3,20.0,1.0,false)
	check(motion.speed>0.5 and motion.brace>0.65,"Concentric brace reacts to motion")
	for i in range(120):
		motion.step(0,59.0/60.0,1.0/60.0,1.0,0.0,0.0,1.0,false)
	check(absf(motion.speed)<0.01 and motion.brace<0.5,"Bracing relaxes after effort")
	motion.reset(0,0.0)
	var peak:=0.0
	for i in range(90):
		peak=maxf(peak,absf(motion.pendulum(Vector3(0,1.0,0.15*sin(float(i)/60.0*TAU)),1.0/60.0,20.0)))
	check(peak>0.01,"Weight actually responds to acceleration")
	for i in range(300):
		motion.pendulum(Vector3(0,1.0,0),1.0/60.0,20.0)
	check(absf(motion.weight_angle)<0.005,"Pendulum settles without perpetual motion")
	check_npc_styles(a)
	print("Exercise motion: samples=",total," max contact=",max_contact," max hip step=",max_step," failures=",failures)
	quit(0 if failures==0 else 1)

# Test all 30 identities without depending on random generation, plus live IK.
func check_npc_styles(a: Athlete) -> void:
	var tempos: Dictionary={}
	for identity in range(30):
		var tempo: float=Motion.descent_scale(identity)
		check(tempo>=0.88 and tempo<=1.12,"NPC eccentric tempo bounded")
		tempos[tempo]=true
		check(is_equal_approx(tempo,Motion.descent_scale(identity)),"Stable NPC tempo")
	check(tempos.size()==30,"Every roster slot has its own tempo")
	check(is_equal_approx(Motion.descent_scale(-1),1.0),"Human tempo stays unchanged")
	a.set_height_cm(178)
	var growth: Array=[0.0,0.0,0.0,0.0,0.0,0.0]
	var motion:=a.exercise_motion
	for ex in [0,1,5,6]:
		var poses: Array=[]
		for identity in [-1,0,29]:
			motion.npc_identity=identity
			a.walk(0.0,0.0,growth)
			a.pose(ex,0.5,0.0,1.0,40.0 if ex==6 else 0.0,growth,0,false,1.0,1.0/60.0,ex)
			var pose: Dictionary=a.last_pose.duplicate(true)
			poses.append(pose)
			for side in range(2):
				check(a.anatomical_model.last_target_errors[side]*a.stature_scale<0.035,"Styled NPC grip error ex=%d"%ex)
				if ex==6:
					check(absf(Vector3(pose.hands[side]).y-a.bar.position.y)<0.001,"Styled bench follows bar")
				elif identity>=0:
					check(Vector3(pose.hands[side]).distance_to(Vector3(poses[0].hands[side]))<0.0001,"NPC style keeps hands anchored")
				if identity>=0 and ex in [1,6]:
					check(Vector3(pose.ankles[side]).distance_to(Vector3(poses[0].ankles[side]))<0.0001,"NPC style keeps planted feet")
		if ex==6:
			check(absf(Vector3(poses[1].hands[0]).z-Vector3(poses[2].hands[0]).z)>0.001,"Distinct bench bar paths")
		else:
			check(Vector3(poses[1].hip).distance_to(Vector3(poses[2].hip))>0.001,"Distinct exercise body pose ex=%d"%ex)
	motion.npc_identity=-1
