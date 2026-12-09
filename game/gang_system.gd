extends RefCounted
# Fictional district factions. A single simulation owner controls all outcomes.
const Events=preload("res://district_events.gd")
const Battle=preload("res://gang_battle.gd")
const INTERVAL=300.0
const PREP_WINDOW=60.0
const RETRY_DELAY=90.0
const REQUEST_LIMIT=120.0
const TRAINING_DELAY=135.0
const GATHER_LIMIT=120.0
const RESULT_TIME=12.0
const ARRIVAL_RADIUS=0.9
const Life=preload("res://npc_life.gd")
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
	return {"control":[-60.0,0.0,60.0],"members":{},"leaders":["",""],"next":300.0,"serial":0,"kind":"","left":0.0,"zone":1,"ids":[],"scores":[],"line":"","request":"","request_team":-1,
		"treasury":[0,0],"treasury_ledger":[],"treasury_bonus":[0.0,0.0,0.0],"treasury_support":[false,false],"treasury_revision":0,"treasury_processed":[]}

static func ensure_treasury(s: Dictionary) -> void:
	var raw_balance: Variant=s.get("treasury",[])
	var clean_balance: Array=[0,0]
	if raw_balance is Array and raw_balance.size()==2:
		for i in range(2):
			var value: Variant=raw_balance[i]
			if (value is int or value is float) and is_finite(float(value)):
				clean_balance[i]=clampi(int(value),0,1000000)
	s.treasury=clean_balance
	var raw_bonus: Variant=s.get("treasury_bonus",[])
	var clean_bonus: Array=[0.0,0.0,0.0]
	if raw_bonus is Array and raw_bonus.size()==3:
		for i in range(3):
			var value: Variant=raw_bonus[i]
			if (value is int or value is float) and is_finite(float(value)):
				clean_bonus[i]=clampf(float(value),-20.0,20.0)
	s.treasury_bonus=clean_bonus
	var raw_support: Variant=s.get("treasury_support",[])
	var clean_support: Array=[false,false]
	if raw_support is Array and raw_support.size()==2:
		for i in range(2):
			clean_support[i]=raw_support[i] is bool and bool(raw_support[i])
	s.treasury_support=clean_support
	var raw_ledger: Variant=s.get("treasury_ledger",[])
	var clean_ledger: Array=[]
	if raw_ledger is Array:
		for row in raw_ledger:
			if not row is Dictionary:
				continue
			var id:=str(row.get("id","")).left(96)
			var team_raw: Variant=row.get("team",-1)
			var amount_raw: Variant=row.get("amount",0)
			var balance_raw: Variant=row.get("balance",-1)
			var at_raw: Variant=row.get("at",-1)
			if not ((team_raw is int or team_raw is float) and is_finite(float(team_raw)) and (amount_raw is int or amount_raw is float) and is_finite(float(amount_raw)) and (balance_raw is int or balance_raw is float) and is_finite(float(balance_raw)) and (at_raw is int or at_raw is float) and is_finite(float(at_raw))):
				continue
			var team_id:=int(team_raw)
			var amount:=int(amount_raw)
			var kind:=str(row.get("kind",""))
			var reason:=str(row.get("reason","")).left(80)
			var actor:=str(row.get("actor","system"))
			var balance:=int(balance_raw)
			var at:=int(at_raw)
			if not id.is_empty() and team_id in [0,1] and amount!=0 and kind in ["event_training","event_contest","support_purchase"] and actor in ["solo","host","guest","system"] and balance>=0 and balance<=1000000 and at>=0:
				clean_ledger.append({"id":id,"team":team_id,"amount":clampi(amount,-1000000,1000000),"kind":kind,"reason":reason,"actor":actor,"balance":balance,"at":at})
	while clean_ledger.size()>24:
		clean_ledger.pop_front()
	s.treasury_ledger=clean_ledger
	var raw_processed: Variant=s.get("treasury_processed",[])
	var clean_processed: Array=[]
	if raw_processed is Array:
		for item in raw_processed:
			if item is String and not item.strip_edges().is_empty():
				var key: String=item.left(96)
				if key not in clean_processed:
					clean_processed.append(key)
	while clean_processed.size()>128:
		clean_processed.pop_front()
	s.treasury_processed=clean_processed
	var raw_revision: Variant=s.get("treasury_revision",0)
	s.treasury_revision=clampi(int(raw_revision),0,1000000000) if (raw_revision is int or raw_revision is float) and is_finite(float(raw_revision)) else 0

static func apply_treasury_data(s: Dictionary,data: Variant,force_server: bool=false) -> void:
	if not data is Dictionary: return
	var revision: Variant=data.get("revision",-1)
	if not (revision is int or revision is float) or not is_finite(float(revision)) or float(revision)<0.0: return
	var team_value: Variant=data.get("team",-1)
	var balance: Variant=data.get("balance",0)
	var bonus: Variant=data.get("influence_bonus",[])
	var support: Variant=data.get("pending_support",false)
	if not (team_value is int or team_value is float) or not is_finite(float(team_value)) or int(team_value)!=team_value or int(team_value)<-1 or int(team_value)>1: return
	if not (balance is int or balance is float) or not is_finite(float(balance)) or float(balance)<0.0 or float(balance)>1000000.0: return
	if not bonus is Array or bonus.size()!=3 or not support is bool: return
	for value in bonus:
		if not (value is int or value is float) or not is_finite(float(value)) or absf(float(value))>20.0: return
	var team_id:=int(team_value)
	var expected_balance: Array=[0,0]
	var expected_support: Array=[false,false]
	if team_id in [0,1]:
		expected_balance[team_id]=int(balance)
		expected_support[team_id]=support
	var expected_bonus: Array=[float(bonus[0]),float(bonus[1]),float(bonus[2])]
	var ledger: Variant=data.get("ledger",[])
	var expected_ledger: Array=ledger.duplicate(true).slice(maxi(0,ledger.size()-24)) if team_id in [0,1] and ledger is Array else []
	if force_server:
		if float(revision)==float(s.get("treasury_revision",-1)) and s.get("treasury",[])==expected_balance and s.get("treasury_support",[])==expected_support and s.get("treasury_bonus",[])==expected_bonus and s.get("treasury_ledger",[])==expected_ledger:
			return
	elif float(revision)<=float(s.get("treasury_revision",-1)):
		return
	s.treasury=expected_balance
	s.treasury_support=expected_support
	s.treasury_bonus=expected_bonus
	s.treasury_ledger=expected_ledger
	s.treasury_revision=int(revision)

static func state(crowd: Node) -> Dictionary:
	if crowd.agents.is_empty():
		return {}
	if not crowd.agents[0].get("gang_state") is Dictionary:
		crowd.agents[0].gang_state=fresh()
	var s:Dictionary=crowd.agents[0].gang_state
	ensure_treasury(s)
	if crowd.online and is_instance_valid(crowd.owner_game) and is_instance_valid(crowd.owner_game.online_connection):
		apply_treasury_data(s,crowd.owner_game.online_connection.gang_treasury,true)
	if s.kind=="contest":
		finish(s,"Старая встреча отменена после обновления.")
		s.next=RETRY_DELAY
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
static func influence_value(s: Dictionary,z: int) -> float:
	var raw: float=float(s.control[z]) if z>=0 and z<3 else 0.0
	var bonus: Variant=s.get("treasury_bonus",[0.0,0.0,0.0])
	if bonus is Array and z>=0 and z<bonus.size() and (bonus[z] is int or bonus[z] is float):
		raw+=float(bonus[z])
	return clampf(raw,-100.0,100.0)

static func owner(s: Dictionary,z: int) -> int:
	var value:=influence_value(s,z)
	return 0 if value<=-20.0 else (1 if value>=20.0 else -1)
static func shift(s: Dictionary,z: int,t: int,amount: float) -> void:
	s.control[z]=clampf(float(s.control[z])+amount*(-1.0 if t==0 else 1.0),-100.0,100.0)
static func action(crowd: Node,role: String,kind: String,id: int,point: Vector3) -> String:
	if not crowd.authority or role not in ROLES or not point.is_finite() or id<0 or id>=crowd.profiles.size() or id>=crowd.agents.size() or Vector3(crowd.agents[id].pos).distance_to(point)>4.0 or reserved(crowd,id):
		return ""
	var a: Dictionary=crowd.agents[id]
	if bool(a.get("away",false)) or bool(a.get("arena_fighting",false)) or Events.reserved(crowd,id) or (crowd.talk_busy(id) and crowd.talk_role_for(id)!=role):
		return "Сейчас не могу говорить."
	var t:=team(crowd.profiles[id])
	if t<0: return "Я не состою в банде."
	var s:=state(crowd)
	var m:=member(s,role)
	var current:=int(m.team)
	var ids:=roster(crowd.profiles,t)
	var senior: bool=id in ids.slice(0,2)
	match kind:
		"gang_join":
			if current==t: return "Ты уже с нами."
			if current>=0: return "Сначала покинь свою команду."
			if not senior: return "Поговори с лидером или авторитетом."
			s.members[role]={"team":t,"rep":0.0,"sessions":0,"wins":0}
			return "Ты принят в «%s». Докажи себя на тренировках."%TEAMS[t]
		"gang_leave":
			if current!=t: return "Ты не состоишь в нашей команде."
			var was_leader: bool=str(s.leaders[t])==role
			if was_leader: s.leaders[t]=""
			s.members.erase(role)
			return "Ты покинул команду. Лидерство вернулось NPC." if was_leader else "Ты покинул команду."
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
			s.left=REQUEST_LIMIT
			if kind=="gang_contest":
				s.next=minf(float(s.next),12.0)
				s.line="Запрошена встреча · "+TEAMS[t]
			else:
				s.next=maxf(float(s.next),TRAINING_DELAY)
				s.line="Запрошена командная тренировка · "+TEAMS[t]
			return "Запрос принят. Подберём свободных участников; если не получится, сообщим об отмене."
	return ""
static func award(crowd: Node,role: String,id: int,shared: bool,result: String,value: float) -> void:
	if not crowd.authority or role not in ROLES or not is_finite(value) or value<=0.0 or id<0 or id>=crowd.profiles.size(): return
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
	if crowd.online and is_instance_valid(crowd.owner_game) and is_instance_valid(crowd.owner_game.online_connection):
		var cp: Array=crowd.owner_game.online_connection.npc_checkpoint
		if not cp.is_empty():
			var result: Dictionary=cp[0].get("gang_state",fresh()).duplicate(true)
			ensure_treasury(result)
			apply_treasury_data(result,crowd.owner_game.online_connection.gang_treasury,true)
			return result
	return fresh()

static func append_treasury_row(s: Dictionary,team_id: int,amount: int,event_id: String,kind: String,reason: String,actor: String) -> void:
	s.treasury_ledger.append({"id":event_id.left(96),"team":team_id,"amount":amount,"kind":kind,"reason":reason.left(80),"actor":actor,"balance":int(s.treasury[team_id]),"at":int(Time.get_unix_time_from_system())})
	while s.treasury_ledger.size()>24:
		s.treasury_ledger.pop_front()

static func credit_treasury(s: Dictionary,team_id: int,amount: int,event_id: String,reason: String,actor: String="solo") -> int:
	ensure_treasury(s)
	var key: String=event_id.strip_edges().left(96)
	if team_id not in [0,1] or amount<=0 or key.is_empty() or key in s.treasury_processed:
		return 0
	s.treasury_processed.append(key)
	while s.treasury_processed.size()>128:
		s.treasury_processed.pop_front()
	var credited: int=mini(amount,maxi(0,1000000-int(s.treasury[team_id])))
	s.treasury[team_id]=int(s.treasury[team_id])+credited
	if credited>0:
		append_treasury_row(s,team_id,credited,key,"event_training" if reason=="Командная тренировка" else "event_contest",reason,actor if actor in ROLES else "solo")
	s.treasury_revision=int(s.treasury_revision)+1
	return credited

static func purchase_support(s: Dictionary,role: String,team_id: int) -> String:
	ensure_treasury(s)
	if team_id not in [0,1] or int(member(s,role).get("team",-1))!=team_id:
		return "Сначала вступи в эту банду."
	if rank(s,role)!=3:
		return "Распоряжаться казной может только лидер банды."
	if not str(s.kind).is_empty() or not str(s.request).is_empty():
		return "Дождись завершения текущего командного события."
	if bool(s.treasury_support[team_id]):
		return "Поддержка следующего боя уже оплачена."
	if int(s.treasury[team_id])<80:
		return "В казне недостаточно средств: нужно 80 ₽."
	s.treasury[team_id]=int(s.treasury[team_id])-80
	s.treasury_support[team_id]=true
	var event_id: String="local-support:"+role+":"+str(Time.get_unix_time_from_system())+":"+str(int(s.treasury_revision)+1)
	append_treasury_row(s,team_id,-80,event_id,"support_purchase","Поддержка следующего боя",role if role in ROLES else "solo")
	s.treasury_revision=int(s.treasury_revision)+1
	return "Поддержка оплачена. При победе в следующем территориальном бою банда получит +8 влияния."

static func settle_support(s: Dictionary,zone: int,winner: int) -> void:
	ensure_treasury(s)
	var changed:=false
	for team_id in range(2):
		if bool(s.treasury_support[team_id]):
			if winner==team_id and zone in [0,1,2]:
				var signed: float=-8.0 if team_id==0 else 8.0
				s.treasury_bonus[zone]=clampf(float(s.treasury_bonus[zone])+signed,-20.0,20.0)
			s.treasury_support[team_id]=false
			changed=true
	if changed:
		s.treasury_revision=int(s.treasury_revision)+1

static func treasury_description(s: Dictionary,team_id: int,role: String) -> String:
	ensure_treasury(s)
	if team_id not in [0,1]:
		return "Ты пока не состоишь в банде. Вступи к старшему, чтобы открыть общую казну."
	var lines:=PackedStringArray()
	lines.append("КАЗНА БАНДЫ · "+TEAMS[team_id])
	lines.append("Баланс: %d ₽"%int(s.treasury[team_id]))
	lines.append("Поддержка следующего боя: %s"%("оплачена" if bool(s.treasury_support[team_id]) else "не куплена"))
	lines.append("Поддержка стоит 80 ₽ и даёт +8 влияния при победе в следующем территориальном бою.")
	lines.append("Ты можешь оплатить поддержку как лидер." if rank(s,role)==3 else "Оплатить поддержку может только лидер банды.")
	var recent: Array=s.treasury_ledger
	var shown:=0
	for i in range(recent.size()-1,-1,-1):
		var row: Variant=recent[i]
		if row is Dictionary and int(row.get("team",-1))==team_id:
			var amount:=int(row.get("amount",0))
			lines.append("%s%d ₽ · %s"%["+" if amount>0 else "−",absi(amount),str(row.get("reason","Операция"))])
			shown+=1
			if shown>=3: break
	if shown==0: lines.append("Операций пока нет.")
	return "\n".join(lines)

static func description(s: Dictionary,ps: Array,role: String,id: int) -> String:
	if s.is_empty(): s=fresh()
	ensure_treasury(s)
	var lines:=PackedStringArray()
	var m:=member(s,role)
	var r:=rank(s,role)
	if r<0:
		lines.append("Ты вне команд. Для вступления поговори со старшим.")
	else:
		lines.append("%s · %s · репутация %d/100"%[TEAMS[int(m.team)],RANKS[r],int(m.rep)])
		lines.append("Совместные подходы: %d · победы: %d"%[int(m.sessions),int(m.wins)])
		if r<3:
			lines.append("До лидерства: реп. %d/80 · подходы %d/4 · победы %d/2"%[mini(80,int(m.rep)),mini(4,int(m.sessions)),mini(2,int(m.wins))])
	if id>=0 and id<ps.size() and team(ps[id])>=0:
		lines.append("Собеседник: "+TEAMS[team(ps[id])]+" · "+npc_rank(ps,id))
	for t in range(2):
		var ids:=roster(ps,t)
		var leader:=str(s.leaders[t])
		var chief: String=str(ps[int(ids[0])].name) if not ids.is_empty() else "—"
		if not leader.is_empty(): chief="ты" if leader==role else "другой игрок"
		lines.append("%s · %d NPC · лидер: %s"%[TEAMS[t],ids.size(),chief])
	lines.append("ТЕРРИТОРИИ")
	for z in range(TERRITORIES.size()):
		var value:=influence_value(s,z)
		var o:=owner(s,z)
		var influence:=absi(roundi(value))
		var side: String="нейтральная" if influence==0 else TEAMS[0 if value<0.0 else 1]
		lines.append("%s: %s · %s %d/100"%[TERRITORIES[z],"спорная" if o<0 else TEAMS[o],side,influence])
	if r>=0:
		lines.append("КАЗНА БАНДЫ · %d ₽"%int(s.treasury[int(m.team)]))
		if bool(s.treasury_support[int(m.team)]): lines.append("Поддержка следующего боя оплачена.")
	if not str(s.line).is_empty(): lines.append(str(s.line))
	if s.kind=="gather" or not str(s.request).is_empty():
		lines.append("На сбор: %d сек."%ceili(float(s.left)))
	if str(s.kind).is_empty() and str(s.request).is_empty():
		lines.append("Следующая встреча: через %d сек."%ceili(float(s.next)))
	lines.append("Подходы со своими и спортивные победы над соперниками повышают ранг.")
	return "\n".join(lines)

static func active(crowd: Node) -> bool:
	return crowd.authority and not crowd.agents.is_empty() and str(crowd.agents[0].get("gang_state",{}).get("kind",""))in ["gather","battle"]
static func reserved(crowd: Node,id: int) -> bool:
	return active(crowd) and id in state(crowd).ids
static func due(crowd:Node,id:int)->bool:
	if not crowd.authority or crowd.agents.is_empty() or id<0 or id>=crowd.profiles.size() or team(crowd.profiles[id])<0:
		return false
	var s:=state(crowd)
	if s.kind!="" or s.request=="training" or float(s.next)>PREP_WINDOW:
		return false
	return Events.state(crowd).stage in ["idle","result"]

static func patrol_point(crowd: Node,id: int) -> Variant:
	var t:=team(crowd.profiles[id])
	if t<0 or reserved(crowd,id): return null
	var s:=state(crowd)
	for offset in range(3):
		var zone:=int(s.serial+id+offset)%3
		if owner(s,zone)==t:
			return POINTS[zone]+Vector3(float(id%3-1)*1.8,0,2.0)
	return null
static func finish(s: Dictionary,line: String) -> void:
	s.kind=""
	s.left=RESULT_TIME
	s.ids=[]
	s.scores=[]
	s.line=line
	s.request=""
	s.request_team=-1
# Small sporting results build influence, but never flip control during a team event.
static func record_bout(crowd: Node,ids: Array,winner: int) -> void:
	if not crowd.authority or crowd.agents.is_empty() or ids.size()!=2 or winner not in ids:
		return
	var s:=state(crowd)
	if s.kind!="" or s.request!="": return
	var first:=int(ids[0])
	var second:=int(ids[1])
	if first<0 or second<0 or first>=crowd.profiles.size() or second>=crowd.profiles.size(): return
	var t:=team(crowd.profiles[winner])
	var other:=team(crowd.profiles[second if winner==first else first])
	if t<0 or other<0 or t==other: return
	shift(s,1,t,3.0)
	s.line="%s · победа на арене · влияние +3"%TEAMS[t]

# Prefer a disputed district; a team-issued request challenges its weakest district.
static func choose_zone(s: Dictionary,t: int=-1) -> int:
	var best:=int(s.serial)%3
	var score:=INF
	for offset in range(3):
		var z: int=(int(s.serial)+offset)%3
		var value:=influence_value(s,z)
		var candidate: float=absf(value) if t<0 else value*(-1.0 if t==0 else 1.0)
		if candidate<score:
			score=candidate
			best=z
	return best

static func available(crowd: Node,id: int) -> bool:
	if id<0 or id>=crowd.agents.size() or id>=crowd.profiles.size(): return false
	var a: Dictionary=crowd.agents[id]
	if crowd.talk_busy(id):
		return false
	if bool(a.get("away",false)) or bool(a.get("arena_fighting",false)) or bool(a.get("gang_fighting",false)) or bool(a.get("challenge",false)):
		return false
	if int(a.get("station",-1))>=0 or int(a.get("arena_ring",-1))>=0 or float(a.life.get("look_left",0.0))>0.0:
		return false
	if str(a.phase) not in ["rest","social","social_walk"] or str(a.social_kind) in ["chat","chat_wait","argument","arena_prepare","invite"]:
		return false
	if Events.reserved(crowd,id) or Events.cup_member(crowd,id) or (crowd.world_duel_active() and int(crowd.world_duel.id)==id):
		return false
	if Life.fatigue(crowd.profiles[id])>=55.0:
		return false
	var game: Node=crowd.owner_game
	if is_instance_valid(game) and "arena" in game and is_instance_valid(game.arena):
		if game.arena.npc_slot(id)>=0 or id in game.arena.travel_pair or id in game.arena.pending.get("ids",[]) or id in game.arena.argument.get("ids",[]):
			return false
	return true
static func field(s:Dictionary)->Vector3:
	return POINTS[0] if int(s.zone)==0 or (int(s.zone)==1 and int(s.serial)%2==0) else POINTS[2]
static func release(crowd:Node,s:Dictionary,line:String)->void:
	for id in s.ids:
		if int(id)<0 or int(id)>=crowd.agents.size(): continue
		var a:Dictionary=crowd.agents[int(id)]
		if s.kind!="battle" and (crowd.talk_busy(int(id)) or int(a.station)>=0 or str(a.phase) in ["walk","mount","train","exit","failed","fall"]): continue
		a.phase="rest"
		a.social_kind=""
		a.path=[]
		a.station=-1
		a.speed=0.0
		a.timer=8.0 if s.kind=="battle" else 2.0
		a.arena_cooldown=55.0 if s.kind=="battle" else 12.0
		a.social_target=-1
		a.social_time=0.0
		a.erase("gang_fighting")
	if crowd.gang_bout!=null:
		crowd.gang_bout.dispose()
		crowd.gang_bout=null
	crowd.agents[0].erase("gang_frame")
	finish(s,line)
static func team_start(c:Vector3,i:int,split:int,total:int)->Vector3:
	var side_index:int=i if i<split else i-split
	var side_size:int=split if i<split else total-split
	return c+Vector3(-2.2 if i<split else 2.2,0,(float(side_index)-float(side_size-1)*0.5)*1.5)

static func prepare(crowd:Node,s:Dictionary)->bool:
	var ids: Array=[]
	var sizes:Array=[5,5]
	if str(s.request).is_empty() and int(s.serial)%4==2:
		sizes=[2,3] if int(s.serial)%8==2 else [2,2]
	for t in range(2):
		var selected: Array=[]
		for id in roster(crowd.profiles,t):
			if available(crowd,int(id)): selected.append(id)
		if selected.size()<int(sizes[t]): return false
		ids.append_array(selected.slice(0,int(sizes[t])))
	var old_zone:=int(s.zone)
	s.zone=choose_zone(s,int(s.request_team))
	var paths:Array=[]
	for i in range(ids.size()):
		var target:=team_start(field(s),i,int(sizes[0]),ids.size())
		var path:Array=crowd.route(crowd.agents[ids[i]].pos,target)
		if path.is_empty() or Vector3(path[-1]).distance_to(target)>ARRIVAL_RADIUS:
			s.zone=old_zone
			return false
		paths.append(path)
	s.ids=ids
	s.team_split=int(sizes[0])
	s.scores=[]
	s.kind="gather"
	s.left=GATHER_LIMIT
	s.line="Сходка %d×%d · "%sizes+TERRITORIES[int(s.zone)]
	for i in range(ids.size()):
		var id:int=ids[i]
		crowd.release_pair(id)
		crowd.clear_arena_spectator(id)
		var a:Dictionary=crowd.agents[id]
		a.life.look_left=0.0
		a.seat=-1
		a.social_kind="stroll"
		a.social_duration=GATHER_LIMIT+5.0
		a.social_time=0.0
		a.path=paths[i]
		a.phase="social_walk"
		a.station=-1
		a.speed=0.0
		crowd.say(id,"Команда собирается на встречу!",4.0)
	s.request=""
	s.request_team=-1
	return true

# Early arrivals stay at their assigned point until the entire team is ready.
# Restore a lost route at most once per second; never teleport a resident.
static func gather_member(crowd: Node,id: int,target: Vector3,center: Vector3,retry: bool) -> bool:
	var a: Dictionary=crowd.agents[id]
	if crowd.talk_busy(id) or int(a.station)>=0 or str(a.phase) in ["walk","mount","train","exit","failed","fall"] or bool(a.get("arena_fighting",false)):
		return false
	if Vector3(a.pos).distance_to(target)<ARRIVAL_RADIUS:
		a.phase="social"
		a.social_kind="stroll"
		a.social_duration=GATHER_LIMIT+5.0
		a.social_time=0.0
		a.life.look_left=0.0
		a.path=[]
		a.speed=0.0
		a.yaw=-PI*0.5 if target.x<center.x else PI*0.5
		return true
	if retry and (str(a.phase)!="social_walk" or a.path.is_empty()):
		var path: Array=crowd.route(a.pos,target)
		if not path.is_empty() and Vector3(path[-1]).distance_to(target)<=ARRIVAL_RADIUS:
			a.phase="social_walk"
			a.social_kind="stroll"
			a.social_time=0.0
			a.social_duration=GATHER_LIMIT+5.0
			a.life.look_left=0.0
			a.path=path
			a.speed=0.0
	return false

static func begin_training(crowd: Node,s: Dictionary,e: Dictionary) -> bool:
	if e.stage!="idle": return false
	var teams:Array=[[],[]]
	for t in range(2):
		var candidates:=roster(crowd.profiles,t)
		for offset in range(candidates.size()):
			var id:int=candidates[(int(e.serial)+offset)%candidates.size()]
			if teams[t].size()<2 and available(crowd,id) and Events.available(crowd,id) and Train.can_train(crowd.profiles[id],1,0.0):
				teams[t].append(id)
	if teams[0].size()!=2 or teams[1].size()!=2: return false
	if not Events.begin_sets(crowd,e,"district",teams[0]+teams[1]): return false
	e.serial=int(e.serial)+1
	s.zone=1
	s.kind="training"
	s.left=0.0
	s.line="Командная тренировка · 2×2 · отжимания"
	s.request=""
	s.request_team=-1
	return true

static func tick(crowd: Node,dt: float) -> void:
	if not crowd.authority or crowd.agents.is_empty(): return
	var s:=state(crowd)
	var e:=Events.state(crowd)
	var previous:=float(s.next)
	s.next=maxf(0.0,previous-dt)
	if s.kind=="training":
		if e.stage=="result":
			if e.kind=="district" and e.scores.size()==4 and e.scores.all(func(v): return float(v)>=0.0):
				var west:=float(e.scores[0])+float(e.scores[1])
				var east:=float(e.scores[2])+float(e.scores[3])
				if west!=east:
					shift(s,1,0 if west>east else 1,8.0)
				finish(s,"Командная тренировка · Запад %.0f : %.0f Восток"%[west,east])
			else:
				finish(s,"Командная тренировка завершилась без полного результата.")
			crowd.persist()
		elif e.stage!="sets" or e.kind!="district":
			finish(s,"Командная тренировка отменена.")
		return
	if s.kind=="battle":
		if crowd.gang_bout==null:
			release(crowd,s,"Бой прерван при загрузке или смене ведущего.")
			s.next=maxf(float(s.next),RETRY_DELAY)
			return
		var b:RefCounted=crowd.gang_bout
		var remain:=minf(dt,0.20)
		while remain>0.00001:
			var step_dt:=minf(remain,1.0/60.0)
			b.step(step_dt)
			remain-=step_dt
		for i in range(s.ids.size()):
			var a:Dictionary=crowd.agents[int(s.ids[i])]
			a.pos=b.actors[i].position
			a.yaw=b.actors[i].rotation.y
			crowd.profiles[int(s.ids[i])].face_damage=b.actors[i].anatomical_model.face_damage.duplicate()
		s.left=maxf(0.0,Battle.LIMIT-float(b.clock))
		s.line="КОМАНДНЫЙ БОЙ %d×%d · Запад %d — %d Восток"%[b.team_split,s.ids.size()-b.team_split,b.alive(0),b.alive(1)]
		if b.finished:
			var winner:int=b.winner
			var line:String="Ничья · территория без изменений"
			if winner>=0:
				shift(s,int(s.zone),winner,45.0)
				line=TEAMS[winner]+" выиграл командный бой · "+TERRITORIES[int(s.zone)]
			if not crowd.online:
				settle_support(s,int(s.zone),winner)
			release(crowd,s,line)
			crowd.persist()
		return
	if s.kind=="gather":
		var split:int=int(s.get("team_split",5))
		if split<1 or split>5 or s.ids.size()-split<1 or s.ids.size()-split>5:
			release(crowd,s,"Сходка отменена: состав изменился.")
			s.next=RETRY_DELAY
			return
		var previous_left:=float(s.left)
		s.left=maxf(0.0,previous_left-dt)
		var retry:=floori(previous_left)!=floori(float(s.left))
		var ready:=0
		for i in range(s.ids.size()):
			if gather_member(crowd,int(s.ids[i]),team_start(field(s),i,split,s.ids.size()),field(s),retry): ready+=1
		s.line="Сходка %d×%d · собрались %d/%d · %s"%[split,s.ids.size()-split,ready,s.ids.size(),"Западный двор" if field(s).x<0 else "Восточный двор"]
		if ready==s.ids.size() and float(s.next)<=0.0:
			var b:=Battle.new()
			b.setup(crowd,crowd.profiles,s.ids,field(s),int(s.serial)+1234,split)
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
			s.line="КОМАНДНЫЙ БОЙ %d×%d"%[split,s.ids.size()-split]
		elif s.left<=0.0:
			release(crowd,s,"Сходка сорвалась. Участники не добрались.")
			s.next=RETRY_DELAY
			crowd.persist()
		return
	if str(s.request).is_empty():
		s.left=maxf(0.0,float(s.left)-dt)
	var game:Node=crowd.owner_game
	if not is_instance_valid(game) or not "arena" in game or not is_instance_valid(game.arena): return
	# A request is a bounded queue, not a permanent reservation of all ten NPCs.
	var pending: bool=not str(s.request).is_empty()
	var request_tick:=false
	if pending:
		var old_left:=float(s.left)
		# Older saves did not store a request timeout.
		if old_left<=0.0: old_left=REQUEST_LIMIT
		s.left=maxf(0.0,old_left-dt)
		request_tick=floori(old_left)!=floori(float(s.left))
		if float(s.left)<=0.0:
			finish(s,"Запрос отменён: участники не освободились.")
			s.next=maxf(float(s.next),RETRY_DELAY)
			return
	if s.request=="training":
		s.next=maxf(float(s.next),PREP_WINDOW+5.0)
		if request_tick: begin_training(crowd,s,e)
		return
	if float(s.next)>PREP_WINDOW: return
	# Route planning is limited to once per second; a failed preparation yields
	# time to other activities instead of monopolising the district indefinitely.
	var attempt: bool=floori(previous)!=floori(float(s.next)) or (previous==0.0 and request_tick)
	if attempt and e.stage in ["idle","result"] and prepare(crowd,s): return
	if float(s.next)<=0.0 and not pending:
		s.next=RETRY_DELAY
		s.line="Встреча перенесена: спортсмены заняты."
		s.left=RESULT_TIME

static func banner(s: Dictionary) -> String:
	if str(s.get("kind","")).is_empty() and str(s.get("request","")).is_empty() and float(s.get("left",0.0))<=0.0: return ""
	return "БАНДЫ · "+str(s.get("line",""))
