extends SceneTree
const Balance=preload("res://training_balance.gd")
const Physique=preload("res://anatomical_physique.gd")
const Layout=preload("res://station_layout.gd")
const Athlete=preload("res://athlete.gd")
const Book=preload("res://record_book.gd")
const Game=preload("res://game.gd")
var failures:=0
func _initialize() -> void:
	call_deferred("_run")
func check(ok: bool,msg: String) -> void:
	if not ok:
		failures+=1
		push_error(msg)
func _run() -> void:
	check(Balance.SQUAT==22 and Balance.EXERCISE_COUNT>=23 and Book.EXERCISES.size()==Balance.EXERCISE_COUNT,"Append new exercise without renumbering legacy records")
	var zero: Array=Physique.zero6()
	var profile: Dictionary=Physique.clean({},zero)
	var dose: Array=[1.0,1.0,1.0,1.0,1.0,2.0]
	Physique.growth_step(profile,dose,0,0,false)
	check(float(profile.groups[3])>0.0,"Pullups still develop core")
	for i in [5,6,7,8]:
		check(float(profile.groups[i])==0.0,"Non-leg exercises do not credit leg group growth")
	Physique.growth_step(profile,dose,Balance.SQUAT,0,false)
	for i in [5,6,7,8]:
		check(float(profile.groups[i])>0.0,"Squat grows lower-body group "+str(i))
	check(float(profile.groups[6])>float(profile.groups[8]),"Squat targets quadriceps more than calves")
	check(Balance.squat_capacity(profile.groups,30.0,0.0)>Balance.squat_capacity(profile.groups,30.0,50.0),"Fatigue reduces squat capacity")
	for id in range(9,12):
		check(Layout.station_type(id)==Balance.SQUAT and Layout.nearest(Layout.center(id))==id,"Distinct squat station")
		check(Layout.blocked(Layout.center(id)+Vector3(0.86,0,0.82)),"Rack post blocks walking")
		var pos: Vector3=Layout.center(id)
		var snap: Array=[pos.x,0,pos.z,0,1,Balance.SQUAT,1,0,1,20,0,0,1,zero,2,-1,0,0,0]
		check(Layout.remote_station(snap)==id,"Network squat occupancy")
	var history: Array=[]
	var old_row: Array=[]
	old_row.resize(38)
	old_row.fill(0.0)
	old_row[16]=42.0
	history.append(old_row)
	var clean_history: Array=Book.clean_history(history,false)
	check(clean_history.size()==1 and clean_history[0].size()==16+Balance.EXERCISE_COUNT and float(clean_history[0][16])==42.0,"Old mastery graph is migrated intact")
	var game:=Game.new()
	game.exercise=Balance.SQUAT
	game.mass=20.0
	game.strength[5]=80.0
	game.physique=Physique.clean({},zero)
	game.reset_set()
	# Partial descent and reversal must not produce a rep.
	for i in range(20):
		game.squat_step(1.0/60.0,false,false)
	for i in range(120):
		game.squat_step(1.0/60.0,true,false)
	check(game.reps==0 and float(game.earned_growth[5])==0.0,"Partial squat does not credit a repetition")
	game.fatigue.fill(0.0)
	game.reset_set()
	for i in range(150):
		game.squat_step(1.0/60.0,false,false)
	for i in range(180):
		game.squat_step(1.0/60.0,true,false)
	check(game.reps==1 and float(game.earned_growth[5])>0.0 and game.records.has("22:40"),"Full squat credits exactly one rep and its record")
	game.free()
	var actor:=Athlete.new()
	root.add_child(actor)
	for growth in [zero,[1.0,1.0,1.0,1.0,1.0,1.0],[1.6,1.6,1.6,1.6,1.6,1.6]]:
		var reference: Array=[]
		var bottom_y: float=0.0
		for i in range(11):
			var phase: float=float(i)/10.0
			actor.pose(Balance.SQUAT,phase,0.0,1.0,60.0,growth,0,false,1.0,1.0/60.0)
			var pose: Dictionary=actor.last_pose
			check(Vector3(pose.hip).is_finite() and Vector3(pose.shoulder).is_finite(),"Finite squat trajectory")
			check(actor.bar.visible and not actor.hanging.visible,"Back squat uses shoulder bar, not hanging belt")
			if i==0:
				reference=pose.ankles.duplicate()
				bottom_y=Vector3(pose.hip).y
			else:
				check(pose.ankles==reference,"Both squat feet stay planted")
			if i==10:
				check(Vector3(pose.hip).y-bottom_y>0.30,"Full depth to standing travel")
			check(actor.bar.position.is_equal_approx((Vector3(pose.hands[0])+Vector3(pose.hands[1]))*0.5),"Bar follows both hands")
			check(absf(actor.bar.position.z)<0.065,"Bar stays above the planted stance")
			var model=actor.anatomical_model
			var torso_up: Vector3=(Vector3(pose.shoulder)-Vector3(pose.hip)).normalized()
			var torso_back: Vector3=Vector3.RIGHT.cross(torso_up).normalized()
			check((actor.bar.position-Vector3(pose.shoulder)).dot(torso_back)>=0.14,"Bar clears upper-back tissue")
			for side in range(2):
				var shoulder: Vector3=model.rig.get_bone_pose_position(2+side*6)
				var elbow: Vector3=model.rig.get_bone_pose_position(3+side*6)
				var wrist: Vector3=model.rig.get_bone_pose_position(4+side*6)
				var outward: float=-1.0 if side==0 else 1.0
				check((elbow.x-shoulder.x)*outward>0.065,"Squat elbow clearance %.3f, phase %.2f, growth %.1f" % [(elbow.x-shoulder.x)*outward,phase,float(growth[0])])
				check((wrist.x-shoulder.x)*outward>0.20,"Squat wrist has enough lateral clearance")
				check(elbow.y<shoulder.y-0.08,"Elbow bends down, not into neck")
				check(model.last_target_errors[side]<0.025,"Real palm holds bar")
				check(model.last_foot_errors[side]<0.015,"Real foot keeps its target")
	actor.queue_free()
	await process_frame
	print("Squat regression failures=",failures)
	quit(0 if failures==0 else 1)
