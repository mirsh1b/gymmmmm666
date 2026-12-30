extends RefCounted
## Advisory read-only field directions: no pathfinding, reservations or clocks of our own.
const Layout := preload("res://station_layout.gd")
const Venue := preload("res://district_map.gd")
const Progress := preload("res://progression.gd")
const Meet := preload("res://sport_meet.gd")
const Series := preload("res://sport_series.gd")
const Wallet := preload("res://economy.gd")
const ARROWS := ["↑","↗","→","↘","↓","↙","←","↖"]

static func bearing(origin:Vector3,target:Vector3,yaw:float)->Dictionary:
	# The same frame of reference as camera-relative WASD. Distance is a
	# straight horizontal measurement, not a promised navigable route.
	var delta:=Vector3(target.x-origin.x,0.0,target.z-origin.z)
	var distance:=delta.length()
	if distance<.1:return {"distance":distance,"arrow":"·"}
	var local:=delta.rotated(Vector3.UP,-yaw)
	var sector:=posmod(roundi(atan2(local.x,-local.z)/(PI/4.0)),8)
	return {"distance":distance,"arrow":ARROWS[sector]}

static func near_text(origin:Vector3,target:Vector3,yaw:float)->String:
	var b:=bearing(origin,target,yaw)
	return "%s %.0f м"%[str(b.arrow),float(b.distance)]

static func nearest_hang(origin:Vector3,yaw:float,occupied:Array,reserved:Array)->Dictionary:
	var chosen:=-1
	var best:=INF
	for sid in range(Layout.TYPES.size()):
		if Layout.station_type(sid)!=0 or occupied.has(sid) or reserved.has(sid):continue
		var p:=Layout.center(sid)
		var distance:=Vector2(p.x-origin.x,p.z-origin.z).length()
		if distance<best:
			chosen=sid;best=distance
	if chosen<0:return {"station":-1}
	var target:=Layout.center(chosen)
	var b:=bearing(origin,target,yaw)
	b.station=chosen
	b.target=target
	return b

static func station_name(sid:int)->String:
	var family:=Layout.station_type(sid)
	var name:String={0:"Турник",5:"Брусья",6:"Скамья",22:"Стойка",23:"Скотт",24:"Гантели",28:"Кольца"}.get(family,"Снаряд")
	return "%s №%d"%[name,Layout.number(sid)]

static func station_hint(sid:int,position:Vector3,yaw:float)->String:
	return (station_name(sid)+" [E]") if Layout.nearest(position)==sid else station_name(sid)+" "+near_text(position,Layout.center(sid),yaw)

static func time_seconds(value:float)->int:
	# Avoid displaying 121 s for a freshly assigned 120 s round due to
	# floating-point subtraction noise at the exact boundary.
	return maxi(0,ceili(value-1.e-7)) if is_finite(value) else 0

static func schedule_hint(event:Meet,position:Vector3,yaw:float,network:bool=false,synced:bool=true)->Dictionary:
	var series:=event is Series
	var mode:="3 дисциплины" if series else "1 раунд"
	var help:="Тренировочный 1×1 без денежных призов. "
	if series:
		help+="Турнир: один чистый подход в каждой из трёх дисциплин; для приза нужны все 3 положительных результата и реальные попытки соперников. "
	elif network:help+="В сети действует один зачётный раунд. "
	else:help+="Сохранённый одиночный раунд завершится по прежним правилам. "
	help+="Новички: места 1–3 — %d/%d/%d ₽; четвёртое место при зачтённом результате — 12 ₽."%Wallet.PURSES[0]
	if network and not synced:
		return {"text":"Турнир · синхронизация", "phase":"sync", "seconds":-1,"station":-1,"help":help}
	var board:="стойка [E]" if Venue.competition_at(position) else "стойка "+near_text(position,Venue.EVENT_ENTRY,yaw)
	var local:=event.local_time()
	var caption:="Турнир ("+mode+") · "
	if event.registered>=0 and not event.finalized:
		if local<Meet.REGISTRATION and (not series or not (event as Series).live()):
			var left:=time_seconds(Meet.REGISTRATION-local)
			return {"text":caption+"записан · старт %d с"%left,"phase":"registered","seconds":left,"station":-1,"help":help}
		var title:="Раунд %d/3"%((event as Series).round_index+1) if series else "Раунд турнира"
		var left:=time_seconds(float((event as Series).round_deadline)-event.clock) if series and (event as Series).round_deadline>=0.0 else (time_seconds(Meet.CYCLE-local) if not series else -1)
		if event.submitted:
			return {"text":title+" · результат принят, ждём", "phase":"submitted","seconds":left,"station":-1,"help":help}
		if event.station<0 or event.field.is_empty():
			var wait:=-1
			if series and (event as Series).wait_deadline>=0.0:wait=time_seconds(float((event as Series).wait_deadline)-event.clock)
			return {"text":title+" · ждём снаряд/соперников", "phase":"waiting","seconds":wait,"station":-1,"help":help}
		if not event.can_attempt():
			return {"text":title+" · ожидаем завершения попытки", "phase":"waiting", "seconds":left,"station":-1,"help":help}
		var assigned:=int(event.station)
		if Layout.station_type(assigned)<0:
			return {"text":title+" · ждём снаряд", "phase":"waiting","seconds":left,"station":-1,"help":help}
		return {"text":title+" · "+station_hint(assigned,position,yaw)+(" · %d с"%left if left>=0 else ""),"phase":"assigned","seconds":left,"station":assigned,"help":help}
	if not event.finalized and local<Meet.REGISTRATION:
		var left:=time_seconds(Meet.REGISTRATION-local)
		return {"text":caption+"запись %d с · "%left+board,"phase":"registration","seconds":left,"station":-1,"help":help}
	var next:=time_seconds(Meet.CYCLE-local)
	return {"text":caption+"следующий %d с · "%next+board,"phase":"next","seconds":next,"station":-1,"help":help}

static func describe(g:Node)->Dictionary:
	# Existing tasks and active training always win. Nothing here can accept a
	# task or competition, change a record, start a timer, or move an athlete.
	if not g.session_ready or g.returning_to_menu or g.mounted or g.dismounting or g.resting or g.bag_open or g.watch_id>=0 or g.death_time>0.0 or g.slip_time>0.0 or g.collision_fall_time>=0.0 or g.modal_ui_open():return {}
	if not g.economy.contract.is_empty() or not is_instance_valid(g.npc_crowd) or g.npc_crowd.duel_active() or not is_instance_valid(g.athlete) or not is_instance_valid(g.yard):return {}
	var position:Vector3=g.athlete.position
	var yaw:float=g.yard.rendered_yaw
	var network:bool=is_instance_valid(g.online_connection)
	var synced:bool=not network or (g.online_connection.ready_online and not g.online_connection.meet_key.is_empty() and g.online_connection.meet_key!="0" and g.economy.meet_scope==g.online_connection.meet_key)
	var schedule:=schedule_hint(g.sport_meet.meet,position,yaw,network,synced)
	var goal:="Следующие цели · Дневник [J]"
	var hang_station:=-1
	var target:=Vector3.INF
	if not g.practice_circuit.field_caption().is_empty():
		goal=g.practice_circuit.field_caption()
		if g.practice_circuit.guidance_active() and g.sport_meet.meet.registered>=0 and not g.sport_meet.meet.finalized:goal+=" · после турнира"
	elif Progress.best(g.records,9,0.0)<15.0:
		goal="Цель: вис 15 с"
		if g.sport_meet.meet.registered>=0 and not g.sport_meet.meet.finalized:
			goal+=" · после турнира"
		elif network and not g.online_connection.ready_online:
			goal+=" · ждём данные мира"
		else:
			var occupied:Array=g.all_occupied_stations()
			var reserved:Array=[]
			for sid in range(Layout.TYPES.size()):
				if Layout.station_type(sid)==0 and g.npc_crowd.meet_lane_reserved(sid):reserved.append(sid)
			var hint:=nearest_hang(position,yaw,occupied,reserved)
			hang_station=int(hint.station)
			if hang_station<0:goal+=" · свободных турников нет"
			else:
				target=hint.target
				goal+=" · "+station_hint(hang_station,position,yaw)
	elif Progress.best(g.records,1,0.0)<20.0:
		goal="Цель: 20 отжиманий · F на свободной площадке"
	return {"text":goal+"\n"+str(schedule.text),"tooltip":"Направление относительно камеры и расстояние по прямой, не маршрут. Турник свободен по текущим данным; его могут занять.\n"+str(schedule.help),"hang_station":hang_station,"hang_target":target,"tournament":schedule}

static func refresh(g:Node)->void:
	var guidance:=describe(g)
	# A generic invitation to a nearby 1×1 cannot be acted on from a
	# mounted station. Never hide an existing accepted assignment.
	g.contract_label.visible=not g.mounted or not g.economy.contract.is_empty()
	if guidance.is_empty():
		g.contract_label.text=g.economy.contract_text()
		g.contract_label.tooltip_text="" if not g.economy.contract.is_empty() else "Обычный спортивный 1×1 — без денежного приза."
		g.contract_label.mouse_filter=Control.MOUSE_FILTER_IGNORE
	else:
		g.contract_label.text=str(guidance.text)
		g.contract_label.tooltip_text=str(guidance.tooltip)
		g.contract_label.mouse_filter=Control.MOUSE_FILTER_PASS
