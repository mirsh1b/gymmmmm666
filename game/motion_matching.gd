extends RefCounted
# Phase-constrained motion matching: controller/IK still own world displacement
# and foot contacts. Only the retargeted capture channels are selected here.
const Bank = preload("res://motion_capture_bank.gd")
const Transitions = preload("res://motion_transition_bank.gd")
const Style = preload("res://walk_style.gd")
const BLEND_SECONDS := 0.30
const MIN_SPEED := 0.16
const HISTORY := 4
# Normalize metres and radians to comparable feature units. Velocity and
# contact-pitch descriptors prevent a low-cost trajectory from snapping limbs.
const BODY_SCALE = [23.0,18.0,5.0,5.0,12.0,5.0]
const ARM_SCALE = [3.0,2.4,5.0,4.0,3.0,2.4,5.0,4.0]
static var descriptors: Array[PackedFloat32Array] = []
var current_id := -1
var previous_id := -1
var contact := -1
var blend := 1.0
var serial := 0
var recent: Array[int] = []
var mix := 0.64
var scans := 0
var base_descriptors: Array[PackedFloat32Array] = []
# Exact per-base distances, cached lazily and invalidated with descriptors.
var base_distances: Array[PackedFloat64Array] = []
var transition_id := -1
var transition_age := 0.0
var transition_scale := 0.0
var last_transition_id := -1
var moving_gate := false
var stop_armed := false
var transition_abort_age := -1.0
var pending_transition := ""
var directional_mode: bool=false
const TRANSITION_ABORT_SECONDS := 0.12

static func feature(profile: Dictionary,side: int) -> PackedFloat32Array:
	var result := PackedFloat32Array()
	var phase: float=float(side)*0.5
	for kind in ["body","arms"]:
		var scales: Array=BODY_SCALE if kind=="body" else ARM_SCALE
		var rows: Array=profile[kind]
		for channel in range(scales.size()):
			var pose: float=Style.channel(rows,phase,channel)
			var next: float=Style.channel(rows,phase+0.07,channel)
			result.append(pose*float(scales[channel]))
			result.append((next-pose)*float(scales[channel])*1.3)
	for foot in range(2):
		var f: Dictionary=profile.feet[foot]
		# At the incoming foot contact, the other foot is near toe-off.
		var pitch: float=float(f.support[0]) if foot==side else float(f.support[-1])
		result.append(pitch*4.0)
		result.append(float(f.width)*10.0)
	return result

static func prepare_database() -> void:
	if not descriptors.is_empty():
		return
	for clip in Bank.CLIPS:
		descriptors.append(feature(clip,0))
		descriptors.append(feature(clip,1))

static func clip_count() -> int:
	return Bank.CLIPS.size()

static func fragment_count() -> int:
	return Bank.CLIPS.size()*2

static func family_for_style(style: int) -> int:
	match style:
		5: return 1
		6: return 2
		7: return 3
		_: return 0

static func distance(a: PackedFloat32Array,b: PackedFloat32Array) -> float:
	var total:=0.0
	for i in range(a.size()):
		var d: float=a[i]-b[i]
		total+=d*d
	return total/maxf(1.0,float(a.size()))

func reset_stride() -> void:
	current_id=-1
	previous_id=-1
	contact=-1
	blend=1.0

func reset(clear_history: bool=false) -> void:
	reset_stride()
	transition_id=-1
	transition_age=0.0
	transition_scale=0.0
	moving_gate=false
	stop_armed=false
	transition_abort_age=-1.0
	pending_transition=""
	directional_mode=false
	if clear_history:
		base_descriptors.clear()
		base_distances.clear()
		last_transition_id=-1
		recent.clear()
		serial=0

static func blended_distance(candidate: PackedFloat32Array,base: PackedFloat32Array,actual: PackedFloat32Array,amount: float) -> float:
	var total:=0.0
	for i in range(candidate.size()):
		var d: float=lerpf(base[i],candidate[i],amount)-actual[i]
		total+=d*d
	return total/maxf(1.0,float(candidate.size()))

func choose(base: Dictionary,side: int,speed: float,turn: float,accel: float,fatigue: float,style: int,identity: int) -> int:
	prepare_database()
	if base_descriptors.is_empty():
		base_descriptors.append(feature(base,0))
		base_descriptors.append(feature(base,1))
		base_distances.clear()
	if base_distances.size()!=2:
		for i in range(2):
			var values:=PackedFloat64Array()
			values.resize(Bank.CLIPS.size())
			values.fill(-1.0)
			base_distances.append(values)
	var cache: PackedFloat64Array=base_distances[side]
	var cache_changed:=false
	var base_feature: PackedFloat32Array=base_descriptors[side]
	var prior: PackedFloat32Array=base_feature
	if current_id>=0:
		var current: PackedFloat32Array=descriptors[current_id*2+side]
		var before: PackedFloat32Array=descriptors[previous_id*2+side] if previous_id>=0 else base_feature
		prior=base_feature.duplicate()
		var w: float=weight()
		for i in range(prior.size()):
			prior[i]=lerpf(base_feature[i],lerpf(before[i],current[i],w),mix)
	# Source actor walked much more slowly than the playable game character.
	# Compare normalized pace, never apply capture root motion to gameplay.
	var wanted_speed: float=clampf(speed/2.6*1.48,0.38,1.55)
	var wanted_turn: float=clampf(turn*0.52,-1.7,1.7)
	var wanted_accel: float=clampf(accel*0.40,-1.8,1.8)
	var family:=family_for_style(style)
	var target_mix: float=0.66 if family==0 else 0.44
	var preferred_stance: float=clampf(float(base.stance)+fatigue*0.025,0.55,0.65)
	var best: float=INF
	var selected: int=-1
	for id in range(Bank.CLIPS.size()):
		var clip: Dictionary=Bank.CLIPS[id]
		var clip_family: int=int(clip.family)
		if clip_family!=0 and clip_family!=family:
			continue
		var d: PackedFloat32Array=descriptors[id*2+side]
		var speed_error: float=(float(clip.speed)-wanted_speed)/0.55
		var turn_error: float=(float(clip.turn)-wanted_turn)/1.20
		var accel_error: float=(float(clip.accel)-wanted_accel)/1.60
		var stance_error: float=(float(clip.stance)-preferred_stance)/0.10
		var cost: float=0.42*speed_error*speed_error+0.52*turn_error*turn_error+0.16*accel_error*accel_error+0.11*stance_error*stance_error
		# All remaining terms are non-negative. A losing lower bound cannot
		# become the best clip; retain the exact scoring and order for survivors.
		if cost>=best:
			continue
		var base_cost: float=cache[id]
		if base_cost<0.0:
			base_cost=distance(d,base_feature)
			cache[id]=base_cost
			cache_changed=true
		cost+=blended_distance(d,base_feature,prior,target_mix)*1.25+base_cost*0.30
		if clip_family!=family:
			cost+=0.54
		if id==current_id:
			cost+=1.35
		elif recent.has(id):
			cost+=0.78
		# Stable, tiny identity-dependent tie-break; no global RNG in poses.
		cost+=float(posmod(id*97+(identity+1)*53+serial*131,101))*0.0016
		if cost<best:
			best=cost
			selected=id
	if cache_changed:
		base_distances[side]=cache
	scans+=1
	return selected

# Real non-looping transition bank is matched to the currently visible
# upper-body pose. Its envelope is zero at both ends; IK owns the feet.
func start_transition(kind: String,phase: float,speed: float,base: Dictionary,identity: int) -> void:
	if transition_id>=0:
		# Rapid reversal: fade the outgoing sample before selecting a new
		# one. A stale launch must not continue through a sudden stop.
		if str(Transitions.CLIPS[transition_id].kind)!=kind:
			pending_transition=kind
			if transition_abort_age<0.0:
				transition_abort_age=0.0
		elif transition_abort_age>=0.0:
			pending_transition=kind
		return
	var best: float=INF
	var selected: int=-1
	var source_speed: float=clampf(speed/2.6*1.48,0.15,1.55)
	# The currently rendered pose does not depend on the candidate clip.
	# Sample it once, using full precision and the original channel method.
	var actual_pose: Array[PackedFloat64Array]=[]
	for row_kind in ["body","arms"]:
		var rows: Array=base[row_kind]
		var scales: Array=BODY_SCALE if row_kind=="body" else ARM_SCALE
		var samples:=PackedFloat64Array()
		samples.resize(scales.size())
		for i in range(scales.size()):
			if row_kind=="body" and i in [2,3]:
				continue
			samples[i]=channel(row_kind,phase,i,Style.channel(rows,phase,i))
		actual_pose.append(samples)
	for id in range(Transitions.CLIPS.size()):
		var clip: Dictionary=Transitions.CLIPS[id]
		if str(clip.kind)!=kind:
			continue
		var cost: float=absf(float(clip.entry_speed)-source_speed)*0.55
		for row_kind in ["body","arms"]:
			var actuals: PackedFloat64Array=actual_pose[0 if row_kind=="body" else 1]
			var scales: Array=BODY_SCALE if row_kind=="body" else ARM_SCALE
			var entry: Array=clip[row_kind][0]
			for i in range(scales.size()):
				if row_kind=="body" and i in [2,3]:
					continue
				var actual: float=actuals[i]
				var d: float=(actual-float(entry[i]))*float(scales[i])
				cost+=d*d*0.075
		if id==last_transition_id:
			cost+=0.7
		cost+=float(posmod(id*19+(identity+1)*31+serial*13,41))*0.002
		if cost<best:
			best=cost
			selected=id
	if selected>=0:
		transition_id=selected
		last_transition_id=selected
		transition_age=0.0
		transition_abort_age=-1.0
		pending_transition=""

func update_transition(dt: float,phase: float,speed: float,accel: float,base: Dictionary,identity: int,running: float,directional: float=0.0) -> void:
	transition_scale=1.0-smoothstep(0.20,0.85,running)
	if transition_id>=0:
		transition_age+=dt
		if directional>0.12 and transition_abort_age<0.0:
			transition_abort_age=0.0
		if transition_abort_age>=0.0:
			transition_abort_age+=dt
		if transition_age>=float(Transitions.CLIPS[transition_id].duration) or transition_abort_age>=TRANSITION_ABORT_SECONDS:
			transition_id=-1
			transition_age=0.0
			transition_abort_age=-1.0
	if directional>0.12:
		pending_transition=""
		moving_gate=false
		stop_armed=false
		return
	# Handle the brake before clearing the armed flag at zero speed.
	# At low frame rates an actor can cross both thresholds in one tick.
	if speed>0.95:
		stop_armed=true
	if stop_armed and speed<0.95 and accel<-0.35:
		stop_armed=false
		start_transition("stop",phase,speed,base,identity)
	if speed<0.10:
		moving_gate=false
		stop_armed=false
	elif speed>0.24 and not moving_gate:
		moving_gate=true
		if running<0.55:
			start_transition("start",phase,speed,base,identity)
	if transition_id<0 and not pending_transition.is_empty():
		var kind: String=pending_transition
		pending_transition=""
		if (kind=="start" and speed>0.24 and accel>=-0.35 and running<0.55) or (kind=="stop" and speed<1.10):
			start_transition(kind,phase,speed,base,identity)

func transition_weight() -> float:
	if transition_id<0:
		return 0.0
	var duration: float=float(Transitions.CLIPS[transition_id].duration)
	var t: float=clampf(transition_age/maxf(duration,0.001),0.0,1.0)
	var envelope: float=sin(PI*t)
	var release: float=1.0 if transition_abort_age<0.0 else 1.0-smoothstep(0.0,TRANSITION_ABORT_SECONDS,transition_abort_age)
	return envelope*envelope*transition_scale*0.34*release

func transition_channel(kind: String,index: int,fallback: float) -> float:
	if transition_id<0 or (kind=="body" and index in [2,3]):
		return fallback
	var clip: Dictionary=Transitions.CLIPS[transition_id]
	var rows: Array=clip[kind]
	var t: float=clampf(transition_age/maxf(float(clip.duration),0.001),0.0,1.0)*float(rows.size()-1)
	var i: int=mini(floori(t),rows.size()-2)
	var sample: float=lerpf(float(rows[i][index]),float(rows[i+1][index]),t-float(i))
	return lerpf(fallback,sample,transition_weight())

func update(dt: float,phase: float,speed: float,turn: float,accel: float,fatigue: float,style: int,identity: int,base: Dictionary,running: float,directional: float=0.0) -> void:
	if dt<=0.0:
		return
	var use_directional: bool=directional>0.12
	if use_directional and not directional_mode:
		reset_stride()
	directional_mode=use_directional
	update_transition(dt,phase,speed,accel,base,identity,running,directional)
	if directional_mode:
		return
	if speed<MIN_SPEED:
		if current_id>=0:
			reset_stride()
		return
	blend=minf(1.0,blend+dt/BLEND_SECONDS)
	if running>0.88:
		contact=-1
		return
	var next_contact: int=floori(fposmod(phase,1.0)*2.0)
	# Search only when entering a half-stride, not every rendered frame.
	# Contact timing/foot anchoring are continuous across selections.
	if current_id>=0 and next_contact==contact:
		return
	contact=next_contact
	if current_id>=0 and blend<0.999:
		return
	var selected:=choose(base,contact,speed,turn,accel,fatigue,style,identity)
	if selected<0 or selected==current_id:
		return
	previous_id=current_id
	current_id=selected
	blend=0.0
	serial+=1
	recent.append(selected)
	if recent.size()>HISTORY:
		recent.pop_front()
	mix=0.66 if family_for_style(style)==0 else 0.44

func weight() -> float:
	return smoothstep(0.0,1.0,blend)

func channel(kind: String,phase: float,index: int,fallback: float) -> float:
	var value: float=fallback
	if current_id>=0:
		var next: float=Style.channel(Bank.CLIPS[current_id][kind],phase,index)
		var before: float=fallback
		if previous_id>=0 and blend<1.0:
			before=Style.channel(Bank.CLIPS[previous_id][kind],phase,index)
		elif blend>=1.0:
			before=next
		value=lerpf(fallback,lerpf(before,next,weight()),mix)
	return transition_channel(kind,index,value)

# Non-periodic phase-normalized shoe curves with bounded cubic interpolation.
static func curve(samples: Array,phase: float) -> float:
	var x: float=clampf(phase,0.0,1.0)*float(samples.size()-1)
	var i: int=mini(floori(x),samples.size()-2)
	var u: float=x-float(i)
	var a: float=float(samples[maxi(i-1,0)])
	var b: float=float(samples[i])
	var c: float=float(samples[i+1])
	var d: float=float(samples[mini(i+2,samples.size()-1)])
	var value: float=0.5*(2.0*b+(-a+c)*u+(2.0*a-5.0*b+4.0*c-d)*u*u+(-a+3.0*b-3.0*c+d)*u*u*u)
	return clampf(value,minf(b,c),maxf(b,c))

func foot_channel(foot: int,key: String,phase: float,fallback: float) -> float:
	if current_id<0:
		return fallback
	var next: float=curve(Bank.CLIPS[current_id].feet[foot][key],phase)
	var before: float=fallback
	if previous_id>=0 and blend<1.0:
		before=curve(Bank.CLIPS[previous_id].feet[foot][key],phase)
	elif blend>=1.0:
		before=next
	return lerpf(fallback,lerpf(before,next,weight()),mix*0.80)

func foot_width(foot: int,fallback: float) -> float:
	if current_id<0:
		return fallback
	var next: float=float(Bank.CLIPS[current_id].feet[foot].width)
	var before: float=float(Bank.CLIPS[previous_id].feet[foot].width) if previous_id>=0 else fallback
	return lerpf(fallback,lerpf(before,next,weight()),mix*0.60)

static func stride_factor(id: int) -> float:
	if id<0:
		return 1.0
	var clip: Dictionary=Bank.CLIPS[id]
	return clampf(float(clip.cycle)*float(clip.speed)/0.95,0.91,1.09)

func cadence_scale() -> float:
	if current_id<0:
		return 1.0
	return lerpf(1.0,lerpf(stride_factor(previous_id),stride_factor(current_id),weight()),mix)
