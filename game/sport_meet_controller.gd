extends RefCounted
const Meet=preload("res://sport_meet.gd")
const Venue=preload("res://district_map.gd")
const Layout=preload("res://station_layout.gd")
var meet:=Meet.new()
var game:Node
var announced:=""
var relay_retry:=0.0
var dirty:=false
func setup(g:Node)->void:game=g
func at_board()->bool:
	return is_instance_valid(game) and game.session_ready and is_instance_valid(game.athlete) and Venue.competition_at(game.athlete.position) and not game.mounted and not game.dismounting
func data()->Dictionary:
	var x:=meet.display(game.records,at_board(),game.nickname)
	x.station_name=("Скамья" if meet.is_gym() else "Турник")+" №%d"%Layout.number(meet.station) if meet.station>=0 else "Снаряд назначается при регистрации"
	x.notice+=" Время указано в секундах игры."
	if meet.registered>=0 and not meet.finalized:
		x.notice+=" Твой снаряд: %s."%x.station_name
		if meet.field.is_empty():x.notice+=" Ждём свободного соперника и снаряд: без участника победа не присуждается."
		if meet.entered and not meet.submitted:x.notice+=" Для фиксации результата заверши подход обычным способом."
	return x
func preferred_stations()->Array:
	var out:Array=[]
	for sid in Venue.EVENT_STATIONS["gym" if meet.is_gym() else "outdoor"]:
		if Layout.station_type(sid)==meet.ex():out.append(sid)
	for sid in range(Layout.TYPES.size()):
		if Layout.station_type(sid)==meet.ex() and not out.has(sid):out.append(sid)
	return out
func enrollment(tier:int)->bool:
	if not at_board() or game.npc_crowd.duel_active() or meet.registered>=0 or meet.local_time()>=Meet.REGISTRATION or not meet.can_join(tier,game.records):return false
	var used:Array=game.all_occupied_stations().duplicate()
	var c:Node=game.npc_crowd
	var rows:Array=c.agents if c.authority else (game.online_connection.npc_checkpoint if is_instance_valid(game.online_connection) else [])
	for a in rows:
		if int(a.get("station",-1))>=0:used.append(int(a.station))
	var st:=-1
	for sid in preferred_stations():
		if not used.has(sid):st=int(sid);break
	if st<0:return false
	if not meet.enroll(tier,game.records,st):return false
	if not game.save_game():
		meet.registered=-1;meet.station=-1;return false
	start_heat()
	return true
func start_heat()->void:
	if meet.registered<0 or meet.finalized or not game.npc_crowd.has_method("start_meet_heat"):return
	var c:Node=game.npc_crowd
	if c.authority:
		c.start_meet_heat(meet.id(),meet.registered,meet.ex(),meet.kg(),meet.station)
	elif is_instance_valid(game.online_connection) and game.online_connection.ready_online:
		game.online_connection.send({"type":"npc_meet_request","id":meet.id(),"tier":meet.registered,"exercise":meet.ex(),"kg":meet.kg(),"station":meet.station})
func stop_heat(id:int)->void:
	var c:Node=game.npc_crowd
	if is_instance_valid(c) and c.authority and c.has_method("end_meet_heat"):c.end_meet_heat(id)
func announce(msg:String)->void:
	game.toast=msg;game.toast_time=5.0
func sound_finish(result:Dictionary,station:int)->void:
	if not result.get("completed",false) or not is_instance_valid(game.courtyard_audio):return
	var winning:=false
	for row in result.get("standings",[]):
		if bool(row.get("player",false)):
			winning=int(result.get("place",0))==1 and float(row.get("score",0.0))>0
			break
	game.courtyard_audio.sport_event("victory" if winning else "crowd_finish",Layout.center(station) if station>=0 else Venue.EVENT_BOARD)

func tick(dt:float)->void:
	if not is_instance_valid(game.npc_crowd):return
	var c:Node=game.npc_crowd
	if is_instance_valid(game.online_connection) and game.online_connection.ready_online and c.authority and c.has_method("start_meet_heat"):
		for cmd in game.online_connection.npc_meet_requests:
			c.start_meet_heat(int(cmd.id),int(cmd.tier),int(cmd.exercise),float(cmd.kg),int(cmd.station))
		game.online_connection.npc_meet_requests.clear()
	# Pausing a local career pauses its event clock. A shared world keeps moving.
	if (not is_instance_valid(game.online_connection) or not game.online_connection.ready_online) and game.pause_interface_active():return
	var net=game.online_connection
	if is_instance_valid(net) and net.ready_online and not net.meet_key.is_empty() and net.meet_key!="0":
		var now:float=net.meet_now()
		if game.economy.meet_scope!=net.meet_key:
			meet=Meet.new();meet.clock=now;game.economy.set_meet_scope(net.meet_key)
		dt=maxf(0.0,now-meet.clock)
	elif game.economy.meet_scope!="solo":
		meet=Meet.new();game.economy.set_meet_scope("solo")
		meet.clock=float(game.economy.last_competition_id)*Meet.CYCLE
	var old_id:=meet.id();var prev:=meet.local_time()
	var was_final:=meet.finalized;var old_station:=meet.station
	if meet.registered>=0 and not meet.finalized and c.has_method("meet_scores"):
		meet.observe(c.meet_scores(old_id))
		relay_retry-=dt
		if meet.field.is_empty() and relay_retry<=0:
			relay_retry=2.0;start_heat()
		if meet.settle(game.economy,game.nickname):
			sound_finish(meet.last,old_station);was_final=true
			stop_heat(old_id);dirty=true;announce("Соревнования: место %d · приз %d ₽. Таблица у стойки."%[int(meet.last.place),int(meet.last.paid)])
	# A live clean movement counts at the horn, without free repetitions for an unfinished phase.
	if meet.registered>=0 and meet.entered and not meet.submitted and meet.local_time()+dt>=Meet.CYCLE and game.mounted and game.active:
		meet.record_set(game.station_id,game.exercise,game.mass,game.grip,game.reps)
	if meet.advance(dt,game.economy,game.nickname):
		if not was_final and int(meet.last.get("id",-1))==old_id:sound_finish(meet.last,old_station)
		stop_heat(old_id);dirty=true;announce("Открыта регистрация: %s. Стойка соревнований у восточной аллеи."%("зал" if meet.is_gym() else "воркаут"))
	elif prev<Meet.REGISTRATION and meet.local_time()>=Meet.REGISTRATION and meet.registered>=0:
		announce("Твой старт! %s · один чистый подход."%str(data().station_name))
	if dirty and game.save_game():dirty=false
func mount_if_entered(sid:int)->bool:
	if meet.field.is_empty() or not meet.start_attempt(sid):return false
	if is_instance_valid(game.courtyard_audio):game.courtyard_audio.sport_event("crowd_start",Layout.center(sid))
	game.exercise=meet.ex();game.mass=meet.kg();game.grip=0
	if meet.is_gym():
		game.bench_weight=game.mass;game.bench_stack=preload("res://plate_load.gd").for_weight(game.mass)
	game.mount_here();game.message="Соревновательная попытка: один чистый подход.";game.save_game()
	return true
func finish(sid:int,movement:int,weight:float,grip:int,clean:int)->void:
	if meet.record_set(sid,movement,weight,grip,clean):dirty=true
func locked()->bool:return meet.entered and not meet.submitted and not meet.finalized
