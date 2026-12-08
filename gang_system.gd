extends RefCounted
# Fictional district factions. A single simulation owner controls all outcomes.
const Events=preload("res://district_events.gd")
const Train=preload("res://npc_training.gd")
const Social=preload("res://npc_social.gd")
const TEAMS=["Запад","Восток"]
const ROLES=["solo","host","guest"]
const TERRITORIES=["Западный квартал","Южная улица","Восточный квартал"]
const POINTS=[Vector3(-22,0,48),Vector3(0,0,57.5),Vector3(22,0,48)]
const RANKS=["Новичок","Участник","Авторитет","Лидер"]
static func fresh() -> Dictionary:
	return {"control":[-60.0,0.0,60.0],"members":{},"leaders":["",""],"next":35.0,"serial":0,"kind":"","left":0.0,"zone":1,"ids":[],"scores":[],"line":"","request":"","request_team":-1}
static func state(crowd: Node) -> Dictionary:
	if crowd.agents.is_empty():
		return {}
	if not crowd.agents[0].get("gang_state") is Dictionary:
		crowd.agents[0].gang_state=fresh()
	return crowd.agents[0].gang_state
static func team(p: Dictionary) -> int:
	return TEAMS.find(str(p.get("faction","")))
static func roster(ps: Array,t: int) -> Array:
	var result: Array=[]
	for i in range(ps.size()):
		if team(ps[i])==t:
			result.append(i)
	return result
static func npc_rank(ps: Array,id: int) -> String:
	var t:=team(ps[id])
	if t<0: return "Независимый"
	var ids:=roster(ps,t)
	var index:=ids.find(id)
	return "Лидер NPC" if index==0 else ("Авторитет" if index==1 else "Участник")
static func member(s: Dictionary,role: String) -> Dictionary:
	return s.get("members",{}).get(role,{"team":-1,"rep":0.0,"sessions":0,"wins":0})
static func rank(s: Dictionary,role: String) -> int:
	var m:=member(s,role)
	var t:=int(m.team)
	if t<0 or t>1: return -1
	if str(s.leaders[t])==role: return 3
	return 2 if float(m.rep)>=40.0 else (1 if float(m.rep)>=15.0 else 0)
static func owner(s: Dictionary,z: int) -> int:
	var value:=float(s.control[z])
	return 0 if value<=-20.0 else (1 if value>=20.0 else -1)
static func shift(s: Dictionary,z: int,t: int,amount: float) -> void:
	s.control[z]=clampf(float(s.control[z])+amount*(-1.0 if t==0 else 1.0),-100.0,100.0)
static func action(crowd: Node,role: String,kind: String,id: int,point: Vector3) -> String:
	if not crowd.authority or role not in ROLES or id<0 or id>=crowd.profiles.size() or Vector3(crowd.agents[id].pos).distance_to(point)>4.0:
		return ""
	var t:=team(crowd.profiles[id])
	if t<0: return "Я не состою в банде."
	var s:=state(crowd)
	var m:=member(s,role)
	var current:=int(m.team)
	var ids:=roster(crowd.profiles,t)
	var senior: bool=ids.find(id)<2
	match kind:
		"gang_join":
			if current==t: return "Ты уже с нами."
			if current>=0: return "Сначала покинь свою команду."
			if not senior: return "Поговори с лидером или авторитетом."
			s.members[role]={"team":t,"rep":0.0,"sessions":0,"wins":0}
			return "Ты принят в «%s». Докажи себя на тренировках."%TEAMS[t]
		"gang_leave":
			if current!=t: return "Ты не состоишь в нашей команде."
			if s.leaders[t]==role: s.leaders[t]=""
			s.members.erase(role)
			return "Ты покинул команду. Лидерство вернулось NPC."
		"gang_lead":
			if current!=t or not senior: return "Обратись к старшим своей команды."
			if not str(s.leaders[t]).is_empty() and s.leaders[t]!=role: return "У команды уже есть лидер-игрок."
			if float(m.rep)<80.0 or int(m.sessions)<4 or int(m.wins)<2:
				return "Нужно 80 репутации, 4 успешных совместных подхода и 2 победы над соперниками."
			s.leaders[t]=role
			return "Команда признала тебя лидером!"
		"gang_train","gang_contest":
			if current!=t: return "Сначала вступи в команду."
			if kind=="gang_contest" and rank(s,role)<2: return "Территориальные встречи назначают авторитеты и лидеры."
			if not str(s.kind).is_empty() or not str(s.request).is_empty(): return "Уже готовится командное событие."
			s.request="training" if kind=="gang_train" else "contest"
			s.request_team=t
			s.next=0.0
			return "Собираем участников. Событие начнётся, когда они освободятся."
	return ""
static func award(crowd: Node,role: String,id: int,shared: bool,result: String,value: float) -> void:
	if not crowd.authority or value<=0.0 or id<0 or id>=crowd.profiles.size(): return
	var s:=state(crowd)
	var m:=member(s,role)
	var t:=int(m.team)
	var other:=team(crowd.profiles[id])
	if t<0 or other<0: return
	if shared and other==t:
		m.sessions=mini(100000,int(m.sessions)+1)
		m.rep=minf(100.0,float(m.rep)+12.0)
	elif not shared and other!=t and result=="win":
		m.wins=mini(100000,int(m.wins)+1)
		m.rep=minf(100.0,float(m.rep)+18.0)
static func view(crowd: Node) -> Dictionary:
	if crowd.authority: return state(crowd)
	if crowd.online and is_instance_valid(crowd.owner_game):
		var cp: Array=crowd.owner_game.online_connection.npc_checkpoint
		if not cp.is_empty(): return cp[0].get("gang_state",fresh())
	return fresh()
static func description(s: Dictionary,ps: Array,role: String,id: int) -> String:
	if s.is_empty(): s=fresh()
	var lines:=PackedStringArray()
	var m:=member(s,role)
	var r:=rank(s,role)
	lines.append("Ты: "+("независимый" if r<0 else TEAMS[int(m.team)]+" · "+RANKS[r]+" · %d/100 репутации · совместных %d · побед %d"%[int(m.rep),int(m.sessions),int(m.wins)]))
	if id>=0 and id<ps.size() and team(ps[id])>=0: lines.append("Собеседник: "+TEAMS[team(ps[id])]+" · "+npc_rank(ps,id))
	for t in range(2):
		var ids:=roster(ps,t)
		var leader:=str(s.leaders[t])
		var names:=PackedStringArray()
		for j in range(ids.size()):
			names.append(str(ps[ids[j]].name)+(" (лидер NPC)" if j==0 else (" (авторитет)" if j==1 else "")))
		lines.append(TEAMS[t]+": "+", ".join(names)+(" · лидер: "+("ты" if leader==role else "второй игрок") if not leader.is_empty() else ""))
	for z in range(TERRITORIES.size()):
		var o:=owner(s,z)
		lines.append(TERRITORIES[z]+": "+("спорная" if o<0 else TEAMS[o])+" · влияние %d"%roundi(float(s.control[z])))
	if not str(s.line).is_empty(): lines.append(str(s.line))
	lines.append("Репутация: совместные подходы со своими и победы в спортивных дуэлях с другой командой. Мирные зоны нейтральны.")
	return "\n".join(lines)
static func active(crowd: Node) -> bool:
	return crowd.authority and not crowd.agents.is_empty() and str(crowd.agents[0].get("gang_state",{}).get("kind",""))=="contest"
static func reserved(crowd: Node,id: int) -> bool:
	return active(crowd) and id in state(crowd).ids
static func patrol_point(crowd: Node,id: int) -> Variant:
	var t:=team(crowd.profiles[id])
	if t<0 or reserved(crowd,id): return null
	var s:=state(crowd)
	var zone:=int(s.serial+id)%3
	if owner(s,zone)!=t: return null
	return POINTS[zone]+Vector3(float(id%3-1)*1.8,0,2.0)
static func finish(s: Dictionary,line: String) -> void:
	s.kind=""
	s.left=0.0
	s.ids=[]
	s.scores=[]
	s.next=95.0
	s.line=line
static func pair(s: Dictionary) -> Array:
	if s.kind!="contest" or s.ids.size()!=4 or s.scores.size()!=2: return []
	var round_index: int=s.scores.find(-1.0)
	if round_index<0: return []
	return [int(s.ids[round_index]),int(s.ids[2+round_index])]
static func record_bout(crowd: Node,ids: Array,winner: int) -> void:
	if not active(crowd): return
	var s:=state(crowd)
	var expected:=pair(s)
	if expected.size()!=2 or ids.size()!=2 or winner not in ids or not (ids[0] in expected and ids[1] in expected): return
	var index: int=s.scores.find(-1.0)
	s.scores[index]=float(team(crowd.profiles[winner]))
	if s.scores.has(-1.0):
		s.line="Командный бой 1/2 · победил "+TEAMS[int(s.scores[0])]
		return
	var z:=int(s.zone)
	if s.scores[0]==s.scores[1]:
		var t:=int(s.scores[0])
		shift(s,z,t,45.0)
		finish(s,TEAMS[t]+" выиграл командную встречу 2:0 · "+TERRITORIES[z])
	else:
		finish(s,"Командная встреча 1:1 · территория без изменений")
static func tick(crowd: Node,dt: float) -> void:
	if not crowd.authority or crowd.agents.is_empty(): return
	var s:=state(crowd)
	var e:=Events.state(crowd)
	if s.kind=="training":
		if e.stage=="result":
			var west:=float(e.scores[0])+float(e.scores[1]) if e.scores.size()==4 else 0.0
			var east:=float(e.scores[2])+float(e.scores[3]) if e.scores.size()==4 else 0.0
			finish(s,"Командная тренировка · Запад %.0f : %.0f Восток"%[west,east])
		elif e.stage!="sets":
			finish(s,"Командная тренировка отменена.")
		return
	var game: Node=crowd.owner_game
	if s.kind=="contest":
		s.left=maxf(0.0,float(s.left)-dt)
		if s.left<=0.0:
			finish(s,"Командная встреча прервана; контроль не изменился.")
			return
		if not is_instance_valid(game) or not "arena" in game or not is_instance_valid(game.arena): return
		var arena: Node=game.arena
		var current:=pair(s)
		if current.size()!=2 or arena.free_slot()<0 or not arena.travel_pair.is_empty() or not arena.pending.is_empty() or game.fight_league.waiting_for_pairs(): return
		if arena.npc_slot(current[0])>=0 or arena.npc_slot(current[1])>=0: return
		var candidates: Array=arena.npc_candidates()
		if current[0] in candidates and current[1] in candidates:
			arena.plan_travel(current)
		return
	s.next=maxf(0.0,float(s.next)-dt)
	if s.next>0.0 or e.stage!="idle": return
	var kind:=str(s.request) if not str(s.request).is_empty() else ("contest" if int(s.serial)%2==0 else "training")
	var teams: Array=[[],[]]
	var candidates: Array=[]
	if kind=="contest":
		if not is_instance_valid(game) or not "arena" in game or not is_instance_valid(game.arena): return
		if game.arena.free_slot()<0 or not game.arena.travel_pair.is_empty() or not game.arena.pending.is_empty(): return
		candidates=game.arena.npc_candidates()
	else:
		for i in range(crowd.profiles.size()):
			if team(crowd.profiles[i])>=0 and Events.available(crowd,i) and Train.can_train(crowd.profiles[i],1,0.0):
				candidates.append(i)
	for id in candidates:
		var t:=team(crowd.profiles[int(id)])
		if t>=0 and teams[t].size()<2: teams[t].append(id)
	if teams[0].size()<2 or teams[1].size()<2:
		s.next=6.0
		return
	var ids: Array=teams[0]+teams[1]
	if kind=="training":
		if not Events.begin_sets(crowd,e,"district",ids):
			s.next=8.0
			return
		e.serial=int(e.serial)+1
		s.kind="training"
		s.line="Командная тренировка: два атлета от каждой банды."
	else:
		s.zone=int(s.serial)%3
		if int(s.request_team)>=0:
			var t:=int(s.request_team)
			for z in range(3):
				if owner(s,z)!=t:
					s.zone=z
					break
		s.kind="contest"
		s.ids=ids
		s.scores=[-1.0,-1.0]
		s.left=480.0
		s.line="Командная встреча 2 на 2 · "+TERRITORIES[int(s.zone)]
	s.serial=int(s.serial)+1
	s.request=""
	s.request_team=-1
static func banner(s: Dictionary) -> String:
	if str(s.get("kind","")).is_empty(): return ""
	return "БАНДЫ · "+str(s.get("line",""))
