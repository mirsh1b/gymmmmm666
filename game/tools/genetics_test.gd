extends SceneTree
const Athlete = preload("res://athlete.gd")
const Genetics = preload("res://genetics.gd")
const Origins = preload("res://npc_origins.gd")
const Crowd = preload("res://npc_crowd.gd")
const Remote = preload("res://remote_athlete.gd")
const Balance = preload("res://training_balance.gd")
const D7=preload("res://tools/d7_render_contract.gd")
var failures: int=0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures+=1
		push_error(message)

func _run() -> void:
	var rolled: Dictionary={}
	for i in range(1500):
		var cm: int=Genetics.roll()
		check(Genetics.valid(cm),"Dice produced an invalid height")
		rolled[cm]=true
	check(rolled.size()==29,"Every integer centimetre is possible")
	check(not Genetics.valid(166) and not Genetics.valid(196) and not Genetics.valid(175.5),"Reject invalid genetic values")
	var crowd:=Crowd.new()
	crowd.become_authority([])
	var heights: Dictionary={}
	for i in range(30):
		var profile: Dictionary=crowd.profiles[i]
		check(int(profile.height_cm)==Genetics.npc_height(i),"Stable height for NPC %d"%i)
		heights[int(profile.height_cm)]=true
	check(heights.size()==29 and heights.has(167) and heights.has(195),"Complete height range")
	var saved: Array=JSON.parse_string(JSON.stringify(crowd.profiles))
	crowd.become_authority(saved)
	for i in range(30):
		check(int(crowd.profiles[i].height_cm)==int(saved[i].height_cm),"Save handoff preserves height")
	crowd.free()
	var remote:=Remote.new()
	root.add_child(remote)
	remote.set_process(false)
	remote.set_motion({"height_cm":195})
	check(remote.actor.height_cm==195 and is_equal_approx(remote.actor.scale.y,195.0/178.0),"Remote player stature applied")
	remote.set_motion({"height_cm":167})
	check(remote.actor.height_cm==167,"Another player save changes the visible height")
	remote.queue_free()
	var athlete:=Athlete.new()
	root.add_child(athlete)
	var model=athlete.anatomical_model
	var max_contact: float=0.0
	# Same training, different frames; no height or arm-length distortion.
	var identical: Array=[0.35,0.35,0.35,0.35,0.35,0.35]
	var widths: Array=[]
	var lengths: Array=[]
	var meshes: Array=[]
	var hips:Array=[];var calibrated:Array=[];var thighs:Array=[]
	for cm in [167,178,195]:
		athlete.set_height_cm(cm)
		athlete.walk(0.0,0.0,identical)
		widths.append(absf(model.rest_a[2].x)*2.0)
		lengths.append([model.bone_length(2),model.bone_length(3),model.bone_length(4),model.bone_length(0),model.bone_length(1)])
		meshes.append(D7.skin(model).mesh)
		hips.append(model.cz_d7_visual.visual_hip_center.y)
		calibrated.append(D7.value(model,"LegsStatureCalibrated"))
		thighs.append(D7.section(model,D7.vertices(model),.55,.70,["Thigh"],true))
	check(float(widths[0])<float(widths[1]) and float(widths[2])>float(widths[1])*1.10,"Tall frame is broader relative to height")
	for i in range(5):
		check(is_equal_approx(float(lengths[0][i]),float(lengths[2][i])),"Frame preserves normalized bone lengths")
	check(meshes[0]==meshes[1] and meshes[1]==meshes[2] and model.body.mesh==null,"One immutable D7 source, no old stature meshes")
	check(hips[0]>hips[1] and hips[1]>hips[2],"Increasing height uses balanced visual leg-to-torso proportion")
	check(calibrated[0]>calibrated[1] and calibrated[1]>calibrated[2],"Height-specific leg morph is independent on shared source")
	check(thighs[0].x>thighs[2].x and thighs[0].is_finite() and thighs[2].is_finite(),"Shorter athlete actual normalized thigh section is broader")
	athlete.set_height_cm(167)
	athlete.walk(0.0,0.0,identical)
	check(D7.skin(model).mesh==meshes[0] and absf(D7.value(model,"LegsStatureCalibrated")-calibrated[0])<0.000001,"Correct shared source and restored stature morph")
	print("Normalized shoulder breadths: ",widths)
	for cm in [167,178,195]:
		athlete.set_height_cm(cm)
		var factor: float=float(cm)/178.0
		check(athlete.scale.is_equal_approx(Vector3.ONE*factor),"Uniform skeletal scale")
		for shape in [0.0,0.5,1.0]:
			var growth: Array=[shape,shape,shape,shape,shape,shape]
			for pace in [0.0,Athlete.WALK_SPEED,Athlete.RUN_SPEED]:
				athlete.position=Vector3.ZERO
				athlete.walk(0.0,pace,growth)
				for frame in range(90):
					athlete.position+=Vector3.FORWARD*pace/60.0
					athlete.walk(1.0/60.0,pace,growth)
					for side in range(2):
						var bone: int=7+side*6
						var deform: Transform3D=model.rig.get_bone_pose(bone)*model.rig.get_bone_rest(bone).affine_inverse()
						for sample in Athlete.SOLE_PROFILE:
							var point: Vector3=athlete.to_global(deform*(model.rest_a[bone]+Vector3(0,sample.y,sample.x)))
							check(point.is_finite() and point.y>=-0.009,"Stature sole penetration %d / %s"%[cm,pace])
			athlete.position=Vector3.ZERO
			for ex in range(Balance.EXERCISE_COUNT):
				if ex in [7,8]:
					for frame in range(21):
						athlete.airborne_pose(float(frame)/20.0,growth,ex==8)
						check(athlete.last_pose.hip.is_finite(),"Finite airborne trick")
					continue
				for grip in range(3 if ex==0 else 1):
					for frame in range(11):
						athlete.pose(ex,float(frame)/10.0,0.0,1.0,0.0,growth,grip)
						for side in range(2):
							var hand: Vector3=athlete.to_global(athlete.last_pose.hands[side])
							check(hand.is_finite(),"Finite exercise hand")
							if ex==19 and side==0:
								continue
							var error: float=float(model.last_target_errors[side])*factor
							max_contact=maxf(max_contact,error)
							if ex in [0,2,3,4,5,6,9,10,11,12,13,14,15,16,17,18,19,20,21]:
								check(error<0.018,"Grip error %.4f: %d cm ex=%d grip=%d frame=%d side=%d"%[error,cm,ex,grip,frame,side])
							if ex in [0,2,3,4,9,10,11,12,13,17,18,19,21]:
								check(absf(hand.y-2.65)<0.001,"Crossbar stays at 2.65 m")
							elif ex==5:
								check(absf(hand.y-1.20)<0.001 and absf(absf(hand.x)-0.35)<0.001,"Fixed dip rails")
							elif ex==20:
								check(absf(hand.x+1.22)<0.001,"Fixed flag pole")
							elif ex==6:
								check(absf(hand.y-athlete.bar.global_position.y)<0.001 and athlete.bar.global_basis.x.length()>0.999 and athlete.bar.global_basis.x.length()<1.001,"Fixed-size bench bar")
			athlete.walk(0.0,0.0,growth)
			await process_frame
	print("Height regression: max grip error=",max_contact," failures=",failures)
	athlete.queue_free()
	await process_frame
	quit(0 if failures==0 else 1)
