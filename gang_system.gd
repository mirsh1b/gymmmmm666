extends RefCounted
# Fictional district factions. A single simulation owner controls all outcomes.
const Events=preload("res://district_events.gd")
const Battle=preload("res://gang_battle.gd")
const INTERVAL=300.0
const CORE=[[21,22,23],[24,25,26]]
const RECRUITS=[[10,12],[11,7]]
const Train=preload("res://npc_training.gd")
const Social=preload("res://npc_social.gd")
const TEAMS=["Запад","Восток"]
const ROLES=["solo","host","guest"]
const TERRITORIES=["Западный квартал","Южная улица","Восточный квартал"]
const POINTS=[Vector3(-22,0,48),Vector3(0,0,57.5),Vector3(22,0,48)]
const RANKS=["Новичок","Участник","Авторитет","Лидер"]
static func fresh() -> Dictionary:
	return {"control":[-60.0,0.0,60.0],"members":{},"leaders":["",""],"next":300.0,"serial":0,"kind":"","left":0.0,"zone":1,"ids":[],"scores":[],"line":"","request":"","request_team":-1}
static func state(crowd: Node) -> Dictionary:
	if crowd.agents.is_empty():
		return {}
	if not crowd.agents[0].get("gang_state") is Dictionary:
		crowd.agents[0].gang_state=fresh()
	var s:Dictionary=crowd.agents[0].gang_state
	if s.kind=="contest":
		finish(s,"Старая встреча отменена после обновления.")
		s.next=0.0
	return s
static func team(p: Dictionary) -> int:
	return TEAMS.find(str(p.get("faction","")))
static func assign(ps:Array)->void:
	for t in range(2):
		for id in CORE[t]+RECRUITS[t]:
			if id<ps.size(): ps[id].faction=TEAMS[t]
static func roster(ps: Array,t: int) -> Array:
	var result: Array=[]
	for id in CORE[t]:
		if id<ps.size() and team(ps[id])==t: result.append(id)
	for i in range(ps.size()):
		if team(ps[i])==t and i not in result:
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
			if kind=="gang_contest": s.next=0.0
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
	lines.append("Следующая сходка: примерно через %d сек."%ceili(float(s.next)))
	lines.append("Репутация: совместные подходы со своими и победы в спортивных дуэлях с другой командой. Мирные зоны нейтральны.")
	return "\n".join(lines)
static func active(crowd: Node) -> bool:
	return crowd.authority and not crowd.agents.is_empty() and str(crowd.agents[0].get("gang_state",{}).get("kind",""))in ["gather","battle"]
static func reserved(crowd: Node,id: int) -> bool:
	return active(crowd) and id in state(crowd).ids
static func due(crowd:Node,id:int)->bool:
	return crowd.authority and not crowd.agents.is_empty() and id>=0 and id<crowd.profiles.size() and team(crowd.profiles[id])>=0 and state(crowd).kind=="" and float(state(crowd).next)<=60.0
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
	s.line=line
static func record_bout(_crowd: Node,_ids: Array,_winner: int) -> void:
	pass
static func field(s:Dictionary)->Vector3:
	return POINTS[0] if int(s.zone)==0 or (int(s.zone)==1 and int(s.serial)%2==0) else POINTS[2]
static func release(crowd:Node,s:Dictionary,line:String)->void:
	for id in s.ids:
		var a:Dictionary=crowd.agents[int(id)]
		a.phase="rest"
		a.social_kind=""
		a.path=[]
		a.station=-1
		a.speed=0.0
		a.timer=8.0
		a.arena_cooldown=55.0
		a.erase("gang_fighting")
	if crowd.gang_bout!=null:
		crowd.gang_bout.dispose()
		crowd.gang_bout=null
	crowd.agents[0].erase("gang_frame")
	finish(s,line)
static func prepare(crowd:Node,s:Dictionary)->bool:
	var game:Node=crowd.owner_game
	var ids:Array=roster(crowd.profiles,0).slice(0,5)+roster(crowd.profiles,1).slice(0,5)
	if ids.size()!=10: return false
	for id in ids:
		var a:Dictionary=crowd.agents[id]
		if bool(a.get("away",false)) or bool(a.get("arena_fighting",false)) or (crowd.world_duel_active() and int(crowd.world_duel.id)==id): return false
		if game.arena.npc_slot(id)>=0 or id in game.arena.travel_pair or id in game.arena.pending.get("ids",[]) or id in game.arena.argument.get("ids",[]): return false
		if str(a.phase) in ["mount","train","exit","failed","fall"] or int(a.station)>=0 or Events.reserved(crowd,id) or crowd.talk_busy(id): return false
	s.zone=int(s.serial)%3
	if int(s.request_team)>=0:
		for z in range(3):
			if owner(s,z)!=int(s.request_team):
				s.zone=z
				break
	var paths:Array=[]
	for i in range(10):
		var target:=Battle.start_point(field(s),i)
		var path:Array=crowd.route(crowd.agents[ids[i]].pos,target)
		if path.is_empty(): return false
		paths.append(path)
	s.ids=ids
	s.scores=[]
	s.kind="gather"
	s.left=120.0
	s.line="Сходка 5 на 5 · "+TERRITORIES[int(s.zone)]
	for i in range(10):
		var id:int=ids[i]
		crowd.release_pair(id)
		crowd.clear_arena_spectator(id)
		var a:Dictionary=crowd.agents[id]
		a.life.look_left=0.0
		a.seat=-1
		a.social_kind="stroll"
		a.social_duration=2.0
		a.social_time=0.0
		a.path=paths[i]
		a.phase="social_walk"
		a.station=-1
		a.speed=0.0
		crowd.say(id,"Собираемся на встречу!",4.0)
	s.request=""
	s.request_team=-1
	return true
static func tick(crowd: Node,dt: float) -> void:
	if not crowd.authority or crowd.agents.is_empty(): return
	var s:=state(crowd)
	var e:=Events.state(crowd)
	s.next=maxf(0.0,float(s.next)-dt)
	if s.kind=="training":
		if e.stage=="result":
			var west:=float(e.scores[0])+float(e.scores[1]) if e.scores.size()==4 else 0.0
			var east:=float(e.scores[2])+float(e.scores[3]) if e.scores.size()==4 else 0.0
			finish(s,"Командная тренировка · Запад %.0f : %.0f Восток"%[west,east])
		elif e.stage!="sets": finish(s,"Командная тренировка отменена.")
		return
	if s.kind=="battle":
		if crowd.gang_bout==null:
			release(crowd,s,"Бой прерван при загрузке или смене ведущего.")
			return
		var b:RefCounted=crowd.gang_bout
		var remain:=minf(dt,0.12)
		while remain>0.00001:
			var step_dt:=minf(remain,1.0/60.0)
			b.step(step_dt)
			remain-=step_dt
		for i in range(10):
			var a:Dictionary=crowd.agents[int(s.ids[i])]
			a.pos=b.actors[i].position
			a.yaw=b.actors[i].rotation.y
			crowd.profiles[int(s.ids[i])].face_damage=b.actors[i].anatomical_model.face_damage.duplicate()
		s.left=maxf(0.0,Battle.LIMIT-float(b.clock))
		s.line="КОМАНДНЫЙ БОЙ 5×5 · Запад %d — %d Восток"%[b.alive(0),b.alive(1)]
		if b.finished:
			var winner:int=b.winner
			var line:String="Ничья · территория без изменений"
			if winner>=0:
				shift(s,int(s.zone),winner,45.0)
				line=TEAMS[winner]+" выиграл командный бой · "+TERRITORIES[int(s.zone)]
			release(crowd,s,line)
			crowd.persist()
		return
	if s.kind=="gather":
		s.left=maxf(0.0,float(s.left)-dt)
		var ready:=0
		for i in range(10):
			var a:Dictionary=crowd.agents[int(s.ids[i])]
			if Vector3(a.pos).distance_to(Battle.start_point(field(s),i))<0.9: ready+=1
		s.line="Сходка 5×5 · собрались %d/10 · %s"%[ready,"Западный двор" if field(s).x<0 else "Восточный двор"]
		if ready==10 and float(s.next)<=0.0:
			var b:=Battle.new()
			b.setup(crowd,crowd.profiles,s.ids,field(s),int(s.serial)+1234)
			crowd.gang_bout=b
			for id in s.ids:
				var a:Dictionary=crowd.agents[int(id)]
				a.gang_fighting=true
				a.phase="rest"
				a.social_kind=""
				a.path=[]
				a.speed=0.0
			s.kind="battle"
			s.serial=int(s.serial)+1
			s.next=INTERVAL
			s.left=Battle.LIMIT
			s.line="КОМАНДНЫЙ БОЙ 5×5 · Запад 5 — 5 Восток"
		elif s.left<=0.0:
			release(crowd,s,"Сходка сорвалась. Участники не добрались.")
			s.next=10.0
		return
	var game:Node=crowd.owner_game
	if not is_instance_valid(game) or not "arena" in game or not is_instance_valid(game.arena): return
	if s.next<=60.0 and e.stage in ["idle","result"]:
		prepare(crowd,s)
		return
	if s.request=="training" and e.stage=="idle" and s.next>100.0:
		var teams:Array=[[],[]]
		for i in range(crowd.profiles.size()):
			var t:=team(crowd.profiles[i])
			if t>=0 and teams[t].size()<2 and Events.available(crowd,i) and Train.can_train(crowd.profiles[i],1,0.0): teams[t].append(i)
		if teams[0].size()==2 and teams[1].size()==2 and Events.begin_sets(crowd,e,"district",teams[0]+teams[1]):
			e.serial=int(e.serial)+1
			s.kind="training"
			s.line="Командная тренировка · по два спортсмена."
			s.request=""
			s.request_team=-1
static func banner(s: Dictionary) -> String:
	if str(s.get("kind","")).is_empty(): return ""
	return "БАНДЫ · "+str(s.get("line",""))
