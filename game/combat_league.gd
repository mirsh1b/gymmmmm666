extends RefCounted
const Origins = preload("res://npc_origins.gd")
const ArenaRating=preload("res://arena_relationships.gd")
# Per-save district league. All official bouts share the existing combat rules.
# Real tournament pairs are played in the arena; legacy unit simulations remain available.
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
var skills: Array=[0.0,0.0,0.0]
var rival_skills: Array=[]
var career_stats: Dictionary = {
	"bouts":0.0,"wins":0.0,"losses":0.0,"draws":0.0,
	"damage":0.0,"received":0.0,"attempts":0.0,"clean":0.0,
	"blocks":0.0,"attempts_against":0.0,"clean_against":0.0,"blocks_against":0.0,
	"spent":0.0,"spent_against":0.0,"knockdowns":0.0,"knockdowns_received":0.0,
	"ko_wins":0.0,"ko_losses":0.0,"seconds":0.0,
	"dodges":0.0,"dodges_against":0.0,"ground_hits":0.0,"ground_hits_against":0.0
}

static func empty_career_stats() -> Dictionary:
	return {
		"bouts":0.0,"wins":0.0,"losses":0.0,"draws":0.0,
		"damage":0.0,"received":0.0,"attempts":0.0,"clean":0.0,
		"blocks":0.0,"attempts_against":0.0,"clean_against":0.0,"blocks_against":0.0,
		"spent":0.0,"spent_against":0.0,"knockdowns":0.0,"knockdowns_received":0.0,
		"ko_wins":0.0,"ko_losses":0.0,"seconds":0.0,
		"dodges":0.0,"dodges_against":0.0,"ground_hits":0.0,"ground_hits_against":0.0
	}

static func clean_career_stats(raw: Variant) -> Dictionary:
	var result: Dictionary=empty_career_stats()
	if not raw is Dictionary:
		return result
	for field in result.keys():
		var value: Variant=raw.get(field,0.0)
		if (value is int or value is float) and is_finite(float(value)):
			result[field]=clampf(float(value),0.0,1.0e12)
	return result

func _init() -> void:
	ratings.resize(COUNT)
	ratings.fill(1000)
	reset_rival_skills()

func reset_rival_skills() -> void:
	rival_skills.clear()
	for i in range(COUNT):
		rival_skills.append([0.0,0.0,0.0])

static func clean_skill(raw: Variant) -> Array:
	var values: Array=[0.0,0.0,0.0]
	if raw is Array:
		for i in range(mini(3,raw.size())):
			if (raw[i] is int or raw[i] is float) and is_finite(float(raw[i])):
				values[i]=clampf(float(raw[i]),0.0,100.0)
	return values

func skill_for(id: int) -> Array:
	return skills.duplicate() if id<0 else (rival_skills[id].duplicate() if id<COUNT else [0.0,0.0,0.0])

static func learn_skill(current: Array, fighter: Fighter, other: Fighter, seconds: float) -> Array:
	var next: Array=clean_skill(current)
	# No points for waiting, whiffing, farming ground contacts or leaving.
	# A short clean win can count; conditioning requires active exchanges.
	if seconds<3.0 or fighter.clean_hits+fighter.blocks<1 or fighter.clean_hits+fighter.blocks+other.clean_hits<2:
		return next
	var meaningful: float=minf(1.0,float(fighter.clean_hits+fighter.blocks)/8.0)
	var gains: Array=[minf(4.0,float(fighter.clean_hits)*0.45),minf(4.0,float(fighter.blocks)*0.55),minf(3.0,fighter.energy_spent*0.018)*meaningful]
	for i in range(3):
		next[i]=minf(100.0,float(next[i])+float(gains[i])*(1.0-0.75*float(next[i])/100.0))
	return next

func learn_bout(id: int,player: Fighter,enemy: Fighter,seconds: float) -> Array:
	if id<0 or id>=COUNT:
		return [0.0,0.0,0.0]
	var before: Array=skills.duplicate()
	skills=learn_skill(skills,player,enemy,seconds)
	rival_skills[id]=learn_skill(rival_skills[id],enemy,player,seconds)
	return [float(skills[0])-float(before[0]),float(skills[1])-float(before[1]),float(skills[2])-float(before[2])]

static func integer(v: Variant, fallback: int, lo: int, hi: int) -> int:
	if not (v is int or v is float) or not is_finite(float(v)):
		return fallback
	return int(clampf(float(v),float(lo),float(hi)))

static func names(roster: Array, id: int) -> String:
	return "Ты" if id==-1 else (Origins.display_name(roster[id],id).left(40) if id>=0 and id<roster.size() and roster[id] is Dictionary else "NPC %d" % (id+1))

func snapshot() -> Dictionary:
	return {"rating":rating,"ratings":ratings.duplicate(),"wins":wins,"losses":losses,"draws":draws,"kos":kos,"streak":streak,"best_streak":best_streak,"peak":peak,"cups":cups,"finals":finals,"serial":serial,"history":history.duplicate(true),"tournament":tournament.duplicate(true),"pending":pending.duplicate(true),"skills":skills.duplicate(),"rival_skills":rival_skills.duplicate(true),"career_stats":career_stats.duplicate(true)}

func restore(raw: Variant) -> void:
	if not raw is Dictionary:
		raw = {}
	skills=clean_skill(raw.get("skills",[]))
	reset_rival_skills()
	var raw_skills: Variant=raw.get("rival_skills",[])
	if raw_skills is Array:
		for i in range(mini(COUNT,raw_skills.size())):
			rival_skills[i]=clean_skill(raw_skills[i])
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
			var entry: Dictionary={"time":str(r.get("time","")).left(25),"name":str(r.get("name","NPC")).left(40),"mode":str(r.mode),"outcome":str(r.outcome),"method":str(r.get("method","points")).left(16),"delta":integer(r.get("delta"),0,-32,32),"hits":integer(r.get("hits"),0,0,1000),"against":integer(r.get("against"),0,0,1000),"seconds":integer(r.get("seconds"),0,0,90)}
			if r.get("details") is Dictionary:
				entry.details=clean_bout_details(r.details)
				entry.details_committed=bool(r.get("details_committed",true))
			history.append(entry)
	var saved_career: Variant=raw.get("career_stats",null)
	if saved_career is Dictionary and not saved_career.is_empty():
		career_stats=clean_career_stats(saved_career)
	else:
		career_stats=empty_career_stats()
		for entry in history:
			var old_details: Variant=entry.get("details",{})
			if old_details is Dictionary and not old_details.is_empty():
				accumulate_career_bout(entry,old_details)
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
			# Store completed pairs, not live fighter state. Interrupted NPC matches replay.
			if bool(t.get("live_wait",false)) and stage<2 and str(t.status)=="active":
				var resolved: Dictionary={}
				var saved: Variant=t.get("live_results",{})
				if saved is Dictionary:
					for j in range(2,ids.size(),2):
						var key:=str(j)
						var win:=integer(saved.get(key),-1,-1,COUNT-1)
						if win in [int(ids[j]),int(ids[j+1])]:
							resolved[key]=win
				tournament.live_wait=true
				tournament.live_results=resolved
				complete_live_stage()
	pending={}
	var p: Variant=raw.get("pending",{})
	if p is Dictionary and str(p.get("mode")) in ["ranked","cup"]:
		var id := integer(p.get("id"),-1,-1,COUNT-1)
		if id>=0 and (str(p.mode)!="cup" or (active_cup() and id==next_opponent())):
			pending={"id":id,"name":str(p.get("name","NPC")).left(40),"mode":str(p.mode)}
	refresh_awards()

static func clean_bout_details(raw: Dictionary) -> Dictionary:
	var result: Dictionary={}
	for field in ["attempts","clean","blocks","spent","damage","received","knockdowns","attempts_against","clean_against","blocks_against","spent_against","knockdowns_received","dodges","dodges_against","ground_hits","ground_hits_against"]:
		var value: Variant=raw.get(field)
		if (value is int or value is float) and is_finite(float(value)):
			result[field]=clampf(float(value),0.0,10000.0)
	if result.has("attempts") and result.has("clean"):
		result.clean=minf(float(result.clean),float(result.attempts))
	if raw.get("gains") is Array:
		result.gains=clean_skill(raw.gains)
	return result

func attach_bout_details(player: Fighter,enemy: Fighter,gains: Array) -> void:
	if history.is_empty() or bool(history[-1].get("details_committed",false)):
		return
	var details: Dictionary=clean_bout_details({
		"attempts":player.attacks_started,
		"clean":player.clean_hits,
		"blocks":player.blocks,
		"spent":player.energy_spent,
		"damage":enemy.max_health-enemy.health,
		"received":player.max_health-player.health,
		"knockdowns":enemy.knockdowns,
		"attempts_against":enemy.attacks_started,
		"clean_against":enemy.clean_hits,
		"blocks_against":enemy.blocks,
		"spent_against":enemy.energy_spent,
		"knockdowns_received":player.knockdowns,
		"dodges":player.dodges_started,
		"dodges_against":enemy.dodges_started,
		"ground_hits":player.ground_hits,
		"ground_hits_against":enemy.ground_hits,
		"gains":gains
	})
	history[-1].details=details
	history[-1].details_committed=true
	accumulate_career_bout(history[-1],details)

func accumulate_career_bout(entry: Dictionary,details: Dictionary) -> void:
	var seconds: float=maxf(0.0,float(entry.get("seconds",0.0)))
	if seconds<=0.0 or str(entry.get("method",""))=="forfeit":
		return
	career_stats["bouts"]=float(career_stats.get("bouts",0.0))+1.0
	match str(entry.get("outcome","")):
		"win": career_stats["wins"]=float(career_stats.get("wins",0.0))+1.0
		"loss": career_stats["losses"]=float(career_stats.get("losses",0.0))+1.0
		"draw": career_stats["draws"]=float(career_stats.get("draws",0.0))+1.0
	if str(entry.get("method",""))=="ko":
		if str(entry.get("outcome",""))=="win":
			career_stats["ko_wins"]=float(career_stats.get("ko_wins",0.0))+1.0
		elif str(entry.get("outcome",""))=="loss":
			career_stats["ko_losses"]=float(career_stats.get("ko_losses",0.0))+1.0
	for field in ["damage","received","attempts","clean","blocks","spent","attempts_against","clean_against","blocks_against","spent_against","knockdowns","knockdowns_received","dodges","dodges_against","ground_hits","ground_hits_against"]:
		var value: Variant=details.get(field,0.0)
		if value is int or value is float:
			career_stats[field]=float(career_stats.get(field,0.0))+maxf(0.0,float(value))
	career_stats["seconds"]=float(career_stats.get("seconds",0.0))+seconds

func active_cup() -> bool:
	return str(tournament.get("status",""))=="active"

func next_opponent() -> int:
	return int(tournament.ids[1]) if active_cup() and not waiting_for_pairs() else -1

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

# Preserve personal player-vs-NPC history while incorporating the shared
# NPC-vs-NPC ladder. No guest can overwrite another client's local save.
func rival_rating(id: int,roster: Array) -> int:
	if id<0 or id>=COUNT:
		return 1000
	var world:int=ArenaRating.elo(roster[id]) if id<roster.size() and roster[id] is Dictionary else 1000
	return clampi(world+int(ratings[id])-1000,100,3000)

func start_cup(roster: Array) -> bool:
	if active_cup() or not pending.is_empty() or roster.size()<COUNT:
		return false
	serial+=1
	var candidates: Array=range(COUNT)
	# Similar personal rating first; rotate tie order with tournament number.
	candidates.sort_custom(func(a,b):
		var da:=absi(rival_rating(int(a),roster)-rating)
		var db:=absi(rival_rating(int(b),roster)-rating)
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

static func npc_result(a: int,b: int,roster: Array,seed_value: int,experience: Array=[]) -> int:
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
	if a<experience.size():
		pa.combat_skill=clean_skill(experience[a])
	if b<experience.size():
		pb.combat_skill=clean_skill(experience[b])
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
		var old_a: float=fa.age
		var old_b: float=fb.age
		var sa:=Fighter.IDLE if hold_a else fa.tick(dt)
		var sb:=Fighter.IDLE if hold_b else fb.tick(dt)
		if fa.state==Fighter.FINISH and x.distance_to(y)<=1.05:
			simulated_ground_contacts(fa,fb,old_a)
		if fb.state==Fighter.FINISH and x.distance_to(y)<=1.05:
			simulated_ground_contacts(fb,fa,old_b)
		if sa in [Fighter.QUICK,Fighter.HEAVY] and x.distance_to(y)<=(1.30 if sa==Fighter.QUICK else 1.42):
			var out:=fb.receive(fa.attack_damage(sa),sa==Fighter.HEAVY)
			if out in ["hit","ko","down","ground_hit"]:
				fa.hits+=1
		if sb in [Fighter.QUICK,Fighter.HEAVY] and x.distance_to(y)<=(1.30 if sb==Fighter.QUICK else 1.42):
			var out:=fa.receive(fb.attack_damage(sb),sb==Fighter.HEAVY)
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

static func simulated_ground_contacts(attacker: Fighter,defender: Fighter,previous_age: float) -> void:
	for cue in Fighter.FINISH_CUES:
		var moment: float=float(cue)*attacker.duration
		if previous_age<moment and attacker.age>=moment:
			var outcome: String=defender.receive_finish(attacker.attack_damage(Fighter.FINISH),true)
			if outcome in ["ground_hit","ko"]:
				attacker.hits+=1

func waiting_for_pairs() -> bool:
	return active_cup() and bool(tournament.get("live_wait",false))

func live_pairs() -> Array:
	var pairs: Array=[]
	if waiting_for_pairs():
		for j in range(2,tournament.ids.size(),2):
			if not tournament.live_results.has(str(j)):
				pairs.append([int(tournament.ids[j]),int(tournament.ids[j+1])])
	return pairs

func resolve_live_pair(pair: Array,winner: int,roster: Array) -> bool:
	if not waiting_for_pairs() or pair.size()!=2 or winner not in pair:
		return false
	for j in range(2,tournament.ids.size(),2):
		if int(tournament.ids[j])==int(pair[0]) and int(tournament.ids[j+1])==int(pair[1]) and not tournament.live_results.has(str(j)):
			tournament.live_results[str(j)]=winner
			tournament.log.append("%s · %s — %s: %s" % [stage_name(),names(roster,int(pair[0])),names(roster,int(pair[1])),names(roster,winner)])
			while tournament.log.size()>20:
				tournament.log.pop_front()
			complete_live_stage()
			refresh_awards()
			return true
	return false

func complete_live_stage() -> void:
	if not waiting_for_pairs() or not live_pairs().is_empty():
		return
	var next: Array=[-1]
	for j in range(2,tournament.ids.size(),2):
		next.append(int(tournament.live_results[str(j)]))
	tournament.ids=next
	tournament.stage=int(tournament.stage)+1
	tournament.erase("live_wait")
	tournament.erase("live_results")
	if int(tournament.stage)==2:
		finals+=1

func advance_cup(outcome: String, roster: Array, live: bool=false) -> void:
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
	if live:
		tournament.live_wait=true
		tournament.live_results={}
		return
	var next: Array=[-1]
	for i in range(2,ids.size(),2):
		var a:=int(ids[i])
		var b:=int(ids[i+1])
		var winner:=npc_result(a,b,roster,serial*1009+int(tournament.stage)*71+i,rival_skills)
		next.append(winner)
		tournament.log.append("%s · %s — %s: %s" % [stage_name(),names(roster,a),names(roster,b),names(roster,winner)])
	while tournament.log.size()>20:
		tournament.log.pop_front()
	tournament.ids=next
	tournament.stage=int(tournament.stage)+1
	if int(tournament.stage)==2:
		finals+=1

func record(mode: String,id: int,name: String,outcome: String,method: String,hits: int,against: int,seconds: float,roster: Array,live: bool=false) -> Dictionary:
	if outcome not in ["win","loss","draw"]:
		return {}
	var change:=0
	if mode!="practice":
		if pending.is_empty() or str(pending.mode)!=mode or int(pending.id)!=id:
			return {}
		pending.clear()
		var old:=rating
		var expected:=1.0/(1.0+pow(10.0,float(rival_rating(id,roster)-rating)/400.0))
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
			advance_cup(outcome,roster,live)
	history.append({"time":Time.get_datetime_string_from_system(false,true),"name":name.left(40),"mode":mode,"outcome":outcome,"method":method,"delta":change,"hits":hits,"against":against,"seconds":clampi(roundi(seconds),0,90)})
	while history.size()>MAX_HISTORY:
		history.pop_front()
	return {"delta":change,"awards":refresh_awards()}

func recover_interrupted(roster: Array) -> void:
	if not pending.is_empty():
		var p:=pending.duplicate()
		record(str(p.mode),int(p.id),str(p.name),"loss","forfeit",0,0,0.0,roster)
