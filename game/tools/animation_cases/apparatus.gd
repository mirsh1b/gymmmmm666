extends RefCounted

const Fixture = preload("res://tools/animation_cases/fixture.gd")

static func run(suite: Fixture) -> void:
	var a := suite.actor
	var model = suite.actor.anatomical_model
	var dt := Fixture.STEP_SECONDS
	# Returning from apparatus poses must preserve the real hand frame until
	# the gait solver takes over. Check the last blend frame and first stride.
	var max_return_jump: float = 0.0
	for ex in [0,5,6,14]:
		a.walk(0.0,0.0,suite.growth)
		a.pose(ex,0.5,0.0,1.0,0.0,suite.growth,0,false,1.0)
		var old_arm_rot: Array[Quaternion] = []
		for bone in [2,3,4,8,9,10]:
			old_arm_rot.append(model.rig.get_bone_pose_rotation(bone))
		for frame in range(30):
			a.walk(dt,0.0,suite.growth)
			suite.check_rig(a)
			var i: int = 0
			for bone in [2,3,4,8,9,10]:
				var rot: Quaternion = model.rig.get_bone_pose_rotation(bone)
				if frame>=16:
					max_return_jump = maxf(max_return_jump,rot.angle_to(old_arm_rot[i]))
				old_arm_rot[i]=rot
				i+=1
			await suite.process_frame
		suite.check(a.return_source.is_empty(),"Exercise return did not finish")
	suite.check(max_return_jump<0.50,"Arm snaps at exercise return boundary: "+str(max_return_jump))
	print("Arm return boundary: ",max_return_jump," rad")
	# Sample all exercises, all pull-up grips and the three physique stages.
	for stage in [0.0,0.5,1.0]:
		suite.growth = [stage,stage,stage,stage,stage,stage]
		for exercise in [0,1,2,3,4,5,6,10,11,12,13,14,15,16,17,18,19,20,21]:
			for grip in range(3 if exercise==0 else 1):
				a.walk(0.0,0.0,suite.growth)
				for frame in range(13):
					a.pose(exercise,0.0,0.0,1.0,0.0,suite.growth,grip,false,smoothstep(0.0,1.0,float(frame)/12.0))
					suite.check_rig(a)
				for frame in range(21):
					a.pose(exercise,float(frame)/20.0,0.0,1.0,0.0,suite.growth,grip)
					suite.check_rig(a)
					for hand in range(2):
						suite.max_grip_error = maxf(suite.max_grip_error,model.last_target_errors[hand])
						if exercise!=19 or hand==1:
							suite.check(model.last_target_errors[hand]<0.008,"Apparatus grip error: "+str(exercise)+"/"+str(grip)+": "+str(model.last_target_errors[hand]))
					await suite.process_frame
				if exercise in [3,4]:
					for side in range(2):
						var base: int = 2+side*6
						for first in [base,base+3]:
							var start: Vector3 = model.rig.get_bone_pose_position(first)
							var mid: Vector3 = model.rig.get_bone_pose_position(first+1)
							var end: Vector3 = model.rig.get_bone_pose_position(first+2)
							suite.check((mid-start).normalized().dot((end-mid).normalized())>0.96,"Full hold has bent limbs: "+str(exercise)+"/"+str(first))
				if exercise in [10,11,12,13,14,15,16,17,18,19,20,21,2]:
					for first in [2,8]:
						if exercise==21 or (exercise==19 and first==2):
							continue
						var upper: Vector3 = model.rig.get_bone_pose_position(first+1)-model.rig.get_bone_pose_position(first)
						var lower: Vector3 = model.rig.get_bone_pose_position(first+2)-model.rig.get_bone_pose_position(first+1)
						suite.check(upper.normalized().dot(lower.normalized())>0.90,"Advanced exercise lockout: "+str(exercise)+"/"+str(first))
					if exercise in [14,15,16]:
						suite.check(Vector3(a.last_pose["hip"]).y>0.40,"Floor hold hip collapsed")
						for foot in [7,13]:
							suite.check(model.rig.get_bone_pose_position(foot).y>0.05,"Floor hold foot underground")
					if exercise==16:
						suite.check(Vector3(a.last_pose["hip"]).y>Vector3(a.last_pose["shoulder"]).y+0.46,"Handstand not inverted")
					if exercise in [13,15,16,20,21]:
						for first in [5,11]:
							var upper: Vector3 = model.rig.get_bone_pose_position(first+1)-model.rig.get_bone_pose_position(first)
							var lower: Vector3 = model.rig.get_bone_pose_position(first+2)-model.rig.get_bone_pose_position(first+1)
							suite.check(upper.normalized().dot(lower.normalized())>0.96,"Straight leg hold bent: "+str(exercise))
					if exercise==13:
						suite.check(Vector3(a.last_pose["ankles"][0]).distance_to(Vector3(a.last_pose["ankles"][1]))>1.0,"Straddle is too narrow")
					if exercise==20:
						suite.check(Vector3(a.last_pose["hip"]).z>Vector3(a.last_pose["shoulder"]).z+0.46,"Flag not extended sideways")
						suite.check(Vector3(a.last_pose["hands"][0]).y>Vector3(a.last_pose["hands"][1]).y,"Flag hands are crossed")
					if exercise==21:
						for entry in range(21):
							a.pose(21,0.0,0.0,float(entry)/20.0,0.0,suite.growth)
							suite.check_rig(a)
							for hand in range(2):
								suite.check(model.last_target_errors[hand]<0.008,"Front pull entry lost grip")
					if exercise in [2,17,18,19]:
						suite.check(Vector3(a.last_pose["shoulder"]).y>3.10,"Muscle-up support too low")
					for frame in range(20,-1,-1):
						a.pose(exercise,float(frame)/20.0,0.0,1.0,0.0,suite.growth,grip)
						suite.check_rig(a)
						for hand in range(2):
							if exercise!=19 or hand==1:
								suite.check(model.last_target_errors[hand]<0.008,"Return lost grip: "+str(exercise))
				for frame in range(22):
					a.walk(dt,0.0,suite.growth)
					suite.check_rig(a)
		# Live holds and transitions, not only isolated static samples.
		for exercise in [3,4,10,11,12,13,14,15,16,20,21]:
			a.walk(0.0,0.0,suite.growth)
			a.pose(exercise,1.0,0.0,1.0,0.0,suite.growth)
			var original: Dictionary = a.last_pose.duplicate(true)
			var motion: float = 0.0
			for frame in range(90):
				a.pose(exercise,1.0,0.0,1.0,0.0,suite.growth,0,false,1.0,dt)
				suite.check_rig(a)
				motion = maxf(motion,Vector3(a.last_pose["hip"]).distance_to(Vector3(original["hip"])))
				suite.check(a.last_pose["hands"]==original["hands"],"Hold hand target moved")
				for hand in range(2):
					suite.check(model.last_target_errors[hand]<0.008,"Live hold lost contact: "+str(exercise))
			suite.check(motion>0.001 and motion<0.040,"Hold movement is absent/excessive: "+str(exercise))
		for pair in [[0,2],[4,20],[14,16],[19,0]]:
			a.walk(0.0,0.0,suite.growth)
			a.pose(pair[0],1.0,0.0,1.0,0.0,suite.growth)
			var before: Vector3 = a.last_pose["hip"]
			a.pose(pair[1],0.0,0.0,1.0,0.0,suite.growth,0,false,1.0,dt)
			suite.check(Vector3(a.last_pose["hip"]).distance_to(before)<0.06,"Exercise switch snapped")
			for frame in range(24):
				a.pose(pair[1],0.0,0.0,1.0,0.0,suite.growth,0,false,1.0,dt)
				suite.check_rig(a)
			suite.check(a.switch_source.is_empty(),"Exercise switch never finished")
		for ex in [0,4,10,19,20,21]:
			a.walk(0.0,0.0,suite.growth)
			a.pose(ex,1.0,0.0,1.0,0.0,suite.growth)
			var before: Vector3 = a.last_pose["hip"]
			a.slip_pose(0.0,suite.growth)
			suite.check(Vector3(a.last_pose["hip"]).distance_to(before)<0.0001,"Slip snapped to another exercise")
			for frame in range(31):
				a.slip_pose(float(frame)/30.0,suite.growth)
				suite.check_rig(a)
			suite.check(Vector3(a.last_pose["hip"]).distance_to(Vector3(a.standing_targets()["hip"]))<0.001,"Slip did not recover")
		# Fall and tuck lever used to share the same motion-mode integer.
		a.pose(10,1.0,0.0,1.0,0.0,suite.growth)
		var tuck_start: Vector3 = a.last_pose["hip"]
		a.fall_pose(0.0,suite.growth)
		suite.check(Vector3(a.last_pose["hip"]).distance_to(tuck_start)<0.0001,"Tuck/fall state collision")
		# Dynamic exercise endpoints, including maximum physique and added load.
		for grip in range(3):
			a.pose(0,0.0,0.0,1.0,20.0,suite.growth,grip)
			for first in [2,8]:
				var upper: Vector3 = model.rig.get_bone_pose_position(first+1)-model.rig.get_bone_pose_position(first)
				var lower: Vector3 = model.rig.get_bone_pose_position(first+2)-model.rig.get_bone_pose_position(first+1)
				suite.check(upper.normalized().dot(lower.normalized())>0.94,"Pull-up dead hang has bent arms: "+str(grip))
			a.pose(0,1.0,0.5,1.0,20.0,suite.growth,grip)
			suite.check(Vector3(a.last_pose["head"]).y>2.76,"Pull-up did not clear bar")
			suite.check(a.hanging.visible,"Pull-up weight missing")
		a.pose(5,1.0,0.5,1.0,20.0,suite.growth)
		for first in [2,8]:
			var upper: Vector3 = model.rig.get_bone_pose_position(first+1)-model.rig.get_bone_pose_position(first)
			var lower: Vector3 = model.rig.get_bone_pose_position(first+2)-model.rig.get_bone_pose_position(first+1)
			suite.check(upper.normalized().dot(lower.normalized())>0.94,"Dip top has bent arms")
		suite.check(absf(Vector3(a.last_pose["hands"][0]).y-1.20)<0.0001,"Dip hand is not on rail")
		var bench_feet: Array = []
		for failed in [false,true]:
			for frame in range(21):
				a.pose(6,float(frame)/20.0,0.7,1.0,100.0,suite.growth,0,failed)
				suite.check_rig(a)
				suite.check(absf(a.bar.rotation.z)<0.0001,"Bench bar rotated away from hands")
				for hand in range(2):
					suite.check(model.last_target_errors[hand]<0.008,"Bench palm lost bar on failed/loaded rep")
				if bench_feet.is_empty():
					bench_feet = a.last_pose["ankles"].duplicate()
				suite.check(a.last_pose["ankles"]==bench_feet,"Bench foot targets moved")
				await suite.process_frame
		for full_turn in [false,true]:
			a.pose(0,0.0,0.0,1.0,0.0,suite.growth)
			var hang: Dictionary = a.last_pose.duplicate(true)
			for frame in range(31):
				a.airborne_pose(float(frame)/30.0,suite.growth,full_turn)
				suite.check_rig(a)
			suite.check(Vector3(a.last_pose["hip"]).distance_to(Vector3(hang["hip"]))<0.0001,"Flight did not return to catch pose")
			suite.check(Vector3(a.last_pose["hands"][0]).distance_to(Vector3(hang["hands"][0]))<0.0001,"Flight did not return to grip")
		for frame in range(31):
			a.fall_pose(float(frame)/30.0,suite.growth)
			suite.check_rig(a)
		suite.check(Vector3(a.last_pose["hip"]).y<0.25,"Fall did not land")
		a.walk(0.0,0.0,suite.growth)
