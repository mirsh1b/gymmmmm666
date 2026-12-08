extends RefCounted
# One authority-owned event, stored in the ordinary NPC checkpoint. All scores
# come from completed units of the existing training simulation.
const Train=preload("res://npc_training.gd")
const Life=preload("res://npc_life.gd")
const District=preload("res://district_map.gd")
const KINDS=["cup","strong","rivalry","shared","record","district"]
const TITLES={"cup":"Уличный кубок · бокс","strong":"Сильный атлет во дворе","rivalry":"Спор на арене","shared":"Совместная тренировка","record":"Вызов на рекорд","district":"Соревнование района · отжимания"}
const PLACES=[Vector3(-2.2,0,2.8),Vector3(1.2,0,3.0),Vector3(5.5,0,2.1),Vector3(-2.1,0,-4.0)]

static func fresh() -> Dictionary:
	return {"serial":0,"kind":"","stage":"idle","left":25.0,"ids":[],"scores":[],"line":""}

static func state(crowd: Node) -> Dictionary:
	if crowd.agents.is_empty():
		return {}
	var a: Dictionary=crowd.agents[0]
	if not a.get("district_event") is Dictionary:
		a.district_event=fresh()
	return a.district_event

static func reserved(crowd: Node,id: int) -> bool:
	if crowd.agents.is_empty():
		return false
	var e: Dictionary=crowd.agents[0].get("district_event",{})
	var ids: Array=e.get("ids",[])
	var scores: Array=e.get("scores",[])
	var index:=ids.find(id)
	return str(e.get("stage",""))=="sets" and index>=0 and index<scores.size() and float(scores[index])<0.0

static func available(crowd: Node,id: int) -> bool:
	var a: Dictionary=crowd.agents[id]
	return crowd.can_chat(id) and str(a.phase)=="rest" and not bool(a.get("challenge",false)) and Life.fatigue(crowd.profiles[id])<48.0

static func name_of(crowd: Node,id: int) -> String:
	return str(crowd.profiles[id].name)

static func pool(crowd: Node,center: Vector3,max_dist: float) -> Array:
	var result: Array=[]
	for i in range(crowd.agents.size()):
		if available(crowd,i) and Vector3(crowd.agents[i].pos).distance_to(center)<max_dist:
			result.append(i)
	return result

static func result_text(crowd: Node,e: Dictionary) -> String:
	var best:=-1.0
	var names: Array[String]=[]
	for j in range(e.ids.size()):
		var score:=float(e.scores[j])
		if score<0.0:
			continue
		if score>best:
			best=score
			names.clear()
		if is_equal_approx(score,best):
			names.append(name_of(crowd,int(e.ids[j])))
	if best<=0.0:
		return "Нет завершённых повторений."
	if e.kind=="strong":
		return "%s: %d чистых повторений."%[names[0],roundi(best)]
	return "%s: %s · %d повт."%["Ничья" if names.size()>1 else "Победитель",", ".join(names),roundi(best)]

static func announce(e: Dictionary,line: String,seconds: float=12.0) -> void:
	e.stage="result"
	e.left=seconds
	e.line=line

static func finish_set(crowd: Node,id: int) -> void:
	if not reserved(crowd,id):
		return
	var e:=state(crowd)
	var a: Dictionary=crowd.agents[id]
	e.scores[e.ids.find(id)]=float(maxi(0,int(a.reps)))

static func begin_sets(crowd: Node,e: Dictionary,kind: String,ids: Array) -> bool:
	var paths: Array=[]
	var selected: Array=[]
	for i in range(ids.size()):
		var id:=int(ids[i])
		var target: Vector3=crowd.safe_destination(PLACES[i])
		if not Life.training_zone(District.zone_at(target)):
			continue
		var blocked:=false
		for point in crowd.human_points.values():
			if Vector3(point).distance_to(target)<1.6:
				blocked=true
		for j in range(crowd.agents.size()):
			if j==id or j in ids:
				continue
			var other: Dictionary=crowd.agents[j]
			var reserved_point: Vector3=other.pos
			if str(other.phase)=="walk" and not other.path.is_empty():
				reserved_point=other.path[-1]
			if reserved_point.distance_to(target)<1.45 or Vector3(other.pos).distance_to(target)<1.45:
				blocked=true
				break
		if blocked:
			continue
		var path: Array=crowd.route(crowd.agents[id].pos,target)
		if path.is_empty():
			continue
		selected.append(id)
		paths.append(path)
	if selected.size()!=ids.size():
		return false
	e.kind=kind
	e.stage="sets"
	e.left=95.0
	e.ids=selected
	e.scores=[]
	e.scores.resize(selected.size())
	e.scores.fill(-1.0)
	e.line="Площадка воркаута · участники идут на старт"
	for j in range(selected.size()):
		var id:=int(selected[j])
		var a: Dictionary=crowd.agents[id]
		var p: Dictionary=crowd.profiles[id]
		crowd.release_pair(id)
		a.social_kind=""
		a.life.look_left=0.0
		a.station=-1
		a.ex=1
		a.kg=0.0
		a.grip=0
		a.intensity=3
		a.path=paths[j]
		a.phase="walk"
		a.reps=0
		a.hold=0.0
		a.blend=0.0
		a.height=0.0
		a.speed=0.0
		a.target=25 if kind=="district" else 40
		a.duration=Train.duration(p,1,0.0)
		Train.reset_set(a)
		a.life.record_before=crowd.record_value(p,a)
		a.challenge=false
		a.bad_unit=Life.roll(a.life)<Train.risk(p,a)
		crowd.say(id,"Проверим, кто сильнее!" if kind!="strong" else "Покажу свой лучший подход.")
	return true

static func begin(crowd: Node,e: Dictionary,kind: String) -> bool:
	if kind in ["district","strong"]:
		var ids:=pool(crowd,Vector3.ZERO,38.0 if kind=="strong" else 21.0)
		ids=ids.filter(func(id): return Train.can_train(crowd.profiles[int(id)],1,0.0))
		if kind=="strong":
			ids=ids.filter(func(id): return Train.reserve(crowd.profiles[int(id)],1,0.0)>=1.40)
			ids.sort_custom(func(x,y): return Train.reserve(crowd.profiles[int(x)],1,0.0)>Train.reserve(crowd.profiles[int(y)],1,0.0))
		else:
			ids.shuffle()
		var count:=2 if kind=="district" else 1
		if ids.size()<count:
			return false
		return begin_sets(crowd,e,kind,ids.slice(0,count))
	if kind in ["cup","rivalry"]:
		var game: Node=crowd.owner_game
		if not is_instance_valid(game) or not "arena" in game or not is_instance_valid(game.arena):
			return false
		var arena: Node=game.arena
		if arena.free_slot()<0 or not arena.pending.is_empty() or not arena.travel_pair.is_empty() or game.fight_league.waiting_for_pairs():
			return false
		var ids: Array=arena.npc_candidates()
		if kind=="cup":
			if ids.size()<4:
				return false
			ids.shuffle()
			e.kind=kind
			e.stage="cup"
			e.ids=ids.slice(0,4)
			e.scores=[-1.0,-1.0,-1.0]
			e.left=540.0
			e.line="Четыре бойца · два полуфинала и финал"
			return true
		var pair: Array=[]
		for x in ids:
			for y in ids:
				var fx:=str(crowd.profiles[int(x)].get("faction",""))
				var fy:=str(crowd.profiles[int(y)].get("faction",""))
				if x!=y and not fx.is_empty() and not fy.is_empty() and fx!=fy:
					pair=[x,y]
					break
			if not pair.is_empty():
				break
		if pair.is_empty() or not arena.plan_travel(pair):
			return false
		e.kind=kind
		e.ids=pair
		e.scores=[]
		e.stage="arena"
		e.left=150.0
		e.line="%s и %s выясняют, кто сильнее · арена"%[name_of(crowd,int(pair[0])),name_of(crowd,int(pair[1]))]
		return true
	# Existing G dialogue and authoritative duel path handle both players.
	if crowd.world_duel_active():
		return false
	var candidates: Array=[]
	for point in crowd.human_points.values():
		for id in pool(crowd,point,8.0):
			if id not in candidates and Life.training_zone(District.zone_at(crowd.agents[id].pos)) and Train.can_train(crowd.profiles[id],0,0.0):
				candidates.append(id)
	if candidates.is_empty():
		return false
	var id:=int(candidates.pick_random())
	var a: Dictionary=crowd.agents[id]
	a.phase="social"
	a.social_kind="invite"
	a.social_time=0.0
	a.social_duration=18.0
	a.invite_left=120.0
	a.speed=0.0
	e.kind=kind
	e.ids=[id]
	e.scores=[]
	e.stage="invite"
	e.left=18.0
	e.line="%s: %s · подойди, нажми G"%[name_of(crowd,id),"потренируемся вместе?" if kind=="shared" else "проверим рекорд?"]
	crowd.say(id,"Совместный подход? [G]" if kind=="shared" else "Вызов на рекорд! [G]",8.0)
	return true

static func cup_pair(e: Dictionary) -> Array:
	if str(e.get("stage",""))!="cup" or e.ids.size()!=4 or e.scores.size()!=3:
		return []
	if float(e.scores[0])<0.0:
		return [int(e.ids[0]),int(e.ids[1])]
	if float(e.scores[1])<0.0:
		return [int(e.ids[2]),int(e.ids[3])]
	if float(e.scores[2])<0.0:
		return [int(e.scores[0]),int(e.scores[1])]
	return []

static func cup_active(crowd: Node) -> bool:
	return crowd.authority and not crowd.agents.is_empty() and str(crowd.agents[0].get("district_event",{}).get("stage",""))=="cup"

static func cup_member(crowd: Node,id: int) -> bool:
	return cup_active(crowd) and id in state(crowd).ids

static func record_arena(crowd: Node,pair: Array,winner: int) -> void:
	if not crowd.authority or crowd.agents.is_empty() or pair.size()!=2 or winner not in pair:
		return
	var e:=state(crowd)
	var expected: Array=cup_pair(e) if e.stage=="cup" else (e.ids if e.stage=="arena" else [])
	if expected.size()!=2 or not (pair[0] in expected and pair[1] in expected):
		return
	if e.stage=="arena":
		announce(e,"Победитель встречи: "+name_of(crowd,winner),18.0)
		return
	for i in range(3):
		if float(e.scores[i])<0.0:
			e.scores[i]=float(winner)
			if i==2:
				announce(e,"Чемпион уличного кубка: "+name_of(crowd,winner),22.0)
			else:
				e.line="Полуфинал %d · победил %s"%( [i+1,name_of(crowd,winner)] )
			return

static func tick_cup(crowd: Node,e: Dictionary,allow_schedule: bool) -> void:
	var game: Node=crowd.owner_game
	if not is_instance_valid(game) or not "arena" in game or not is_instance_valid(game.arena) or float(e.left)<=0.0:
		announce(e,"Кубок прерван.")
		return
	var arena: Node=game.arena
	var pair:=cup_pair(e)
	if pair.size()!=2:
		announce(e,"Кубок завершён.")
		return
	var round_name: String="Финал" if float(e.scores[1])>=0.0 else ("Полуфинал 2" if float(e.scores[0])>=0.0 else "Полуфинал 1")
	e.line="%s · %s — %s"%[round_name,name_of(crowd,int(pair[0])),name_of(crowd,int(pair[1]))]
	for id in pair:
		if arena.npc_slot(int(id))>=0:
			e.line+=" · бой"
			return
	if not arena.travel_pair.is_empty() or not arena.pending.is_empty():
		e.line+=" · подготовка"
		return
	if not allow_schedule or arena.free_slot()<0 or game.fight_league.waiting_for_pairs():
		return
	var candidates: Array=arena.npc_candidates()
	if int(pair[0]) in candidates and int(pair[1]) in candidates and arena.plan_travel(pair):
		e.line+=" · идут на арену"

static func tick(crowd: Node,dt: float) -> void:
	if not crowd.authority or crowd.agents.is_empty():
		return
	var e:=state(crowd)
	var previous_left:=float(e.left)
	e.left=maxf(0.0,previous_left-dt)
	match str(e.stage):
		"cup":
			tick_cup(crowd,e,floori(previous_left)!=floori(float(e.left)))
		"sets":
			var pending:=false
			var running:=false
			for j in range(e.ids.size()):
				if float(e.scores[j])>=0.0:
					continue
				var id:=int(e.ids[j])
				var a: Dictionary=crowd.agents[id]
				if str(a.phase)=="train":
					running=true
				if float(e.left)<=0.0:
					if str(a.phase) in ["train","mount","failed","fall"]:
						crowd.finish(id)
					elif str(a.phase)=="walk":
						a.phase="rest"
						a.path=[]
						a.speed=0.0
						a.timer=2.0
					if float(e.scores[j])<0.0:
						e.scores[j]=0.0
				elif str(a.phase) in ["walk","mount","train","failed","fall"]:
					pending=true
				else:
					e.scores[j]=0.0
			if not pending:
				announce(e,result_text(crowd,e),18.0)
			elif running:
				var lines: Array[String]=[]
				for j in range(e.ids.size()):
					var id:=int(e.ids[j])
					var score:=float(e.scores[j])
					lines.append("%s %d"%[name_of(crowd,id),roundi(score) if score>=0.0 else int(crowd.agents[id].reps)])
				e.line=" · ".join(lines)
		"arena":
			var game: Node=crowd.owner_game
			if not is_instance_valid(game) or not "arena" in game or not is_instance_valid(game.arena):
				announce(e,"Встреча прервана.")
				return
			var arena: Node=game.arena
			var active:=false
			for id in e.ids:
				if arena.npc_slot(int(id))>=0:
					active=true
			if active:
				e.line="Бой на арене · можно посмотреть!"
				if float(e.left)<=0.0:
					announce(e,"Бой продолжается на арене.")
			elif arena.travel_pair.is_empty() and arena.pending.is_empty():
				announce(e,"Встреча завершена." if str(e.line).begins_with("Бой") else "Встреча отменена.")
			elif float(e.left)<=0.0:
				announce(e,"Время события истекло.")
		"invite":
			if crowd.world_duel_active() and int(crowd.world_duel.id) in e.ids:
				announce(e,"Вызов принят! Следуй подсказкам соревнования.")
			elif float(e.left)<=0.0:
				announce(e,"Спортсмен вернулся к своим делам.",5.0)
		"result":
			if float(e.left)<=0.0:
				e.stage="idle"
				e.left=50.0+Life.roll(crowd.agents[0].life)*35.0
				e.ids=[]
				e.scores=[]
				e.line=""
		"idle":
			if float(e.left)<=0.0:
				var start:=int(Life.roll(crowd.agents[0].life)*KINDS.size())%KINDS.size()
				var previous:=str(e.kind)
				for offset in range(KINDS.size()):
					var kind: String=KINDS[(start+offset)%KINDS.size()]
					if kind!=previous and begin(crowd,e,kind):
						e.serial=int(e.serial)+1
						return
				e.left=8.0

static func banner(e: Dictionary) -> String:
	if str(e.get("stage","idle"))=="idle":
		return ""
	return "СОБЫТИЕ · %s\n%s"%[TITLES.get(str(e.get("kind","")),"Район"),str(e.get("line",""))]
