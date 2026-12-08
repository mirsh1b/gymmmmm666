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

static func phase_for(kind: String,elapsed: float,duration: float) -> float:
	if kind=="sit":
		# First captured descent, then hold the recorded seated frame; play
		# the captured rising phase at the end of the actual rest.
		var seated_phase:=0.56
		if elapsed<0.9:
			return seated_phase*clampf(elapsed/0.9,0.0,1.0)
		if elapsed>duration-0.9:
			return lerpf(seated_phase,1.0,clampf((elapsed-duration+0.9)/0.9,0.0,1.0))
		return seated_phase
	if kind=="water":
		return clampf(elapsed/maxf(0.1,minf(duration,float(Bank.CLIPS.water.duration))),0.0,1.0)
	# Play the actual recording once and return to the idle pose through
	# a crossfade, not a discontinuous periodic reset.
	return clampf(elapsed/maxf(0.1,float(Bank.CLIPS.stretch.duration)),0.0,1.0)

static func apply(target: Dictionary,actor,kind: String,elapsed: float,duration: float) -> Dictionary:
	var clip: String="stretch" if kind=="warmup" else kind
	if not Bank.CLIPS.has(clip):
		return {}
	var t:=phase_for(clip,elapsed,duration)
	var sample_data:=sample(clip,t)
	if sample_data.size()!=13:
		return {}
	var blend:=smoothstep(0.0,0.16,elapsed)
	if clip=="stretch":
		blend*=1.0-smoothstep(float(Bank.CLIPS.stretch.duration)-0.25,float(Bank.CLIPS.stretch.duration)+0.25,elapsed)
	elif clip=="water":
		blend*=1.0-smoothstep(maxf(0.2,duration-0.35),duration,elapsed)
	if blend<=0.0001:
		return {}
	var model=actor.anatomical_model
	var loaded: bool=is_instance_valid(model) and model.loaded
	var torso_length: float=model.bone_length(0) if loaded else 0.475486
	var head_length: float=model.bone_length(1) if loaded else 0.284
	var hip: Vector3=target.hip
	var raw: Vector3=sample_data[0]
	if clip!="sit":
		hip+=Vector3(clampf(raw.x,-0.055,0.055),clampf(raw.y,-0.07,0.045),clampf(raw.z,-0.055,0.055))*blend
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
	var yaw:=atan2(-right.z,right.x)
	captured.twist=clampf(yaw,-0.55,0.55)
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
		var elbow:=shoulder+right*side*width+upper*arm_length
		captured.hands[i]=elbow+lower*(forearm_length+palm)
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
