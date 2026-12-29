extends "res://athlete_modules/athlete_rig.gd"
## Ground locomotion and contact history on the shared character rig.
const AccadLocomotion = preload("res://accad_locomotion.gd")

# A uniform root transform preserves the skinned mesh and bone proportions.
# Apparatus targets compensate for fixed world dimensions.
func set_height_cm(value: Variant) -> void:
	var next: int = Genetics.clean(value)
	if next==height_cm and is_equal_approx(scale.x,Genetics.body_scale(next)):
		return
	height_cm=next
	stature_scale=Genetics.body_scale(next)
	scale=Vector3.ONE*stature_scale
	if is_instance_valid(anatomical_model):
		anatomical_model.set_frame_breadth(Genetics.frame_breadth(next))
		anatomical_model.set_stature(stature_scale)
	gait_history=false
	reset_gait_contacts()
	if is_instance_valid(bar):
		bar.scale=Vector3.ONE/stature_scale
	if is_instance_valid(hanging):
		hanging.scale=Vector3.ONE/stature_scale

# A distance-driven gait: alternating support and swing, heel strike, toe
# off, opposed arm swing, weight transfer and small counter-rotation.
# Human locomotion: separate pelvis/chest counter-rotation, loading and
# toe-off, delayed knee recovery, and a two-link arm swing. Contact feet
# are world anchored; swing starts at the last actual support location.
# Authored non-sinusoidal phase curves with bounded cubic interpolation.
func gait_profile(samples: Array, phase: float) -> float:
	var x: float = clampf(phase,0.0,1.0)*float(samples.size()-1)
	var i: int = mini(int(floor(x)),samples.size()-2)
	var u: float = x-float(i)
	var p0: float = float(samples[maxi(i-1,0)])
	var p1: float = float(samples[i])
	var p2: float = float(samples[i+1])
	var p3: float = float(samples[mini(i+2,samples.size()-1)])
	var m1: float = (p2-p0)*0.5
	var m2: float = (p3-p1)*0.5
	if i==0:
		m1 = 0.0
	if i==samples.size()-2:
		m2 = 0.0
	var u2: float = u*u
	var u3: float = u2*u
	return clampf((2.0*u3-3.0*u2+1.0)*p1+(u3-2.0*u2+u)*m1+(-2.0*u3+3.0*u2)*p2+(u3-u2)*m2,minf(p1,p2),maxf(p1,p2))

# Approximate the shoe contact patch, not just the ankle joint.
# Lower envelope of the actual shoe mesh in ankle-relative (z,y) metres.
# Mirrored feet share the same sole; these seven hull points cover the full
# walking/running pitch range. Unlike a guessed pivot, this cannot sink toes.
const SOLE_PROFILE = [Vector2(-0.19559,-0.06993),Vector2(-0.18983,-0.07152),Vector2(-0.17665,-0.07267),Vector2(-0.10204,-0.07365),Vector2(0.03189,-0.07211),Vector2(0.04103,-0.06972),Vector2(0.04478,-0.06855)]

func shoe_roll_offset(pitch: float, yaw: float, ankle_height: float) -> Vector3:
	var pivot_z: float = lerpf(-0.178,0.038,smoothstep(-0.045,0.045,pitch))
	var pivot := Vector3(0,-ankle_height,pivot_z)
	var delta: Vector3 = pivot-Quaternion(Vector3.RIGHT,pitch)*pivot
	var lowest: float = INF
	for sole in SOLE_PROFILE:
		lowest = minf(lowest,sole.y*cos(pitch)-sole.x*sin(pitch))
	delta.y = maxf(0.0,-lowest-ankle_height)
	return delta.rotated(Vector3.UP,yaw)

# Shared ground-motion envelope, used by gameplay and the rendered review.
# Ease out of rest, build momentum, then taper into the requested speed.
static func locomotion_speed(current: float, desired: float, dt: float) -> float:
	var gap: float = absf(desired-current)
	var rate: float
	if desired>current:
		rate = (2.1+2.7*smoothstep(0.0,1.4,current))*(0.48+0.52*smoothstep(0.0,0.8,gap))
		# Sprint has a measured acceleration phase (~2 seconds from rest).
		# Keep normal walking acceleration responsive.
		if desired>WALK_SPEED+0.01:
			rate /= 2.0
	else:

		# Ease out of momentum: progressively reduce deceleration near the
		# target instead of slamming the last step into a stationary pose.
		rate = (1.65+2.35*smoothstep(0.0,2.4,gap))*(0.60+0.40*smoothstep(0.0,0.65,gap))
	return move_toward(current,desired,maxf(0.0,dt)*rate)

# Remote snapshots update a phase error, not the pose itself.
func synchronize_gait_phase(phase: float, immediate: bool = false) -> void:
	if not is_finite(phase):
		return
	if immediate:
		walk_phase = fposmod(phase,1.0)
		gait_phase_error = 0.0
		motion_matching.reset()
	else:
		gait_phase_error = wrapf(phase-walk_phase,-0.5,0.5)

# Cross-sections measured from torso-weighted vertices of all anatomy morphs.
# X radius, front depth, back depth; rows from pelvis to shoulders.
const BodyClearance=preload("res://body_clearance.gd")
const ARM_TORSO_SLIM=BodyClearance.ARM_TORSO_SLIM
const ARM_TORSO_MID=BodyClearance.ARM_TORSO_MID
const ARM_TORSO_FULL=BodyClearance.ARM_TORSO_FULL

func run_arm_clearance(point: Vector3, shoulder: Vector3, up: Vector3, right: Vector3, back: Vector3, side: float, growth: float, radius: float) -> float:
	return BodyClearance.lateral_push(point,shoulder,up,right,back,side,growth,radius,Genetics.frame_breadth(height_cm),pow(stature_scale,-1.5))

func set_walk_style(value: int,identity: int=-1) -> void:
	var clean := WalkStyle.clean(value)
	if clean==walk_style_id and identity==walk_identity and not walk_style_profile.is_empty():
		return
	walk_style_id=clean
	walk_identity=identity
	walk_style_profile=WalkStyle.profile(clean,identity)
	motion_matching.reset(true)

func set_run_style(value: int,identity: int=-1) -> void:
	var clean:=RunStyle.clean(value)
	if clean==run_style_id and identity==run_identity and not run_style_profile.is_empty():
		return
	run_style_id=clean
	run_identity=identity
	run_style_profile=RunStyle.profile(clean,identity)

# Invalidate every world-space foot contact together. Keeping even one old
# anchor after a teleport, height change or exercise transition can pull a
# leg toward the previous location on the next stance frame.
func reset_gait_contacts() -> void:
	planted=[false,false]
	gait_was_support=[false,false]
	swing_offsets=[Vector3.ZERO,Vector3.ZERO]
	sole_anchors=[Vector3.ZERO,Vector3.ZERO]
	sole_yaws=[0.0,0.0]
	plant_points=[Vector3.ZERO,Vector3.ZERO]
	last_gait_world=[Vector3.ZERO,Vector3.ZERO]
	last_gait_ankles=[Vector3.ZERO,Vector3.ZERO]
	settle_keep=[false,false]
	gait_restart=1.0
	gait_settle=1.0
	turn_motion.reset()

# Keep both coordinates: the last actual contact for pinning and its
# initial local offset for deciding whether a recovery step is necessary.
func _remember_step() -> void:
	settle_pitches = last_pose.get("pitch",[0.0,0.0]).duplicate()
	var prior_gait: Dictionary = last_pose.get("gait",{})
	settle_yaws = prior_gait.get("foot_yaws",[0.0,0.0]).duplicate()
	for n in range(2):
		settle_world[n]=last_gait_world[n]
		settle_source[n]=to_local(settle_world[n]) if is_inside_tree() else last_gait_ankles[n]
		settle_keep[n]=false

func set_muscle_power(value: Variant) -> void:
	var power: float=float(value) if value is float or value is int else 60.0
	visual_muscle_power=power if is_finite(power) else 60.0

func set_gait_fatigue(normalized: float) -> void:
	gait_fatigue_target=clampf(normalized,0.0,1.0) if is_finite(normalized) else 0.0
	if is_instance_valid(anatomical_model):
		anatomical_model.set_workout_fatigue(gait_fatigue_target)

func set_gait_intent(turn: float) -> void:
	gait_intent_turn=clampf(turn,-PI,PI) if is_finite(turn) else 0.0

func set_gait_direction(direction: Vector2) -> void:
	if not direction.is_finite() or direction.length_squared()<0.0001:
		gait_direction_target=Vector2(0.0,-1.0)
	else:
		gait_direction_target=direction.normalized()

func matched_walk_channel(kind: String,phase: float,index: int) -> float:
	var base: float=WalkStyle.channel(walk_style_profile[kind],phase,index)
	return motion_matching.channel(kind,phase,index,base)

# Deterministic look-and-hold rather than constant metronomic head sway.
# Twelve five-second slots form a seamless 60 s replicated idle clock.
static func idle_gaze(clock: float,identity: int) -> float:
	var offset: float=float(maxi(identity,0))*0.73
	var elapsed: float=fposmod(clock+offset,60.0)
	var slot: int=floori(elapsed/5.0)
	var from: float=sin(float(slot)*2.399+offset)*0.13
	var to: float=sin(float(posmod(slot+1,12))*2.399+offset)*0.13
	var weight: float=smoothstep(0.55,1.75,fposmod(elapsed,5.0))
	return lerpf(from,to,weight)

func walk(dt: float, speed: float, muscles: Array) -> void:
	if is_instance_valid(anatomical_model):
		anatomical_model.contraction_dt=dt if dt>0.0 else 1.0/60.0
		anatomical_model.external_load=clampf(speed/maxf(RUN_SPEED,0.01),0.0,1.0)
	if run_style_profile.is_empty():
		set_run_style(run_style_id,run_identity)
	var sprint: Array=run_style_profile
	if walk_style_profile.is_empty():
		set_walk_style(walk_style_id,walk_identity)
	var style: Dictionary=walk_style_profile
	if motion_mode != -1:
		reset_gait_contacts()
		physical_fall = null
		physical_fall_progress = -1.0
		physical_recovery_source.clear()
		return_source = last_pose.duplicate(true)
		return_arm_state = anatomical_model.capture_running_return_arms() if is_instance_valid(anatomical_model) and anatomical_model.loaded else {}
		return_time = 0.0
		return_mode = 0 if motion_mode==7 else (-1 if motion_mode<0 else motion_mode)
		return_grip = last_grip
		switch_source.clear()
		motion_mode = -1
		gait_history = false
		motion_matching.reset()
	if dt<=0.0 or not gait_history:
		reset_gait_contacts()
		gait_dynamics.reset()
		exercise_dynamics.reset()
		previous_gait_origin = global_position if is_inside_tree() else position
		previous_gait_yaw = global_rotation.y if is_inside_tree() else rotation.y
		previous_requested_speed = speed
		gait_turn = 0.0
		gait_accel = 0.0
		gait_history = true
		gait_turn_bank=0.0
		gait_head_lead=0.0
		gait_pelvis_height=-1.0
	var origin: Vector3 = global_position if is_inside_tree() else position
	var yaw: float = global_rotation.y if is_inside_tree() else rotation.y
	var begin_stop: bool=false
	if dt>0.0:
		var expected_motion: float=maxf(absf(speed),maxf(absf(previous_requested_speed),absf(gait_speed)))*dt
		var discontinuity_limit: float=maxf(0.18,expected_motion*1.25+0.08)
		var discontinuity: bool = origin.distance_to(previous_gait_origin)>discontinuity_limit
		if discontinuity:
			reset_gait_contacts()
			gait_dynamics.reset()
			motion_matching.reset()
			gait_turn = 0.0
			gait_accel = 0.0
			gait_turn_bank=0.0
			gait_head_lead=0.0
			gait_pelvis_height=-1.0
		else:
			var response: float = 1.0-exp(-dt*9.0)
			gait_turn = lerpf(gait_turn,clampf(wrapf(yaw-previous_gait_yaw,-PI,PI)/dt,-8.0,8.0),response)
			gait_accel = lerpf(gait_accel,clampf((speed-previous_requested_speed)/dt,-12.0,12.0),response)
			if speed<0.08 and previous_requested_speed>=0.08:
				begin_stop=true
				_remember_step()
				gait_settle=0.0
				gait_restart=1.0
				# Finish the swing before relocating the support foot.
				if gait_was_support[0]!=gait_was_support[1]:
					settle_first=1 if gait_was_support[0] else 0
				else:
					settle_first=0 if settle_source[0].y+absf(settle_source[0].z)*0.3 > settle_source[1].y+absf(settle_source[1].z)*0.3 else 1
			elif speed>=0.08 and previous_requested_speed<0.08:
				_remember_step()
				gait_restart=0.0
				gait_settle=1.0
			gait_restart=minf(1.0,gait_restart+dt/0.14)
			gait_settle=minf(1.0,gait_settle+dt/0.48)
	previous_gait_origin = origin
	previous_gait_yaw = yaw
	previous_requested_speed = speed
	if dt<=0.0:
		motion_matching.reset()
		gait_fatigue=gait_fatigue_target
		gait_speed = speed
		return_source.clear()
		planted = [false,false]
		gait_was_support = [false,false]
		swing_offsets = [Vector3.ZERO,Vector3.ZERO]
	else:
		gait_speed = move_toward(gait_speed,speed,dt*(11.5 if speed>gait_speed else 13.0))
	gait_fatigue=lerpf(gait_fatigue,gait_fatigue_target,1.0-exp(-maxf(dt,0.0)*1.7))
	if dt>0.0:
		var direction_goal: Vector2=gait_direction_target if speed>0.08 else Vector2(0.0,-1.0)
		var current_angle: float=atan2(gait_direction.x,-gait_direction.y)
		var target_angle: float=atan2(direction_goal.x,-direction_goal.y)
		var direction_response: float=1.0-exp(-dt*12.0)
		var direction_angle: float=lerp_angle(current_angle,target_angle,direction_response)
		gait_direction=Vector2(sin(direction_angle),-cos(direction_angle)).normalized()
	var backward_weight: float=clampf(gait_direction.y,0.0,1.0)
	var side_weight: float=clampf(absf(gait_direction.x),0.0,1.0)
	var directional_weight: float=clampf(maxf(backward_weight,side_weight*0.96),0.0,1.0)
	var amount: float=clampf(gait_speed/WALK_SPEED,0.0,1.0)
	var running: float=smoothstep(WALK_SPEED,RUN_SPEED,gait_speed)*(1.0-0.88*directional_weight)
	var moving: float = smoothstep(0.0,0.65,gait_speed)
	# Acceleration-specific body drive, independent of the run blend.
	var launch: float = smoothstep(0.1,1.2,gait_accel)*smoothstep(0.0,0.85,gait_speed)*(1.0-smoothstep(2.4,RUN_SPEED,gait_speed))
	idle_clock = fposmod(idle_clock+maxf(dt,0.0),60.0)
	var idle: float = 1.0-moving
	# Presentation-only weight for D7's relaxed cervical frame. Do not alter
	# any controller, foot, arm, hip or exercise target.
	var neutral_idle:float=(1.0-smoothstep(0.025,0.20,gait_speed))*(1.0-smoothstep(0.03,0.25,absf(gait_turn)))*smoothstep(0.5,1.0,gait_settle)
	var person_phase: float=float(maxi(walk_identity,0))*0.71
	var tired: float=smoothstep(0.25,0.95,gait_fatigue)
	# Integrate the respiratory phase instead of changing its frequency
	# against an absolute time; fatigue must not snap the current breath.
	if not gait_breath_ready:
		gait_breath_phase=fposmod(idle_clock*TAU/4.0+person_phase,TAU)
		gait_breath_ready=true
	gait_breath_phase=fposmod(gait_breath_phase+maxf(dt,0.0)*TAU/(4.0-1.25*tired),TAU)
	var breath: float=sin(gait_breath_phase)*idle*(1.0+0.38*tired)
	# Periods divide the existing replicated 60-second idle clock. No
	# discontinuity when that clock wraps on either network peer.
	var weight_shift: float=(0.72*sin(idle_clock*TAU*9.0/60.0+person_phase)+0.28*sin(idle_clock*TAU/12.0+person_phase*0.73))*idle
	# Keep gameplay movement speeds, but use distinct walking/running cadence.
	var walk_stance: float=lerpf(0.67,float(style.stance),amount)
	# Prefer longer, less hurried steps at everyday NPC speeds. The reach
	# cap still prevents hyperextension at the fast playable walk speed.
	var capture_cadence: float=lerpf(motion_matching.cadence_scale(),1.0,directional_weight)
	# More developed torsos have slightly slower natural cadence and
	# quieter counter-rotation; world movement and reach limits are unchanged.
	var build: float=smoothstep(0.35,1.60,(float(muscles[0])+float(muscles[1])+float(muscles[2])+float(muscles[5]))*0.25)
	var walk_cycle: float=lerpf(1.17,0.73,smoothstep(0.55,2.4,gait_speed))*float(style.cadence)*capture_cadence*(1.0-0.085*tired)*(1.0+0.045*build)
	walk_cycle=minf(walk_cycle,0.84*stature_scale/maxf(gait_speed*walk_stance,0.01))
	var cycle: float=lerpf(lerpf(walk_cycle,RunCapture.CYCLE*float(sprint[0]),running)*(1.0-0.09*launch),0.72*float(style.cadence),directional_weight)
	var stance: float=lerpf(lerpf(walk_stance,RunCapture.STANCE,running),0.58,directional_weight)
	# A lateral step brings the trailing foot in, not through the lead
	# leg. Bound the travel in one support interval, not the player speed.
	var shuffle: float=smoothstep(0.08,0.68,side_weight)
	var side_cycle: float=lerpf(0.68,0.49,smoothstep(0.30,1.9,gait_speed))*float(style.cadence)
	side_cycle=minf(side_cycle,(0.79+0.11*smoothstep(1.9,3.0,gait_speed))*stature_scale/maxf(gait_speed,0.01))
	cycle=lerpf(cycle,side_cycle,shuffle)
	stance=lerpf(stance,lerpf(0.55,0.355,smoothstep(0.2,1.9,gait_speed)),shuffle)
	var half_stride: float = gait_speed*cycle*stance*0.5/stature_scale
	if dt>0.0 and gait_speed>0.01:
		# The support foot travels speed * cycle * stance in body space.
		# Applying a second speed fade to phase made slow walkers slide
		# past a pinned shoe, then hurry through an unnaturally short swing.
		var advance: float = dt/cycle
		# Slow travel is still walking: phase and stride must agree with
		# world displacement. Fade only in the sub-threshold idle blend.
		advance *= lerpf(0.30,1.0,smoothstep(0.01,0.08,gait_speed))
		var correction: float = clampf(gait_phase_error*(1.0-exp(-dt*5.0)),-advance*0.28,advance*0.28)
		walk_phase = fposmod(walk_phase+advance+correction,1.0)
		gait_phase_error -= correction
	elif gait_speed<=0.01:
		gait_phase_error = 0.0
		planted = [false,false]
		gait_was_support = [false,false]
		swing_offsets = [Vector3.ZERO,Vector3.ZERO]
	motion_matching.update(dt,walk_phase,gait_speed,gait_turn+gait_intent_turn*1.2,gait_accel,tired,walk_style_id,walk_identity,style,running,directional_weight)
	var phase_angle: float = walk_phase*TAU
	# Weight acceptance is not the same as the full-speed run blend. A
	# resident walking at 1.15 m/s already fully loads each leg. Previously
	# its pelvis, arm swing and toe clearance were all scaled by 1.15/2.6.
	var walking_weight:float=smoothstep(0.10,1.10,gait_speed)*(1.0-running)*(1.0-directional_weight*0.90)
	# Body/arm timing from two real male performers; keep directional, fatigue,
	# restrained/asymmetric profiles and all contact solving intact.
	var capture_mix: float = smoothstep(0.25,1.1,gait_speed)*(1.0-directional_weight)*(1.0-0.60*tired)
	if walk_style_id >= 5:
		capture_mix *= 0.25
	var walk_clip: int = posmod(walk_identity,2)
	var run_clip: int = 2 if walk_clip == 0 else 3
	var load_wave:float=-sin(phase_angle-0.18)
	var load_event:float=sin(phase_angle*2.0-1.42)
	# The captured phase starts at right-foot contact; left is half a cycle later.
	var capture_phase: float = fposmod(walk_phase+0.5,1.0)
	var ankle_height: float = 0.074
	var leg_reach: float = 0.880
	var hip_width: float = 0.112
	var shoulder_width: float = 0.192
	var upper_arm: float = 0.259
	var forearm: float = 0.267
	var hand_length: float = 0.153
	if is_instance_valid(anatomical_model) and anatomical_model.loaded:
		anatomical_model.update_growth(muscles)
		ankle_height = (anatomical_model.rest_a[7].y+anatomical_model.rest_a[13].y)*0.5
		leg_reach = minf(anatomical_model.bone_length(5)+anatomical_model.bone_length(6),anatomical_model.bone_length(11)+anatomical_model.bone_length(12))-0.0015
		hip_width = absf(anatomical_model.rest_a[5].x)
		shoulder_width = absf(anatomical_model.rest_a[2].x)
		upper_arm = anatomical_model.bone_length(2)
		forearm = anatomical_model.bone_length(3)
		hand_length = anatomical_model.bone_length(4)
	var standing_height: float = ankle_height+leg_reach-0.002
	# Move the centre of mass toward the supporting leg, not the swing leg.
	# Lateral acceleration drives body banking; the head anticipates
	# the bend without following every oscillation of the pelvis.
	var desired_bank: float=clampf(atan(gait_speed*gait_turn/9.81)*0.46-gait_direction.x*0.045*side_weight,-0.16,0.16)*moving
	var desired_head: float=clampf(gait_turn*0.052+gait_intent_turn*0.09,-0.24,0.24)*moving
	gait_turn_bank=lerpf(gait_turn_bank,desired_bank,1.0-exp(-maxf(dt,0.0)*9.0))
	gait_head_lead=lerpf(gait_head_lead,desired_head,1.0-exp(-maxf(dt,0.0)*13.0))
	var turn_lean: float = gait_turn_bank
	var braking: float = clampf(gait_accel/12.0,-1.0,1.0)*amount
	var brake_drive: float = smoothstep(0.15,3.8,-gait_accel)*smoothstep(0.0,1.1,gait_speed)
	var walk_lateral: float=matched_walk_channel("body",walk_phase,1)*0.86*(1.0-0.72*directional_weight)
	var lateral: float = lerpf(walk_lateral,RunCapture.channel(capture_phase,1)*float(sprint[6]),running)*amount+0.009*weight_shift-turn_lean*0.35
	# Walk rises over a planted leg. Run compresses on loading and rebounds
	# into flight, with less artificial bounce at mid-stance.
	var walking_bob: float = matched_walk_channel("body",walk_phase,0)*0.85*(1.0-0.14*tired)
	var running_bob: float = RunCapture.channel(capture_phase,0)*float(sprint[6])
	var loading: float = lerpf(walking_bob,running_bob,running)*amount
	# Peak lateral load occurs after acceptance, not at heel strike.
	# Let the COM travel above the loaded foot before unloading onto the
	# other. Keep individual styles and running/side-step capture intact.
	lateral=lerpf(lateral,0.0265*load_wave+0.29*walk_lateral-turn_lean*0.35,walking_weight)
	loading=lerpf(loading,0.016*load_event+0.36*walking_bob,walking_weight)
	lateral=lerpf(lateral,lerpf(AccadLocomotion.channel(walk_clip,walk_phase,1),AccadLocomotion.channel(run_clip,walk_phase,1),running)*moving-turn_lean*0.35,capture_mix*0.55)
	loading=lerpf(loading,lerpf(AccadLocomotion.channel(walk_clip,walk_phase,0),AccadLocomotion.channel(run_clip,walk_phase,0),running)*moving,capture_mix*0.42)
	var hip := Vector3(lateral+0.014*gait_direction.x*side_weight,standing_height-lerpf(0.026,0.039,running)*amount+loading-0.018*launch-0.012*brake_drive-0.012*tired*(1.0-running)*moving,(-0.027+0.012*sin(2.0*phase_angle-0.60))*running-0.013*braking-0.026*launch+0.022*brake_drive)
	# First yield at the knee, then pass taller over the planted shoe;
	# a continuously locked knee reads as a walking mannequin.
	hip.y-=0.017*walking_weight+0.033*shuffle*moving
	hip.z+=0.008*walking_weight*sin(phase_angle*2.0+0.25)
	var pelvis_yaw: float=lerpf(matched_walk_channel("body",walk_phase,2)*float(style.rotation),RunCapture.channel(capture_phase,2)*float(sprint[6]),running)*amount+0.025*gait_direction.x*side_weight
	var pelvis_roll: float=lerpf(matched_walk_channel("body",walk_phase,4)*float(style.rotation),RunCapture.channel(capture_phase,4)*float(sprint[6]),running)*amount-0.018*gait_direction.x*side_weight
	pelvis_yaw=lerpf(pelvis_yaw,-0.077*cos(phase_angle-0.07)*float(style.rotation)+0.29*pelvis_yaw,walking_weight)
	pelvis_roll=lerpf(pelvis_roll,0.054*load_wave+0.24*pelvis_roll,walking_weight)
	pelvis_yaw=lerpf(pelvis_yaw,lerpf(AccadLocomotion.channel(walk_clip,walk_phase,2),AccadLocomotion.channel(run_clip,walk_phase,2),running)*moving,capture_mix*0.38)
	pelvis_roll=lerpf(pelvis_roll,lerpf(AccadLocomotion.channel(walk_clip,walk_phase,4),AccadLocomotion.channel(run_clip,walk_phase,4),running)*moving,capture_mix*0.25)
	var pelvis_right: Vector3 = Vector3.RIGHT.rotated(Vector3.UP,pelvis_yaw).rotated(Vector3.BACK,pelvis_roll)
	var walk_twist: float=lerpf(-pelvis_yaw*0.85,matched_walk_channel("body",walk_phase,3)*float(style.rotation)*amount,0.38)
	var twist: float = lerpf(walk_twist,RunCapture.channel(capture_phase,3)*float(sprint[6]),running)*(1.0-0.10*build)+0.012*weight_shift
	twist=lerpf(twist,lerpf(AccadLocomotion.channel(walk_clip,walk_phase,3),AccadLocomotion.channel(run_clip,walk_phase,3),running)*moving,capture_mix*0.32)
	var knees: Array = []
	var ankles: Array = []
	var hands: Array = []
	var pitches: Array = []
	var foot_yaws: Array = []
	# Keep left/right foot identity stable through a 180-degree change of travel.
	# Forward/back uses the body-right axis; a side shuffle gradually staggers
	# the feet along the body-forward axis instead of crossing the legs.
	var across_axis: Vector2=Vector2(1.0,0.13*shuffle*moving).normalized()
	var travel_yaw: float=atan2(-gait_direction.x,-gait_direction.y)
	var arm_poles: Array = []
	var hand_axes: Array = []
	var hand_palms: Array = []
	var hand_curls: Array = []
	var shoulder_offsets: Array = []
	var reach_ceiling: float=INF
	for n in range(2):
		var side: float = -1.0 if n==0 else 1.0
		var phase: float = fposmod(walk_phase+float(n)*0.5,1.0)
		var support_phase: bool = phase<stance
		var foot_track: Dictionary=style.feet[n]
		var z: float = 0.0
		var lift: float = 0.0
		var pitch: float = 0.0
		var swing: float = 0.0
		if support_phase:
			var support: float = phase/stance
			z = lerpf(-half_stride,half_stride,support)
			# Walk lands on heel; run lands closer to mid-foot.
			var recorded_pitch: float=motion_matching.foot_channel(n,"support",support,gait_profile(foot_track.support,support))
			var walk_pitch: float=lerpf(gait_profile([0.17,0.06,0.0,0.0,0.0,-0.04,-0.14,-0.26,-0.34],support),recorded_pitch,0.68)
			# Heel, full sole, then metatarsal rocker. The pivot offset below
			# keeps the relevant shoe patch fixed in the world.
			var rocker:float=gait_profile([0.235,0.045,0.0,0.0,0.0,-0.040,-0.145,-0.285,-0.435],support)
			walk_pitch=lerpf(walk_pitch,rocker,0.78*walking_weight)
			pitch = lerpf(walk_pitch,gait_profile(RunCapture.SUPPORT_PITCH,support),running)*moving
		else:
			swing = (phase-stance)/(1.0-stance)
			var tangent: float = gait_speed*cycle*(1.0-stance)/stature_scale
			var s2: float = swing*swing
			var s3: float = s2*swing
			z = (2.0*s3-3.0*s2+1.0)*half_stride+(s3-2.0*s2+swing)*tangent+(-2.0*s3+3.0*s2)*(-half_stride)+(s3-s2)*tangent
			# Interior swing uses captured, side-specific forward travel. Blend
			# back to the Hermite path at each edge to preserve contact velocity.
			var capture_z: float=motion_matching.foot_channel(n,"travel",swing,z/maxf(half_stride,0.001))*half_stride
			var swing_interior: float=smoothstep(0.07,0.25,swing)*smoothstep(0.07,0.25,1.0-swing)
			z=lerpf(z,capture_z,swing_interior*(1.0-running)*0.85*(1.0-shuffle))
			# First fold the heel behind the pelvis, then drive the knee,
			# then open the shin and retract just before contact. Match the
			# derivative of the planted path at both boundaries.
			var sprint_z: float = half_stride*gait_profile(RunCapture.SWING_Z,swing)
			# Retain a continuous world-space take-off/landing velocity.
			var edge: float = 1.0-smoothstep(0.0,0.16,minf(swing,1.0-swing))
			sprint_z = lerpf(sprint_z,z,edge)
			z = lerpf(z,sprint_z,running)
			var walk_lift: float = lerpf(gait_profile([0.0,0.30,0.72,1.0,0.91,0.60,0.25,0.06,0.0],swing)*0.095,motion_matching.foot_channel(n,"lift",swing,gait_profile(foot_track.lift,swing))*float(style.lift),0.72)*(1.0-0.15*tired)
			var run_lift: float = gait_profile(RunCapture.SWING_Y,swing)*float(sprint[1])
			lift = lerpf(walk_lift,run_lift,running)*amount
			var walk_pitch: float=lerpf(gait_profile([-0.34,-0.29,-0.17,-0.04,0.07,0.13,0.18,0.19,0.17],swing),motion_matching.foot_channel(n,"swing",swing,gait_profile(foot_track.swing,swing)),0.68)
			walk_pitch=lerpf(walk_pitch,gait_profile([-0.435,-0.377,-0.23,-0.09,0.015,0.093,0.165,0.226,0.235],swing),0.78*walking_weight)
			# Early heel recovery, then low passing clearance, extending the
			# shin in late swing instead of lifting a stiff straight leg.
			lift=lerpf(lift,gait_profile([0.0,0.059,0.108,0.113,0.086,0.051,0.024,0.008,0.0],swing)*clampf(float(style.lift),0.78,1.30),walking_weight*0.70)
			pitch = lerpf(walk_pitch,gait_profile(RunCapture.SWING_PITCH,swing),running)*moving
		pitch=lerpf(pitch,-pitch*0.28,backward_weight)
		pitch*=1.0-0.70*shuffle
		lift=lerpf(lift,0.065*pow(maxf(0.0,sin(PI*swing)),1.5)*moving,shuffle)
		z += 0.045*running
		var body_width: float=0.012*clampf(maxf(float(muscles[0]),float(muscles[1])),0.0,1.0)
		var style_width: float=clampf((motion_matching.foot_width(n,float(foot_track.width))-0.082)*0.45+float(style.width)+body_width,-0.024,0.055)
		var base_width: float=lerpf(hip_width+0.030,hip_width-0.008+style_width*(1.0-running),amount)+(-0.014+float(sprint[5]))*running
		# Reserve a half-stride on each side so the feet can meet without
		# swapping sides. Retain the captured stance for straight travel.
		var width: float=maxf(base_width,0.076*shuffle+side_weight*half_stride*1.14)
		var toe_adjust: float=clampf(travel_yaw,-PI*0.5,PI*0.5)*side_weight*0.10
		var foot_yaw: float=-side*lerpf(0.0,lerpf(float(style.toe),0.085,running),moving)+toe_adjust
		var stride_offset: Vector2=-gait_direction*z
		var foot_across: Vector2=across_axis*(side*(width+0.016*sin(swing*PI)*amount))
		var ankle_planar: Vector2=stride_offset+foot_across
		var ankle := Vector3(ankle_planar.x,ankle_height+lift,ankle_planar.y)
		var roll: Vector3 = shoe_roll_offset(pitch,foot_yaw,ankle_height)
		# Preserve the contact patch and shoe heading through stance.
		# Do not release a loaded foot midway through braking. Previously
		# both soles slid with the body below 28% of walking speed.
		var keep_contact: bool=speed>=0.08 or planted[n] or gait_accel < -0.3
		if support_phase and speed>=0.08 and keep_contact and gait_restart>=1.0 and is_inside_tree():
			if not planted[n]:
				# Keep touchdown continuous with the last airborne sample.
				# Limit the correction to avoid pulling the leg out of reach.
				var landing: Vector3=ankle
				if moving>0.4 and last_gait_world[n]!=Vector3.ZERO and not gait_was_support[n]:
					var prior: Vector3=to_local(last_gait_world[n])-roll
					var adjust: Vector3=(prior-ankle).limit_length(0.045)
					landing.x+=adjust.x
					landing.z+=adjust.z
				sole_anchors[n] = to_global(landing)
				sole_yaws[n] = yaw+foot_yaw
				planted[n] = true
			var locked: Vector3 = to_local(sole_anchors[n])
			# A sudden reversal or network position correction may make the
			# old anchor unreachable. Ease toward the animated target rather
			# than forcing the pelvis down to reach a distant foot.
			var limit: float=lerpf(0.49,0.55,running)
			var locked_planar: Vector2=Vector2(locked.x,locked.z)
			var along_distance: float=absf(locked_planar.dot(-gait_direction))
			var across_distance: float=absf(locked_planar.dot(across_axis))
			var across_limit: float=lerpf(0.25,0.56,shuffle)
			var side_order_release: float=1.0-smoothstep(0.012+0.023*shuffle,0.055+0.025*shuffle,locked.x*side)
			var release: float=maxf(smoothstep(limit,limit+0.12,along_distance),maxf(smoothstep(across_limit,across_limit+0.12,across_distance),side_order_release))
			ankle.x = lerpf(locked.x,ankle.x,release)
			ankle.z = lerpf(locked.z,ankle.z,release)
			foot_yaw = lerp_angle(wrapf(sole_yaws[n]-yaw,-PI,PI),foot_yaw,release)
			roll = shoe_roll_offset(pitch,foot_yaw,ankle_height)
			if release>0.0:
				sole_anchors[n] = to_global(ankle)
				sole_yaws[n] = yaw+foot_yaw
		else:
			planted[n] = false
		ankle += roll
		if not support_phase and gait_was_support[n] and moving>0.4:
			var previous: Vector3 = to_local(last_gait_world[n]) if is_inside_tree() else last_gait_ankles[n]
			swing_offsets[n] = (previous-ankle).limit_length(0.16)
			swing_offsets[n].y = clampf(swing_offsets[n].y,-0.025,0.035)
		if not support_phase:
			ankle += swing_offsets[n]*(1.0-smoothstep(0.0,0.40,swing))*moving
			ankle.y=maxf(ankle.y,ankle_height+roll.y)
		if gait_settle<1.0 or settle_keep[n]:
			var end:=Vector3(side*(hip_width+0.030),ankle_height,0)
			var start: Vector3=to_local(settle_world[n]) if is_inside_tree() else settle_source[n]
			var travel: float=Vector2(settle_source[n].x-end.x,settle_source[n].z).length()
			# A foot already close to a relaxed stance can stay where it
			# landed. Only a genuinely displaced foot needs a closing step.
			if begin_stop:
				settle_keep[n]=travel<0.095 and settle_source[n].y-ankle_height<0.035
			var delay: float=0.0 if n==settle_first or settle_keep[n] else 0.50
			var q: float=smoothstep(delay,delay+0.50,gait_settle)
			var arc: float=0.0
			if settle_keep[n]:
				var drift: float=start.distance_to(settle_source[n])
				var lock: float=1.0-smoothstep(0.016,0.08,drift)
				end.x=lerpf(end.x,start.x,lock)
				end.z=lerpf(end.z,start.z,lock)
				if lock<=0.0:
					settle_keep[n]=false
			else:
				arc=0.036*smoothstep(0.055,0.22,travel)*(1.0-smoothstep(0.012,0.09,settle_source[n].y-ankle_height))
			ankle=start.lerp(end,q)
			pitch=lerpf(float(settle_pitches[n]),0.0,q)
			foot_yaw=lerp_angle(float(settle_yaws[n]),0.0,q)
			ankle.y=maxf(ankle_height+shoe_roll_offset(pitch,foot_yaw,ankle_height).y,ankle.y)+arc*sin(PI*q)
			planted[n]=false
		elif gait_restart<1.0:
			# A new intent can interrupt either closing step. Blend from
			# that actual placement, without restarting the network phase.
			var start: Vector3=to_local(settle_world[n]) if is_inside_tree() else settle_source[n]
			var q: float=smoothstep(0.0,1.0,gait_restart)
			ankle=start.lerp(ankle,q)
			pitch=lerpf(float(settle_pitches[n]),pitch,q)
			foot_yaw=lerp_angle(float(settle_yaws[n]),foot_yaw,q)
			ankle.y=maxf(ankle_height+shoe_roll_offset(pitch,foot_yaw,ankle_height).y,ankle.y)
		# Keep an airborne foot from snapping across the stance while
		# turning mid-step. Never smooth a loaded foot off its anchor.
		if shuffle>0.0:
			if not support_phase and gait_restart>=1.0 and gait_settle>=1.0 and dt>0.0:
				var previous: Vector3=last_gait_ankles[n]
				var travel:=Vector2(ankle.x-previous.x,ankle.z-previous.z).limit_length(4.6*dt)
				ankle.x=lerpf(ankle.x,previous.x+travel.x,shuffle)
				ankle.z=lerpf(ankle.z,previous.z+travel.y,shuffle)
			ankle.x=side*maxf(0.070*shuffle,ankle.x*side)
		gait_was_support[n] = support_phase
		last_gait_ankles[n] = ankle
		last_gait_world[n] = to_global(ankle) if is_inside_tree() else ankle
		if planted[n]:
			plant_points[n] = last_gait_world[n]
		ankles.append(ankle)
		pitches.append(pitch)
		foot_yaws.append(foot_yaw)
		# Use the actual tilted hip joint when finding the reachable height.
		var socket: Vector3 = pelvis_right*side*hip_width
		var horizontal: float = Vector2(ankle.x-hip.x-socket.x,ankle.z-hip.z-socket.z).length()
		var max_height: float = ankle.y+sqrt(maxf(0.0,leg_reach*leg_reach-horizontal*horizontal))-socket.y
		reach_ceiling=minf(reach_ceiling,max_height)
	# Solve both leg constraints together instead of lowering the pelvis twice.
	var gap: float=maxf(0.0,0.018-absf(hip.y-reach_ceiling))/0.018
	var preferred_height: float=minf(hip.y,reach_ceiling)-gap*gap*0.0045
	if gait_pelvis_height<0.0 or dt<=0.0:
		gait_pelvis_height=preferred_height
	else:
		var response: float=1.0-exp(-dt*(34.0 if preferred_height<gait_pelvis_height else 24.0))
		gait_pelvis_height=minf(lerpf(gait_pelvis_height,preferred_height,response),reach_ceiling)
	hip.y=gait_pelvis_height
	# At very low translational speed, a heading change uses actual
	# alternating pivot steps rather than rotating both planted shoes.
	var pivot: Dictionary = turn_motion.sample(self,dt,maxf(speed,gait_speed),ankles,pitches,foot_yaws,ankle_height,hip_width+0.030)
	if not pivot.is_empty():
		# Pivot owns contacts until it returns both feet to neutral.
		gait_settle=1.0
		gait_restart=1.0
		settle_keep[0]=false
		settle_keep[1]=false
		var support: int=int(pivot.support)
		var weight: float=float(pivot.weight)
		hip.x=lerpf(hip.x,Vector3(ankles[support]).x*0.28,weight)
		hip.y-=0.018*weight
		pelvis_yaw+=float(pivot.lag)*0.58
		pelvis_roll+=(-1.0 if support==0 else 1.0)*0.032*weight
		twist+=float(pivot.lag)*0.92
		pelvis_right=Vector3.RIGHT.rotated(Vector3.UP,pelvis_yaw).rotated(Vector3.BACK,pelvis_roll)
		for n in range(2):
			var side: float=-1.0 if n==0 else 1.0
			var socket: Vector3=pelvis_right*side*hip_width
			var ankle: Vector3=ankles[n]
			var horizontal: float=Vector2(ankle.x-hip.x-socket.x,ankle.z-hip.z-socket.z).length()
			hip.y=minf(hip.y,ankle.y+sqrt(maxf(0.0,leg_reach*leg_reach-horizontal*horizontal))-socket.y-0.003)
			last_gait_ankles[n]=ankle
			last_gait_world[n]=to_global(ankle)
	# Torso counterbalances the pelvis; the neck stabilizes gaze.
	var walk_lean: float=clampf(matched_walk_channel("body",walk_phase,5)+float(style.lean)+0.042*tired,-0.065,0.19)
	var lean: float=lerpf(walk_lean,RunCapture.channel(capture_phase,5)+float(sprint[4]),running)*amount+lerpf(0.065,0.11,running)*braking+0.19*launch-0.075*brake_drive-0.045*backward_weight
	var chest_roll: float=lerpf(-pelvis_roll*0.70,-0.035*RunCapture.channel(capture_phase,1)/0.025,running)-turn_lean+0.035*gait_direction.x*side_weight
	gait_dynamics.configure(muscles)
	var support_load: float=0.5*(float(planted[0])+float(planted[1]))
	var inertial: Vector3=gait_dynamics.gait_response(dt,gait_speed,gait_accel,gait_turn,tired,support_load)
	# Additional inertial sway only above the pelvis; foot targets stay fixed.
	lean+=inertial.x
	chest_roll+=inertial.z
	twist+=inertial.y
	var up: Vector3 = Vector3(sin(chest_roll),cos(lean),-sin(lean)).normalized()
	var shoulder: Vector3 = hip+up*0.475486+Vector3(-hip.x*0.48,0,-0.004*breath)
	up = (shoulder-hip).normalized()
	shoulder = hip+up*0.475486
	var head: Vector3 = shoulder+Vector3(-hip.x*0.36+turn_lean*0.15,0.284,-0.012+0.026*running+0.024*braking+0.003*breath)
	var chest_right: Vector3 = Vector3.RIGHT.rotated(up,twist)
	var chest_back: Vector3 = chest_right.cross(up).normalized()
	chest_right = up.cross(chest_back).normalized()
	for n in range(2):
		var side: float = -1.0 if n==0 else 1.0
		var ankle: Vector3 = ankles[n]
		var thigh: Vector3 = hip+pelvis_right*side*hip_width
		knees.append(thigh.lerp(ankle,0.48)+Vector3(side*lerpf(0.023,0.010,running),0,-0.14-0.12*running))
		var ph: float = phase_angle+float(n)*PI
		# Opposing arm leads each step. Explicit upper/forearm angles
		# produce relaxed walking elbows and bent running elbows.
		# Sprint arms drive from the shoulder: elbow behind the ribs at
		# push-off, opposite hand rises toward the lower chest on recovery.
		var recorded_phase: float = fposmod(ph/TAU,1.0)
		var sprint_arm: float = RunCapture.arm_channel(recorded_phase,n,0)*float(sprint[2])
		var walk_arm: float=matched_walk_channel("arms",walk_phase,n*4)*float(style.arm_amp)*(1.0-0.21*tired)
		var directional_arm_scale: float=1.0-0.34*backward_weight-0.24*side_weight
		var swing_angle: float=(lerpf(walk_arm,sprint_arm,running)*amount+0.16*launch*cos(ph-0.42))*(1.0-0.19*brake_drive)*directional_arm_scale
		var walk_elbow: float=lerpf(0.13,clampf(matched_walk_channel("arms",walk_phase,n*4+1)*(1.0-0.10*tired),0.08,0.74),moving)
		# The arm opposite the stepping leg is forward. Shoulder drives
		# the upper arm; the forearm follows later instead of swinging as
		# a rigid pole. Preserve genuine style differences in both tracks.
		swing_angle=lerpf(swing_angle,0.65*walk_arm+0.23*cos(ph-0.10),walking_weight)
		walk_elbow=lerpf(walk_elbow,0.38+0.115*cos(ph-0.62)+0.31*(walk_elbow-0.35),walking_weight)
		var elbow_flex: float=lerpf(walk_elbow,RunCapture.arm_channel(recorded_phase-0.024,n,1)+float(sprint[3]),running)+0.34*launch*(1.0-running)+0.10*backward_weight+0.05*side_weight
		var walk_flare: float=lerpf(0.18,clampf(matched_walk_channel("arms",walk_phase,n*4+2)+float(style.flare),0.12,0.40),moving)
		var flare: float=lerpf(walk_flare,RunCapture.arm_channel(recorded_phase,n,2)+float(sprint[7]),running)+lerpf(0.10,0.055,running)*float(muscles[2])+0.045*side_weight
		# Capture both sides independently rather than replacing their timing
		# with identical cosines. Bound the raw performer differences for D7.
		var arm_channel: int = 6+n*4
		var accad_swing: float = lerpf(AccadLocomotion.channel(walk_clip,walk_phase,arm_channel),AccadLocomotion.channel(run_clip,walk_phase,arm_channel)-0.25,running)
		swing_angle=lerpf(swing_angle,clampf(accad_swing,-0.65,0.70)*moving,capture_mix*0.62)
		var accad_elbow: float=lerpf(AccadLocomotion.channel(walk_clip,walk_phase,arm_channel+1),AccadLocomotion.channel(run_clip,walk_phase,arm_channel+1),running)
		elbow_flex=lerpf(elbow_flex,clampf(accad_elbow,lerpf(0.08,0.85,running),lerpf(0.75,1.70,running)),capture_mix*0.55)
		var accad_flare:float=lerpf(AccadLocomotion.channel(walk_clip,walk_phase,arm_channel+2),AccadLocomotion.channel(run_clip,walk_phase,arm_channel+2),running)
		flare=lerpf(flare,clampf(accad_flare,0.12,0.48)+0.08*build,capture_mix*0.42)
		var upper: Vector3 = (-up*cos(swing_angle)+chest_back*sin(swing_angle)+chest_right*side*flare).normalized()
		var walk_lower: float=lerpf(-0.055,matched_walk_channel("arms",walk_phase,n*4+3),moving)
		var lower_lateral: float = lerpf(walk_lower,RunCapture.arm_channel(recorded_phase-0.024,n,3),running)
		var accad_lower:float=lerpf(AccadLocomotion.channel(walk_clip,walk_phase,arm_channel+3),AccadLocomotion.channel(run_clip,walk_phase,arm_channel+3),running)
		lower_lateral=lerpf(lower_lateral,clampf(accad_lower,-0.36,0.12),capture_mix*0.30)
		var distal_angle:float=swing_angle-elbow_flex+0.069*sin(ph-0.17)*walking_weight
		var lower: Vector3 = (-up*cos(distal_angle)+chest_back*sin(distal_angle)+chest_right*side*lower_lateral).normalized()
		# A small scapular glide accompanies the upper-arm drive.
		var glide: Vector3 = (chest_back*sin(swing_angle)*0.018+up*0.004*cos(ph-0.4))*lerpf(moving*0.35,running,running)
		glide+=walking_weight*(chest_back*0.0075*cos(ph-0.12)+up*0.0035*sin(ph-0.28))
		shoulder_offsets.append(glide)
		var socket: Vector3 = shoulder+chest_right*side*shoulder_width+glide
		var elbow: Vector3 = socket+upper*upper_arm
		var wrist: Vector3 = elbow+lower*forearm
		# Adapt to wide lats/pecs instead of intersecting a muscular chest.
		var torso_growth: float = clampf(maxf(float(muscles[0]),maxf(float(muscles[1]),float(muscles[5]))),0.0,1.6)
		var muscle_clearance: float = smoothstep(0.45,1.60,torso_growth)
		if moving>0.001 or muscle_clearance>0.001:
			var radius: float = 0.030+0.012*maxf(float(muscles[3]),float(muscles[4]))+0.012*muscle_clearance
			# Keep the upper arm outside the enlarged lats even in idle.
			var upper_push: float = 0.0
			for k in range(2,5):
				upper_push=maxf(upper_push,run_arm_clearance(socket.lerp(elbow,float(k)/4.0),shoulder,up,chest_right,chest_back,side,torso_growth,radius))
			upper=(upper+chest_right*side*minf(0.42,upper_push/maxf(upper_arm,0.01))*muscle_clearance).normalized()
			elbow=socket+upper*upper_arm
			wrist=elbow+lower*forearm
			var push: float = 0.0
			for i in range(1,5):
				var t: float = float(i)/4.0
				push = maxf(push,run_arm_clearance(elbow.lerp(wrist,t),shoulder,up,chest_right,chest_back,side,torso_growth,radius))
			push = maxf(push,run_arm_clearance(wrist+lower*hand_length*0.55,shoulder,up,chest_right,chest_back,side,torso_growth,0.040))
			lower = (lower+chest_right*side*minf(0.32,push/maxf(forearm,0.01))*maxf(muscle_clearance,maxf(running,moving*0.85))).normalized()
			wrist = elbow+lower*forearm
		# The relaxed hand follows the forearm, then trails it slightly at
		# each reversal. Bounded flexion avoids the rigid right-angle wrist.
		var wrist_lag: float = -lerpf(0.035,0.075,running)*cos(ph-0.75)*moving
		var axis: Vector3 = (lower.lerp(-up,lerpf(0.20,0.035,running))+chest_back*0.045*sin(ph-0.62)*amount).normalized()
		axis = axis.rotated(chest_right,wrist_lag).normalized()
		var palm: Vector3 = -chest_right*side
		# Small pronation/supination, always with the palm mostly inward.
		palm = palm.rotated(axis,side*running*(0.14+0.12*sin(ph-0.52)))
		hand_palms.append(palm)
		hand_curls.append(lerpf(0.14,0.51+0.055*sin(ph-0.65)+0.045*launch,running))
		hands.append(wrist+axis*hand_length*0.52)
		arm_poles.append(elbow-socket)
		hand_axes.append(axis)
	var gait: Dictionary = {"stride_frame":true,"neutral_idle":neutral_idle,"launch":launch,"brake_drive":brake_drive,"direction":gait_direction,"backward":backward_weight,"strafe":side_weight,"pelvis_yaw":pelvis_yaw,"pelvis_roll":pelvis_roll,"foot_yaws":foot_yaws,"arm_poles":arm_poles,"hand_axes":hand_axes,"hand_palms":hand_palms,"hand_curls":hand_curls,"shoulder_offsets":shoulder_offsets,"arm_roll":running,"curl":lerpf(0.14,0.31,running),"head_yaw":clampf(gait_head_lead-float(pivot.get("lag",0.0))*0.40+idle*idle_gaze(idle_clock,walk_identity),-0.26,0.26),"turn_bank":gait_turn_bank}
	var target: Dictionary = {"hip":hip,"shoulder":shoulder,"head":head,"knees":knees,"ankles":ankles,"hands":hands,"pitch":pitches,"twist":twist,"gait":gait}
	var ex: int = -1
	var contact: float = 0.0
	if not return_source.is_empty():
		return_time += maxf(dt,0.0)
		var blend: float = smoothstep(0.0,1.0,return_time/0.32)
		var blended: Dictionary = blend_targets(return_source,target,blend,-PI if return_mode==6 else 0.0)
		if blend>=1.0:
			return_source.clear()
			return_arm_state.clear()
		else:
			if not return_arm_state.is_empty():
				# Preserve actual hand frames and elbow bend directions through
				# the transition, rather than snapping to gait on its last frame.
				var transition: Dictionary = gait.duplicate()
				transition["return_arm_state"] = return_arm_state
				transition["return_arm_blend"] = blend
				blended["gait"] = transition
			target = blended
			ex = return_mode
			contact = 1.0-blend
	draw_targets(target,muscles,ex,return_grip,contact)
	show_weights(-1,0,hip,Vector3.ZERO,false)
