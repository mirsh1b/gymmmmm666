extends SceneTree
const Athlete=preload("res://athlete.gd")
const Style=preload("res://walk_style.gd")
const Run=preload("res://run_style.gd")
const Capture=preload("res://walk_capture_data.gd")
const Preview=preload("res://walk_style_preview.gd")
var failures:=0
func _initialize() -> void:
	call_deferred("_run")
func check(ok: bool,msg: String) -> void:
	if not ok:
		failures+=1
		if failures<=15:
			push_error(msg)
func _run() -> void:
	check(Capture.TRACKS.size()==6,"Six recorded source cycles")
	var signatures: Dictionary={}
	var run_signatures: Dictionary={}
	for identity in range(30):
		var profile:=Style.profile(Style.npc_style(identity),identity)
		var signature:=str(profile.cadence)+":"+str(profile.arm_amp)+":"+str(profile.width)
		check(not signatures.has(signature),"NPC style is distinct")
		signatures[signature]=true
		var run_signature:=str(Run.profile(Run.npc_style(identity),identity))
		check(not run_signatures.has(run_signature),"NPC running style is distinct")
		run_signatures[run_signature]=true
		check(profile==Style.profile(Style.npc_style(identity),identity),"Same identity across clients")
	check(Style.clean(-100)==0 and Style.clean(100)==7 and Style.clean("bad")==0,"Invalid saved style normalized")
	var a:=Athlete.new()
	root.add_child(a)
	check(a.anatomical_model.loaded,"Actual skinned athlete")
	var max_error:=0.0
	for style in range(Style.NAMES.size()):
		var p:=Style.profile(style)
		for index in range(6):
			check(absf(Style.channel(p.body,0.99999,index)-Style.channel(p.body,0.0,index))<0.002,"Cycle seam continuous")
		a.set_walk_style(style)
		check(a.walk_style_id==style,"Selectable style applied")
		for mass in [0.0,1.0]:
			var growth: Array=[mass,mass,mass,mass,mass,mass]
			a.position=Vector3.ZERO
			a.walk(0.0,0.0,growth)
			a.walk_phase=0.0
			for i in range(105):
				var speed:=1.6 if i<55 else 2.6 if i<80 else 0.0
				a.position+=Vector3.FORWARD*speed/60.0
				a.walk(1.0/60.0,speed,growth)
				var rig: Skeleton3D=a.anatomical_model.rig
				for bone in range(14):
					check(rig.get_bone_pose_position(bone).is_finite(),"Finite gait joint")
				for foot in [7,13]:
					var transform:=rig.get_bone_pose(foot)*rig.get_bone_rest(foot).affine_inverse()
					for point in Athlete.SOLE_PROFILE:
						var sample: Vector3=transform*(a.anatomical_model.rest_a[foot]+Vector3(0,point.y,point.x))
						max_error=maxf(max_error,-sample.y)
						check(sample.y>=-0.012,"Ground clearance")
				check(Vector3(a.last_pose.ankles[0]).x<Vector3(a.last_pose.ankles[1]).x,"Foot separation")
	# Exercise the exact resident-specific walk/run assignments used by the
	# crowd: every identity, home and temperament must keep feet finite and
	# the shoe sole above the floor through start, turn, sprint and stop.
	var homes: Array=["mobility_walk","gym","workout","west_walk","east_walk","yard"]
	for identity in range(30):
		var resident_growth: float=0.25 if identity%2==0 else 0.85
		var resident_muscles: Array=[resident_growth,resident_growth,resident_growth,resident_growth,resident_growth,resident_growth]
		a.set_walk_style(Style.resident_style(identity,str(homes[identity%homes.size()]),identity%4),identity)
		a.set_run_style(Run.npc_style(identity),identity)
		a.position=Vector3.ZERO
		a.rotation=Vector3.ZERO
		a.walk(0.0,0.0,resident_muscles)
		a.walk_phase=float(posmod(identity*17,100))/100.0
		var resident_pace:=0.0
		for frame in range(84):
			var desired: float=1.6 if frame<20 else (2.6 if frame<40 else (Athlete.RUN_SPEED if frame<62 else 0.0))
			resident_pace=Athlete.locomotion_speed(resident_pace,desired,1.0/60.0)
			if frame>=30 and frame<52:
				a.rotation.y+=0.0035
			a.position+=Vector3.FORWARD.rotated(Vector3.UP,a.rotation.y)*resident_pace/60.0
			a.walk(1.0/60.0,resident_pace,resident_muscles)
			for bone in range(14):
				check(a.anatomical_model.rig.get_bone_pose_position(bone).is_finite(),"Resident identity %d produced a non-finite joint"%identity)
			for foot in [7,13]:
				var transform:=a.anatomical_model.rig.get_bone_pose(foot)*a.anatomical_model.rig.get_bone_rest(foot).affine_inverse()
				for point in Athlete.SOLE_PROFILE:
					var sample: Vector3=transform*(a.anatomical_model.rest_a[foot]+Vector3(0,point.y,point.x))
					check(sample.y>=-0.012,"Resident identity %d penetrated the floor: %.4f"%[identity,sample.y])
			check(Vector3(a.last_pose.ankles[0]).x<Vector3(a.last_pose.ankles[1]).x,"Resident identity %d crossed the feet"%identity)
	for style in range(Run.NAMES.size()):
		a.set_run_style(style)
		var growth: Array=[0.6,0.6,0.6,0.6,0.6,0.6]
		a.walk(0.0,0.0,growth)
		var peak:=0.0
		for i in range(120):
			a.position+=Vector3.FORWARD*Athlete.RUN_SPEED/60.0
			a.walk(1.0/60.0,Athlete.RUN_SPEED,growth)
			for foot in a.last_pose.ankles:
				peak=maxf(peak,Vector3(foot).y)
			for bone in range(14):
				check(a.anatomical_model.rig.get_bone_pose_position(bone).is_finite(),"Finite run joint")
		check(peak>0.23 and peak<0.7,"Run has bounded heel recovery")
	var preview:=Preview.new()
	root.add_child(preview)
	preview.configure(4,[0.5,0.5,0.5,0.5,0.5,0.5],2,[0,0,0,0])
	check(preview.athlete.walk_style_id==4,"Menu preview uses actual selected style")
	preview.queue_free()
	a.queue_free()
	await process_frame
	print("100STYLE gait tests: 30 identities, 8 styles, 2 body shapes, max ground penetration ",max_error," m; ",failures," failures")
	quit(0 if failures==0 else 1)
