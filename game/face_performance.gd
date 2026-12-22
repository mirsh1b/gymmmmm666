extends RefCounted
## Pure presentation: no RNG consumption, saved fields, timers or network messages.
## x=strain, y=fatigue, z=joy, w=defeat. Each athlete owns its own envelope.
var weights := Vector4.ZERO
var outcome := 0.0
var result_time := 0.0
var clock := 0.0

func react(won: bool) -> void:
	outcome=1.0 if won else -1.0
	result_time=3.0

func advance(dt: float, effort: float, fatigue: float) -> void:
	var step:=clampf(dt,0.0,0.5)
	clock+=step
	result_time=maxf(result_time-step,0.0)
	var expression:=smoothstep(0.0,1.0,result_time)
	var target:=Vector4(clampf(effort,0.0,1.0),clampf(fatigue,0.0,1.0),
			maxf(outcome,0.0)*expression,maxf(-outcome,0.0)*expression)
	weights=weights.lerp(target,1.0-exp(-step*8.0))

static func blink(time: float, identity: int) -> float:
	var seed_value:=float(identity+2)
	var cycle:=4.0+fposmod(seed_value*0.721,1.8)
	var age:=fposmod(time+seed_value*0.819,cycle)
	# Fast downstroke; slower reopening, with a second blink every third cycle.
	var first:=smoothstep(0.0,0.070,age)*(1.0-smoothstep(0.085,0.225,age))
	var alternate:=int(floor((time+seed_value*0.819)/cycle))%3
	if alternate==1:
		first=maxf(first,smoothstep(0.29,0.36,age)*(1.0-smoothstep(0.375,0.51,age)))
	return first

static func fixation(index: int, seed_value: float) -> Vector2:
	var n:=float(index)+seed_value
	return Vector2(sin(n*2.381+0.12)*0.20,sin(n*3.189+1.7)*0.115)

func eyes(identity: int) -> Vector4:
	var seed_value:=float(identity+2)
	var beat:=(clock+seed_value*0.541)/(1.65+fposmod(seed_value*0.24,0.90))
	var index:=floori(beat)
	# A quick saccade, then a held fixation. Exertion steadies the gaze;
	# fatigue and a lost match lower it without moving the head or body.
	var gaze:=fixation(index-1,seed_value).lerp(fixation(index,seed_value),smoothstep(0.0,0.055,fposmod(beat,1.0)))
	gaze*=1.0-0.60*weights.x
	gaze.y+=0.025*weights.z-0.070*weights.y-0.12*weights.w
	var closed:=blink(clock,identity)
	var droop:=clampf(weights.y*0.23+weights.x*0.13+weights.z*0.12+weights.w*0.15,0.0,0.42)
	return Vector4(gaze.x,gaze.y,closed,droop)
