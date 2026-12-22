extends RefCounted
## Presentation only: a breath/grind cannot alter fatigue, strength or score.
var rep_ex:=-1
var spent:=false
var completed:=-1
var last_height:=0.0
var result_ids:Dictionary={}

func effort(ex:int,height:float,holding:bool,failed:bool,ratio:float,fatigue:float,reps:int=-1)->float:
	if ex!=rep_ex:
		rep_ex=ex;spent=false;last_height=height
	if reps>=0 and reps!=completed:
		completed=reps;spent=false
	if not holding and height<0.16:spent=false
	var rising:=height>last_height+0.00003
	last_height=height
	if not holding or failed or spent or not rising or height<0.27 or height>0.88:return 0.0
	var weight:=maxf(1.0-smoothstep(0.86,1.40,ratio),smoothstep(0.34,0.93,clampf(fatigue/100.0,0,1)))
	if weight<0.22:return 0.0
	spent=true
	return weight

func accept(key:String,now:float,delay:float)->bool:
	if now<float(result_ids.get(key,-1.0)):return false
	result_ids[key]=now+delay
	return true

static func audience(near:Vector3,residents:Array)->Dictionary:
	# Do not invent a crowd in an empty yard, or cheer from the athlete's
	# head. Use the actual nearest present bystanders around this result.
	var sum:=Vector3.ZERO;var n:=0
	for person in residents:
		if not person is Dictionary or person.get("away",false) or person.get("population_absent",false):continue
		var point:Variant=person.get("pos")
		if not point is Vector3 or not point.is_finite():continue
		var d:float=point.distance_squared_to(near)
		if d<1.6*1.6 or d>15.0*15.0 or int(person.get("station",-1))>=0:continue
		sum+=point;n+=1
	return {"count":n,"point":(sum/float(n)+Vector3.UP*1.35) if n>0 else near}
