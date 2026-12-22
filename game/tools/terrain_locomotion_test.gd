extends SceneTree
## Exercises the same height field, rig, motion step and replicated snapshot as play.
const Park = preload("res://workout_park.gd")
const Ground = preload("res://locomotion/ground_motion.gd")
const Footing = preload("res://locomotion/footing.gd")
const Athlete = preload("res://athlete.gd")
const Remote = preload("res://remote_athlete.gd")
var failures := 0
var checks := 0
var growth := [0.3,0.3,0.3,0.3,0.3,0.3]

func _initialize() -> void:
	call_deferred("run")

func require(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func flight(hz: int, fatigue: float) -> float:
	var state := Ground.new()
	var y := 0.0
	var peak := 0.0
	var landings := 0
	for i in range(hz*2):
		y = state.advance(y,0.0,1.0/hz,true,fatigue)
		peak = maxf(peak,y)
		if state.just_landed:
			landings += 1
			require(state.landing > 0.65,"Landing must absorb downward momentum")
	require(landings == 1 and not state.airborne and is_zero_approx(y),"Held space may not auto-bounce")
	state.advance(y,0.0,1.0/hz,false,fatigue)
	state.advance(y,0.0,1.0/hz,true,fatigue)
	require(state.airborne,"Fresh jump is possible after release")
	return peak

func run() -> void:
	var pace := [Ground.pace(true,false,false,2.6,3.9),Ground.pace(false,false,false,2.6,3.9),Ground.pace(false,true,false,2.6,3.9),Ground.pace(false,false,true,2.6,3.9)]
	require(pace[0]<pace[1] and pace[1]<pace[2] and pace[2]<pace[3] and pace[3]<=4.0,"Four ordered, protocol-compatible paces")
	var apex := flight(60,0.0)
	require(absf(flight(120,0.0)-apex)<0.004 and apex>0.38,"Jump arc is frame-rate independent")
	require(flight(60,1.0)<apex*0.8,"Fatigued athlete cannot jump as high")
	var park := Park.new()
	root.add_child(park)
	var surface: Object = park.footing
	var ramp := park.get_node("MobilityRamp") as MeshInstance3D
	for t in [0.08,0.33,0.67,0.92]:
		var d: Vector3 = (ramp.mesh as BoxMesh).size
		var point := ramp.to_global(Vector3(0,d.y/2.0,(t-0.5)*d.z))
		var sample: Vector4 = surface.sample(point)
		require(absf(sample.w-point.y)<0.002,"Height must match the rotated ramp mesh")
		require(Vector3(sample.x,sample.y,sample.z).distance_to(ramp.global_basis.y)<0.005,"Foot frame must use the mesh normal")
	for i in 5:
		var step := Vector3(24.2,0,23.5+0.57*i)
		require(absf(float(surface.height_at(step))-0.11*(1+mini(i,4-i)))<0.003,"Wrong stair tread height")
	var actor := Athlete.new();root.add_child(actor)
	actor.position = Vector3(24.2,0.165,23.785)
	actor.rotation.y = PI/2.0
	# Each ankle lands on a different real step. No synthetic height offset or test-only pose.
	for hz in [60,120]:
		actor.ground_motion.reset()
		for frame in 5: actor.walk(1.0/hz,0.0,growth)
		for side in 2:
			var ankle := actor.to_global(Vector3(actor.last_pose.ankles[side]))
			var sole_height := ankle.y-float(surface.height_at(ankle))
			require(sole_height>0.045 and sole_height<0.12,"Each sole should rest on its own step: "+str(sole_height))
			require(float(actor.anatomical_model.last_foot_errors[side]) < 0.05,"Terrain target must remain reachable by numerical leg IK")
	actor.position=Vector3(22.1,0.165,24.64)
	actor.rotation.y=-PI/2.0
	actor.walk(0.0,0.0,growth)
	require(absf(float(actor.last_pose.pitch[0]))>0.05,"Planted shoe follows an inclined surface")
	actor.position = Vector3(0,0,0)
	actor.rotation.y = 0
	for ex in [0,1,22]:
		actor.walk(0.0,0.0,growth)
		var anchors: Array = []
		for phase in [0.0,0.25,0.75,1.0,0.55,0.0]:
			actor.pose(ex,float(phase),0.0,1.0,0.0,growth,0,false,1.0,1.0/60.0,ex,1.3)
			var pair: Array=actor.last_pose.ankles if ex==22 else actor.last_pose.hands
			if anchors.is_empty(): anchors=pair.duplicate()
			for side in 2:
				require(Vector3(pair[side]).distance_to(anchors[side])<0.012,"Foot/palm must not slide across a full rep: "+str(ex))
				if ex==0 or ex==1:
					require(float(actor.anatomical_model.last_target_errors[side]) < 0.04,"Skinned palm must reach its contact, not just request it")
				if ex==1:
					var contact := actor.to_global(Vector3(pair[side]))
					require(absf(contact.y-float(surface.height_at(contact))-0.004)<0.002,"Push-up palm meets physical top face")
	# Existing co-op payload carries root height; remote leg display cannot cancel jump.
	var remote := Remote.new();root.add_child(remote);remote.set_process(false)
	var now := int(Time.get_ticks_msec())
	var snap := [24.2,0.73,24.64,0,0,0,0.0,0.0,1.0,0,0,0,1.0,growth,2,-1.0,0.0,0,0.0]
	remote.set_snapshot(snap,"guest",now,1,now)
	for frame in 3: remote._process(1.0/60.0)
	require(remote.global_position.y>0.6,"Remote root retains transmitted jump height")
	for side in 2:
		var ankle := remote.actor.to_global(Vector3(remote.actor.last_pose.ankles[side]))
		require(ankle.y-float(surface.height_at(ankle))>0.28,"Remote shoes cannot be glued to the ground during jump")
	print("Terrain locomotion: ",checks," checks, ",failures," failures")
	remote.free(); actor.free(); park.free()
	quit(1 if failures>0 else 0)
