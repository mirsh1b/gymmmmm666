extends "res://athlete_modules/athlete_locomotion.gd"
## Public athlete node. Ground motion, rig rendering and pure mount paths live in athlete_modules/.
## This layer owns workout and recovery poses; the gameplay-facing API is unchanged.

# Derive locked-arm hold height from real arm reach and wrist reference.
func hold_shoulder_y(hand_width: float, shoulder_z: float, muscles: Array) -> float:
	var width: float = 0.192
	var reach: float = 0.526
	var palm_length: float = 0.153
	if is_instance_valid(anatomical_model) and anatomical_model.loaded:
		anatomical_model.update_growth(muscles)
		width = absf(anatomical_model.rest_a[2].x)
		reach = anatomical_model.bone_length(2)+anatomical_model.bone_length(3)
		palm_length = anatomical_model.bone_length(4)
	var direction: Vector3 = Vector3(0,0.86,-0.51).normalized()
	var normal: Vector3 = Vector3(0,direction.z,-direction.y)
	var wrist: Vector3 = Vector3(hand_width,2.65,0)-direction*palm_length*0.52-normal*0.034
	return wrist.y-sqrt(maxf(0.0,pow(reach-0.002,2.0)-pow(wrist.x-width,2.0)-pow(wrist.z-shoulder_z,2.0)))

# Solve a symmetric shoulder height at a desired wrist-to-shoulder distance.
# Use the same hand direction and palm reference as BodyModel.
func exercise_shoulder_y(ex: int, grip: int, hand: Vector3, width: float, z: float, extension: float, above: bool, muscles: Array) -> float:
	var shoulder_width: float = 0.192
	var reach: float = 0.526
	var palm_length: float = 0.153
	var direction: Vector3 = Vector3(0,0.86,0.51 if grip==2 else -0.51).normalized()
	var normal: Vector3 = Vector3(0,direction.z,-direction.y)
	if grip==2:
		normal = -normal
	var radius: float = 0.034
	if ex==5:
		direction = Vector3(0,-0.60,-0.80).normalized()
		normal = (Vector3.DOWN-direction*Vector3.DOWN.dot(direction)).normalized()
		radius = 0.035
	elif ex==6:
		direction = Vector3(0,0.90,-0.43).normalized()
		normal = Vector3(0,0.45,0.89)
		normal = (normal-direction*normal.dot(direction)).normalized()
		radius = 0.014
	if is_instance_valid(anatomical_model) and anatomical_model.loaded:
		anatomical_model.update_growth(muscles)
		shoulder_width = absf(anatomical_model.rest_a[2].x)
		reach = anatomical_model.bone_length(2)+anatomical_model.bone_length(3)
		palm_length = anatomical_model.bone_length(4)
	var wrist: Vector3 = hand+Vector3(width,0,0)-direction*palm_length*0.52-normal*radius
	var vertical: float = sqrt(maxf(0.0,pow(reach*extension,2.0)-pow(width-shoulder_width,2.0)-pow(wrist.z-z,2.0)))
	return wrist.y+vertical*(1.0 if above else -1.0)

func hold_leg_lengths(muscles: Array) -> Vector2:
	if is_instance_valid(anatomical_model) and anatomical_model.loaded:
		anatomical_model.update_growth(muscles)
		return Vector2(anatomical_model.bone_length(5),anatomical_model.bone_length(6))
	return Vector2(0.437,0.445)

# Use the same wrist frame as the skinned hand solver at the two
# muscle-up endpoints, so hang and support are both straight-arm poses.
func muscle_up_endpoint_y(width: float, z: float, above: bool, one_arm: bool, muscles: Array) -> float:
	var shoulder_width: float = 0.192
	var reach: float = 0.526
	var palm: float = 0.153
	if is_instance_valid(anatomical_model) and anatomical_model.loaded:
		anatomical_model.update_growth(muscles)
		shoulder_width = absf(anatomical_model.rest_a[2].x)
		reach = anatomical_model.bone_length(2)+anatomical_model.bone_length(3)
		palm = anatomical_model.bone_length(4)
	var angle: float = PI-0.30 if above else 0.36
	var direction := Vector3(0,cos(angle),-sin(angle))
	var normal := Vector3(0,direction.z,-direction.y)
	var wrist: Vector3 = Vector3(width,2.65,0)-direction*palm*0.52-normal*0.034
	var dx: float = 0.0 if one_arm else width-shoulder_width
	var vertical: float = sqrt(maxf(0.0,pow(reach-0.002,2.0)-dx*dx-pow(wrist.z-z,2.0)))
	return wrist.y+vertical*(1.0 if above else -1.0)

# Clamped cubic spline through hang, high pull, turnover and lockout.
# The shared slopes match both speed and acceleration at the two joins;
# only the endpoints stop. Progress still comes from the rep controller.
static func _muscle_up_rise(p: float, pull_end: float, turn_end: float, bottom: float, top: float) -> float:
	const HIGH_PULL := 2.55
	const TURNOVER := 2.85
	# Phase widths a/b/c. Solve the two interior tangent equations
	# together, then use the corresponding cubic Bezier handles.
	var a:=pull_end
	var b:=turn_end-pull_end
	var c:=1.0-turn_end
	var rise: float=(TURNOVER-HIGH_PULL)/b
	var u: float=3.0*(b*(HIGH_PULL-bottom)/a+a*rise)
	var v: float=3.0*(c*rise+b*(top-TURNOVER)/c)
	var divisor: float=4.0*(a+b)*(b+c)-a*c
	var first: float=(2.0*(b+c)*u-a*v)/divisor
	var second: float=(2.0*(a+b)*v-c*u)/divisor
	if p<pull_end:
		return bezier_interpolate(bottom,bottom,HIGH_PULL-first*a/3.0,HIGH_PULL,p/a)
	if p<turn_end:
		return bezier_interpolate(HIGH_PULL,HIGH_PULL+first*b/3.0,TURNOVER-second*b/3.0,TURNOVER,(p-pull_end)/b)
	return bezier_interpolate(TURNOVER,TURNOVER+second*c/3.0,top,top,(p-turn_end)/c)

const StaticRelease=preload("res://athlete_modules/static_release.gd")
var _visual_release:=StaticRelease.new()
var _early_release:=preload("res://athlete_modules/early_release_visual.gd").new()

func pose(exercise: int, height: float, sway: float, form: float, mass: float, muscles: Array, grip: int = 0, failed: bool = false, mount: float = 1.0, visual_dt: float = 0.0, visual_kind: int = -1, strength_ratio: float = 1.65) -> void:
	var visual:=_visual_release.sample(exercise,height,mount,visual_dt,motion_mode==exercise)
	var actual_kind:=exercise if visual_kind<0 else visual_kind
	var same_action:bool=motion_mode==exercise and (visual_kind<0 or last_visual_kind==visual_kind)
	height=_early_release.sample(self,actual_kind,visual.x,mount,visual_dt,same_action,last_pose,hand_equipment)
	mount=visual.y
	if exercise>=SpecialMotion.SCOTT and exercise<=SpecialMotion.LAST_RING:
		pose_special(exercise,height,sway,form,mass,muscles,mount,visual_dt,strength_ratio,failed)
		return
	if exercise==Balance.SQUAT:
		pose_squat(height,mass,muscles,mount,visual_dt,strength_ratio,failed)
		return
	exercise_motion.strength_ratio=ExerciseMotion.clean_ratio(strength_ratio)
	if is_instance_valid(anatomical_model):
		anatomical_model.contraction_dt=visual_dt if visual_dt>0.0 else 1.0/60.0
		anatomical_model.external_load=clampf(mass/100.0+0.35,0.0,1.0)
	var p := clampf(height, 0, 1)
	mount = clampf(mount,0.0,1.0)
	var kind: int=exercise if visual_kind<0 else visual_kind
	var changed: bool = motion_mode!=exercise or last_grip!=grip or last_visual_kind!=kind
	if changed:
		exercise_dynamics.reset()
		exercise_motion.reset(kind,p)
	exercise_motion.step(kind,p,visual_dt,form,sway,mass,mount,failed)
	last_visual_kind=kind
	if changed:
		pose_clock = 0.0
		if motion_mode!=exercise:
			mount_source = last_pose.duplicate(true) if not last_pose.is_empty() else standing_targets()
		# Live changes between exercises/grips release the old hold, move
		# through an intermediate pose, then engage the new grip. Do not
		# delay the gameplay channels or interfere with a trick catch.
		if visual_dt>0.0 and mount>=0.999 and last_mount>=0.999 and motion_mode>=0 and motion_mode!=7 and not last_pose.is_empty():
			switch_source = last_pose.duplicate(true)
			switch_ex = motion_mode
			switch_grip = last_grip
			switch_time = 0.0
		else:
			switch_source.clear()
	elif mount < last_mount and last_mount >= 1.0:
		mount_source = standing_targets()
		switch_source.clear()
	pose_clock = fposmod(pose_clock+clampf(visual_dt,0.0,0.10),60.0)
	gait_history = false
	motion_mode = exercise
	last_grip = grip
	last_mount = mount
	return_source.clear()
	gait_speed = 0.0
	planted = [false,false]
	var hip := Vector3(0, 1.59 + smoothstep(0.0, 1.0, p) * 0.45 + (0.10 * (1.0 - p) if grip == 1 else 0.0), 0.14 + sin(p * PI) * 0.10 + sway * 0.065)
	var shoulder := hip + Vector3(0, 0.52, -0.04 - sin(p * PI) * 0.08)
	var knee := hip + Vector3(0, -0.43, 0.06)
	var ankle := knee + Vector3(0, -0.42, 0.02)
	var head := shoulder + Vector3(0, 0.22, 0)
	var hand := Vector3(0, 2.65, 0)
	var hand_width := float([0.31, 0.50, 0.23][grip])
	var pose_twist: float = 0.0
	var leg_axis := Vector3.DOWN
	var breath: float = sin(pose_clock*TAU/3.8) if visual_dt>0.0 and mount>=0.999 else 0.0
	var strain_wave: float = sin(pose_clock*TAU*3.1)*clampf((0.95-form)*2.6,0.0,1.0) if visual_dt>0.0 and mount>=0.999 else 0.0
	if exercise == 0:
		# Reach-based dead hang: wide grip raises the shoulder slightly;
		# at the top the torso leans back so the chin clears the bar.
		var q: float = smoothstep(0.0,1.0,p)
		var strain: float = clampf(absf(sway),0.0,1.0)
		var extra_pull:=clampf(height-1.0,0.0,0.28) if kind==0 else 0.0
		var shoulder_z: float = lerpf(0.10,0.22,q)+0.022*strain*sin(p*PI)-0.16*extra_pull
		var bottom_y: float = exercise_shoulder_y(0,grip,hand,hand_width,shoulder_z,0.994,false,muscles)
		var top_y: float = (2.53 if grip!=1 else 2.50)+0.52*extra_pull
		shoulder = Vector3(0,lerpf(bottom_y,top_y,q),shoulder_z)
		var lean: float = lerpf(0.025,0.18,q)+strain*0.055*sin(p*PI)+0.014*breath*(1.0-q)
		var torso_axis := Vector3(0,cos(lean),sin(lean))
		hip = shoulder-torso_axis*0.475486
		var links: Vector2 = hold_leg_lengths(muscles)
		var thigh_angle: float = lerpf(0.015,0.12,q)+strain*0.12*sin(p*PI)
		var shin_angle: float = lerpf(0.10,0.24,q)+strain*0.16*sin(p*PI)
		knee = hip+Vector3(0,-cos(thigh_angle),-sin(thigh_angle))*links.x
		ankle = knee+Vector3(0,-cos(shin_angle),sin(shin_angle))*links.y
		head = shoulder+Vector3(0,0.275,-0.045-0.045*q)
	elif exercise == 1:
		# Fixed floor contact and nearly straight shoulder-to-ankle chain.
		ankle = Vector3(0,0.10,1.54)
		var shoulder_y: float = 0.23+p*0.34
		shoulder = Vector3(0,shoulder_y,ankle.z-sqrt(1.35*1.35-pow(shoulder_y-ankle.y,2.0)))
		hip = shoulder+(ankle-shoulder).normalized()*0.475486
		knee = hip.lerp(ankle,0.50)+Vector3(0,-0.01,0)
		head = shoulder + Vector3(0, 0.09, -0.22)
		hand = Vector3(0, 0.052, 0.16)
		hand_width = 0.27
	elif exercise in Balance.MUSCLE_UPS:
		# Distinct wind-up, high pull, turnover, and straight-arm support.
		# The palms remain on the crossbar throughout the transition.
		hand_width = 0.32
		var one_arm: bool = exercise==19
		var lead_style: bool = exercise==17
		var kip: bool = exercise==18
		var pull_end: float = 0.44 if lead_style else (0.50 if one_arm else 0.48)
		var turn_end: float = 0.72 if lead_style else (0.75 if one_arm else 0.70)
		var pull: float=smoothstep(0.0,pull_end-0.035,p)
		var turn: float=smoothstep(pull_end-0.08,turn_end+0.065,p)
		var press: float=smoothstep(turn_end-0.065,1.0,p)
		var bottom_z: float = 0.11
		var top_z: float = 0.115
		var bottom_y: float = muscle_up_endpoint_y(hand_width,bottom_z,false,one_arm,muscles)
		var top_y: float = muscle_up_endpoint_y(hand_width,top_z,true,one_arm,muscles)
		var shoulder_y: float=_muscle_up_rise(p,pull_end,turn_end,bottom_y,top_y)
		# Keep the torso behind the bar until the chest has cleared it.
		# Approaching too early wedges the wrist against the shoulder and
		# can flip the elbow, especially on the one-arm variation.
		var build: float=clampf(maxf(float(muscles[0]),float(muscles[1])),0.0,Balance.MAX_GROWTH)
		var depth: float=lerpf(ARM_TORSO_SLIM[5].y,ARM_TORSO_MID[5].y,build*2.0)
		if build>0.5:
			depth=lerpf(ARM_TORSO_MID[5].y,ARM_TORSO_FULL[5].y,build*2.0-1.0)
		var clearance: float=maxf(0.245,depth*pow(stature_scale,-1.5)+0.034/stature_scale+0.052)
		var pass_height: float=2.62+0.05*smoothstep(0.45,1.35,build)
		var approach: float=smoothstep(pass_height,pass_height+0.44,shoulder_y)
		var shoulder_z: float=lerpf(lerpf(bottom_z,clearance,pull),top_z,approach)
		var shoulder_width: float = 0.192
		if is_instance_valid(anatomical_model) and anatomical_model.loaded:
			shoulder_width = absf(anatomical_model.rest_a[2].x)
		var center_x: float = hand_width-shoulder_width if one_arm else 0.0
		var lead: float = smoothstep(0.18,0.51,p)*(1.0-smoothstep(0.60,0.94,p)) if lead_style else 0.0
		var one_roll: float = sin(p*PI)*0.10 if one_arm else 0.0
		shoulder = Vector3(center_x-0.028*lead,shoulder_y,shoulder_z)
		# Right shoulder leads over the bar, with the pelvis counterbalancing.
		# The bar passes the upper thigh in support; leave clearance
		# for leg growth and the fixed world radius on shorter frames.
		var lower_build: float=maxf(build,float(muscles[5]))
		if is_instance_valid(anatomical_model) and anatomical_model.last_leg_shape.size()==4:
			# Explicit physiques can develop the quads independently of core.
			lower_build=maxf(lower_build,float(anatomical_model.last_leg_shape[1]))
		var support_lean: float=clampf(0.12+0.115*lower_build+0.50*(1.0-stature_scale),0.10,0.35)
		var lean: float=lerpf(lerpf(0.04,0.31,turn)-0.10*pull*(1.0-turn),support_lean,press)
		var kick: float = 0.0
		var knee_flex: float = 0.12+0.13*sin(p*PI)
		if kip:
			# Wind-up at p=0 comes from the existing sway signal, followed
			# by a forward knee drive and a trailing heel snap.
			kick = 0.95*sin(PI*clampf(p/0.75,0.0,1.0))+clampf(sway,-1.0,1.0)*0.85*(1.0-p)
			knee_flex += 0.42*sin(PI*clampf(p/0.8,0.0,1.0))
		elif one_arm:
			kick = 0.12*sin(p*PI)
			knee_flex += 0.12*sin(p*PI)
		else:
			# Blend three techniques, not unlock tiers. Only the free chain
			# moves: no change to shoulder path, grip, rep timing or effort.
			# The manual kip and one-arm balance above retain their controls.
			var tuck: float=1.0-smoothstep(44.0,60.0,visual_muscle_power)
			var strict: float=smoothstep(60.0,84.0,visual_muscle_power)
			var mixed: float=1.0-tuck-strict
			var amplitude: float=1.00*tuck+0.56*mixed+0.17*strict
			var start: float=0.055*tuck+0.11*mixed+0.18*strict
			# The knee comes up first; the shins catch up as the hips
			# open, then heels trail through the turnover. On the way down
			# recover a quiet hang rather than replaying the launch in reverse.
			var lift: float=smoothstep(start,0.44,p)*(1.0-smoothstep(0.45,0.73,p))
			var fold: float=smoothstep(start+0.06,0.49,p)*(1.0-smoothstep(0.51,0.86,p))
			var trail: float=smoothstep(0.53,0.74,p)*(1.0-smoothstep(0.74,0.98,p))
			var drive: float=amplitude*(1.0-0.80*exercise_motion.capture_descent)
			kick=drive*(lift-0.23*trail)
			knee_flex=0.12+drive*(1.04*fold+0.12*trail)
			if mass>0.0:
				# A loaded dip belt hangs in front of the thighs. Fold
				# the heels back rather than driving through the plates.
				kick=-drive*(0.08*lift+0.15*trail)
				knee_flex=0.12+drive*(0.68*fold+0.21*trail)
				# Keep the belt and its chain behind the rail in support.
				lean=lerpf(lean,0.42,smoothstep(0.68,0.95,p))
			# Coil under the pull, then counterbalance behind the rail.
			var coil: float=smoothstep(start,0.34,p)*(1.0-smoothstep(0.34,0.52,p))
			lean+=drive*(0.075*trail-0.12*coil)
		var torso: Vector3 = Vector3(-0.15*lead-one_roll,cos(lean),-sin(lean)).normalized()
		hip = shoulder-torso*0.475486
		head = shoulder+Vector3(-0.025*lead,0.272,-0.065-0.04*turn*(1.0-press))
		pose_twist = -0.14*lead-0.10*one_roll
		var links: Vector2 = hold_leg_lengths(muscles)
		var thigh := Vector3(0,-cos(kick),-sin(kick))
		var shin := Vector3(0,-cos(kick-knee_flex),-sin(kick-knee_flex))
		knee = hip+thigh*links.x
		ankle = knee+shin*links.y
	elif exercise == 3 or exercise in Balance.FRONT_VARIANTS:
		var quality: float = clampf(form,0.0,1.0)
		var lift: float = smoothstep(0.0,1.0,p)
		# The tucked variations fold the legs first, then lift the torso.
		if exercise in [10,11,12]:
			lift = smoothstep(0.12,1.0,p)
		var angle: float = lift*PI*0.5*quality+lift*(0.010*breath+0.009*strain_wave)
		var axis := Vector3(0,-cos(angle),-sin(angle))
		leg_axis = axis
		var shoulder_z: float = 0.09+0.006*breath*lift+0.003*strain_wave*lift if exercise==3 else lerpf(0.10,0.17,lift)
		shoulder = Vector3(0,hold_shoulder_y(hand_width,shoulder_z,muscles),shoulder_z)
		var torso_axis: Vector3 = Vector3(0,-1.0,0.07).normalized() if exercise==3 else axis
		hip = shoulder+torso_axis*0.475486
		var links: Vector2 = hold_leg_lengths(muscles)
		var knee_bend: float = 0.002+0.055*p*(1.0-quality)
		knee = hip+axis*links.x+Vector3(0,0.0,-0.012)
		ankle = hip+axis*(links.x+links.y-knee_bend)
		head = shoulder-torso_axis*0.275
		# Neutral neck at the horizontal position, without looking down
		# the entire length of the body.
		if exercise!=3:
			head += Vector3(0,0.030*lift,0)
	elif exercise==20:
		# Sideways lever on the existing left upright. The left arm pulls
		# above the shoulder and the right arm pushes below it; no crossed arms.
		var q: float = smoothstep(0.0,1.0,p)
		var angle: float = q*PI*0.5*clampf(form,0.0,1.0)+q*(0.009*breath+0.008*strain_wave)
		var axis := Vector3(0,-cos(angle),sin(angle))
		pose_twist = PI*0.5
		var up: Vector3 = -axis
		var right: Vector3 = Vector3.RIGHT.rotated(up,pose_twist)
		var reach: float = 0.524
		var width: float = 0.192
		var palm: float = 0.153
		if is_instance_valid(anatomical_model) and anatomical_model.loaded:
			anatomical_model.update_growth(muscles)
			reach = anatomical_model.bone_length(2)+anatomical_model.bone_length(3)-0.002
			width = absf(anatomical_model.rest_a[2].x)
			palm = anatomical_model.bone_length(4)
		var center_y: float = 1.60
		var max_z: float = 1.0
		for side in [-1,1]:
			var sign_x: float = float(side)
			var direction := Vector3(0,-sign_x*0.65,-0.76).normalized()
			var normal: Vector3 = (Vector3.FORWARD-direction*Vector3.FORWARD.dot(direction)).normalized()
			var wrist: Vector3 = Vector3(-1.22,center_y-sign_x*0.35,0)-direction*palm*0.52-normal*0.075
			var socket: Vector3 = right*sign_x*width
			var dy: float = wrist.y-center_y-socket.y
			var dz: float = sqrt(maxf(0.0,reach*reach-dy*dy))
			max_z = minf(max_z,wrist.z-socket.z+dz)
		shoulder = Vector3(-1.22,center_y,lerpf(minf(0.30,max_z),max_z,q))
		hip = shoulder+axis*0.475486
		var links: Vector2 = hold_leg_lengths(muscles)
		knee = hip+axis*links.x
		ankle = hip+axis*(links.x+links.y-0.003)
		head = shoulder-axis*0.275
	elif exercise==21:
		# Enter the horizontal position with form, then pull without
		# changing the hip/leg line or the fixed crossbar grip.
		var q: float = smoothstep(0.0,1.0,p)
		var angle: float = smoothstep(0.0,1.0,clampf(form,0.0,1.0))*PI*0.5+0.006*breath*clampf(form,0.0,1.0)
		var axis := Vector3(0,-cos(angle),-sin(angle))
		var z: float = lerpf(0.14,0.22,q)
		var low: float = hold_shoulder_y(hand_width,z,muscles)
		shoulder = Vector3(0,lerpf(low,2.50,q),z)
		hip = shoulder+axis*0.475486
		var links: Vector2 = hold_leg_lengths(muscles)
		knee = hip+axis*links.x
		ankle = hip+axis*(links.x+links.y-0.003)
		head = shoulder-axis*0.275+Vector3(0,0.035*sin(angle),0)
	elif exercise in Balance.FLOOR_STATICS:
		# Start with planted palms; transition from a supported crouch/pike
		# into a real locked-arm balance. The shoulders stay within IK reach.
		var frame:=global_transform if is_inside_tree() else transform
		var top:float=preload("res://athlete_modules/visual_mat_support.gd").top_at(frame.origin)
		# D7's measured flat loaded palm extends 10.7 mm below the
		# legacy normalized contact target (10.03–11.71 mm in world
		# over 167–195 cm). Author the support line at the real surface.
		hand = Vector3(0,.0410+maxf(0.,top-frame.origin.y)/stature_scale,0)
		hand_width = 0.25
		var reach: float = 0.526
		var width: float = 0.192
		var palm: float = 0.153
		if is_instance_valid(anatomical_model) and anatomical_model.loaded:
			anatomical_model.update_growth(muscles)
			reach = anatomical_model.bone_length(2)+anatomical_model.bone_length(3)-0.002
			width = absf(anatomical_model.rest_a[2].x)
			palm = anatomical_model.bone_length(4)
		var q: float = smoothstep(0.0,1.0,p)
		var quality: float = clampf(form,0.0,1.0)
		var wrist: Vector3 = hand-Vector3(0,.04,-1.).normalized()*palm*0.52
		var shoulder_z: float = lerpf(-0.07,-0.19,q)
		var angle: float = lerpf(-0.36,0.0,q)-(1.0-quality)*0.28*q
		if exercise==16:
			shoulder_z = lerpf(-0.07,wrist.z,q)
			angle = lerpf(0.20,PI*0.5,smoothstep(0.0,0.76,p))-(1.0-quality)*0.30*q
		# Tiny balance corrections pivot the body around fixed palms.
		angle += q*(0.008*breath+0.008*strain_wave)
		if exercise==16:
			angle += q*0.008*breath
		shoulder_z += q*(0.003*breath+0.002*strain_wave)
		if exercise==16:
			shoulder_z += q*0.007*breath
		var sy: float = wrist.y+sqrt(maxf(0.0,reach*reach-pow(hand_width-width,2.0)-pow(shoulder_z-wrist.z,2.0)))
		shoulder = Vector3(0,sy,shoulder_z)
		var axis := Vector3(0,sin(angle),cos(angle))
		leg_axis = axis
		hip = shoulder+axis*0.475486
		head = shoulder-axis*0.275
		if exercise==16:
			head = shoulder+(-axis*0.245+Vector3(0,0,-0.10*q)).normalized()*0.275
		else:
			head += Vector3(0,0.065*q,0)
		var links: Vector2 = hold_leg_lengths(muscles)
		knee = hip+axis*links.x
		ankle = hip+axis*(links.x+links.y-0.003)
	elif exercise == 5:
		# Hands stay on the actual 1.20m rails; shoulder leads the descent.
		var q: float = smoothstep(0.0,1.0,p)
		hand = Vector3(0,1.20,0)
		hand_width = 0.35/stature_scale
		var shoulder_z: float = lerpf(-0.19,-0.015,q)
		var top_y: float = exercise_shoulder_y(5,grip,hand,hand_width,shoulder_z,0.994,true,muscles)
		shoulder = Vector3(0,lerpf(1.40,top_y,q),shoulder_z)
		var tilt: float = lerpf(0.34,0.055,q)+clampf(absf(sway),0.0,1.0)*0.035
		hip = shoulder-Vector3(0,cos(tilt),-sin(tilt))*0.475486
		var links: Vector2 = hold_leg_lengths(muscles)
		var thigh_angle: float = lerpf(0.08,0.02,q)
		knee = hip+Vector3(0,-cos(thigh_angle),-sin(thigh_angle))*links.x
		ankle = knee+Vector3(0,-0.72,0.694)*links.y
		head = shoulder+Vector3(0,0.275,-0.045)
	elif exercise == 6:
		# Pad top is 0.52m. Keep pelvis and shoulder fixed, with feet on
		# the floor, and move only the bar along a chest-to-shoulder path.
		var q: float = smoothstep(0.0,1.0,p)
		var chest: float = clampf(float(muscles[1]),0.0,1.0)
		var back_growth: float = clampf(float(muscles[0]),0.0,1.0)
		shoulder = Vector3(0,0.635+0.026*back_growth,-0.10)
		hip = shoulder+Vector3(0,-0.020,0.475).normalized()*0.475486
		knee = Vector3(0,0.43,0.78)
		ankle = Vector3(0,0.074,0.88)
		head = shoulder+Vector3(0,-0.008,-0.275)
		hand_width = 0.38
		var bottom_y: float = 0.82+0.066*chest+0.022*back_growth
		var bar_z: float = lerpf(0.105,-0.12,q)+exercise_motion.bench_path(q)
		# Compute the exact highest reachable bar position for this physique.
		var top_reach: float = 0.526
		var shoulder_width: float = 0.192
		var palm_length: float = 0.153
		if is_instance_valid(anatomical_model) and anatomical_model.loaded:
			anatomical_model.update_growth(muscles)
			top_reach = anatomical_model.bone_length(2)+anatomical_model.bone_length(3)-0.002
			shoulder_width = absf(anatomical_model.rest_a[2].x)
			palm_length = anatomical_model.bone_length(4)
		var direction: Vector3 = Vector3(0,0.90,-0.43).normalized()
		var palm: Vector3 = (Vector3(0,0.45,0.89)-direction*Vector3(0,0.45,0.89).dot(direction)).normalized()
		var wrist_offset: Vector3 = -direction*palm_length*0.52-palm*0.014
		var top_y: float = shoulder.y-wrist_offset.y+sqrt(maxf(0.0,top_reach*top_reach-pow(hand_width-shoulder_width,2.0)-pow(-0.12+wrist_offset.z-shoulder.z,2.0)))
		var vibration: Vector2=exercise_motion.bench_shake(q)
		hand = Vector3(0,lerpf(bottom_y,top_y,q)+vibration.x,bar_z+vibration.y)
		if failed:
			hand.y -= 0.025*(1.0-q)
	if exercise in [0,2,3,4,5,10,11,12,13,17,18,19]:
		var fixed_hip: Vector3 = shoulder-(shoulder-hip).normalized()*0.475486
		var shift: Vector3 = fixed_hip-hip
		knee += shift
		ankle += shift
		hip = fixed_hip
	# Start from the last rendered gait targets rather than snapping to an
	# arbitrary standing pose. The gameplay-provided mount curve is kept.
	var knees: Array = []
	var ankles: Array = []
	var hands: Array = []
	for side in [-1,1]:
		var sign_x: float = float(side)
		if exercise==6 and is_instance_valid(anatomical_model) and anatomical_model.loaded:
			sign_x = -sign_x
		var offset := Vector3(sign_x*0.112,0,0)
		if exercise==6:
			offset.x *= 1.7
		if exercise in [17,19,20]:
			var torso_up: Vector3 = (shoulder-hip).normalized()
			var torso_right: Vector3 = Vector3.RIGHT.rotated(torso_up,pose_twist)
			torso_right = (torso_right-torso_up*torso_right.dot(torso_up)).normalized()
			offset = torso_right*sign_x*0.112
		if exercise in [10,11,12,13]:
			var links: Vector2 = hold_leg_lengths(muscles)
			var axis: Vector3 = leg_axis
			var front := Vector3(0,-axis.z,axis.y)
			var fold: float = smoothstep(0.0,0.58,p)
			var thigh: Vector3 = axis
			var shin: Vector3 = axis
			if exercise==10 or exercise==11 or (exercise==12 and side==1):
				var tuck_angle: float = 2.32 if exercise==10 or exercise==12 else 1.52
				var shin_angle: float = -0.58 if exercise!=11 else -0.43
				thigh = (axis*cos(tuck_angle*fold)+front*sin(tuck_angle*fold)).normalized()
				shin = (axis*cos(shin_angle*fold)+front*sin(shin_angle*fold)).normalized()
			elif exercise==13:
				var spread: float = 0.68*smoothstep(0.17,0.85,p)
				thigh = (axis*cos(spread)+Vector3.RIGHT*sign_x*sin(spread)).normalized()
				shin = thigh
			var k: Vector3 = hip+offset+thigh*links.x
			knees.append(k)
			ankles.append(k+shin*(links.y-0.002))
		elif exercise in Balance.FLOOR_STATICS:
			var links: Vector2 = hold_leg_lengths(muscles)
			var q: float = smoothstep(0.0,1.0,p)
			var k: Vector3 = knee+offset
			var foot: Vector3 = ankle+offset
			if exercise==14:
				# Compact tuck with heels under the pelvis, knees off floor.
				var thigh: Vector3 = leg_axis.rotated(Vector3.RIGHT,lerpf(1.05,2.15,q))
				var shin: Vector3 = leg_axis.rotated(Vector3.RIGHT,lerpf(0.75,-0.58,q))
				k = hip+offset+thigh*links.x
				foot = k+shin*(links.y-0.003)
			elif exercise==15:
				# Extend from a low tuck into the full straight-leg planche.
				var unfold: float = smoothstep(0.16,0.88,p)
				var thigh: Vector3 = leg_axis.rotated(Vector3.RIGHT,1.18*(1.0-unfold))
				var shin: Vector3 = leg_axis.rotated(Vector3.RIGHT,-0.40*(1.0-unfold))
				k = hip+offset+thigh*links.x
				foot = k+shin*(links.y-0.003)
			else:
				# One leg kicks first; the trailing leg follows before the rising
				# pelvis pulls its planted ankle outside the available IK reach.
				var rise: float = smoothstep(0.05,0.73,p) if side==1 else smoothstep(0.12,0.91,p)
				var direction_angle: float = lerpf(-1.0,atan2(leg_axis.y,leg_axis.z),rise)
				var thigh := Vector3(0,sin(direction_angle),cos(direction_angle))
				var shin := Vector3(0,sin(direction_angle-0.35*(1.0-rise)),cos(direction_angle-0.35*(1.0-rise)))
				k = hip+offset+thigh*links.x
				foot = k+shin*(links.y-0.003)
			var entry: Vector3 = Vector3(sign_x*0.16,0.074,0.56 if exercise!=16 else (0.68 if side==1 else 0.76))
			var planted_blend: float = smoothstep(0.02,0.38,p) if exercise!=16 else (smoothstep(0.05,0.46,p) if side==1 else smoothstep(0.08,0.49,p))
			foot = entry.lerp(foot,planted_blend)
			foot.y = maxf(0.074,foot.y)
			k.y = maxf(0.13,k.y)
			knees.append(k)
			ankles.append(foot)
		else:
			knees.append(knee+offset)
			ankles.append(ankle+offset)
		if exercise==20:
			hands.append(Vector3(-1.22,1.60-sign_x*0.35,0))
		elif exercise==19 and side==-1:
			# The unused arm balances the torso instead of gripping air.
			var sweep: float = sin(p*PI)
			hands.append(shoulder+Vector3(-0.40-0.09*sweep,-0.31+0.13*sweep,-0.06-0.16*sweep))
		else:
			hands.append(hand+Vector3(sign_x*hand_width,0,0))
	# Convert fixed apparatus anchors back into normalized skeleton space.
	# Apply before blending: previous poses are already in that space.
	var anchor_shift := Vector3.ZERO
	if exercise in [0,2,3,4,7,8,9,10,11,12,13,17,18,19,21]:
		anchor_shift.y=2.65/stature_scale-2.65
	elif exercise==5:
		anchor_shift.y=1.20/stature_scale-1.20
	elif exercise==20:
		anchor_shift=Vector3(-1.22,1.60,0)*(1.0/stature_scale-1.0)
	elif exercise==6:
		anchor_shift.y=0.52/stature_scale-0.52
	hip+=anchor_shift
	shoulder+=anchor_shift
	head+=anchor_shift
	hand+=anchor_shift
	for i in range(2):
		knees[i]=Vector3(knees[i])+anchor_shift
		hands[i]=Vector3(hands[i])+anchor_shift
		if exercise!=6:
			ankles[i]=Vector3(ankles[i])+anchor_shift
	var target: Dictionary = {"hip":hip,"shoulder":shoulder,"head":head,"knees":knees,"ankles":ankles,"hands":hands,"pitch":[0.0,0.0],"twist":pose_twist}
	if visual_dt>0.0 and mount>=0.999:
		target=exercise_motion.pose_overlay(target,p,form,sway)
		if kind in [0,5]:
			exercise_dynamics.configure(muscles)
			exercise_dynamics.hanging_overlay(target,visual_dt,p,exercise_motion.speed,exercise_motion.acceleration,mass,exercise_motion.brace,sway)
	else:
		exercise_dynamics.reset()
	if exercise==1 and is_instance_valid(anatomical_model) and anatomical_model.loaded:
		var actual_links:=hold_leg_lengths(muscles)
		target=PushupSupport.correction(target,global_transform,stature_scale,anatomical_model.bone_length(0),actual_links,shoulder.z)
	if mount<1.0:
		var source: Dictionary=mount_source if not mount_source.is_empty() else standing_targets()
		if exercise==6:
			var turn: float=PI if is_instance_valid(anatomical_model) and anatomical_model.loaded else 0.0
			target=bench_mount_targets(source,target,mount,bench_entry_style,turn)
		elif _visual_release.origin>=0.0:
			# The hold has been lowered first; release the bar deliberately.
			# Reversing a randomized mounting hop yanks the elbow through the hip.
			target=blend_targets(source,target,mount)
		elif exercise==5 or exercise in [0,2,3,4,7,8,9,10,11,12,13,17,18,19,20,21]:
			target=bar_mount_targets(source,target,mount,equipment_entry_style,exercise)
		elif exercise==1:
			# The original double-heavy middle of the entry/release drives
			# the knee too quickly when both supports travel. Ease its visual
			# arc without altering the physical/controller mount clock.
			var linear:=.5-sin(asin(clampf(1.-2.*mount,-1.,1.))/3.)
			var mid_weight:=.35*smoothstep(.04,.18,mount)*(1.-smoothstep(.82,.96,mount))
			target=blend_targets(source,target,lerpf(mount,linear,mid_weight))
		else:
			target=blend_targets(source,target,mount)
	var render_ex: int = exercise
	var render_grip: int = grip
	var render_contact: float = mount
	if not switch_source.is_empty():
		switch_time += clampf(visual_dt,0.0,0.10)
		var mix: float = smoothstep(0.0,1.0,switch_time/0.32)
		var destination: Dictionary=target
		target = blend_targets(switch_source,destination,mix)
		if mix<0.5:
			render_ex = switch_ex
			render_grip = switch_grip
			render_contact = 1.0-smoothstep(0.0,0.5,mix)
			target.gait=switch_source.get("gait",{})
		else:
			render_contact = smoothstep(0.5,1.0,mix)
			target.gait=destination.get("gait",{})
		if mix>=1.0:
			switch_source.clear()
			target=destination
		elif switch_ex in [1,14,15,16] and exercise in [1,14,15,16]:
			# Both actions share the same two floor palms; releasing the
			# hand frame at the midpoint points it through the rubber mat.
			# Preserve palm support independently of torso/leg contact blend.
			var floor_gait:Dictionary=target.get("gait",{}).duplicate()
			floor_gait.floor_hand_contact=true
			floor_gait.floor_hand_axis=Vector3(0.,lerpf(-.26 if switch_ex==1 else .04,-.26 if exercise==1 else .04,mix),-1.).normalized()
			target.gait=floor_gait
	draw_targets(_early_release.targets(self,_visual_release.hinted(target)),muscles,render_ex,render_grip,render_contact)
	hip = target["hip"]
	shoulder = target["shoulder"]
	# Hide loose weights until the pose has reached the equipment.
	# During mounting or grip blending, the final hand pair owns the bar
	# centre, rather than a separate unblended target.
	if exercise==6:
		hand=(Vector3(target.hands[0])+Vector3(target.hands[1]))*0.5
	show_weights(exercise if mount>=0.98 and (exercise!=6 or (mount>=0.999 and render_ex==6 and switch_source.is_empty())) else -1,mass,hip,hand,failed)
	if hanging.visible:
		var anchor: Vector3=hip+Vector3(0,-0.025,-0.20)
		var angle: float=exercise_motion.pendulum(anchor,visual_dt,mass)
		# A second section lets a dip belt pass below the rail at lockout.
		# Keep the standard upper attachment and the original angle limit.
		if exercise==2:
			if not is_instance_valid(dip_chain_extension):
				dip_chain_extension=cylinder(chain,0.012,0.20,Color("#a5aaad"))
				dip_chain_extension.position.y=-0.215
			var thickness: float=maxf(0.0,-chain.position.z-0.025)
			angle=clampf(0.06+thickness*2.15+0.30*angle,-0.36,0.36)
		if is_instance_valid(dip_chain_extension):
			dip_chain_extension.visible=exercise==2
			chain.position.y=0.33 if exercise==2 else 0.13
		hanging.rotation=Vector3(angle,0,exercise_motion.lateral_weight_angle)
		var top: Vector3=chain.position+Vector3.UP*0.115
		hanging.position=anchor-hanging.quaternion*(top/stature_scale)
		weight_label.position=hanging.position+Vector3(0,-0.18,0)
		parts["belt"].quaternion = Quaternion(Vector3.UP,(shoulder-hip).normalized())
	else:
		exercise_motion.weight_ready=false
	if vest.visible:
		vest.position = hip.lerp(shoulder, 0.66)
		vest.scale = Vector3(1.0 + float(muscles[0]) * 0.33, 1.0, 1.0 + float(muscles[1]) * 0.35)
		vest.quaternion = Quaternion(Vector3.UP, (shoulder - hip).normalized())

# Anatomical back squat: fixed shoe contacts, a linked knee/hip trajectory
# and a bar carried by the shoulder line. Phase is shared with remote actors.
const SQUAT_BAR_CONTACT: float=0.88

# Visual-only ring withdrawal history; never an exercise/state gate.
var ring_pull_grip_ready:=false

func set_scott_stack(values:Array)->void:
	if pending_scott_stack==values:return
	pending_scott_stack=values.duplicate()
	if is_instance_valid(hand_equipment):hand_equipment.set_scott_stack(pending_scott_stack)

func pose_special(ex:int,phase:float,sway:float,form:float,mass:float,g:Array,mount:float,dt:float,ratio:float,failed:bool)->void:
	var contact:=clampf(mount,0.0,1.0)
	var p:=clampf(phase,0.0,1.0)
	var changed:=ex!=motion_mode
	if changed or ex!=28:ring_pull_grip_ready=false
	var withdrawing_ring:bool=ex==28 and not changed and ring_pull_grip_ready and contact<last_mount-.000001
	if contact<=.000001:ring_pull_grip_ready=false
	if changed:
		mount_source=last_pose.duplicate(true) if not last_pose.is_empty() else standing_targets()
		if last_mount>=0.999 and motion_mode>=0 and contact>=0.999 and dt>0.0:
			switch_source=mount_source.duplicate(true);switch_time=0.0
		else:switch_source.clear()
		exercise_motion.reset(ex,p);pose_clock=0.0
	elif contact<last_mount and last_mount>=0.999:
		mount_source=standing_targets();switch_source.clear()
	motion_mode=ex;last_visual_kind=ex;last_grip=0;last_mount=contact;return_source.clear()
	gait_history=false;gait_speed=0.0;planted=[false,false]
	exercise_motion.strength_ratio=ExerciseMotion.clean_ratio(ratio)
	exercise_motion.step(ex,p,dt,form,sway,mass,contact,failed)
	var upper:=0.26;var fore:=0.265;var palm:=0.153;var torso:=0.475486;var width:=0.192
	if is_instance_valid(anatomical_model) and anatomical_model.loaded:
		anatomical_model.update_growth(g);anatomical_model.contraction_dt=clampf(dt,1.0/120.0,0.1);anatomical_model.external_load=clampf(mass/75.0+0.35,0,1)
		upper=anatomical_model.bone_length(2);fore=anatomical_model.bone_length(3);palm=anatomical_model.bone_length(4);torso=anatomical_model.bone_length(0);width=absf(anatomical_model.rest_a[2].x)
	var target:Dictionary=SpecialMotion.target(ex,clampf(phase,0.0,1.28) if ex in [28,29] else p,sway,form,stature_scale,Vector2(upper,fore),palm,torso,width,mass)
	target.gait["exercise_phase"]=p
	var alias:=SpecialMotion.ik_kind(ex)
	var live:=contact
	var standing_handover:=false
	if contact<0.999:
		var gait:Dictionary=target.gait
		if ex==24:target=bench_mount_targets(mount_source,target,contact,bench_entry_style,PI)
		else:target=blend_targets(mount_source,target,smoothstep(0.0,1.0,contact))
		target.gait=gait
		if withdrawing_ring:
			# Once the grip has released, withdraw hands around the shoulders,
			# not through their own joint centers. A short physical-space arc
			# gives the bent elbow a continuous, reachable direction.
			var reach_arc:=smoothstep(.08,.44,contact)*(1.-smoothstep(.58,.92,contact))
			for i in 2:
				var side:=float(-1 if i==0 else 1)
				target.hands[i]+=Vector3(side*.07,0.,-.14)*(reach_arc/stature_scale)
	elif not switch_source.is_empty():
		switch_time+=clampf(dt,0,0.1);var f:=smoothstep(0,1,switch_time/0.32)
		var handover:=preload("res://athlete_modules/standing_dumbbell_transition.gd").between(switch_source,target,f,Vector2(upper,fore),width,palm)
		if not handover.is_empty():
			target=handover;standing_handover=true
		else:
			var gait:Dictionary=target.gait;target=blend_targets(switch_source,target,f);target.gait=gait
		live=f
		if f>=1.0:switch_source.clear()
	if ex==28 and live>=.999:ring_pull_grip_ready=true
	target=_early_release.targets(self,_visual_release.hinted(target))
	# The explicit arm frames are already anatomically blended; do not
	# relax them a second time. Equipment and the old switch clock still use live.
	draw_targets(target,g,alias,0,1.0 if standing_handover else live)
	# Pendant belongs only to weighted rings; free dumbbells or the preacher
	# bar must never acquire a second phantom belt, bar or prop.
	show_weights(0 if ex==29 and live>=0.98 else -1,mass,Vector3(target.hip),Vector3.ZERO,failed,false)
	var returning_hoops:=_early_release.draw_rings(hand_equipment)
	if live<0.999 and is_instance_valid(hand_equipment) and not returning_hoops:hand_equipment.clear()
	if ex==29 and hanging.visible:
		var anchor:=Vector3(target.hip)+Vector3(0,-0.025,-0.20)
		var swing:float=exercise_motion.pendulum(anchor,dt,mass)
		# The ring can swing; the top of the athlete's own belt chain may not detach.
		if is_instance_valid(dip_chain_extension):dip_chain_extension.hide()
		chain.position.y=0.13
		hanging.rotation=Vector3(swing,0.0,exercise_motion.lateral_weight_angle)
		var top:Vector3=chain.position+Vector3.UP*0.115
		hanging.position=anchor-hanging.quaternion*(top/stature_scale)
		weight_label.position=hanging.position+Vector3(0,-0.18,0)
	if live>=0.999 and not returning_hoops:
		if not is_instance_valid(hand_equipment):
			hand_equipment=HandEquipment.new();hand_equipment.name="ActiveHandEquipment";add_child(hand_equipment);hand_equipment.set_scott_stack(pending_scott_stack)
		hand_equipment.draw(ex,target,p,sway,form,mass,stature_scale)

func pose_squat(height: float,mass: float,muscles: Array,mount: float,dt: float,ratio: float,failed: bool) -> void:
	var p: float=clampf(height,0.0,1.0)
	var contact: float=clampf(mount,0.0,1.0)
	if motion_mode!=Balance.SQUAT:
		mount_source=last_pose.duplicate(true) if not last_pose.is_empty() else standing_targets()
		exercise_motion.reset(Balance.SQUAT,p)
		pose_clock=0.0
	elif contact<last_mount and last_mount>=0.999:
		mount_source=standing_targets()
	motion_mode=Balance.SQUAT
	last_grip=0
	last_mount=contact
	gait_history=false
	return_source.clear()
	switch_source.clear()
	exercise_motion.strength_ratio=ExerciseMotion.clean_ratio(ratio)
	exercise_motion.step(Balance.SQUAT,p,dt,1.0,0.0,mass,contact,failed)
	pose_clock+=maxf(0.0,dt)
	var thigh: float=0.435
	var shin: float=0.444
	var ankle_y: float=0.085
	var hip_width: float=0.112
	var shoulder_width: float=0.192
	var torso_length: float=0.475486
	if is_instance_valid(anatomical_model) and anatomical_model.loaded:
		anatomical_model.update_growth(muscles)
		anatomical_model.contraction_dt=dt if dt>0.0 else 1.0/60.0
		anatomical_model.external_load=clampf(mass/150.0+0.25,0.0,1.0)
		thigh=anatomical_model.bone_length(5)
		shin=anatomical_model.bone_length(6)
		ankle_y=anatomical_model.rest_a[7].y
		hip_width=absf(anatomical_model.rest_a[5].x)
		shoulder_width=absf(anatomical_model.rest_a[2].x)
		torso_length=anatomical_model.bone_length(0)
	var depth: float=1.0-smoothstep(0.0,1.0,p)
	# On the way down the knees lead; on the return the hip/shoulder
	# drive is briefly slower at the sticking point. Solve the linked leg
	# lengths and balance below from this phase, not independent offsets.
	# Feet, bar midline, full depth/lockout and the rep clock stay exact.
	var middle:=sin(PI*p);middle*=middle
	var eccentric:=exercise_motion.capture_descent
	var drive:=exercise_motion.drive_blend*exercise_motion.strain_blend
	var knee_angle: float=lerpf(0.18,0.64,depth)+middle*(0.050*eccentric-0.025*drive)
	var thigh_angle: float=lerpf(0.06,1.52,depth)+middle*(0.050*drive-0.022*eccentric)
	var stance: float=hip_width+0.055
	var knee_width: float=hip_width+lerpf(0.038,0.084,depth)
	var shin_plane: float=sqrt(maxf(0.001,shin*shin-pow(knee_width-stance,2.0)))
	var thigh_plane: float=sqrt(maxf(0.001,thigh*thigh-pow(knee_width-hip_width,2.0)))
	var knee_y: float=ankle_y+shin_plane*cos(knee_angle)
	var knee_z: float=-shin_plane*sin(knee_angle)
	var hip:=Vector3(0,knee_y+thigh_plane*cos(thigh_angle),knee_z+thigh_plane*sin(thigh_angle))
	# Solve the bar trajectory over the planted feet rather than drifting back.
	var bar_offset: float=clampf(0.145+maxf(0.0,shoulder_width-0.192)*0.45,0.145,0.185)
	var bar_link: float=maxf(0.10,torso_length-0.035)
	var lean: float=clampf(atan2(bar_offset,bar_link)+asin(clampf((hip.z-0.025)/Vector2(bar_link,bar_offset).length(),-0.85,0.85)),0.035,0.92)
	var up:=Vector3(0,cos(lean),-sin(lean))
	var shoulder: Vector3=hip+up*torso_length
	var head: Vector3=shoulder+Vector3(0,0.275,-0.020-depth*0.070)
	var back:=Vector3(0,sin(lean),cos(lean))
	var bar_center: Vector3=shoulder-up*0.035+back*bar_offset
	var grip_width: float=clampf(maxf(0.51,shoulder_width+0.28),0.51,0.63)
	var target: Dictionary={"hip":hip,"shoulder":shoulder,"head":head,"knees":[Vector3(-knee_width,knee_y,knee_z),Vector3(knee_width,knee_y,knee_z)],"ankles":[Vector3(-stance,ankle_y,0),Vector3(stance,ankle_y,0)],"hands":[bar_center+Vector3(-grip_width,0,0),bar_center+Vector3(grip_width,0,0)],"pitch":[0.0,0.0],"twist":0.0,"gait":{"exercise_phase":p,"exercise_speed":exercise_motion.speed,"exercise_strain":exercise_motion.strain_blend,"exercise_ascent":exercise_motion.drive_blend,"exercise_drive":exercise_motion.brace,"exercise_grip":exercise_motion.grip_tension,"foot_yaws":[-0.12,0.12]}}
	if contact<1.0:
		var grip_target: Array=target.hands.duplicate()
		target=blend_targets(mount_source,target,contact)
		# Reach the bar before carrying it. Do not spawn a loaded rod at
		# waist height during entry or drag it along the exit walkway.
		if not mount_source.is_empty():
			var grip_blend: float=smoothstep(0.12,SQUAT_BAR_CONTACT,contact)
			for i in range(2):
				target.hands[i]=Vector3(mount_source.hands[i]).lerp(Vector3(grip_target[i]),grip_blend)
	draw_targets(target,muscles,Balance.SQUAT,0,contact)
	var center: Vector3=(Vector3(target.hands[0])+Vector3(target.hands[1]))*0.5
	show_weights(Balance.SQUAT if contact>=SQUAT_BAR_CONTACT else -1,mass,Vector3(target.hip),center,failed)

# Cache both launch and catch from the actual pose solver.
func airborne_pose(progress: float, muscles: Array, full_turn: bool = true) -> void:
	var p: float = clampf(progress,0.0,1.0)
	# A remote peer may miss the intermediate hang packet between attempts.
	# Rebuild the catch on a genuine progress wrap, not on normal updates.
	if motion_mode!=7 or airborne_catch.is_empty() or p+0.15<airborne_progress:
		airborne_source = last_pose.duplicate(true) if motion_mode in [0,7] else {}
		switch_source.clear()
		pose(0,0.0,0.0,1.0,0.0,muscles,last_grip)
		airborne_catch = last_pose.duplicate(true)
		if airborne_source.is_empty():
			airborne_source = airborne_catch.duplicate(true)
	motion_mode = 7
	airborne_progress=p
	var tuck: float = pow(maxf(0.0,sin(p*PI)),1.25)
	var turn_drive: float=sin(PI*p)*sin(PI*p)
	var lead: float=0.10*turn_drive if full_turn else 0.16*turn_drive
	var release: float = smoothstep(0.0,0.17,p)*(1.0-smoothstep(0.70,1.0,p))
	var hip: Vector3 = Vector3(airborne_catch["hip"])+Vector3(0,-0.10*tuck,-0.06*tuck)
	var shoulder: Vector3 = Vector3(airborne_catch["shoulder"])+Vector3(0,-0.10*tuck,-0.06*tuck)
	var head: Vector3 = Vector3(airborne_catch["head"])+Vector3(0,-0.10*tuck,-0.06*tuck)
	var knees: Array = []
	var ankles: Array = []
	var hands: Array = []
	for i in range(2):
		var side: float = -1.0 if i==0 else 1.0
		knees.append(Vector3(airborne_catch["knees"][i]).lerp(hip+Vector3(side*0.14,-0.19,-0.32),tuck))
		ankles.append(Vector3(airborne_catch["ankles"][i]).lerp(hip+Vector3(side*0.14,-0.51,-0.15),tuck))
		var open_hand := shoulder+Vector3(side*(0.24 if full_turn else 0.39),-0.07+side*lead*0.35,-0.25+side*lead)
		open_hand.z-=0.08*turn_drive if full_turn else 0.0
		hands.append(Vector3(airborne_catch["hands"][i]).lerp(open_hand,release))
	var target: Dictionary = {"hip":hip,"shoulder":shoulder,"head":head,"knees":knees,"ankles":ankles,"hands":hands,"pitch":[0.12*turn_drive,0.12*turn_drive],"twist":lead}
	target = blend_targets(airborne_source,target,smoothstep(0.0,0.23,p))
	draw_targets(target,muscles,0,last_grip,1.0-release)
	show_weights(-1,0,target["hip"],Vector3.ZERO,false)

# Failed tricks descend into a braced crouch and then a supine pose.
# Reuse the combat position-based solver for uncontrolled training falls.
# The same progress and fixed substeps are available to local/remote actors.
# Keep the keyed fallback for missing rigs and deterministic review tools.
func physical_fall_pose(progress: float,muscles: Array,dt: float,impulse: Vector3=Vector3(0.12,0,1),heavy: bool=false) -> void:
	var p: float=clampf(progress,0.0,1.0)
	if motion_mode!=MOTION_FALL or physical_fall==null or p+0.001<physical_fall_progress:
		physical_fall=FallPhysics.new()
		physical_fall.setup(self,muscles,impulse,heavy)
		physical_fall_progress=-1.0
		physical_recovery_source.clear()
	if physical_fall.points.size()!=15:
		fall_pose(p,muscles)
		return
	motion_mode=MOTION_FALL
	switch_source.clear()
	turn_motion.reset()
	var advance: float=maxf(0.0,p*0.72-physical_fall.elapsed)
	if p>=0.999 and physical_fall_progress>=0.999:
		# A paused window or long frame must not run seconds of ragdoll
		# simulation synchronously on the first frame back.
		advance=maxf(advance,clampf(dt,0.0,0.15))
	while advance>0.00001:
		var part: float=minf(0.10,advance)
		physical_fall.advance(part)
		advance-=part
	physical_fall_progress=p
	var target: Dictionary=physical_fall.pose()
	draw_targets(target,muscles,-1,0,0.0)
	show_weights(-1,0,target.hip,Vector3.ZERO,false)

# A short physical-fall recovery: settle into a crouch, then regain a stable
# standing pose from the actual ragdoll output rather than snapping upright.
func physical_getup_pose(progress: float,muscles: Array) -> void:
	var p: float=clampf(progress,0.0,1.0)
	if motion_mode!=MOTION_FALL or physical_recovery_source.is_empty():
		physical_recovery_source=last_pose.duplicate(true) if not last_pose.is_empty() else (physical_fall.pose() if physical_fall!=null else standing_targets())
	motion_mode=MOTION_FALL
	switch_source.clear()
	var crouch: Dictionary={
		"hip":Vector3(0,0.48,0.16),"shoulder":Vector3(0,0.90,0.02),"head":Vector3(0,1.15,-0.05),
		"knees":[Vector3(-0.15,0.42,-0.22),Vector3(0.15,0.42,-0.22)],
		"ankles":[Vector3(-0.16,0.074,0.02),Vector3(0.16,0.074,0.02)],
		"hands":[Vector3(-0.34,0.55,-0.25),Vector3(0.34,0.55,-0.25)],"pitch":[0.0,0.0],"twist":0.0}
	var stand: Dictionary=standing_targets()
	var target: Dictionary
	if p<0.58:
		target=blend_targets(physical_recovery_source,crouch,smoothstep(0.0,0.58,p))
	else:
		target=blend_targets(crouch,stand,smoothstep(0.58,1.0,p))
	draw_targets(target,muscles,-1,last_grip,0.0)
	show_weights(-1,0,target.hip,Vector3.ZERO,false)
	if p>=0.999:
		motion_mode=-1
		physical_fall=null
		physical_fall_progress=-1.0
		physical_recovery_source.clear()

func fall_pose(progress: float, muscles: Array) -> void:
	var p: float = clampf(progress,0.0,1.0)
	if motion_mode!=MOTION_FALL or fall_source.is_empty():
		fall_source = last_pose.duplicate(true) if not last_pose.is_empty() else standing_targets()
	motion_mode = MOTION_FALL
	switch_source.clear()
	var crouch: Dictionary = {
		"hip":Vector3(0,0.48,0.20),"shoulder":Vector3(0,0.88,0.02),"head":Vector3(0,1.13,-0.06),
		"knees":[Vector3(-0.15,0.42,-0.24),Vector3(0.15,0.42,-0.24)],
		"ankles":[Vector3(-0.16,0.074,0.02),Vector3(0.16,0.074,0.02)],
		"hands":[Vector3(-0.34,0.54,-0.27),Vector3(0.34,0.54,-0.27)],"pitch":[0.0,0.0],"twist":0.0}
	var lying: Dictionary = {
		"hip":Vector3(0,0.20,0.08),"shoulder":Vector3(0,0.23,0.555),"head":Vector3(0,0.24,0.82),
		"knees":[Vector3(-0.16,0.30,-0.28),Vector3(0.16,0.30,-0.28)],
		"ankles":[Vector3(-0.17,0.074,-0.67),Vector3(0.17,0.074,-0.67)],
		"hands":[Vector3(-0.43,0.14,0.23),Vector3(0.43,0.14,0.23)],"pitch":[0.0,0.0],"twist":0.0}
	var target: Dictionary
	if p<0.52:
		target = blend_targets(fall_source,crouch,smoothstep(0.0,0.52,p))
	else:
		target = blend_targets(crouch,lying,smoothstep(0.52,1.0,p))
	draw_targets(target,muscles,-1,last_grip,0.0)
	show_weights(-1,0,target["hip"],Vector3.ZERO,false)

# Recover from a lost grip starting at the actual last pose, including
# one-arm support, flag, and inverted body positions. Never teleport
# to a pull-up pose before releasing the apparatus.
func slip_pose(progress: float, muscles: Array) -> void:
	var p: float = clampf(progress,0.0,1.0)
	if motion_mode!=MOTION_SLIP or slip_source.is_empty():
		slip_source = last_pose.duplicate(true) if not last_pose.is_empty() else standing_targets()
		slip_ex = motion_mode if motion_mode>=0 and motion_mode!=7 else 0
		slip_grip = last_grip
	motion_mode = MOTION_SLIP
	switch_source.clear()
	var stand: Dictionary = standing_targets()
	var crouch: Dictionary = {
		"hip":Vector3(0,0.63,0.11),"shoulder":Vector3(0,1.06,-0.05),"head":Vector3(0,1.33,-0.08),
		"knees":[Vector3(-0.15,0.39,-0.18),Vector3(0.15,0.39,-0.18)],
		"ankles":[Vector3(-0.15,0.074,0.04),Vector3(0.15,0.074,0.04)],
		"hands":[Vector3(-0.35,0.88,-0.26),Vector3(0.35,0.88,-0.26)],"pitch":[0.0,0.0],"twist":0.0}
	var target: Dictionary
	if p<0.64:
		target = blend_targets(slip_source,crouch,smoothstep(0.0,0.64,p))
	else:
		target = blend_targets(crouch,stand,smoothstep(0.64,1.0,p))
	var release: float = 1.0-smoothstep(0.0,0.24,p)
	draw_targets(target,muscles,slip_ex if release>0.0 else -1,slip_grip,release)
	show_weights(-1,0,target["hip"],Vector3.ZERO,false)
