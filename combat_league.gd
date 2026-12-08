extends RefCounted
# Per-save district league. All official bouts share the existing combat rules.
# NPC-vs-NPC results are simulated without rendering, not decided by a rating coin toss.
const Fighter = preload("res://combat_fighter.gd")
const AI = preload("res://combat_ai.gd")
const Train = preload("res://npc_training.gd")
const MAX_HISTORY = 160
const COUNT = 30
const STAGES = ["Четвертьфинал","Полуфинал","Финал"]
const AWARDS = [
	["first","Первый шаг","Первая официальная победа"],
	["ko","Нокаутёр","5 официальных побед нокаутом"],
	["streak","На серии","3 официальные победы подряд"],
	["rating","Элита района","Рейтинг 1150"],
	["silver","Финалист","Выход в финал турнира"],
	["gold","Чемпион района","Победа в турнире"],
	["legend","Легенда арены","3 выигранных турнира"]
]
var rating := 1000
var ratings: Array = []
var wins := 0
var losses := 0
var draws := 0
var kos := 0
var streak := 0
var best_streak := 0
var peak := 1000
var cups := 0
var finals := 0
var serial := 0
var history: Array = []
var tournament: Dictionary = {}
var pending: Dictionary = {}
var awards: Array = []

func _init() -> void:
	ratings.resize(COUNT)
	ratings.fill(1000)

static func integer(v: Variant, fallback: int, lo: int, hi: int) -> int:
	if not (v is int or v is float) or not is_finite(float(v)):
		return fallback
	return int(clampf(float(v),float(lo),float(hi)))

static func names(roster: Array, id: int) -> String:
	return "Ты" if id==-1 else (str(roster[id].get("name","NPC")).left(40) if id>=0 and id<roster.size() and roster[id] is Dictionary else "NPC %d" % (id+1))

func snapshot() -> Dictionary:
	return {"rating":rating,"ratings":ratings.duplicate(),"wins":wins,"losses":losses,"draws":draws,"kos":kos,"streak":streak,"best_streak":best_streak,"peak":peak,"cups":cups,"finals":finals,"serial":serial,"history":history.duplicate(true),"tournament":tournament.duplicate(true),"pending":pending.duplicate(true)}

func restore(raw: Variant) -> void:
	if not raw is Dictionary:
		raw = {}
	rating=integer(raw.get("rating"),1000,100,3000)
	ratings.resize(COUNT)
	ratings.fill(1000)
	var saved_ratings: Variant=raw.get("ratings",[])
	if saved_ratings is Array:
		for i in range(mini(COUNT,saved_ratings.size())):
			ratings[i]=integer(saved_ratings[i],1000,100,3000)
	wins=integer(raw.get("wins"),0,0,1000000)
	losses=integer(raw.get("losses"),0,0,1000000)
	draws=integer(raw.get("draws"),0,0,1000000)
	kos=integer(raw.get("kos"),0,0,wins)
	streak=integer(raw.get("streak"),0,0,wins)
	best_streak=integer(raw.get("best_streak"),streak,streak,wins)
	peak=integer(raw.get("peak"),rating,rating,3000)
	cups=integer(raw.get("cups"),0,0,1000000)
	finals=integer(raw.get("finals"),cups,cups,1000000)
	serial=integer(raw.get("serial"),0,0,1000000)
	history.clear()
	var h: Variant=raw.get("history",[])
	if h is Array:
		for i in range(maxi(0,h.size()-MAX_HISTORY),h.size()):
			var r: Variant=h[i]
			if not r is Dictionary or str(r.get("mode")) not in ["practice","ranked","cup"] or str(r.get("outcome")) not in ["win","loss","draw"]:
				continue
			history.append({"time":str(r.get("time","")).left(25),"name":str(r.get("name","NPC")).left(40),"mode":str(r.mode),"outcome":str(r.outcome),"method":str(r.get("method","points")).left(16),"delta":integer(r.get("delta"),0,-32,32),"hits":integer(r.get("hits"),0,0,1000),"against":integer(r.get("against"),0,0,1000),"seconds":integer(r.get("seconds"),0,0,90)})
	tournament={}
	var t: Variant=raw.get("tournament",{})
	if t is Dictionary and str(t.get("status")) in ["active","champion","eliminated"]:
		var stage := integer(t.get("stage"),0,0,2)
		var ids: Variant=t.get("ids",[])
		var valid: bool=ids is Array and ids.size()==(8>>stage)
		var unique := {}
		if valid:
			for i in range(ids.size()):
				var id := integer(ids[i],-2,-2,COUNT-1)
				if unique.has(id) or (id<0 and (i!=0 or id!=-1)) or (i==0 and id!=-1):
					valid=false
					break
				unique[id]=true
		if valid:
			var log_rows: Array=[]
			if t.get("log") is Array:
				for entry in t.log.slice(0,20):
					log_rows.append(str(entry).left(160))
			tournament={"stage":stage,"ids":ids.duplicate(),"status":str(t.status),"log":log_rows}
	pending={}
	var p: Variant=raw.get("pending",{})
	if p is Dictionary and str(p.get("mode")) in ["ranked","cup"]:
		var id := integer(p.get("id"),-1,-1,COUNT-1)
		if id>=0 and (str(p.mode)!="cup" or (active_cup() and id==next_opponent())):
			pending={"id":id,"name":str(p.get("name","NPC")).left(40),"mode":str(p.mode)}
	refresh_awards()

func active_cup() -> bool:
	return str(tournament.get("status",""))=="active"

func next_opponent() -> int:
	return int(tournament.ids[1]) if active_cup() else -1

func stage_name() -> String:
	return STAGES[int(tournament.get("stage",0))]

func title() -> String:
	for i in range(AWARDS.size()-1,-1,-1):
		if str(AWARDS[i][0]) in awards:
			return str(AWARDS[i][1])
	return "Претендент"

func refresh_awards() -> Array:
	var previous := awards.duplicate()
	awards.clear()
	var conditions := [wins>=1,kos>=5,best_streak>=3,peak>=1150,finals>=1,cups>=1,cups>=3]
	for i in range(AWARDS.size()):
		if conditions[i]:
			awards.append(str(AWARDS[i][0]))
	var unlocked: Array=[]
	for a in AWARDS:
		if a[0] in awards and a[0] not in previous:
			unlocked.append(a[1])
	return unlocked

func start_cup(roster: Array) -> bool:
	if active_cup() or not pending.is_empty() or roster.size()<COUNT:
		return false
	serial+=1
	var candidates: Array=range(COUNT)
	# Similar personal rating first; rotate tie order with tournament number.
	candidates.sort_custom(func(a,b):
		var da:=absi(int(ratings[a])-rating)
		var db:=absi(int(ratings[b])-rating)
		return ((int(a)+serial*7)%COUNT)<((int(b)+serial*7)%COUNT) if da==db else da<db)
	var ids: Array=[-1]
	ids.append_array(candidates.slice(0,7))
	tournament={"stage":0,"ids":ids,"status":"active","log":[]}
	return true

func begin(mode: String, id: int, name: String) -> bool:
	if not pending.is_empty() or mode not in ["ranked","cup"] or id<0 or id>=COUNT:
		return false
	if mode=="cup" and (not active_cup() or id!=next_opponent()):
		return false
	pending={"mode":mode,"id":id,"name":name.left(40)}
	return true

static func npc_result(a: int,b: int,roster: Array,seed_value: int) -> int:
	# Fast fixed-step tactical simulation; same action costs, reach, guard,
	# damage and recovery, but no rendered ragdoll or collision geometry.
	if a<0 or b<0 or a>=roster.size() or b>=roster.size():
		return a
	var fa:=Fighter.new()
	var fb:=Fighter.new()
	var pa: Dictionary=roster[a].duplicate(true)
	var pb: Dictionary=roster[b].duplicate(true)
	pa.mass=Train.mass(pa)
	pb.mass=Train.mass(pb)
	fa.configure(pa)
	fb.configure(pb)
	var aa:=AI.new()
	var ab:=AI.new()
	aa.configure(pa,seed_value,a)
	ab.configure(pb,seed_value+113,b)
	var x:=Vector3(-0.88,0,0)
	var y:=Vector3(0.88,0,0)
	var dt:=1.0/60.0
	for i in range(5400):
		var ma:=aa.step(dt,fa,fb,x,y,Vector3.ZERO,2.27,x.distance_to(y))
		var mb:=ab.step(dt,fb,fa,y,x,Vector3.ZERO,2.27,x.distance_to(y))
		var nx:Vector3=(x+ma*2.05*fa.movement_factor()*dt).limit_length(2.27)
		var ny:Vector3=(y+mb*2.05*fb.movement_factor()*dt).limit_length(2.27)
		if nx.distance_to(ny)>=0.72:
			x=nx
			y=ny
		if fa.state==Fighter.DOWN and fa.age>0.76:
			fa.ko_landed=true
		if fb.state==Fighter.DOWN and fb.age>0.76:
			fb.ko_landed=true
		var hold_a:=fb.state==Fighter.FINISH and fa.state==Fighter.DOWN
		var hold_b:=fa.state==Fighter.FINISH and fb.state==Fighter.DOWN
		var sa:=Fighter.IDLE if hold_a else fa.tick(dt)
		var sb:=Fighter.IDLE if hold_b else fb.tick(dt)
		if sa!=Fighter.IDLE and x.distance_to(y)<=(1.05 if sa==Fighter.FINISH else 1.30 if sa==Fighter.QUICK else 1.42):
			var out:=fb.receive_finish(fa.attack_damage(sa)) if sa==Fighter.FINISH else fb.receive(fa.attack_damage(sa),sa==Fighter.HEAVY)
			if out in ["hit","ko","down","ground_hit"]:
				fa.hits+=1
		if sb!=Fighter.IDLE and x.distance_to(y)<=(1.05 if sb==Fighter.FINISH else 1.30 if sb==Fighter.QUICK else 1.42):
			var out:=fa.receive_finish(fb.attack_damage(sb)) if sb==Fighter.FINISH else fa.receive(fb.attack_damage(sb),sb==Fighter.HEAVY)
			if out in ["hit","ko","down","ground_hit"]:
				fb.hits+=1
		if fa.state==Fighter.KO or fb.state==Fighter.KO:
			break
	var hp_a:=fa.health/fa.max_health
	var hp_b:=fb.health/fb.max_health
	if absf(hp_a-hp_b)>0.001:
		return a if hp_a>hp_b else b
	if fa.hits!=fb.hits:
		return a if fa.hits>fb.hits else b
	return a if seed_value%2==0 else b

func advance_cup(outcome: String, roster: Array) -> void:
	if not active_cup():
		return
	var ids: Array=tournament.ids
	tournament.log.append("%s · Ты — %s: %s" % [stage_name(),names(roster,int(ids[1])),"победа" if outcome=="win" else "поражение" if outcome=="loss" else "ничья · повтор"])
	if outcome=="draw":
		# Limit repeated ties in bracket log while keeping history separately.
		if tournament.log.size()>20:
			tournament.log.pop_front()
		return
	if outcome=="loss":
		tournament.status="eliminated"
		return
	if int(tournament.stage)==2:
		tournament.status="champion"
		cups+=1
		return
	var next: Array=[-1]
	for i in range(2,ids.size(),2):
		var a:=int(ids[i])
		var b:=int(ids[i+1])
		var winner:=npc_result(a,b,roster,serial*1009+int(tournament.stage)*71+i)
		next.append(winner)
		tournament.log.append("%s · %s — %s: %s" % [stage_name(),names(roster,a),names(roster,b),names(roster,winner)])
	while tournament.log.size()>20:
		tournament.log.pop_front()
	tournament.ids=next
	tournament.stage=int(tournament.stage)+1
	if int(tournament.stage)==2:
		finals+=1

func record(mode: String,id: int,name: String,outcome: String,method: String,hits: int,against: int,seconds: float,roster: Array) -> Dictionary:
	if outcome not in ["win","loss","draw"]:
		return {}
	var change:=0
	if mode!="practice":
		if pending.is_empty() or str(pending.mode)!=mode or int(pending.id)!=id:
			return {}
		pending.clear()
		var old:=rating
		var expected:=1.0/(1.0+pow(10.0,float(int(ratings[id])-rating)/400.0))
		var score:=1.0 if outcome=="win" else (0.0 if outcome=="loss" else 0.5)
		change=roundi(32.0*(score-expected))
		rating=clampi(rating+change,100,3000)
		change=rating-old
		ratings[id]=clampi(int(ratings[id])-change,100,3000)
		peak=maxi(peak,rating)
		match outcome:
			"win":
				wins+=1
				streak+=1
				best_streak=maxi(best_streak,streak)
				if method=="ko":
					kos+=1
			"loss":
				losses+=1
				streak=0
			"draw":
				draws+=1
				streak=0
		if mode=="cup":
			advance_cup(outcome,roster)
	history.append({"time":Time.get_datetime_string_from_system(false,true),"name":name.left(40),"mode":mode,"outcome":outcome,"method":method,"delta":change,"hits":hits,"against":against,"seconds":clampi(roundi(seconds),0,90)})
	while history.size()>MAX_HISTORY:
		history.pop_front()
	return {"delta":change,"awards":refresh_awards()}

func recover_interrupted(roster: Array) -> void:
	if not pending.is_empty():
		var p:=pending.duplicate()
		record(str(p.mode),int(p.id),str(p.name),"loss","forfeit",0,0,0.0,roster)
