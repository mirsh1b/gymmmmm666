extends RefCounted
## Physical weather clock, independent of graphics, time-of-day and simulation rate.
## IDs 0/1/2 are persistent legacy clear/rain/snow; AUTO is a selection, never a renderer mode.
const NAMES := ["Ясно","Дождь","Снег","Переменная облачность","Пасмурно","Лёгкий туман","Ветер","Авто · смена погоды"]
const RAIN:=1
const SNOW:=2
const AUTO:=7
const MODES:=[0,3,4,1,4,6,5,0]
const END:=[90.0,155.0,200.0,282.0,322.0,375.0,421.0,480.0]
const PERIOD:=480.0
const TAU_SECONDS:=[76.0,32.0,235.0,112.0,155.0,220.0,47.0]
const WINDS:=[0.16,0.61,0.38,0.31,0.26,0.08,0.91]
const DIRECTIONS:=[0.58,1.12,0.83,0.68,0.97,0.50,1.30]
# Daytime palette. The independent sun/moon profile still owns time-of-day lighting.
# top, horizon, ambient, sunlight, energy, fill, clouds, cloud tint, distance fog.
const SKY:=[
	["#5488ba","#d9e3e7","#c7dbef","#ffe1b8",1.12,.45,.48,"#f4f3ef",.009],
	["#515d6b","#a0a9b0","#b7c8db","#d4e0ed",.58,.66,.77,"#aab5c2",.023],
	["#879bac","#e0e6ea","#d9e8f4","#e4ecff",.75,.68,.72,"#e2e8ef",.017],
	["#7095b7","#d3dfe4","#c7dbef","#f4e6d3",.91,.52,.62,"#e6eaed",.011],
	["#7f8e9c","#c1ccd1","#c2ccd5","#dae2e5",.59,.70,.91,"#b4bfc8",.019],
	["#a9bac5","#d5deda","#d2dcd9","#f1eee3",.74,.72,.53,"#e6eaed",.036],
	["#5b83a6","#ccd8dd","#c7dbef","#ffe1b8",.96,.50,.59,"#e6eaed",.010],
]
var selection:=0
var mode:=0
var wetness:=0.0
var age:=0.0

func snapshot() -> Dictionary:
	return {"selection":selection,"wetness":wetness,"age":age}

func restore(saved:Variant) -> bool:
	if not saved is Dictionary: return false
	var which:Variant=saved.get("selection")
	var water:Variant=saved.get("wetness")
	var elapsed:Variant=saved.get("age")
	if not (which is int or which is float) or not is_finite(float(which)) or float(which)!=floorf(float(which)) or which<0 or which>AUTO: return false
	if not (water is int or water is float) or not is_finite(float(water)) or water<0 or water>1: return false
	if not (elapsed is int or elapsed is float) or not is_finite(float(elapsed)) or elapsed<0 or elapsed>=PERIOD: return false
	choose(int(which),float(water),float(elapsed))
	return true

func phase() -> int:
	for i in END.size():
		if age<float(END[i]): return i
	return 0

func choose(value:int, moisture:float=-1.0, elapsed:float=-1.0) -> void:
	var next:=clampi(value,0,AUTO)
	if next!=selection: age=0.0
	selection=next
	if is_finite(elapsed) and elapsed>=0.0: age=fposmod(elapsed,PERIOD)
	if is_finite(moisture) and moisture>=0.0: wetness=clampf(moisture,0.0,1.0)
	mode=int(MODES[phase()]) if selection==AUTO else selection

func integrate(seconds:float) -> void:
	var target:=1.0 if mode==RAIN else 0.0
	wetness=clampf(target+(wetness-target)*exp(-seconds/float(TAU_SECONDS[mode])),0.0,1.0)

func advance(seconds:float) -> void:
	if not is_finite(seconds) or seconds<=0: return
	if selection!=AUTO:
		integrate(seconds)
		age=fposmod(age+seconds,PERIOD)
		return
	# After 16 full cycles even the slowest decay retains <1e-14 of its input.
	# Bound catch-up after suspend without changing the ending phase.
	var left:=minf(seconds,PERIOD*16.0+fposmod(seconds,PERIOD))
	while left>0.00000001:
		var step:=minf(left,float(END[phase()])-age)
		integrate(step)
		age=fposmod(age+step,PERIOD)
		mode=int(MODES[phase()])
		left-=step

func wind_strength() -> float:
	return clampf(float(WINDS[mode])*(0.94+0.06*sin(age*TAU/16.0)),0.0,1.0)

func wind_vector() -> Vector2:
	var angle:=float(DIRECTIONS[mode])+0.13*sin(age*TAU/48.0)
	return Vector2(cos(angle),sin(angle))
