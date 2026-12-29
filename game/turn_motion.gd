extends RefCounted
# In-place turning with planted world-space feet and a damped angular
# response. No root motion is generated: controller/network own heading.
var initialized: bool=false
var active: bool=false
var last_yaw: float=0.0
var last_position: Vector3=Vector3.ZERO
var lag: float=0.0
var angular_velocity: float=0.0
var anchors: Array[Vector3]=[Vector3.ZERO,Vector3.ZERO]
var headings: Array[float]=[0.0,0.0]
var stepping: int=-1
var step_time: float=0.0
var step_from: Vector3=Vector3.ZERO
var step_heading: float=0.0
var step_duration: float=0.18
var last_step: int=1

func reset() -> void:
	initialized=false
	active=false
	lag=0.0
	angular_velocity=0.0
	stepping=-1
	step_time=0.0
	step_from=Vector3.ZERO
	step_heading=0.0
	step_duration=0.18
	anchors=[Vector3.ZERO,Vector3.ZERO]
	headings=[0.0,0.0]
	last_position=Vector3.ZERO

func sample(actor,dt: float,speed: float,ankles: Array,pitches: Array,yaws: Array,height: float,width: float) -> Dictionary:
	if dt<=0.0 or not actor.is_inside_tree() or speed>0.20:
		reset()
		return {}
	var yaw: float=actor.global_rotation.y
	var position: Vector3=actor.global_position
	if not initialized:
		last_yaw=yaw
		last_position=position
		initialized=true
		return {}
	var root_delta: float=position.distance_to(last_position)
	var expected_motion: float=absf(speed)*dt
	var position_limit: float=maxf(0.18,expected_motion*1.25+0.08)
	last_position=position
	if root_delta>position_limit:
		# Network correction/teleport while turning: re-seed from the new
		# transform rather than solving against anchors from the old place.
		reset()
		last_yaw=yaw
		last_position=position
		initialized=true
		return {}
	var delta: float=wrapf(yaw-last_yaw,-PI,PI)
	last_yaw=yaw
	if absf(delta)>0.85:
		reset()
		return {}
	# Critically damped rotational inertia. Relative yaw changes first
	# with the root, then the spring restores the torso's alignment.
	lag=clampf(lag-delta,-0.36,0.36)
	var h: float=minf(dt,0.10)
	var omega: float=18.0
	var decay: float=exp(-omega*h)
	var temp: float=(angular_velocity+omega*lag)*h
	angular_velocity=(angular_velocity-omega*temp)*decay
	lag=(lag+temp)*decay
	if not active:
		if absf(delta)<0.0025:
			return {}
		active=true
		for i in range(2):
			anchors[i]=actor.to_global(Vector3(ankles[i]))
			# Restore the previous world orientation on the first frame.
			anchors[i]=actor.global_position+(anchors[i]-actor.global_position).rotated(Vector3.UP,-delta)
			headings[i]=yaw-delta+float(yaws[i])
	var desired: Array[Vector3]=[]
	var desired_heading: Array[float]=[]
	var preview: float=clampf(delta/maxf(dt,0.001)*0.075,-0.28,0.28)
	for i in range(2):
		var side: float=-1.0 if i==0 else 1.0
		desired.append(actor.to_global(Vector3(side*width,height,0).rotated(Vector3.UP,preview)))
		desired_heading.append(yaw+preview)
	if stepping<0:
		var score: Array[float]=[0.0,0.0]
		for i in range(2):
			var displacement: Vector3=desired[i]-anchors[i]
			score[i]=Vector2(displacement.x,displacement.z).length()+absf(wrapf(desired_heading[i]-headings[i],-PI,PI))*0.15
		var candidate: int=0 if score[0]>score[1]+0.012 else 1 if score[1]>score[0]+0.012 else 1-last_step
		var threshold: float=0.065 if absf(delta)>0.0025 else 0.016
		if score[candidate]>threshold:
			stepping=candidate
			step_time=0.0
			step_from=anchors[candidate]
			step_heading=headings[candidate]
			# Finish deliberate turns with slower weighted foot placement;
			# quick pivots retain enough agility to catch the heading.
			step_duration=lerpf(0.24,0.16,smoothstep(0.6,4.0,absf(delta)/maxf(dt,0.001)))
		elif absf(delta)<0.0005 and absf(lag)<0.005:
			active=false
			return {}
	var lift: float=0.0
	if stepping>=0:
		step_time=minf(1.0,step_time+dt/step_duration)
		var q: float=smoothstep(0.0,1.0,step_time)
		anchors[stepping]=step_from.lerp(desired[stepping],q)
		headings[stepping]=lerp_angle(step_heading,desired_heading[stepping],q)
		lift=sin(PI*q)*0.055
	for i in range(2):
		var local: Vector3=actor.to_local(anchors[i])
		local.y=height+(lift if i==stepping else 0.0)
		ankles[i]=local
		pitches[i]=0.0
		yaws[i]=wrapf(headings[i]-yaw,-PI,PI)
	var support: int=1-stepping if stepping>=0 else last_step
	var weight: float=sin(PI*step_time) if stepping>=0 else 0.0
	if stepping>=0 and step_time>=1.0:
		last_step=stepping
		stepping=-1
	return {"lag":lag,"weight":weight,"support":support,"lift":lift}
