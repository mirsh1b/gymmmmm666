extends RefCounted
const Crowd = preload("res://npc_crowd.gd")

# Conversation reservation: only the world authority may stop a resident.
# Requests never grant rewards, and partial training uses the normal finish path.
static func talk_role_for(crowd: Crowd, id: int) -> String:
	if id<0 or id>=Crowd.COUNT:
		return ""
	if crowd.authority and id<crowd.agents.size():
		return str(crowd.agents[id].get("talk_role",""))
	if crowd.online and is_instance_valid(crowd.owner_game.online_connection) and crowd.owner_game.online_connection.npc_checkpoint.size()==Crowd.COUNT:
		return str(crowd.owner_game.online_connection.npc_checkpoint[id].get("talk_role",""))
	return ""

static func talk_ready(crowd: Crowd, id: int) -> bool:
	if crowd.talk_role_for(id)!=crowd.role_key():
		return false
	var a: Dictionary=crowd.agents[id] if crowd.authority else crowd.owner_game.online_connection.npc_checkpoint[id]
	return str(a.phase)=="social" and str(a.social_kind)=="player_chat"

static func talk_busy(crowd: Crowd, id: int) -> bool:
	return not crowd.talk_role_for(id).is_empty()

static func begin_player_talk(crowd: Crowd, id: int,role: String,point: Vector3) -> String:
	if Crowd.Meet.active(crowd):return "Сейчас идёт турнир. Личный вызов доступен после него."
	if not crowd.authority or id<0 or id>=crowd.agents.size():
		return "Спортсмен недоступен."
	var a: Dictionary=crowd.agents[id]
	if bool(a.away) or Vector3(a.pos).distance_to(point)>3.5:
		return "Подойди ближе к спортсмену."
	if str(a.phase) in ["mount","train","exit","failed","fall"] or float(a.get("collision_fall",-1.0))>=0.0:
		return "Спортсмен заканчивает подход. Вызови его после отдыха."
	if crowd.world_duel_active() and int(crowd.world_duel.id)==id:
		return "Соперник уже выступает. Дождись конца старта."
	if Crowd.Events.reserved(crowd,id):
		return "Спортсмен участвует в другом событии."
	if not str(a.get("talk_role","")).is_empty() and str(a.talk_role)!=role:
		return "Другой игрок уже выбирает дисциплину с этим спортсменом."
	for j in range(crowd.agents.size()):
		if j!=id and str(crowd.agents[j].get("talk_role",""))==role:
			crowd.end_player_talk(j,role)
	var first: bool=str(a.get("talk_role","")).is_empty()
	a.talk_role=role
	a.talk_lease=10.0
	if first:
		if str(a.social_kind) in ["chat","chat_wait"]:
			crowd.release_pair(id)
		a.life.look_left=0.0
		a.life.observed=-1
		a.speech_left=0.0
		crowd.enter_player_talk(id,point)
	return ""

static func enter_player_talk(crowd: Crowd, id: int,point: Vector3) -> void:
	var a: Dictionary=crowd.agents[id]
	preload("res://npc/neighborhood_rounds.gd").clear(a)
	a.station=-1
	a.path=[]
	a.phase="social"
	a.social_kind="player_chat"
	a.social_target=-1
	a.social_time=0.0
	a.social_duration=1000.0
	a.seat=-1
	a.speed=0.0
	a.air=-1.0
	a.blend=0.0
	a.fall=-1.0
	a.failed=false
	crowd.face_point(a,point,0.2)
	a.speech=""
	a.speech_left=0.0

static func end_player_talk(crowd: Crowd, id: int,role: String) -> void:
	if id<0 or id>=crowd.agents.size():
		return
	var a: Dictionary=crowd.agents[id]
	if str(a.get("talk_role",""))!=role or role.is_empty():
		return
	a.erase("talk_role")
	a.erase("talk_lease")
	if str(a.social_kind)=="player_chat":
		a.phase="rest"
		a.social_kind=""
		a.timer=2.0
		a.speed=0.0
		a.speech=""
		a.speech_left=0.0

static func player_talk_tick(crowd: Crowd, i: int,dt: float) -> bool:
	var a: Dictionary=crowd.agents[i]
	var role:=str(a.get("talk_role",""))
	if role.is_empty():
		return false
	a.talk_lease=maxf(0.0,float(a.get("talk_lease",0.0))-dt)
	if float(a.talk_lease)<=0.0 or not crowd.human_points.has(role):
		crowd.end_player_talk(i,role)
		return false
	var point: Vector3=crowd.human_points[role]
	if Vector3(a.pos).distance_to(point)>4.8:
		crowd.end_player_talk(i,role)
		return false
	if str(a.phase) in ["fall","failed","exit"]:
		return false
	if str(a.phase) in ["mount","train"]:
		crowd.end_player_talk(i,role)
		return false
	if str(a.social_kind)!="player_chat":
		crowd.enter_player_talk(i,point)
	Crowd.Train.recover(crowd.profiles[i],dt)
	a.social_time=fposmod(float(a.social_time)+dt,120.0)
	a.speech_left=maxf(0.0,float(a.speech_left)-dt)
	crowd.face_point(a,point,dt)
	return true

static func talk_action(crowd: Crowd, id: int,action: String) -> String:
	if id<0 or id>=Crowd.COUNT:
		return "Спортсмен недоступен."
	if crowd.authority:
		return crowd.apply_talk_action(id,crowd.role_key(),action,crowd.owner_game.athlete.position)
	if not crowd.online or not crowd.owner_game.online_connection.ready_online:
		return "Нет связи с районом."
	var error: Error=crowd.owner_game.online_connection.send({"type":"npc_talk_action","id":id,"action":action})
	return "" if error==OK else "Не удалось связаться с районом."

static func apply_talk_action(crowd: Crowd, id: int,role: String,action: String,point: Vector3,_legacy_line: String="") -> String:
	if id<0 or id>=crowd.agents.size():
		return "Спортсмен недоступен."
	var a: Dictionary=crowd.agents[id]
	match action:
		"begin":
			return crowd.begin_player_talk(id,role,point)
		"end":
			crowd.end_player_talk(id,role)
		"keep":
			if str(a.get("talk_role",""))==role and Vector3(a.pos).distance_to(point)<=4.8:
				a.talk_lease=10.0
			else:
				return "Приглашение больше не активно."
		_:
			return "Недоступное действие приглашения."
	return ""

static func say(crowd: Crowd, i: int,words: String,duration: float=4.5) -> void:
	if words.is_empty() or i<0 or i>=crowd.agents.size():
		return
	crowd.agents[i].speech=words
	crowd.agents[i].speech_left=duration

static func resolve_character_collision(crowd: Crowd, role: String,point: Vector3,id: int,attacker_mass: float,speed: float) -> void:
	if id<0 or id>=crowd.agents.size() or id>=crowd.profiles.size() or bool(crowd.agents[id].get("population_absent",false)) or not point.is_finite():
		return
	if not is_finite(attacker_mass) or not is_finite(speed) or speed<0.0 or speed>4.5:
		return
	var a: Dictionary=crowd.agents[id]
	var phase:=str(a.get("phase",""))
	if bool(a.get("away",false)) or crowd.talk_busy(id):
		return
	if phase in ["mount","train","exit","failed","fall"] or float(a.get("collision_fall",-1.0))>=0.0 or float(a.get("collision_cooldown",0.0))>0.0:
		return
	var target_position: Vector3=Vector3(a.pos)
	if point.distance_to(target_position)>2.0:
		return
	var direction:=target_position-point
	direction.y=0.0
	if direction.length_squared()<0.0001:
		direction=Vector3.FORWARD.rotated(Vector3.UP,float(a.yaw))
	direction=direction.normalized()
	var attacker_power: float=35.0
	if is_instance_valid(crowd.owner_game):
		if role==crowd.role_key():
			attacker_power=float(crowd.owner_game.explosive_power)
		elif crowd.online and is_instance_valid(crowd.owner_game.online_connection):
			var remote_motion: Dictionary=crowd.owner_game.online_connection.player_motion.get(role,{})
			var profile: Variant=remote_motion.get("profile",{})
			if profile is Dictionary:
				attacker_power=float(profile.get("power",35.0))
	var defender: Dictionary=crowd.profiles[id]
	var attacker_velocity:=direction*clampf(speed,0.0,4.5)
	var defender_direction:=Vector3.FORWARD.rotated(Vector3.UP,float(a.yaw))
	var defender_velocity:=defender_direction*clampf(float(a.get("speed",0.0)),0.0,4.0)
	var result: Dictionary=Crowd.CharacterCollision.resolve_motion(attacker_mass,attacker_power,Crowd.Train.mass(defender),float(defender.get("power",35.0)),attacker_velocity,defender_velocity,direction,1.0)
	var outcome:=str(result.get("result","block"))
	a.collision_cooldown=0.55 if outcome=="block" else 2.0
	if outcome=="block":
		var impulse:=float(result.get("defender_recoil",0.0))
		if impulse>0.0:
			var carried:=Vector3(a.get("collision_velocity",Vector3.ZERO))+direction*impulse
			a.collision_velocity=carried.limit_length(1.05)
			a.speed=maxf(0.0,float(a.speed)-impulse*0.18)
		if crowd.online:
			crowd.network_clock=Crowd.NETWORK_INTERVAL
		return
	if outcome!="defender_falls":
		return
	Crowd.Meet.finalize(crowd,id)
	a.collision_velocity=Vector3.ZERO
	a.phase="rest"
	a.station=-1
	a.path=[]
	a.social_kind=""
	a.social_target=-1
	a.speech=""
	a.speech_left=0.0
	a.speed=0.0
	a.air=-1.0
	a.blend=0.0
	a.timer=4.0
	a.collision_fall=0.0
	a.collision_direction=[direction.x,0.0,direction.z]
	a.collision_heavy=bool(result.get("heavy",false))
	if crowd.online:
		crowd.network_clock=Crowd.NETWORK_INTERVAL

static func event_for(crowd: Crowd, role: String,kind: String,point: Vector3,id: int=-1,ex: int=0,kg: float=0.0,grip: int=0,value: float=0.0) -> void:
	if not crowd.authority:
		return
	if kind=="collision":
		crowd.resolve_character_collision(role,point,id,kg,value)
		return
	# Only the three live social notifications may change attention or relationships.
	if kind not in ["hello","record","fall"]:
		return
	var nearest: int=-1
	var distance: float=5.0
	for i in range(crowd.agents.size()):
		if bool(crowd.agents[i].get("away",false)) or (id>=0 and i!=id) or crowd.talk_busy(i) or str(crowd.agents[i].social_kind) in ["chat","chat_wait"]:
			continue
		if kind in ["hello","record","fall"] and (not crowd.can_chat(i) or float(crowd.agents[i].social_cooldown)>0.0 or not crowd.clear_view(crowd.agents[i].pos,point)):
			continue
		var dist: float=Vector3(crowd.agents[i].pos).distance_to(point)
		if dist<distance:
			distance=dist
			nearest=i
	if nearest<0:
		return
	var a: Dictionary=crowd.agents[nearest]
	if float(a.social_cooldown)>0.0 and kind in ["hello","record","fall"]:
		return
	a.social_cooldown=12.0 if kind=="hello" else 6.0
	if str(a.phase) in ["rest","social","walk","social_walk"] and not bool(a.get("challenge",false)) and str(a.social_kind) not in ["sit","chat","chat_wait"]:
		a.life.look_left=7.0 if kind=="hello" else 3.0
		if str(a.phase)=="rest":
			a.timer=maxf(float(a.timer),float(a.life.look_left))
		a.life.look_role=role
	if kind=="record":Crowd.ResidentEvents.witness(crowd,nearest,role,ex,kg,grip,value)
	crowd.say(nearest,Crowd.Social.apply_event(crowd.profiles[nearest],role,kind,ex,kg,grip,value))

static func player_event(crowd: Crowd, kind: String,point: Vector3,id: int=-1,ex: int=0,kg: float=0.0,grip: int=0,value: float=0.0) -> void:
	if crowd.authority:
		crowd.event_for(crowd.role_key(),kind,point,id,ex,kg,grip,value)
	elif crowd.online:
		crowd.owner_game.online_connection.send({"type":"npc_social_event","kind":kind,"id":id,"ex":ex,"kg":kg,"grip":grip,"value":value})

# A dialogue reads the same authoritative roster that drives visible actors.
static func conversation_data(crowd: Crowd, id: int) -> Dictionary:
	if id<0 or id>=crowd.actors.size() or not is_instance_valid(crowd.actors[id]):
		return {}
	var roster: Array=crowd.profiles
	if crowd.online:
		if not is_instance_valid(crowd.owner_game.online_connection) or not crowd.owner_game.online_connection.ready_online:
			return {}
		if not crowd.authority:
			roster=crowd.owner_game.online_connection.npc_profiles
	if not crowd.valid_profiles(roster) or id>=roster.size():
		return {}
	var state: Array=crowd.actors[id].snapshot
	if state.size()!=19 or not crowd.actors[id].visible:
		return {}
	return {"id":id,"profile":roster[id],"state":state}

static func can_converse(crowd: Crowd, id: int,point: Vector3,radius: float=2.4) -> bool:
	# Range checks run every rendered frame; do not build contacts, sort or format dialogue text here.
	if id<0 or id>=crowd.actors.size() or not is_instance_valid(crowd.actors[id]):
		return false
	if not crowd.actors[id].visible or crowd.actors[id].snapshot.size()!=19 or crowd.actors[id].position.distance_squared_to(point)>radius*radius:
		return false
	var roster: Array=crowd.profiles
	if crowd.online:
		if not is_instance_valid(crowd.owner_game.online_connection) or not crowd.owner_game.online_connection.ready_online:
			return false
		if not crowd.authority:
			roster=crowd.owner_game.online_connection.npc_profiles
	if not crowd.valid_profiles(roster) or id>=roster.size():
		return false
	return true

static func nearest_conversation(crowd: Crowd, point: Vector3,radius: float=2.4) -> int:
	var nearest := -1
	var best := radius
	for id in range(crowd.actors.size()):
		if not is_instance_valid(crowd.actors[id]) or crowd.actors[id].snapshot.size()!=19 or not crowd.actors[id].visible or (crowd.talk_busy(id) and crowd.talk_role_for(id)!=crowd.role_key()):
			continue
		var distance: float=crowd.actors[id].position.distance_to(point)
		if distance<=best:
			nearest=id
			best=distance
	return nearest
