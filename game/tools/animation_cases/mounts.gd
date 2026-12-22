extends RefCounted

const Fixture = preload("res://tools/animation_cases/fixture.gd")
const Athlete = preload("res://athlete.gd")
const NpcCrowd = preload("res://npc_crowd.gd")
const RemoteAthlete = preload("res://remote_athlete.gd")

static func run(suite: Fixture) -> void:
	var dt := Fixture.STEP_SECONDS
	# Bench entries: four distinct ways to sit, reach and lie back.
	var bench_midpoints: Array[Dictionary]=[]
	for style in range(4):
		var bench_actor: Athlete=Athlete.new()
		suite.root.add_child(bench_actor)
		bench_actor.bench_entry_style=style
		bench_actor.walk(0.0,0.0,suite.growth)
		var previous_hip: Vector3=bench_actor.last_pose["hip"]
		var max_mount_step:=0.0
		for frame in range(37):
			var progress:=float(frame)/36.0
			bench_actor.pose(6,0.0,0.0,1.0,60.0,suite.growth,0,false,progress,dt,6)
			suite.check_rig(bench_actor)
			var current_hip: Vector3=bench_actor.last_pose["hip"]
			max_mount_step=maxf(max_mount_step,current_hip.distance_to(previous_hip))
			previous_hip=current_hip
			if frame==18:
				bench_midpoints.append(bench_actor.last_pose.duplicate(true))
		suite.check(max_mount_step<0.16,"Bench entry has a visible pose snap: style "+str(style))
		var previous_exit: Vector3=bench_actor.last_pose["hip"]
		var max_exit_step:=0.0
		for frame in range(1,37):
			var progress:=1.0-float(frame)/36.0
			bench_actor.pose(6,0.0,0.0,1.0,60.0,suite.growth,0,false,progress,dt,6)
			suite.check_rig(bench_actor)
			var current_exit: Vector3=bench_actor.last_pose["hip"]
			max_exit_step=maxf(max_exit_step,current_exit.distance_to(previous_exit))
			previous_exit=current_exit
		suite.check(max_exit_step<0.16,"Bench dismount has a visible pose snap: style "+str(style))
		suite.check(Vector3(bench_actor.last_pose["hip"]).distance_to(Vector3(bench_actor.standing_targets()["hip"]))<0.002,"Bench dismount must return to standing: style "+str(style))
		bench_actor.queue_free()
	await suite.process_frame
	for style in range(1,bench_midpoints.size()):
		var difference:=Vector3(bench_midpoints[0]["hip"]).distance_to(Vector3(bench_midpoints[style]["hip"]))+Vector3(bench_midpoints[0]["shoulder"]).distance_to(Vector3(bench_midpoints[style]["shoulder"]))+Vector3(bench_midpoints[0]["hands"][0]).distance_to(Vector3(bench_midpoints[style]["hands"][0]))
		suite.check(difference>0.045,"Bench entry styles look too similar: "+str(style))
	# Pull-up bars and parallel bars use staged hand-first entries. Each path
	# must stay continuous, finish on the real apparatus anchors, and reverse.
	for ex in [0,5]:
		var entry_midpoints: Array[Dictionary]=[]
		for style in range(4):
			var bar_actor: Athlete=Athlete.new()
			suite.root.add_child(bar_actor)
			bar_actor.equipment_entry_style=style
			bar_actor.walk(0.0,0.0,suite.growth)
			var previous_hip: Vector3=bar_actor.last_pose["hip"]
			var max_step:=0.0
			for frame in range(37):
				var progress:=float(frame)/36.0
				bar_actor.pose(ex,0.0,0.0,1.0,0.0,suite.growth,0,false,progress,dt,ex)
				suite.check_rig(bar_actor)
				var current_hip: Vector3=bar_actor.last_pose["hip"]
				max_step=maxf(max_step,current_hip.distance_to(previous_hip))
				previous_hip=current_hip
				if frame==18:
					entry_midpoints.append(bar_actor.last_pose.duplicate(true))
			suite.check(max_step<0.16,"Equipment mount snaps: ex="+str(ex)+" style="+str(style))
			var anchor_y: float=2.65 if ex==0 else 1.20
			for side in range(2):
				suite.check(absf(Vector3(bar_actor.last_pose["hands"][side]).y-anchor_y)<0.001,"Equipment hand misses final anchor ex="+str(ex))
				suite.check(bar_actor.anatomical_model.last_target_errors[side]<0.008,"Equipment hand IK loses contact ex="+str(ex))
			var previous_exit: Vector3=bar_actor.last_pose["hip"]
			var max_exit_step:=0.0
			for frame in range(1,37):
				var progress:=1.0-float(frame)/36.0
				bar_actor.pose(ex,0.0,0.0,1.0,0.0,suite.growth,0,false,progress,dt,ex)
				suite.check_rig(bar_actor)
				var current_exit: Vector3=bar_actor.last_pose["hip"]
				max_exit_step=maxf(max_exit_step,current_exit.distance_to(previous_exit))
				previous_exit=current_exit
			suite.check(max_exit_step<0.16,"Equipment dismount snaps ex="+str(ex)+" style="+str(style))
			suite.check(Vector3(bar_actor.last_pose["hip"]).distance_to(Vector3(bar_actor.standing_targets()["hip"]))<0.002,"Equipment dismount does not return to standing ex="+str(ex))
			bar_actor.queue_free()
		await suite.process_frame
		for style in range(1,entry_midpoints.size()):
			var difference:=Vector3(entry_midpoints[0]["hip"]).distance_to(Vector3(entry_midpoints[style]["hip"]))+Vector3(entry_midpoints[0]["shoulder"]).distance_to(Vector3(entry_midpoints[style]["shoulder"]))+Vector3(entry_midpoints[0]["hands"][0]).distance_to(Vector3(entry_midpoints[style]["hands"][0]))
			suite.check(difference>0.035,"Equipment entry styles look too similar ex="+str(ex)+" style="+str(style))
	suite.check(is_equal_approx(NpcCrowd.EQUIPMENT_MOUNT_DURATION,0.62),"NPC mount duration matches the player")
	suite.check(is_equal_approx(NpcCrowd.equipment_exit_blend(0.0),1.0),"NPC exit starts fully mounted")
	suite.check(is_equal_approx(NpcCrowd.equipment_exit_blend(0.31),0.5),"NPC exit uses a smooth half-way release")
	suite.check(is_equal_approx(NpcCrowd.equipment_exit_blend(0.62),0.0),"NPC exit reaches standing endpoint")
	suite.check(NpcCrowd.snapshot_mounted("exit",0.5),"NPC remains in equipment pose during exit")
	suite.check(not NpcCrowd.snapshot_mounted("exit",0.0),"NPC releases station after exit")
	var remote_style:=RemoteAthlete.new()
	suite.root.add_child(remote_style)
	remote_style.set_motion({"equipment_entry_style":3,"bench_entry_style":2,"gait_direction":[0,1]})
	suite.check(remote_style.actor.equipment_entry_style==3 and remote_style.actor.bench_entry_style==2,"Co-op peer must replay the host's equipment entry variants")
	suite.check(remote_style.actor.gait_direction_target.is_equal_approx(Vector2(0.0,1.0)),"Co-op peer receives backpedal gait direction")
	remote_style.queue_free()
	await suite.process_frame
