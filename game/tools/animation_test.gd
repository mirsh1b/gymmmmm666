extends "res://tools/animation_cases/fixture.gd"
const Steering = preload("res://locomotion_steering.gd")
const RemoteAthlete = preload("res://remote_athlete.gd")
const Gait = preload("res://tools/animation_cases/gait.gd")
const SteeringCases = preload("res://tools/animation_cases/steering.gd")
const Apparatus = preload("res://tools/animation_cases/apparatus.gd")
const Recovery = preload("res://tools/animation_cases/recovery.gd")
const Mounts = preload("res://tools/animation_cases/mounts.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	# The local direction must reflect rendered movement, not the NPC's
	# intended heading, while the body rotates through a corner.
	for yaw in [0.0,PI*0.5,-PI*0.5,PI]:
		var travel: Vector3=Vector3.FORWARD.rotated(Vector3.UP,yaw)
		check(RemoteAthlete.local_travel_direction(travel,yaw).distance_to(Vector2(0,-1))<0.0001,"NPC actual forward travel")
		var lateral: Vector3=Vector3.RIGHT.rotated(Vector3.UP,yaw)
		check(RemoteAthlete.local_travel_direction(lateral,yaw).distance_to(Vector2(1,0))<0.0001,"NPC actual lateral travel")
	for identity in range(30):
		check(absf(Athlete.idle_gaze(59.99999,identity)-Athlete.idle_gaze(0.0,identity))<0.0001,"Idle gaze continuous across network clock wrap")
	check(not is_equal_approx(Athlete.idle_gaze(8.0,1),Athlete.idle_gaze(8.0,2)),"Resident gaze varies with identity")
	# Camera/body yaw conversion must preserve the same local gait direction.
	for yaw in [0.0,PI*0.5,-PI*0.5,PI]:
		var forward_intent: Dictionary=Steering.intent(Vector2(0.0,-1.0),yaw,yaw)
		var forward_local: Vector2=forward_intent.local
		check(forward_local.distance_to(Vector2(0.0,-1.0))<0.0001,"Forward gait changed under body yaw")
		var backward_intent: Dictionary=Steering.intent(Vector2(0.0,1.0),yaw,yaw)
		var backward_local: Vector2=backward_intent.local
		check(backward_local.distance_to(Vector2(0.0,1.0))<0.0001,"Backward gait changed under body yaw")
		var side_intent: Dictionary=Steering.intent(Vector2(1.0,0.0),yaw,yaw)
		var side_local: Vector2=side_intent.local
		check(side_local.distance_to(Vector2(1.0,0.0))<0.0001,"Strafe gait changed under body yaw")
	actor = Athlete.new()
	root.add_child(actor)
	if not actor.anatomical_model.loaded:
		push_error("Character mesh did not load")
		quit(1)
		return

	await Gait.run(self)
	await SteeringCases.run(self)
	await Apparatus.run(self)
	Recovery.run(self)
	await Mounts.run(self)
	print("Animation regression: length error=",max_length_error," grip error=",max_grip_error," stance error=",max_stance_error," failures=",failures)
	quit(0 if failures==0 else 1)
