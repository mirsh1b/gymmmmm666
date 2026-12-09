extends RefCounted
# Full-body captured bone directions; existing anatomical solver retargets
# proportions. Gameplay root and bench position remain authoritative.
const Bank=preload("res://social_capture_bank.gd")

static func direction(row: Array,index: int) -> Vector3:
	var n:=index*3
	return Vector3(float(row[n]),float(row[n+1]),float(row[n+2]))

static func sample(kind: String,t: float) -> Array:
	if not Bank.CLIPS.has(kind):
		return []
	var frames: Array=Bank.CLIPS[kind].samples
	var x:=clampf(t,0.0,1.0)*float(frames.size()-1)
	var i:=mini(floori(x),frames.size()-2)
	var w:=x-float(i)
	var result: Array=[]
	for j in range(13):
		var v:=direction(frames[i],j).lerp(direction(frames[i+1],j),w)
		result.append(v if j==0 else v.normalized())
	return result

static func is_speech_clip(kind: String) -> bool:
	return kind in ["talk_a","talk_b","argument"]

static func speech_clip(kind: String,identity: int) -> String:
	if kind=="argument":
		return "argument"
	if kind in ["chat","player_chat","invite","greet","coach"]:
		return "talk_a" if posmod(identity,2)==0 else "talk_b"
	return ""

static func speech_envelope(t: float) -> float:
	return smoothstep(0.0,0.12,t)*(1.0-smoothstep(0.86,1.0,t))

static func phase_for(kind: String,elapsed: float,duration: float) -> float:
	if is_speech_clip(kind):
		return fposmod(maxf(0.0,elapsed),float(Bank.CLIPS[kind].duration))/float(Bank.CLIPS[kind].duration)
	if kind=="sit":
		# First captured descent, then hold the recorded seated frame; play
		# the captured rising phase at the end of the actual rest.
		var seated_phase:=0.56
		var ramp:=minf(0.9,maxf(0.05,duration*0.45))
		if elapsed<ramp:
			return seated_phase*clampf(elapsed/ramp,0.0,1.0)
		if elapsed>duration-ramp:
			return lerpf(seated_phase,1.0,clampf((elapsed-duration+ramp)/ramp,0.0,1.0))
		return seated_phase
	if not Bank.CLIPS.has(kind):
		return 0.0
	# A short action compresses the original take rather than cutting it off.
	return clampf(elapsed/maxf(0.1,minf(duration,float(Bank.CLIPS[kind].duration))),0.0,1.0)

static func apply(target: Dictionary,actor,kind: String,elapsed: float,duration: float,weight: float=1.0) -> Dictionary:
	var clip: String=kind
	if not Bank.CLIPS.has(clip):
		return {}
	var t:=phase_for(clip,elapsed,duration)
	var blend:=smoothstep(0.0,0.16,elapsed)*clampf(weight,0.0,1.0)
	if is_speech_clip(clip):
		blend*=speech_envelope(t)
	elif clip in ["stretch","warmup","water"]:
		var end:=minf(duration,float(Bank.CLIPS[clip].duration)+0.25)
		blend*=1.0-smoothstep(maxf(0.05,end-0.40),end,elapsed)
	elif clip=="phone":
		# Hold the last recorded dialing pose until the action ends.
		blend*=1.0-smoothstep(maxf(0.05,duration-0.35),duration,elapsed)
	if blend<=0.0001:
		return {}
	var sample_data:=sample(clip,t)
	if sample_data.size()!=13:
		return {}
	var model=actor.anatomical_model
	var loaded: bool=is_instance_valid(model) and model.loaded
	var torso_length: float=model.bone_length(0) if loaded else 0.475486
	var head_length: float=model.bone_length(1) if loaded else 0.284
	var hip: Vector3=target.hip
	var raw: Vector3=sample_data[0]
	if clip!="sit":
		hip+=Vector3(clampf(raw.x,-0.055,0.055),clampf(raw.y,-0.07,0.045),clampf(raw.z,-0.055,0.055))
	var up: Vector3=sample_data[1]
	var head_axis: Vector3=sample_data[2]
	var right: Vector3=sample_data[3]
	var pelvis: Vector3=sample_data[4]
	var shoulder:=hip+up*torso_length
	var head:=shoulder+head_axis*head_length
	var captured: Dictionary=target.duplicate(true)
	captured.hip=hip
	captured.shoulder=shoulder
	captured.head=head
	# Chest rotation follows the recorded shoulders, while planted feet
	# stay on the floor and seated pelvis stays on the actual bench.
	var base_right: Vector3=(Vector3.RIGHT-up*Vector3.RIGHT.dot(up)).normalized()
	var capture_right: Vector3=(right-up*right.dot(up)).normalized()
	var yaw: float=clampf(base_right.signed_angle_to(capture_right,up),-0.55,0.55) if base_right.length_squared()>0.001 and capture_right.length_squared()>0.001 else 0.0
	captured.twist=yaw
	right=base_right.rotated(up,yaw) if base_right.length_squared()>0.001 else Vector3.RIGHT
	var poles: Array=[]
	var axes: Array=[]
	for i in range(2):
		var side: float=-1.0 if i==0 else 1.0
		var j:=5+i*4
		var bone:=2+i*6
		var width: float=absf(model.rest_a[bone].x) if loaded else 0.192
		var arm_length: float=model.bone_length(bone) if loaded else 0.26
		var forearm_length: float=model.bone_length(bone+1) if loaded else 0.266
		var palm: float=model.bone_length(bone+2)*0.52 if loaded else 0.079
		var upper: Vector3=sample_data[j]
		var lower: Vector3=sample_data[j+1]
		var socket:=shoulder+right*side*width
		var elbow:=socket+upper*arm_length
		var wrist:=socket+(elbow+lower*forearm_length-socket).limit_length(maxf(0.01,arm_length+forearm_length-0.005))
		captured.hands[i]=wrist+lower*palm
		poles.append(upper)
		axes.append(lower)
		var thigh: Vector3=sample_data[j+2]
		var leg_width: float=absf(model.rest_a[bone+3].x) if loaded else 0.10
		var leg_length: float=model.bone_length(bone+3) if loaded else 0.42
		captured.knees[i]=hip+pelvis*side*leg_width+thigh*leg_length
		# No source root translation or foot sliding; simulation controls
		# the actual seat/floor targets, IK computes exact knee reach.
		captured.ankles[i]=target.ankles[i]
	var out: Dictionary=actor.blend_targets(target,captured,blend)
	for key in ["hip","shoulder","head","knees","ankles","hands","pitch","twist"]:
		target[key]=out[key]
	return {"weight":blend,"arm_poles":poles,"hand_axes":axes,"pelvis_yaw":clampf(atan2(-pelvis.z,pelvis.x),-0.45,0.45)*blend}

static func apply_gait(gait: Dictionary,capture: Dictionary,entry_weight: float) -> void:
	if capture.is_empty():
		return
	var w: float=float(capture.weight)*entry_weight
	for i in range(2):
		var pole:=Vector3(gait.arm_poles[i]).lerp(Vector3(capture.arm_poles[i]),w)
		var axis:=Vector3(gait.hand_axes[i]).lerp(Vector3(capture.hand_axes[i]),w)
		if pole.length_squared()>0.0001:
			gait.arm_poles[i]=pole.normalized()
		if axis.length_squared()>0.0001:
			gait.hand_axes[i]=axis.normalized()
	gait.pelvis_yaw=float(capture.pelvis_yaw)*entry_weight

# Fit the pelvis to the two real leg lengths without changing the shoes or
# the captured upper-body shape. Coordinates are in the unscaled rig space.
static func fit_support(pose: Dictionary,actor) -> void:
	var model=actor.anatomical_model
	if not is_instance_valid(model) or not model.loaded:
		return
	var yaw: float=float(pose.gait.get("pelvis_yaw",0.0))
	var lateral:=Vector3.RIGHT.rotated(Vector3.UP,yaw)
	var hip: Vector3=pose.hip
	var ceiling: float=INF
	for i in range(2):
		var index:=5+i*6
		var side: float=-1.0 if i==0 else 1.0
		var socket: Vector3=lateral*side*absf(model.rest_a[index].x)
		var ankle: Vector3=pose.ankles[i]
		var reach: float=model.bone_length(index)+model.bone_length(index+1)-0.006
		var offset: Vector3=ankle-hip-socket
		var horizontal_sq: float=offset.x*offset.x+offset.z*offset.z
		ceiling=minf(ceiling,ankle.y+sqrt(maxf(0.0,reach*reach-horizontal_sq)))
	var correction:=Vector3(0,minf(0.0,ceiling-hip.y),0)
	for key in ["hip","shoulder","head"]:
		pose[key]=Vector3(pose[key])+correction
	for i in range(2):
		pose.hands[i]=Vector3(pose.hands[i])+correction
		# Retarget the bend plane to the same pelvis basis as the IK solver.
		var index:=5+i*6
		var side: float=-1.0 if i==0 else 1.0
		var socket: Vector3=Vector3(pose.hip)+lateral*side*absf(model.rest_a[index].x)
		var forward:=Vector3.FORWARD.rotated(Vector3.UP,yaw)
		pose.knees[i]=socket.lerp(Vector3(pose.ankles[i]),0.5)+forward*0.12+lateral*side*0.025

# The 2.2 s replicated emotion event is presentation only. Ease out before
# the next checkpoint clears it, rather than abruptly dropping both arms.
static func emotion_envelope(elapsed: float) -> float:
	return smoothstep(0.0,0.16,elapsed)*(1.0-smoothstep(1.78,2.20,elapsed))

static func blend_direction(from: Vector3,to: Vector3,weight: float) -> Vector3:
	if from.length_squared()<0.0001 or to.length_squared()<0.0001:
		return to
	var a: Vector3=from.normalized()
	var b: Vector3=to.normalized()
	var angle: float=a.angle_to(b)
	if angle<0.0001:
		return b
	var axis: Vector3=a.cross(b)
	if axis.length_squared()<0.000001:
		axis=a.cross(Vector3.RIGHT if absf(a.x)<0.8 else Vector3.UP)
	return a.rotated(axis.normalized(),angle*clampf(weight,0.0,1.0)).normalized()

static func blend_gait(source: Dictionary,destination: Dictionary,weight: float) -> void:
	for key in ["arm_poles","hand_axes"]:
		var prior: Array=source.get(key,[])
		if prior.size()==2:
			for i in range(2):
				destination[key][i]=blend_direction(Vector3(prior[i]),Vector3(destination[key][i]),weight)
	destination.head_yaw=lerp_angle(float(source.get("head_yaw",0.0)),float(destination.get("head_yaw",0.0)),weight)
	destination.pelvis_yaw=lerp_angle(float(source.get("pelvis_yaw",0.0)),float(destination.get("pelvis_yaw",0.0)),weight)
	destination.curl=lerpf(float(source.get("curl",0.15)),float(destination.curl),weight)

static func settle_feet(source: Dictionary,target: Dictionary,pose: Dictionary,progress: float) -> void:
	var first: int=0 if Vector3(source.ankles[0]).y>=Vector3(source.ankles[1]).y else 1
	for i in range(2):
		var delay: float=0.0 if i==first else 0.50
		var w: float=smoothstep(0.0,1.0,clampf((progress-delay)/0.50,0.0,1.0))
		var start: Vector3=source.ankles[i]
		var goal: Vector3=target.ankles[i]
		var step: Vector3=start.lerp(goal,w)
		var distance: float=Vector2(start.x-goal.x,start.z-goal.z).length()
		step.y+=minf(0.035,distance*0.30)*sin(PI*w)
		pose.ankles[i]=step
		pose.pitch[i]=lerpf(float(source.pitch[i]),float(target.pitch[i]),w)
