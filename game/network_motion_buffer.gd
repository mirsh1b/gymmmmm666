extends RefCounted
# Presentation only: authoritative snapshots, collisions, records and leases
# are never modified by interpolation or prediction.
const MAX_SAMPLES:=32
var samples: Array[Dictionary]=[]
var interval:=0.085
var jitter:=0.0
var delay:=0.16
var cursor:=0.0
var last_arrival:=0.0
var stamped:=false
var nominal:=0.085

func reset() -> void:
	samples.clear()
	jitter=0.0

func push(state: Array, sample_ms: int, arrival_ms: int, cadence: float) -> void:
	nominal=cadence
	var has_stamp:=sample_ms>=0
	var t:=float(sample_ms if has_stamp else arrival_ms)*0.001
	var arrival:=float(arrival_ms)*0.001
	var point:=Vector3(float(state[0]),float(state[1]),float(state[2]))
	var walking:=int(state[4])==0 and int(state[11])==0 and float(state[15])<0.0
	var sample: Dictionary={"t":t,"p":point,"yaw":float(state[3]),"speed":float(state[16]),"walking":walking}
	if not samples.is_empty():
		var previous: Dictionary=samples.back()
		var gap:=t-float(previous.t)
		if has_stamp!=stamped or gap<0.0 or gap>8.0 or walking!=bool(previous.walking):
			reset()
		elif gap<=0.0:
			return
		elif point.distance_to(Vector3(previous.p))>maxf(2.5,gap*6.0+1.0):
			# Actual discontinuity (respawn/scene relocation), not packet jitter.
			reset()
		else:
			var variation:=absf(maxf(0.0,arrival-last_arrival)-gap)
			jitter=lerpf(jitter,minf(variation,1.0),0.18)
			interval=lerpf(interval,clampf(gap,nominal*0.5,nominal*2.0),0.12)
	if samples.is_empty():
		interval=nominal
		delay=nominal*1.65
		cursor=t-delay
	stamped=has_stamp
	last_arrival=arrival
	samples.append(sample)
	if samples.size()>MAX_SAMPLES:
		samples.pop_front()

func sample_pose(dt: float, now_ms: int) -> Dictionary:
	if samples.is_empty():
		return {}
	var last: Dictionary=samples.back()
	var wanted_delay:=clampf(interval*1.65+jitter*2.5,nominal*1.5,0.95 if nominal>0.2 else 0.45)
	delay=move_toward(delay,wanted_delay,maxf(0.0,dt)*0.45)
	var prediction_limit:=0.24 if nominal>0.2 else 0.18
	var since:=maxf(0.0,float(now_ms)*0.001-last_arrival)
	var desired:=float(last.t)+minf(since,delay+prediction_limit)-delay
	if desired-cursor>1.5:
		cursor=desired
	else:
		cursor=minf(float(last.t)+prediction_limit,cursor+maxf(0.0,dt)*clampf(1.0+(desired-cursor)*3.0,0.35,1.45))
	while samples.size()>2 and float(samples[1].t)<=cursor:
		samples.pop_front()
	var first: Dictionary=samples[0]
	if cursor<=float(first.t):
		return first
	for i in range(1,samples.size()):
		var b: Dictionary=samples[i]
		if cursor<=float(b.t):
			var a: Dictionary=samples[i-1]
			var alpha:=clampf((cursor-float(a.t))/maxf(0.001,float(b.t)-float(a.t)),0.0,1.0)
			return {"p":Vector3(a.p).lerp(Vector3(b.p),alpha),"yaw":lerp_angle(float(a.yaw),float(b.yaw),alpha),"speed":lerpf(float(a.speed),float(b.speed),alpha)}
	# A brief missing sample can be concealed, but never invent long movement.
	var ahead:=clampf(cursor-float(last.t),0.0,prediction_limit)
	var velocity:=Vector3.ZERO
	if samples.size()>=2 and bool(last.walking) and float(last.speed)>0.12:
		var prev: Dictionary=samples[samples.size()-2]
		if bool(prev.walking):
			velocity=(Vector3(last.p)-Vector3(prev.p))/maxf(0.001,float(last.t)-float(prev.t))
			velocity.y=0.0
			velocity=velocity.limit_length(4.5)
	return {"p":Vector3(last.p)+velocity*ahead,"yaw":float(last.yaw),"speed":float(last.speed)*clampf(1.0-(since-delay)/prediction_limit,0.0,1.0) if velocity.length_squared()>0.001 else 0.0}
