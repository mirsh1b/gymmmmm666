extends RefCounted
const Rules=preload("res://competition/rules.gd")
const Series=preload("res://competition/series.gd")
const Crowd = preload("res://npc_crowd.gd")

static func handle_duel_action(crowd: Crowd, data: Dictionary,humans: Array) -> void:
	var role: String=str(data.get("role",""))
	if role not in ["host","guest"] or role==crowd.role_key():
		return
	var action: String=str(data.get("action",""))
	var error: String=""
	if action=="request":
		var id: int=int(data.get("id",-1))
		var pos: Array=data.get("pos",[])
		if id<0 or id>=crowd.agents.size() or pos.size()!=3 or bool(crowd.agents[id].away) or Vector3(crowd.agents[id].pos).distance_to(crowd.decode_vector(pos))>4.0:
			error="Подойди ближе к спортсмену."
		else:
			error=crowd.start_world_duel(id,int(data.ex),float(data.kg),humans,bool(data.get("shared",false)),role)
	elif str(crowd.world_duel.get("role",""))!=role:
		error="Соревнование уже завершено или отменено."
	else:
		match action:
			"next":
				error=continue_world(crowd,humans)
			"begin":
				var pos: Array=data.get("pos",[])
				if str(crowd.world_duel.phase)=="ready" and float(crowd.world_duel.get("ready_in",0.0))<=0.0 and int(data.station)==int(crowd.world_duel.station) and pos.size()==3 and crowd.decode_vector(pos).distance_to(Rules.location(crowd.world_duel))<=2.1:
					crowd.world_duel.phase="player"
					crowd.duel_lease=180.0
				else:
					error="Снаряд для соревнования ещё не готов."
			"submit":
				if not crowd.submit_world_duel(int(data.ex),float(data.kg),int(data.grip),int(data.reps),float(data.hold)):
					error="Попытка не засчитана."
			"cancel": crowd.cancel_world_duel()
			"dismiss":
				if not crowd.world_duel_active():
					crowd.world_duel.clear()
	var state: Dictionary=crowd.world_duel if str(crowd.world_duel.get("role",""))==role else {}
	crowd.owner_game.online_connection.send({"type":"npc_duel_reply","recipient":role,"error":error,"duel":state})

static func invitation_agent(crowd: Crowd, id: int) -> Dictionary:
	if id<0:
		return {}
	if crowd.authority:
		return crowd.agents[id] if id<crowd.agents.size() else {}
	if crowd.online and is_instance_valid(crowd.owner_game.online_connection):
		var cp: Array=crowd.owner_game.online_connection.npc_checkpoint
		if id<cp.size() and cp[id] is Dictionary:
			return cp[id]
	return {}

static func invitation_busy(crowd: Crowd) -> bool:
	if crowd.authority:
		return crowd.world_duel_active() or Crowd.Meet.active(crowd)
	if crowd.online and is_instance_valid(crowd.owner_game.online_connection) and crowd.owner_game.online_connection.ready_online:
		var cp: Array=crowd.owner_game.online_connection.npc_checkpoint
		if cp.size()==Crowd.COUNT and cp[0] is Dictionary:
			return str(cp[0].get("duel_state",{}).get("phase","")) in ["npc","exit","ready","player"] or (Crowd.Meet.valid(cp[0].get("meet_field"),cp.size()) and cp[0].meet_field.active and cp[0].meet_field.scope==Crowd.Meet.scope(crowd))
	return true

static func invitation_valid(crowd: Crowd, id: int, pending: bool=false) -> bool:
	if crowd.invitation_busy() or id<0 or id>=crowd.actors.size() or not is_instance_valid(crowd.actors[id]) or not crowd.actors[id].visible:
		return false
	var a:=crowd.invitation_agent(id)
	var own_hold: bool=pending and crowd.authority and str(a.get("life",{}).get("look_role",""))==crowd.role_key()
	if not Crowd.Invitation.available_state(a,own_hold):
		return false
	if crowd.authority and (Crowd.Events.reserved(crowd,id)):
		return false
	var point: Vector3=crowd.actors[id].position
	var player: Vector3=crowd.owner_game.athlete.position
	return point.distance_to(player)<=3.2 and Crowd.Life.training_zone(Crowd.District.zone_at(point)) and crowd.clear_view(point,player)

# A guest can check reservations from the existing checkpoint, including
# NPCs walking to a station (not yet included in occupied()). The host still
# authoritatively rechecks when the player accepts.
static func invitation_station_available(crowd: Crowd, ex: int,id: int,humans: Array) -> bool:
	if crowd.authority:
		return crowd.pick_station(ex,id,humans)>=0
	if crowd.invitation_busy():
		return false
	var kind: int=0 if Crowd.Train.uses_grip(ex) else ex
	var taken: Array=humans.duplicate()
	var cp: Array=crowd.owner_game.online_connection.npc_checkpoint
	for j in range(cp.size()):
		if j!=id and cp[j] is Dictionary:
			var station: int=int(cp[j].get("station",-1))
			if station>=0:
				taken.append(station)
	for station in range(Crowd.Layout.CENTERS.size()):
		if Crowd.Layout.station_type(station)==kind and not taken.has(station):
			return true
	return false

static func make_player_invitation(crowd: Crowd, last_id: int, humans: Array, bench_limit: float, front_ready: bool) -> Dictionary:
	if crowd.invitation_busy():
		return {}
	var roster: Array=crowd.profiles if crowd.authority else crowd.owner_game.online_connection.npc_profiles
	var best: Dictionary={}
	var repeat: Dictionary={}
	var distance:=3.2
	for id in range(mini(crowd.actors.size(),roster.size())):
		if not crowd.invitation_valid(id) or Crowd.Life.fatigue(roster[id])>45.0:
			continue
		var point: Vector3=crowd.actors[id].position
		var d:=point.distance_to(crowd.owner_game.athlete.position)
		if d>=distance and id!=last_id:
			continue
		var p: Dictionary=roster[id]
		var goal: Array=Crowd.Social.goal(p)
		var ex:=0
		var kg:=0.0
		if int(goal[0])==6 and bench_limit>=20.0:
			ex=6
			kg=maxf(20.0,floorf(minf(60.0,bench_limit)/2.5)*2.5)
		elif int(goal[0])==4 and front_ready:
			ex=4
		if not Crowd.Train.can_train(p,ex,kg) or not crowd.invitation_station_available(ex,id,humans):
			ex=0
			kg=0.0
		if not Crowd.Train.can_train(p,ex,kg) or not crowd.invitation_station_available(ex,id,humans):
			continue
		var candidate: Dictionary={"id":id,"name":Crowd.Origins.display_name(p,id),"ex":ex,"kg":kg,"shared":false}
		if id==last_id:
			repeat=candidate
		else:
			distance=d
			best=candidate
	# Avoid immediate repeats when possible, but do not permanently exclude
	# the only nearby resident after the multi-minute cooldown.
	return repeat if best.is_empty() else best

static func hold_player_invitation(crowd: Crowd, id: int) -> void:
	if not crowd.authority or not crowd.invitation_valid(id):
		return
	var a: Dictionary=crowd.agents[id]
	a.phase="social"
	a.social_kind="invite"
	a.social_time=0.0
	a.social_duration=Crowd.Invitation.ANSWER_TIME+1.0
	a.social_target=-1
	a.speed=0.0
	a.life.look_left=Crowd.Invitation.ANSWER_TIME+1.0
	a.life.look_role=crowd.role_key()
	# Only a neutral greeting is replicated to other clients; the actual offer is private.
	crowd.say(id,"Есть минутка?",3.0)

static func release_player_invitation(crowd: Crowd, id: int) -> void:
	if not crowd.authority or id<0 or id>=crowd.agents.size():
		return
	var a: Dictionary=crowd.agents[id]
	if str(a.social_kind)=="invite" and str(a.life.look_role)==crowd.role_key():
		Crowd.Invitation.clear_stale_hold(a)

static func world_duel_active(crowd: Crowd) -> bool:
	return str(crowd.world_duel.get("phase","")) in ["npc","exit","ready","player"]

static func duel_active(crowd: Crowd) -> bool:
	return str(crowd.duel.get("phase","")) in ["npc","exit","ready","player"]

static func start_duel(crowd: Crowd, i: int,ex: int,kg: float,humans: Array,shared: bool=false) -> String:
	if not crowd.authority:
		if not crowd.online or not crowd.owner_game.online_connection.ready_online or crowd.duel_pending>0.0 or crowd.duel_active():
			return "Соревнование сейчас недоступно."
		var data: Dictionary=crowd.conversation_data(i)
		if data.is_empty():
			return "Спортсмен недоступен."
		crowd.guest_duel={"id":i,"name":Crowd.Origins.display_name(data.profile,i),"ex":Rules.exercise(ex),"mode":ex,"kg":kg,"station":-1,"phase":"npc","npc_score":0.0,"player_score":0.0,"shared":shared,"role":crowd.role_key()}
		crowd.duel_pending=5.0
		if crowd.owner_game.online_connection.send({"type":"npc_duel_action","action":"request","id":i,"ex":ex,"kg":kg,"shared":shared})!=OK:
			crowd.guest_duel.clear()
			crowd.duel_pending=0.0
			return "Не удалось отправить вызов."
		return ""
	return crowd.start_world_duel(i,ex,kg,humans,shared,crowd.role_key())

static func start_world_duel(crowd: Crowd, i: int,ex: int,kg: float,humans: Array,shared: bool,participant: String) -> String:
	if not Rules.legal(ex,kg): return "Недопустимый вид или вес соревнования."
	if shared and ex not in [0,4,6]: return "Совместный подход недоступен для этой дисциплины."
	if not Series.calendar(crowd,ex,participant): return "Ты уже использовал попытку этого периода."
	var seeds:Array=Series.seeds(crowd,i) if ex in [Rules.WEEKLY,Rules.SEASON] else [i]
	if seeds.is_empty(): return "Для сетки нужны ещё два свободных спортсмена."
	var error:=start_leg(crowd,ex,kg,humans,shared,participant,0,seeds,[])
	if error.is_empty(): Series.calendar(crowd,ex,participant,true)
	return error

static func start_leg(crowd:Crowd, mode:int, kg:float, humans:Array, shared:bool, participant:String, leg:int, seeds:Array, rounds:Array) -> String:
	if Crowd.Meet.active(crowd):return "Сначала закончи турнир у стойки."
	if crowd.world_duel_active():return "Сначала закончи текущее соревнование."
	var i:=int(seeds[leg] if mode in [Rules.WEEKLY,Rules.SEASON] else seeds[0])
	var ex:=Rules.exercise(mode,leg)
	if i<0 or i>=crowd.agents.size() or bool(crowd.agents[i].get("population_absent",false)) or crowd.agents[i].get("away",false):
		return "Спортсмен сейчас недоступен."
	var a: Dictionary=crowd.agents[i]
	if not str(a.get("talk_role","")).is_empty() and str(a.talk_role)!=participant:
		return "У этого спортсмена уже есть приглашение."
	if Crowd.Events.reserved(crowd,i):
		return "Сейчас я участвую в районном соревновании."
	if str(a.phase) not in ["rest","walk","social"] or a.get("social_kind","")=="sit":
		return "Я сейчас в подходе. Давай после него!"
	var floor_event:=Crowd.Train.is_floor(ex)
	var mat:Variant=crowd.floor_training_point(i) if floor_event else null
	var id:=-1 if floor_event else crowd.pick_station(ex,i,humans)
	if (floor_event and mat==null) or (not floor_event and id<0):
		return "Подожди, пока освободится снаряд или мат."
	var destination:Vector3=mat if floor_event else Crowd.Layout.center(id)+Vector3(0,0,1.25)
	var points:=crowd.route(a.pos,destination)
	if points.is_empty() or Vector3(points[-1]).distance_to(destination)>0.08:
		return "Не могу добраться до снаряда."
	crowd.end_player_talk(i,participant)
	crowd.release_pair(i)
	a.social_kind=""
	a.life.observed=-1
	var series_key:String=crowd.world_duel.get("series_key","") if leg>0 else ""
	if series_key.is_empty():
		var serial:=int(crowd.agents[0].get("contest_serial",0))+1
		crowd.agents[0].contest_serial=serial
		series_key="%s:%s:%d"%[str(Crowd.Meet.scope(crowd)).left(16),participant,serial]
	crowd.world_duel={"id":i,"name":Crowd.Origins.display_name(crowd.profiles[i],i),"ex":ex,"kg":kg,"station":id,"phase":"npc","npc_score":0.0,"player_score":0.0,"shared":shared,"role":participant}
	var names:Array=[]
	for seed_id:int in seeds: names.append(Crowd.Origins.display_name(crowd.profiles[seed_id],seed_id))
	crowd.world_duel.merge({"series_key":series_key,"mode":mode,"leg":leg,"seeds":seeds,"seed_names":names,"rounds":rounds,"ready_in":Rules.COUNTDOWN,"confirmed":false})
	if floor_event: crowd.world_duel.mat=[destination.x,destination.y,destination.z]
	crowd.duel_lease=180.0
	a.ex=ex
	a.kg=kg
	a.grip=0
	a.intensity=3
	a.station=id
	a.path=points
	a.phase="walk"
	a.reps=0
	a.hold=0.0
	a.blend=0.0
	Crowd.Train.reset_set(a)
	a.life.record_before=crowd.record_value(crowd.profiles[i],a)
	a.challenge=true
	a.bad_unit=randf()<Crowd.Train.risk(crowd.profiles[i],a)
	# No planned repetition cap: stop on actual strength, form or grip failure.
	a.target=5 if shared and ex!=4 else (3 if shared else 100000)
	return ""

static func begin_duel_player(crowd: Crowd, station: int) -> bool:
	var current: Dictionary=crowd.duel
	if str(current.get("phase",""))!="ready" or float(current.get("ready_in",0.0))>0.0 or station!=int(current.get("station",-1)):
		return false
	if not crowd.authority:
		if crowd.owner_game.online_connection.send({"type":"npc_duel_action","action":"begin","station":station})!=OK:
			return false
		crowd.duel_pending=5.0
	current.phase="player"
	var game=crowd.owner_game
	if is_instance_valid(game) and "courtyard_audio" in game and is_instance_valid(game.courtyard_audio) and game.courtyard_audio.has_method("sport_event") and is_instance_valid(game.athlete):
		game.courtyard_audio.sport_event("crowd_start",game.athlete.global_position)
	return true

static func submit_duel_player(crowd: Crowd, ex: int,kg: float,grip: int,reps: int,hold: float) -> bool:
	if str(crowd.duel.get("phase",""))!="player":
		return false
	if not crowd.authority:
		if crowd.owner_game.online_connection.send({"type":"npc_duel_action","action":"submit","ex":ex,"kg":kg,"grip":grip,"reps":reps,"hold":hold})!=OK:
			return false
		crowd.guest_duel.confirmed=false # host reply alone finalizes result
		crowd.guest_duel.phase="player"
		crowd.duel_pending=5.0
		return true
	return crowd.submit_world_duel(ex,kg,grip,reps,hold)

static func submit_world_duel(crowd: Crowd, ex: int,kg: float,grip: int,reps: int,hold: float) -> bool:
	if str(crowd.world_duel.get("phase",""))!="player":
		return false
	if ex!=int(crowd.world_duel.ex) or not is_equal_approx(kg,float(crowd.world_duel.kg)) or (ex==0 and grip!=0):
		crowd.world_duel.phase="cancelled"
		crowd.world_duel.reason="Условия подхода изменились."
		return false
	crowd.world_duel.player_score=Rules.score(int(crowd.world_duel.get("mode",ex)),ex,reps,hold)
	Series.settle(crowd.world_duel)
	if not crowd.world_duel.get("shared",false):
		var witness:=Series.spectators(crowd,crowd.world_duel)
		if crowd.has_method("record_sport_event"):
			var d:=crowd.world_duel
			var result_for_npc:="draw" if is_equal_approx(d.npc_score,d.player_score) else ("win" if d.npc_score>d.player_score else "loss")
			crowd.call("record_sport_event",int(d.id),"contest_result",{"mode":int(d.get("mode",ex)),"exercise":ex,"npc_score":d.npc_score,"player_score":d.player_score,"outcome":result_for_npc,"final":not d.more,"spectator":witness,"event_key":str(d.get("series_key",""))+":"+str(d.rounds.size()),"role":str(d.role)})
	crowd.network_clock=crowd.NETWORK_INTERVAL
	var result: String="draw" if is_equal_approx(float(crowd.world_duel.player_score),float(crowd.world_duel.npc_score)) else ("win" if float(crowd.world_duel.player_score)>float(crowd.world_duel.npc_score) else "loss")
	crowd.say(int(crowd.world_duel.id),Crowd.Social.apply_event(crowd.profiles[int(crowd.world_duel.id)],str(crowd.world_duel.get("role",crowd.role_key())),"shared" if bool(crowd.world_duel.get("shared",false)) else result))
	return true

static func continue_world(crowd:Crowd, humans:Array) -> String:
	var d:=crowd.world_duel
	if d.get("phase")!="done" or not d.get("confirmed",false): return "Судья ещё не зафиксировал результат."
	var mode:=int(d.get("mode",d.ex))
	if d.get("more",false):
		return start_leg(crowd,mode,float(d.kg),humans,false,str(d.role),int(d.leg)+1,d.seeds,d.rounds)
	if mode in [Rules.WEEKLY,Rules.SEASON]: return "Одна сетка на период."
	return start_world_duel(crowd,int(d.id),mode,float(d.kg),humans,false,str(d.role))

static func continue_duel(crowd:Crowd, humans:Array) -> String:
	if crowd.authority: return continue_world(crowd,humans)
	if crowd.duel_pending>0.0: return "Ждём судью."
	if crowd.owner_game.online_connection.send({"type":"npc_duel_action","action":"next"})!=OK: return "Нет связи с судьёй."
	crowd.duel_pending=5.0
	return ""

static func cancel_duel(crowd: Crowd) -> void:
	if not crowd.duel_active():
		return
	if not crowd.authority:
		crowd.owner_game.online_connection.send({"type":"npc_duel_action","action":"cancel"})
		crowd.guest_duel.phase="cancelled"
		crowd.guest_duel.reason="Соревнование отменено."
		crowd.duel_pending=5.0
		return
	crowd.cancel_world_duel()

static func dismiss_duel(crowd: Crowd) -> void:
	if not crowd.authority:
		crowd.owner_game.online_connection.send({"type":"npc_duel_action","action":"dismiss"})
		crowd.guest_duel.clear()
		crowd.duel_pending=5.0
	elif not crowd.duel.is_empty():
		crowd.world_duel.clear()

static func cancel_world_duel(crowd: Crowd) -> void:
	if not crowd.world_duel_active():
		return
	var i := int(crowd.world_duel.id)
	var was_npc := str(crowd.world_duel.phase)=="npc"
	crowd.world_duel.phase="cancelled"
	crowd.world_duel.reason="Соревнование отменено."
	if was_npc and i>=0 and i<crowd.agents.size():
		var a: Dictionary=crowd.agents[i]
		a.challenge=false
		if str(a.phase)=="walk":
			a.phase="rest"
			a.station=-1
			a.speed=0.0
			a.timer=2.0
		elif str(a.phase) in ["mount","train"]:
			crowd.finish(i)
