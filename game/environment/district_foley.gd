extends RefCounted
## Pure location/gear decisions. Existing pooled players own all audio voices;
## no resident tick is disabled and no new emitter is needed for this layer.
const District = preload("res://district_map.gd")
# Distant city is intentionally outside the playable pedestrian district.
const CITY_EDGE: Array[Vector3] = [Vector3(-21,2.4,-40),Vector3(24,2.0,-41),Vector3(44,2.3,25)]
const GARDEN: Array[Vector3] = [Vector3(-20.8,0.65,16),Vector3(20.8,0.55,6.5),Vector3(-30.6,0.6,-18)]
var settled_once:=false
var engaged:=false
var voiced_load:=0.0
var cooldown:=0.0

static func city_origin(listener:Vector3,seed_value:int)->Vector3:
	# Weighted preference for the two closest fixed perimeter directions.
	var points:=CITY_EDGE.duplicate()
	points.sort_custom(func(a:Vector3,b:Vector3)->bool:return a.distance_squared_to(listener)<b.distance_squared_to(listener))
	return points[1 if posmod(seed_value,4)==0 else 0]

static func garden_origin(listener:Vector3,seed_value:int)->Vector3:
	var choices:Array[Vector3]=[]
	for p in GARDEN:
		if listener.distance_squared_to(p)<38.0*38.0:choices.append(p)
	return Vector3.INF if choices.is_empty() else choices[posmod(seed_value,choices.size())]

static func shelter_db(point:Vector3)->float:
	return 12.0 if District.sheltered_at(point) else 0.0

# Surface already accounts for actual sole contact, shelter and weather;
# only the timbre and level of this contact vary. No extra voices per foot.
static func step_mix(kind:String,speed:float,resident:bool,side:int)->Vector2:
	var speed_fraction:=clampf(speed/4.0,0.0,1.0)
	var gain:float=(-20.0 if resident else -14.0)+5.0*speed_fraction
	var tone:=lerpf(0.94,1.06,speed_fraction)
	match kind:
		"step_grass":gain-=2.7;tone*=0.96
		"step_snow":gain-=1.5;tone*=0.93
		"step_rubber":gain-=1.0
		"step_wet":gain-=0.5
	return Vector2(gain,tone*(1.008 if side==0 else 0.992))

static func equipment_kind(ex:int,gripping:bool,mass:float)->String:
	if ex in [5,34,35,36]:return "bar_creak" # fixed parallel bars always carry the body
	if ex in [6,22]:return "bar_creak" if mass>=35.0 else ""
	if ex in [28,29,30,31,32]:return "cloth" if gripping else ""
	if not gripping or ex in [23,24,25,26,27]:return "" # loose free weights do not creak like fixed rails
	return "bar_creak"

func loaded(dt:float,load:float,gripped:bool)->bool:
	cooldown=maxf(0.0,cooldown-maxf(0.0,dt))
	if not gripped:
		engaged=false;settled_once=false;voiced_load=0.0
		return false
	var force:=clampf(load,0,1)
	if not engaged:
		engaged=true;voiced_load=force
		if force<0.56:return false
	if cooldown>0.0:return false
	# Integrate the change since the last creak rather than checking only
	# one frame: the same slow press should sound alike at 30 and 144 Hz.
	var change:=absf(force-voiced_load)
	if change<0.105 and (settled_once or force<0.56):return false
	voiced_load=force;settled_once=true;cooldown=lerpf(0.85,0.52,force)
	return true
