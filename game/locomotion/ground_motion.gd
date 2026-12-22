extends RefCounted
## Per-athlete transient movement. No new save keys, packets or input while mounted.
const GRAVITY := 10.8
const JUMP_VELOCITY := 3.1
const MAX_STEP := 0.22
const SLOW := 1.12
const JOG := 3.15
var surfaces: RefCounted
var flight_pose:=preload("res://locomotion/air_pose.gd").new()
var contact_envelope:=preload("res://locomotion/sole_contact.gd").new()
var airborne := false
var vertical_speed := 0.0
var landing := 0.0
var jump_held := false
var just_landed := false
var driven := false
var last_clearance := 0.0
var mount_from_yaw := 0.0

static func pace(slow: bool, jog: bool, sprint: bool, walk_speed: float, run_speed: float) -> float:
	if slow: return SLOW
	if sprint: return run_speed
	return JOG if jog else walk_speed

func reset(held: bool = false) -> void:
	contact_envelope.reset()
	flight_pose.reset()
	airborne = false
	vertical_speed = 0.0
	landing = 0.0
	jump_held = held
	just_landed = false
	last_clearance = 0.0

func advance(y: float, floor_y: float, dt: float, pressed: bool, fatigue: float) -> float:
	driven = true
	just_landed = false
	if dt <= 0.0: return y
	landing = move_toward(landing, 0.0, 3.8 * dt)
	var edge := pressed and not jump_held
	jump_held = pressed
	if not airborne and edge and landing < 0.20:
		airborne = true
		vertical_speed = lerpf(JUMP_VELOCITY, JUMP_VELOCITY * 0.79, clampf(fatigue, 0.0, 1.0))
	if not airborne and y - floor_y > MAX_STEP:
		airborne = true
		vertical_speed = 0.0
	if airborne:
		y += vertical_speed * dt - 0.5 * GRAVITY * dt * dt
		vertical_speed -= GRAVITY * dt
		if y <= floor_y and vertical_speed <= 0.0:
			landing = clampf(-vertical_speed / JUMP_VELOCITY, 0.0, 1.0)
			y = floor_y
			airborne = false
			vertical_speed = 0.0
			just_landed = true
	else:
		# Feet plant on the top face, but the actor/camera need not pop up a riser.
		y = move_toward(y, floor_y, (1.45 if floor_y > y else 2.0) * dt)
	last_clearance = maxf(0.0, y - floor_y)
	return y

func resolve_surfaces(actor: Node3D) -> bool:
	if not actor.is_inside_tree(): return false
	if not is_instance_valid(surfaces):
		var park := actor.get_tree().get_first_node_in_group("dvor_walkable_surface")
		if is_instance_valid(park): surfaces = park.footing
	return is_instance_valid(surfaces)

func apply_targets(actor: Node3D, pose: Dictionary, scale_y: float, dt:float=0.0) -> void:
	if not resolve_surfaces(actor): return
	var base: float = surfaces.height_at(actor.global_position)
	var unit := maxf(0.1, scale_y)
	var gap := actor.global_position.y - base
	# Replicas already transmit root Y. Do not ground their feet through a jump.
	var flying := airborne if driven else gap > 0.09
	var tuck := smoothstep(0.0, 0.40, maxf(0.0, gap)) if flying else 0.0
	var offsets := Vector2.ZERO
	var sole_rolls := Vector2.ZERO
	for side in range(2):
		var ankle: Vector3 = pose.ankles[side]
		var world := actor.to_global(ankle)
		var source_pitch:float=pose.pitch[side]
		var foot_yaw:float=pose.gait.foot_yaws[side]
		var support: Vector4 = surfaces.sample(world)
		var dy: float = (support.w - actor.global_position.y) / unit
		if not flying and support.y < 0.99999:
			var n := Vector3(support.x,support.y,support.z)
			var heading := actor.global_basis.orthonormalized() * Basis(Vector3.UP,foot_yaw)
			pose.pitch[side] += clampf(atan2(n.dot(heading.z),n.y),-0.35,0.35)
			sole_rolls[side] = clampf(atan2(-n.dot(heading.x),n.y),-0.35,0.35)
		if flying: dy = 0.10 * tuck
		else: dy=contact_envelope.vertical(actor,surfaces,side,ankle,foot_yaw,source_pitch,float(pose.pitch[side]),sole_rolls[side],dy,dt)
		dy = clampf(dy, -MAX_STEP * 2.0, MAX_STEP * 2.0)
		offsets[side] = dy
		pose.ankles[side] = ankle + Vector3.UP * dy
		pose.knees[side] = Vector3(pose.knees[side]) + Vector3(0, dy * 0.65, -0.08 * tuck)
	pose.gait["terrain_rolls"] = sole_rolls
	var pelvis := minf(offsets.x, offsets.y) - 0.075 * landing - 0.085 * tuck
	for key in ["hip", "shoulder", "head"]:
		pose[key] = Vector3(pose[key]) + Vector3.UP * pelvis
	for side in range(2):
		pose.hands[side] = Vector3(pose.hands[side]) + Vector3.UP * (pelvis + 0.07 * tuck)

	flight_pose.apply(actor,pose,flying,gap,vertical_speed,driven,landing)

func pin_apparatus_floor(actor: Node3D, pose: Dictionary, exercise: int, contact: float) -> void:
	if exercise != 1 and exercise != 22: return
	if contact <= 0.0 or not resolve_surfaces(actor): return
	var units := maxf(actor.global_basis.y.length(),0.1)
	var pairs: Array = pose.hands if exercise == 1 else pose.ankles
	for side in range(2):
		var joint: Vector3 = pairs[side]
		var world := actor.to_global(joint)
		var top: float = surfaces.height_at(world)
		if exercise == 1:
			# The palm target is the contact patch; leave only skin clearance.
			joint.y += (top+0.004-world.y)/units*contact
		else:
			# The squat ankle's rest clearance is already in its keyframes.
			joint.y += (top-actor.global_position.y)/units*contact
		pairs[side] = joint
