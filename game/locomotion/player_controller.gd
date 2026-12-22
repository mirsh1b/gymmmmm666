extends RefCounted
## Camera-relative player translation, vertical motion and feedback.
const State = preload("res://core/session_state.gd")
const Ground = preload("res://locomotion/ground_motion.gd")

static func walk_step(g: State, dt: float) -> void:
	# Input axes use forward = -Y and retreat = +Y.
	var local := Vector2.ZERO
	local.x=float(Input.is_physical_key_pressed(KEY_D))-float(Input.is_physical_key_pressed(KEY_A))
	local.y=float(Input.is_physical_key_pressed(KEY_S))-float(Input.is_physical_key_pressed(KEY_W))

	advance(g,dt,local,Input.is_physical_key_pressed(KEY_CTRL),Input.is_physical_key_pressed(KEY_ALT),Input.is_physical_key_pressed(KEY_SHIFT),Input.is_physical_key_pressed(KEY_SPACE))

static func advance(g: State, dt: float, local: Vector2, slow: bool, jog: bool, sprinting: bool, jump: bool) -> void:
	local=local.limit_length(1.0)
	g.athlete.ground_motion.surfaces=g.yard.park.footing
	g.recover_locker_overlap()
	var recoil_delta:=Vector3.ZERO
	if g.athlete.motion_mode==-1:
		recoil_delta=g.collision_recoil_velocity*dt
		g.collision_recoil_velocity=g.collision_recoil_velocity.move_toward(Vector3.ZERO,dt*3.2)
	else:
		g.collision_recoil_velocity=Vector3.ZERO
	var speed: float=g.net_walk_speed
	# Airborne motion retains takeoff momentum. Turning the camera in flight
	# cannot redirect the body as aggressively as pushing against a planted foot.
	var steering_dt: float=dt*(0.18 if g.athlete.ground_motion.airborne else 1.0)
	if g.athlete.motion_mode!=-1:
		g.walk_angular_velocity=0.0
	var target_speed: float=0.0
	var intended_turn: float=0.0
	var target_direction: Vector3=g.walk_motion_direction
	if local.length_squared()>0.0001:
		g.resting=false
		var move_intent: Dictionary=State.LocomotionSteering.intent(local,g.yard.rendered_yaw,g.athlete.rotation.y)
		var rotate_to_direction: bool=bool(move_intent.rotate)
		var desired := Ground.pace(slow, jog, sprinting, State.Athlete.WALK_SPEED, State.Athlete.RUN_SPEED)
		# Backpedalling and lateral movement are controlled, not full-speed
		# sprinting. Diagonals are normalized before the speed is applied.
		var backward_amount: float=clampf(local.y,0.0,1.0)
		var lateral_amount: float=absf(local.x)
		var directional_slowdown: float=maxf(backward_amount*(0.32 if sprinting else 0.34),lateral_amount*(0.24 if sprinting else 0.28))
		desired*=1.0-directional_slowdown
		if rotate_to_direction:
			var heading: float=float(move_intent.heading)
			intended_turn=wrapf(heading-g.athlete.rotation.y,-PI,PI)
			if speed<0.01:
				g.walk_angular_velocity=0.0
			var steering: Dictionary=State.LocomotionSteering.step(g.athlete.rotation.y,g.walk_angular_velocity,heading,speed,desired,steering_dt)
			g.athlete.rotation.y=float(steering.yaw)
			g.walk_angular_velocity=float(steering.angular)
			target_speed=float(steering.speed)
			# Forward locomotion follows the body as it turns, never the
			# unachieved camera heading.
			target_direction=Vector3.FORWARD.rotated(Vector3.UP,g.athlete.rotation.y)
		else:
			g.walk_angular_velocity=State.LocomotionSteering.release(g.walk_angular_velocity,dt)
			g.athlete.rotation.y+=g.walk_angular_velocity*dt
			target_speed=desired
			target_direction=move_intent.world
	else:
		g.walk_angular_velocity=State.LocomotionSteering.release(g.walk_angular_velocity,dt)
		g.athlete.rotation.y+=g.walk_angular_velocity*dt
	# A full reversal brakes before changing travel direction. Side changes
	# blend velocity smoothly, so collision recovery never snaps through props.
	if State.LocomotionSteering.reversing(g.walk_motion_direction,target_direction,speed):
		speed=move_toward(speed,0.0,4.05*steering_dt)
		if speed<=0.08:
			g.walk_motion_direction=target_direction.normalized()
	else:
		if target_speed>0.08:
			g.walk_motion_direction=State.LocomotionSteering.blend_direction(g.walk_motion_direction,target_direction,speed,steering_dt)
		speed=State.Athlete.locomotion_speed(speed,target_speed,steering_dt)
	var displacement:=g.walk_motion_direction*speed*dt
	var base_candidate:=g.athlete.position
	if g.try_npc_collision(displacement,dt):
		speed=0.0
	else:
		base_candidate=State.MovementGuard.move(g.athlete.position,displacement,g.walk_blocked,g.yard.park.constrain)
		var base_delta:=base_candidate-g.athlete.position
		speed=base_delta.length()/maxf(dt,0.00001)
	var recoil_candidate:=State.MovementGuard.move(base_candidate,recoil_delta,g.walk_blocked,g.yard.park.constrain)
	var actual_delta:=recoil_candidate-g.athlete.position
	var recoil_actual:=recoil_candidate-base_candidate
	var floor_y: float=g.yard.park.footing.height_at(recoil_candidate)
	recoil_candidate.y=g.athlete.ground_motion.advance(g.athlete.position.y,floor_y,dt,jump,g.athlete.gait_fatigue)
	if g.athlete.ground_motion.just_landed:
		g.athlete.reset_gait_contacts()
		g.courtyard_audio.play_at("landing",recoil_candidate,-19.0)
	g.athlete.position=recoil_candidate
	if actual_delta.length_squared()>0.000001:
		g.walk_motion_direction=actual_delta.normalized()
	var recoil_speed:=recoil_actual.length()/maxf(dt,0.00001)
	var visual_speed:=maxf(speed,recoil_speed*0.55)
	if visual_speed>0.04:
		# Project onto the athlete's local axes. Positive 3D yaw rotates
		# clockwise on X/Z, the opposite of a positive Vector2 angle.
		var local_motion:=g.walk_motion_direction.rotated(Vector3.UP,-g.athlete.rotation.y)
		g.walk_gait_direction=Vector2(local_motion.x,local_motion.z).normalized()
		if g.walk_gait_direction.length_squared()<0.0001:
			g.walk_gait_direction=Vector2(0.0,-1.0)
	else:
		g.walk_gait_direction=Vector2(0.0,-1.0)
	g.athlete.set_gait_direction(g.walk_gait_direction)
	g.net_walk_speed=speed
	if speed>0.0:
		g.preview_stage=-1
	var display_growth: Array = g.growth
	if g.preview_stage >= 0:
		var value: float = float(State.PREVIEW_STAGES[g.preview_stage])
		display_growth = [value,value,value,value,value,value]
	var display_physique: Dictionary=g.physique
	if g.preview_stage>=0:
		display_physique=State.Physique.clean({"tone":g.physique.tone,"fat":g.physique.fat},display_growth)
	g.athlete.anatomical_model.set_physique(display_physique,display_growth)
	g.athlete.set_gait_intent(intended_turn)
	g.athlete.walk(dt, visual_speed, display_growth)
	if not g.athlete.ground_motion.airborne:
		g.courtyard_audio.walk_pose(g.athlete,visual_speed,g.yard.park)
	g.courtyard_audio.exert(dt, g.athlete.position + Vector3(0,1.55,0), visual_speed>State.Athlete.WALK_SPEED+0.2, maxf(g.max_fatigue(),30.0 if visual_speed>State.Athlete.WALK_SPEED+0.2 else 0.0))
	g.courtyard_audio.loaded_bar(dt,g.athlete.position,0.0,false)
	g.yard.target = g.athlete.position + Vector3(0, 1.14, 0)
	g.scale_active = g.athlete.position.distance_to(g.yard.scale_position) < 0.28
	var near := State.Stations.nearest(g.athlete.position)
	# Reuse one availability decision for the prompt and the mouse shortcut.
	# toggle_mount still checks live reservations again at input time.
	g.station_open_for_training = near >= 0 and not g.all_occupied_stations().has(near)
	if g.resting:
		g.message = "Восстанавливаешься… Движение или E отменят отдых."
	elif g.toast_time > 0.0:
		g.toast_time = maxf(0.0, g.toast_time - dt)
		g.message = g.toast
	else:
		g.message = ("ОСМОТР · %d кг · F2 — следующий · ПКМ — камера" % (State.PREVIEW_MASS[g.preview_stage])) if g.preview_stage >= 0 else ("E — шкафчик / причёски" if g.locker_near() else ("Весы · твои показатели" if g.scale_active else (g.nearby_station_hint(near, g.station_open_for_training) if near >= 0 else "WASD — шаг  ·  Ctrl — медленно  ·  Alt — бег  ·  Shift — спринт  ·  Пробел — прыжок")))
