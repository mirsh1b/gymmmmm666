extends RefCounted
## Only the final authoritative result enters the local career. Sports rating
## is separate from coins: casual rematches have no mintable cash award.
const Rules = preload("res://competition/rules.gd")
const HISTORY_LIMIT = 48
var history: Array = []
var points := {} # participant/player keys -> district ranking points
var labels := {}
var starts := {}

func snapshot() -> Dictionary:
	return {"history":history.duplicate(true),"points":points.duplicate(),"labels":labels.duplicate(),"starts":starts.duplicate()}

func restore(raw: Variant) -> void:
	history.clear();points.clear();labels.clear();starts.clear()
	if not raw is Dictionary: return
	var rows: Variant = raw.get("history",[])
	if rows is Array:
		for row in rows.slice(-HISTORY_LIMIT):
			if row is Dictionary and row.get("key") is String and (row.get("mode") is int or row.get("mode") is float) and is_finite(float(row.mode)) and int(row.mode)==row.mode and int(row.mode) in Rules.MODES and row.get("name") is String and row.get("summary") is String:
				history.append({"key":row.key.left(96),"mode":int(row.mode),"name":row.name.left(48),"summary":row.summary.left(180)})
	var stored: Variant = raw.get("points",{})
	var names: Variant = raw.get("labels",{})
	if stored is Dictionary and names is Dictionary:
		for id in range(-1,30):
			var k := str(id)
			if stored.get(k) is float or stored.get(k) is int:
				if is_finite(float(stored[k])):
					points[k]=clampi(int(stored[k]),0,10000000);labels[k]=str(names.get(k,"Спортсмен")).left(48)
	var stamps: Variant = raw.get("starts",{})
	if stamps is Dictionary:
		for k in ["weekly","season"]:
			var v: Variant = stamps.get(k)
			if (v is int or v is float) and is_finite(float(v)): starts[k]=clampi(int(v),0,1000000000)

func eligible(mode:int, clock:float) -> bool:
	if mode == Rules.WEEKLY: return int(starts.get("weekly",0))<Rules.week(clock)
	if mode == Rules.SEASON: return int(starts.get("season",0))<Rules.season(clock)
	return true

func mark_start(mode:int, clock:float) -> void:
	if mode==Rules.WEEKLY: starts.weekly=Rules.week(clock)
	if mode==Rules.SEASON: starts.season=Rules.season(clock)

func record(key:String, d:Dictionary, player_name:String) -> bool:
	if key.is_empty() or d.get("phase")!="done" or d.get("shared",false) or d.get("more",false): return false
	for row in history:
		if row.key==key: return false
	var mode:int=d.get("mode",d.ex)
	var rounds:Array=d.get("rounds",[])
	if rounds.is_empty(): return false
	var won:=false
	var tied:=false
	var text:=""
	for r:Dictionary in rounds:
		var rival:=str(clampi(int(r.id),0,29))
		labels[rival]=str(r.name).left(48);labels["-1"]=player_name.left(48)
		var dif:=float(r.player)-float(r.npc)
		if maxf(float(r.player),float(r.npc))>0.0:
			points["-1"]=int(points.get("-1",0))+(3 if dif>0.0 else (1 if is_zero_approx(dif) else 0))
			points[rival]=int(points.get(rival,0))+(3 if dif<0.0 else (1 if is_zero_approx(dif) else 0))
		won=dif>0.0;tied=is_zero_approx(dif)
		var display_mode:int=mode if mode==Rules.PLANK else int(r.ex)
		var line:="%s : %s"%[Rules.format_score(display_mode,r.ex,r.player),Rules.format_score(display_mode,r.ex,r.npc)]
		text+=(" / " if not text.is_empty() else "")+line
	if mode==Rules.MEDLEY:
		won=Rules.count_points(rounds,true)>Rules.count_points(rounds,false)
		tied=is_equal_approx(Rules.count_points(rounds,true),Rules.count_points(rounds,false))
	var verdict:="Победа" if won else ("Ничья" if tied else "Поражение")
	if mode in [Rules.WEEKLY,Rules.SEASON]: verdict="Чемпион" if won and rounds.size()==3 else "Выбыл в раунде %d"%rounds.size()
	history.append({"key":key.left(96),"mode":mode,"name":str(d.name).left(48),"summary":verdict+" · "+text})
	if history.size()>HISTORY_LIMIT: history.pop_front()
	return true

func standings() -> Array:
	var result:Array=[]
	for k in points: result.append({"id":int(k),"name":str(labels[k]),"score":int(points[k]),"player":int(k)==-1})
	result.sort_custom(func(a,b): return a.score>b.score or (a.score==b.score and a.id<b.id))
	var prev:=-1;var place:=0
	for i in result.size():
		if result[i].score!=prev: place=i+1;prev=result[i].score
		result[i].place=place
	return result
