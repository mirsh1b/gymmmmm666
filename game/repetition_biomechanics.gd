extends RefCounted
## Transient repetition clock, not a save field or a second scorekeeper.
## The existing controller alone validates depth, locks, mastery and records.
enum Phase { PREPARE, INITIATE, DRIVE, PEAK, RETURN, COMPLETE }
var phase:=Phase.PREPARE
var settle_left:=0.0
var brace_left:=0.0
var pressing:=false
var buffered_tap:=false
var exercise_id:=-1
var completed_at_lockout:=false

func reset()->void:
	phase=Phase.PREPARE
	settle_left=0.0
	brace_left=0.0
	pressing=false
	buffered_tap=false
	exercise_id=-1
	completed_at_lockout=false

static func local_load(fatigue:Array,weights:Array,neural_fatigue:float)->float:
	var limit:=clampf(neural_fatigue,0.0,100.0)
	for i in mini(fatigue.size(),weights.size()):
		limit=maxf(limit,float(fatigue[i])*clampf(float(weights[i]),0.0,1.0))
	return clampf(limit/100.0,0.0,1.0)

static func recovery_seconds(load:float)->float:
	# A fresh athlete only settles; a fatigued one visibly catches breath.
	return lerpf(0.055,0.78,smoothstep(0.32,0.97,load))

static func stage_for(height:float,rising:bool,at_peak:bool,finished:bool)->int:
	if finished:return Phase.COMPLETE
	if at_peak:return Phase.PEAK
	if not rising:return Phase.RETURN if height>0.003 else Phase.PREPARE
	return Phase.INITIATE if height<0.19 else Phase.DRIVE

# Consume only the portion of a tick spent preparing. Never auto-move the
# athlete, grant stamina, or prevent an immediate release of the apparatus.
func movement_dt(dt:float,ex:int,effort:bool,height:float,load:float)->float:
	if exercise_id!=ex:
		reset()
		exercise_id=ex
	var remaining:=maxf(0.0,dt)
	var used:=minf(remaining,settle_left)
	settle_left-=used
	if not effort:
		pressing=false
		brace_left=0.0
		return remaining # a release can descend even during a between-rep pause
	if used>0.0 and height<0.015:
		remaining-=used
		if remaining<=0.0:
			phase=Phase.COMPLETE
			return 0.0
	if not pressing and height<0.015:
		brace_left=lerpf(0.035,0.13,smoothstep(0.35,0.95,load))
	pressing=true
	var brace:=minf(remaining,brace_left)
	brace_left-=brace
	if brace>0.0:phase=Phase.PREPARE
	return remaining-brace

func observe(height:float,effort:bool,top:bool,scored:bool,load:float)->void:
	# Dips and squats earn their historic score at full extension. Their
	# visual repetition still has a peak and a controlled eccentric return.
	# Do not move the scoring event or award a second rep on that return.
	if scored and height>=0.995:
		completed_at_lockout=true
		# Recovery starts while the lifter is supported at full extension,
		# not in the bottom of a loaded squat. Release remains immediate.
		settle_left=recovery_seconds(load)
		phase=Phase.PEAK
		return
	var settled:=completed_at_lockout and not effort and height<=0.003
	if settled:completed_at_lockout=false
	phase=stage_for(height,effort,top,scored or settled)
	if scored:
		settle_left=recovery_seconds(load)
	if scored or settled:
		pressing=false

static func load_speed(load:float,p:float,ratio:float)->float:
	# Additional loss is localized to the sticking range, not a constant
	# slow-motion multiplier; fresh reps and the rest of their curve survive.
	var reserve:=1.0-smoothstep(1.0,1.55,ratio)
	return 1.0-0.18*smoothstep(0.46,0.97,load)*reserve*band(p,0.10,0.33,0.62,0.88)

static func band(p:float,a:float,b:float,c:float,d:float)->float:
	return smoothstep(a,b,p)*(1.0-smoothstep(c,d,p))

static func stability_rate(load:float,ratio:float,height:float)->float:
	return 0.080*smoothstep(0.46,0.95,load)*(1.0-smoothstep(0.94,1.48,ratio))*band(height,0.06,0.28,0.70,0.98)

static func exhausted_stall(load:float,ratio:float,height:float)->bool:
	if load<0.86 or ratio>=0.97:return false
	return height>=lerpf(0.42,0.76,clampf((ratio-0.70)/0.27,0.0,1.0))
