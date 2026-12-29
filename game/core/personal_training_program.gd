extends RefCounted
## Pure, private three-session prescription and ledger. No athlete, reward or clock writes.
const Balance=preload("res://training_balance.gd")
const Plates=preload("res://plate_load.gd")
const Iron=preload("res://free_weights.gd")
const VERSION=1
const SAVE_KEY="weekly_program_v1"
const IDS=["balanced","gym","street","custom"]
const ROW_KEYS=["ex","kg","grip","target","sets"]
const ROOT_KEYS=["version","selected","cycle","session","phase","days","marks","previous"]
const IRON_IDS=[6,22,23,24,25,26,27,29]
const NAMES=["Подтягивания", "Отжимания", "Выход на две силой", "Уголок в висе", "Передний вис", "Брусья", "Жим лёжа", "180°", "360°", "Вис", "Вис в группировке", "Продв. группировка", "Вис: одна нога", "Вис: ноги врозь", "Горизонт в группировке", "Горизонт", "Стойка на руках", "Выход через одну", "Выход с раскачкой", "Выход на одной руке", "Флажок", "Подтягивания в переднем висе", "Приседания со штангой"]+Iron.NAMES
const GRIPS=["Обычный","Широкий","На бицепс"]
const DAY_NAMES=["Сессия A","Сессия B","Сессия C"]
var state:Dictionary={}
var error:String=""

static func finite_number(v:Variant,lo:float,hi:float)->bool:
	return (v is int or v is float) and is_finite(float(v)) and float(v)>=lo and float(v)<=hi

static func whole(v:Variant,lo:float,hi:float)->bool:
	return finite_number(v,lo,hi) and float(v)==floorf(float(v))

static func exact_keys(v:Variant,keys:Array)->bool:
	if not v is Dictionary or v.size()!=keys.size():return false
	for k in keys:
		if not v.has(k):return false
	return true

static func timed(ex:int)->bool:return ex==9 or ex in Balance.STATICS

static func target_limits(ex:int)->Dictionary:
	if ex<0 or ex>=Balance.EXERCISE_COUNT:return {}
	if timed(ex):return {"min":2,"max":120,"step":2,"timed":true}
	return {"min":1,"max":1 if ex in [7,8] else 50,"step":1,"timed":false}

static func valid_load(ex:int,kg:Variant)->bool:
	if not finite_number(kg,0.,Balance.max_weight(ex)):return false
	var f:=float(kg)
	if ex in [6,22]:return fmod(f,2.5)==0. and Plates.representable(f)
	if ex==23:return Iron.scott_representable(f)
	if ex in [24,25,26,27]:return f in Iron.DB_LOADS
	if ex==29:return f>=2.5 and fmod(f,2.5)==0.0
	if ex>=0 and ex<=5:return fmod(f,2.5)==0.
	return f==0.

static func legal_load(ex:int,kg:Variant)->bool:return valid_load(ex,kg)
static func valid_row(v:Variant)->bool:return not clean_row(v).is_empty()

static func load_options(ex:int)->Array[float]:
	var out:Array[float]=[]
	if ex<0 or ex>=Balance.EXERCISE_COUNT:return out
	if ex in [24,25,26,27]:
		for kg in Iron.DB_LOADS:out.append(float(kg))
		return out
	var first:float=8. if ex==23 else (20. if ex in [6,22] else (2.5 if ex==29 else 0.))
	for k in range(int((Balance.max_weight(ex)-first)/2.5)+1):
		var kg:=first+2.5*k
		if valid_load(ex,kg):out.append(kg)
	return out

static func clean_row(v:Variant)->Dictionary:
	if not exact_keys(v,ROW_KEYS) or not whole(v.ex,0,Balance.EXERCISE_COUNT-1):return {}
	var ex:=int(v.ex)
	if not valid_load(ex,v.kg) or not whole(v.grip,0,2 if ex==0 else 0) or not whole(v.sets,1,4):return {}
	var limits:=target_limits(ex)
	if not whole(v.target,limits.min,limits.max) or int(v.target)%int(limits.step)!=0:return {}
	return {"ex":ex,"kg":float(v.kg),"grip":int(v.grip),"target":int(v.target),"sets":int(v.sets)}

static func row(ex:int,kg:float,target:int,sets:int,grip:int=0)->Dictionary:
	return {"ex":ex,"kg":kg,"grip":grip,"target":target,"sets":sets}

static func clean_days(value:Variant)->Array:
	if not value is Array or value.size()!=3:return []
	var out:Array=[]
	for day in value:
		if not day is Array or day.is_empty() or day.size()>6:return []
		var rows:Array=[]
		var seen:Dictionary={}
		for raw in day:
			var r:=clean_row(raw)
			if r.is_empty():return []
			var k:="%.0f:%s:%d:%d"%[float(r.ex),str(r.kg),r.grip,r.target]
			if seen.has(k):return []
			seen[k]=true
			rows.append(r)
		out.append(rows)
	return out

static func template_days(id:String)->Array:
	match id:
		"balanced":return [[row(9,0,6,2),row(1,0,3,2),row(22,20,3,2)],[row(23,8,5,2),row(24,6,5,2),row(25,6,5,2)],[row(22,20,4,2),row(1,0,4,2),row(9,0,8,2),row(26,2,5,1)]]
		"gym":return [[row(22,20,5,2),row(6,25,5,2),row(25,6,5,2),row(26,2,6,1)],[row(22,20,5,2),row(24,6,5,2),row(23,8,5,2),row(27,4,5,1)],[row(6,25,5,2),row(25,6,5,2),row(23,8,5,2),row(9,0,8,1)]]
		"street":return [[row(0,0,3,2),row(5,0,3,2),row(9,0,8,2)],[row(28,0,1,2),row(32,0,1,2),row(33,0,6,2)],[row(0,0,3,2,2),row(3,0,4,2),row(1,0,5,2),row(9,0,10,1)]]
	return []

static func title(id:String)->String:
	match id:
		"balanced":return "Сбалансированная"
		"gym":return "Силовая · зал"
		"street":return "Воркаут · сложная"
		"custom":return "Своя программа"
	return "Личная программа"

static func templates()->Array:
	return [{"id":"balanced","title":title("balanced"),"detail":"Три сбалансированные сессии, площадка и зал.","days":template_view("balanced")},{"id":"gym","title":title("gym"),"detail":"Основные силовые упражнения и гантели, вес без автоподбора.","days":template_view("gym")},{"id":"street","title":title("street"),"detail":"Площадка и кольца; нужна реальная сила и техника.","days":template_view("street")}]

static func template_view(id:String)->Array:
	var days:=template_days(id)
	return days_view(days,blank_marks(days),Vector2i(-1,-1))

static func blank_marks(days:Array)->Array:
	var out:Array=[]
	for day in days:
		var marks:Array=[]
		for _r in day:marks.append([])
		out.append(marks)
	return out

static func valid_mark(v:Variant,r:Dictionary)->bool:
	if not finite_number(v,float(r.target),1e7):return false
	if timed(r.ex):return whole(v,r.target,1e7) and int(v)%2==0
	return whole(v,r.target,1e7) and (r.ex not in [7,8] or int(v)==1)

static func totals(days:Array,marks:Array,only:int=-1)->Vector2i:
	var result:=Vector2i.ZERO
	for d in range(3):
		if only!=-1 and d!=only:continue
		for i in range(days[d].size()):
			result.x+=marks[d][i].size()
			result.y+=int(days[d][i].sets)
	return result

static func clean_marks(value:Variant,days:Array,session:int,phase:String)->Variant:
	if not value is Array or value.size()!=3:return null
	var out:Array=[]
	for d in range(3):
		if not value[d] is Array or value[d].size()!=days[d].size():return null
		var m:Array=[]
		var full_so_far:=true
		for i in range(days[d].size()):
			var r:Dictionary=days[d][i]
			var raw:Variant=value[d][i]
			if not raw is Array or raw.size()>r.sets or (not full_so_far and not raw.is_empty()):return null
			var vals:Array=[]
			for v in raw:
				if not valid_mark(v,r):return null
				vals.append(float(v) if timed(r.ex) else int(v))
			if vals.size()!=r.sets:full_so_far=false
			m.append(vals)
		if d<session and not full_so_far:return null
		if d>session:
			for vals in m:
				if not vals.is_empty():return null
		if d==session and ((phase=="active" and full_so_far) or (phase!="active" and not full_so_far)):return null
		out.append(m)
	return out

static func same_skeleton(a:Array,b:Array)->bool:
	if a.size()!=b.size():return false
	for d in range(a.size()):
		if a[d].size()!=b[d].size():return false
		for i in range(a[d].size()):
			for k in ["ex","grip","sets"]:
				if a[d][i][k]!=b[d][i][k]:return false
	return true

static func recommend(days:Array)->Array:
	var next:Array=days.duplicate(true)
	for day in next:
		for r in day:
			var ex:int=r.ex
			var limits:=target_limits(ex)
			if ex in IRON_IDS and r.target>=8:
				var weights:=load_options(ex)
				var idx:=weights.find(float(r.kg))
				if idx>=0 and idx+1<weights.size():
					r.kg=weights[idx+1]
					r.target=maxi(6,mini(8,int(r.target)-2))
					continue
			r.target=mini(limits.max,int(r.target)+int(limits.step))
	return days.duplicate(true) if clean_days(next).is_empty() else next

static func clean_snapshot(value:Variant)->Dictionary:
	if not exact_keys(value,ROOT_KEYS) or not whole(value.version,VERSION,VERSION) or not value.selected is String or value.selected not in IDS:return {}
	if not whole(value.cycle,1,9999) or not whole(value.session,0,2):return {}
	var cycle:=int(value.cycle)
	var session:=int(value.session)
	var phase:Variant=value.phase
	if phase not in ["active","between","complete"] or (phase=="between" and session==2) or (phase=="complete" and session!=2):return {}
	var days:=clean_days(value.days)
	if days.is_empty():return {}
	var marks:Variant=clean_marks(value.marks,days,session,phase)
	if marks==null:return {}
	var prev:Variant=value.previous
	var previous:Dictionary={}
	var base:=template_days(value.selected)
	if cycle==1:
		if not prev is Dictionary or not prev.is_empty() or (not base.is_empty() and days!=base):return {}
	else:
		if not exact_keys(prev,["cycle","days","marks"]) or not whole(prev.cycle,cycle-1,cycle-1):return {}
		var old_days:=clean_days(prev.days)
		if old_days.is_empty():return {}
		var old_marks:Variant=clean_marks(prev.marks,old_days,2,"complete")
		if old_marks==null or (days!=old_days and days!=recommend(old_days)):return {}
		if not base.is_empty() and (not same_skeleton(old_days,base) or (cycle==2 and old_days!=base)):return {}
		previous={"cycle":cycle-1,"days":old_days,"marks":old_marks}
	return {"version":VERSION,"selected":str(value.selected),"cycle":cycle,"session":session,"phase":str(phase),"days":days,"marks":marks,"previous":previous}

func restore(value:Variant)->void:
	state=clean_snapshot(value)
	error=""

func snapshot()->Dictionary:return state.duplicate(true)
func selected()->bool:return not state.is_empty()
func active()->bool:return selected() and state.phase=="active"

func reject(reason:String)->bool:
	error=reason
	return false

func begin(id:String,days:Array=[])->bool:
	if selected():return reject("Сначала завершите или отмените выбранную программу.")
	var plan:=clean_days(days if id=="custom" else template_days(id))
	if id not in IDS or plan.is_empty():return reject("Проверьте упражнения, вес, цель и число подходов.")
	state={"version":VERSION,"selected":id,"cycle":1,"session":0,"phase":"active","days":plan,"marks":blank_marks(plan),"previous":{}}
	error=""
	return true

func begin_next_session()->bool:
	if not selected() or state.phase!="between":return reject("Сначала завершите текущую сессию.")
	state.session+=1
	state.phase="active"
	error=""
	return true

func begin_next_cycle(progress:bool)->bool:
	if not selected() or state.phase!="complete" or state.cycle>=9999:return reject("Сначала завершите все три сессии.")
	state.previous={"cycle":state.cycle,"days":state.days.duplicate(true),"marks":state.marks.duplicate(true)}
	state.days=recommend(state.days) if progress else state.days.duplicate(true)
	state.marks=blank_marks(state.days)
	state.cycle+=1
	state.session=0
	state.phase="active"
	error=""
	return true

func restart_week()->bool:
	if not selected() or state.phase=="complete":return reject("Нет активного цикла для перезапуска.")
	state.marks=blank_marks(state.days)
	state.session=0
	state.phase="active"
	error=""
	return true

func cancel_week()->bool:
	if not selected():return reject("Программа не выбрана.")
	state={}
	error=""
	return true

func current_index()->Vector2i:
	if not active():return Vector2i(-1,-1)
	var d:int=state.session
	for i in range(state.days[d].size()):
		if state.marks[d][i].size()<state.days[d][i].sets:return Vector2i(d,i)
	return Vector2i(-1,-1)

func observe(ex:int,kg:float,reps:int,best_hold:float,continuous:float,grip:int,failed:bool,scored:bool)->bool:
	if not active() or failed or scored:return false
	var idx:=current_index()
	if idx.x<0:return false
	var r:Dictionary=state.days[idx.x][idx.y]
	if ex!=r.ex or not is_finite(kg) or kg!=r.kg or (ex==0 and grip!=r.grip):return false
	if timed(ex) and (not is_finite(best_hold) or not is_finite(continuous)):return false
	var units:Variant=minf(best_hold,continuous) if timed(ex) else reps
	if not valid_mark(units,r):return false
	state.marks[idx.x][idx.y].append(units)
	var t:=totals(state.days,state.marks,idx.x)
	if t.x==t.y:state.phase="complete" if idx.x==2 else "between"
	error=""
	return true

static func row_view(r:Dictionary,d:int,i:int,v:Array,status:String)->Dictionary:
	var out:=r.duplicate(true)
	out.merge({"day":d,"row":i,"timed":timed(r.ex),"title":str(NAMES[r.ex]),"unit":"с" if timed(r.ex) else "повт.","done_sets":v.size(),"marks":v.duplicate(true),"status":status})
	return out

static func days_view(days:Array,marks:Array,current:Vector2i)->Array:
	var out:Array=[]
	for d in range(3):
		var rows:Array=[]
		for i in range(days[d].size()):
			var v:Array=marks[d][i]
			var status:="done" if v.size()==int(days[d][i].sets) else ("current" if current==Vector2i(d,i) else "upcoming")
			rows.append(row_view(days[d][i],d,i,v,status))
		out.append({"title":DAY_NAMES[d],"rows":rows})
	return out

func view()->Dictionary:
	var out:Dictionary={"selected":"","title":title(""),"cycle":0,"session":0,"phase":"none","days":[],"current":{},"done_sets":0,"total_sets":0,"session_done_sets":0,"session_total_sets":0,"previous":{},"next_days":[],"error":error}
	if not selected():return out
	var idx:=current_index()
	var days:=days_view(state.days,state.marks,idx)
	var t:=totals(state.days,state.marks)
	var local:=totals(state.days,state.marks,state.session)
	var prev:Dictionary={}
	if not state.previous.is_empty():prev={"cycle":state.previous.cycle,"days":days_view(state.previous.days,state.previous.marks,Vector2i(-1,-1))}
	var next:Array=[]
	if state.phase=="complete":
		var advice:=recommend(state.days)
		next=days_view(advice,blank_marks(advice),Vector2i(-1,-1))
	out.merge({"selected":state.selected,"title":title(state.selected),"cycle":state.cycle,"session":state.session,"phase":state.phase,"days":days,"current":days[idx.x].rows[idx.y] if idx.x>=0 else {},"done_sets":t.x,"total_sets":t.y,"session_done_sets":local.x,"session_total_sets":local.y,"previous":prev,"next_days":next},true)
	return out
