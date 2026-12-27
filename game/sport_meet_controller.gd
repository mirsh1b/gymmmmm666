extends RefCounted
const Meet=preload("res://sport_meet.gd")
const Series=preload("res://sport_series.gd")
const Rules=preload("res://sport_series_rules.gd")
const Venue=preload("res://district_map.gd")
const Layout=preload("res://station_layout.gd")
var meet:=Meet.new()
var game:Node
var announced:=""
var relay_retry:=0.0
var dirty:=false
var local_seed:=""
var legacy_until_boundary:=false
func setup(g:Node)->void:game=g
func restore(raw:Variant,seed_key:String,online:bool)->void:
	local_seed=seed_key;legacy_until_boundary=false
	# Existing in-progress single-round solo events finish under their saved
	# rules. Network careers stay on that established protocol.
	var legacy:bool=online or (raw is Dictionary and raw.get("series_version",0)!=1 and Rules.integer(raw.get("registered"),0,2))
	if legacy:
		meet=Meet.new();meet.restore(raw);legacy_until_boundary=not online
	else:
		var series:=Series.new();series.seed_key=seed_key;series.restore(raw);meet=series

func upgrade_at_boundary()->void:
	if not legacy_until_boundary:return
	var series:=Series.new();series.seed_key=local_seed;series.restore(meet.snapshot());meet=series;legacy_until_boundary=false

func at_board()->bool:
	return is_instance_valid(game) and game.session_ready and is_instance_valid(game.athlete) and Venue.competition_at(game.athlete.position) and not game.mounted and not game.dismounting
func data()->Dictionary:
	var x:=meet.display(game.records,at_board(),game.nickname)
	var family:int=Layout.family(meet.ex())
	var name:String="Скамья" if family==6 else ("Брусья" if family==5 else "Турник")
	x.station_name=name+" №%d"%Layout.number(meet.station) if meet.station>=0 else ("Снаряд назначается перед раундом" if meet is Series else "Снаряд назначается при регистрации")
	x.notice+=" Время указано в секундах игры."
	if not meet is Series and is_instance_valid(game.online_connection):x.notice+=" В сети действует одиночный раунд."
	if meet.registered>=0 and not meet.finalized:
		x.notice+=" Твой снаряд: %s."%x.station_name
		if meet.field.is_empty() and not meet is Series:x.notice+=" Ждём свободного соперника и снаряд: без участника победа не присуждается."
		if meet.entered and not meet.submitted:x.notice+=" Для фиксации результата заверши подход обычным способом."
	return x
# During the finite wait for a real local round, ordinary residents may
# finish an existing set or choose another apparatus. Do not let a fresh
# ordinary reservation continually steal the required free lanes.
func waiting_family()->int:
	if not is_instance_valid(game) or not meet is Series or is_instance_valid(game.online_connection):return -1
	var series:=meet as Series
	return Layout.family(series.ex()) if series.live() and series.station<0 else -1

func preferred_stations()->Array:
	var out:Array=[]
	for sid in Venue.EVENT_STATIONS["gym" if meet.is_gym() else "outdoor"]:
		if Layout.station_type(sid)==Layout.family(meet.ex()):out.append(sid)
	for sid in range(Layout.TYPES.size()):
		if Layout.station_type(sid)==Layout.family(meet.ex()) and not out.has(sid):out.append(sid)
	return out
func enrollment(tier:int)->bool:
	if not at_board() or game.npc_crowd.duel_active() or meet.registered>=0 or meet.local_time()>=Meet.REGISTRATION or not meet.can_join(tier,game.records):return false
	if meet is Series:
		var series:=meet as Series
		var previous:Dictionary=series.snapshot()
		if not series.enroll(tier,game.records,-1):return false
		if not game.save_game():
			series=Series.new();series.seed_key=local_seed;series.restore(previous);meet=series
			return false
		return true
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
func series_heat(series:Series)->bool:
	if game.mounted or game.dismounting or game.npc_crowd.duel_active():return false
	var c:Node=game.npc_crowd
	if not c.authority or c.online:return false
	var used:Array=game.all_occupied_stations().duplicate()
	for agent in c.agents:
		if int(agent.get("station",-1))>=0 and not agent.get("population_absent",false):used.append(int(agent.station))
	var wanted:Array=[]
	for who in series.roster:wanted.append(int(who.id))
	for sid in preferred_stations():
		if used.has(sid):continue
		if not c.start_meet_series_heat(series.heat_id(),series.registered,series.ex(),series.kg(),sid,series.event_id,series.round_index,wanted,series.plan):continue
		var rows:Array=c.meet_scores(series.heat_id())
		if not series.accept_field(sid,rows):
			c.end_meet_series_heat(series.heat_id(),false)
			return false
		c.persist();dirty=true
		announce("Раунд %d/3 · %s. %s."%[series.round_index+1,str(series.current().name),str(data().station_name)])
		return true
	return false

func abort_series(series:Series,reason:String)->void:
	var c:Node=game.npc_crowd
	var f:Dictionary=c.Meet.state(c)
	if f.get("mode","")=="series_v1" and int(f.get("series_id",0))==series.event_id:
		c.end_meet_series_heat(int(f.event_id),false);c.persist()
	series.close_series(game.economy,game.nickname,false);dirty=true
	announce(reason+" · приз не начислен.")

func tick_series(series:Series,dt:float)->void:
	var c:Node=game.npc_crowd
	# The slot result and resident checkpoint are separate crash-safe files.
	# Never keep a stale lease after the durable career advanced/closed.
	var old:Dictionary=c.Meet.state(c)
	if old.get("mode","")=="series_v1" and str(old.get("scope",""))==c.Meet.scope(c) and c.Meet.active(c):
		if series.registered<0 or series.finalized or int(old.get("series_id",0))!=series.event_id:
			c.end_meet_series_heat(int(old.event_id),false);c.persist()
		elif int(old.get("round",-1))<series.round_index and bool(old.get("active",false)):
			c.end_meet_series_heat(int(old.event_id),true);c.persist()
	if series.advance(dt,game.economy,game.nickname):
		dirty=true;announce("Открыта регистрация: три упражнения. Стойка соревнований у восточной аллеи.")
	if series.live():
		if series.station<0:
			if series.wait_deadline<0.:series.begin_wait();dirty=true
			relay_retry-=dt
			if relay_retry<=0.:
				relay_retry=2.;series_heat(series)
			if series.station<0 and series.clock>=series.wait_deadline:
				abort_series(series,"Нет доступного снаряда или тех же соперников")
		else:
			var rows:Array=c.meet_scores(series.heat_id())
			# Shared resident storage may belong to another solo slot. Don't
			# invent a replacement performance or repeat an already started heat.
			if rows.is_empty():
				abort_series(series,"Не восстановлен реальный раунд")
			else:
				series.observe(rows)
				var deadline:bool=series.clock>=series.round_deadline
				var pending_walk:bool=series.field.any(func(row):return bool(row.done) and not bool(row.attempted))
				if pending_walk and not deadline:
					relay_retry-=dt
					if relay_retry<=0.:
						relay_retry=2.
						if c.retry_meet_series_unstarted(series.heat_id()):
							series.observe(c.meet_scores(series.heat_id()));c.persist();dirty=true
				if deadline and not series.submitted and series.entered and game.mounted and game.active:
					series.record_result(game.station_id,game.exercise,game.mass,game.grip,game.reps,game.best_hold)
				if deadline and not series.submitted:
					abort_series(series,"Раунд пропущен")
				elif series.submitted and (deadline or (series.all_done() and not pending_walk)):
					var keep:bool=series.round_index+1<Rules.ROUND_COUNT
					c.end_meet_series_heat(series.heat_id(),keep)
					series.observe(c.meet_scores(series.heat_id()))
					if series.append_round(game.nickname):
						if keep:
							series.next_round();relay_retry=0.;announce("Раунд зачтён · готовим следующий из трёх.")
						else:
							series.close_series(game.economy,game.nickname,true)
							announce("Турнир: место %d · приз %d ₽."%[int(series.last.place),int(series.last.paid)])
						c.persist();dirty=true
					else:abort_series(series,"Не подтверждён результат раунда")
	if dirty and game.save_game():dirty=false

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
	if meet is Series and not is_instance_valid(net):
		tick_series(meet as Series,dt);return
	if is_instance_valid(net) and net.ready_online and not net.meet_key.is_empty() and net.meet_key!="0":
		var now:float=net.meet_now()
		if game.economy.meet_scope!=net.meet_key:
			meet=Meet.new();meet.clock=now;game.economy.set_meet_scope(net.meet_key)
		dt=maxf(0.0,now-meet.clock)
	elif game.economy.meet_scope!="solo":
		meet=Meet.new();game.economy.set_meet_scope("solo")
		meet.clock=float(game.economy.last_competition_id)*Meet.CYCLE
	var old_id:=meet.id();var prev:=meet.local_time()
	if meet.registered>=0 and not meet.finalized and c.has_method("meet_scores"):
		meet.observe(c.meet_scores(old_id))
		relay_retry-=dt
		if meet.field.is_empty() and relay_retry<=0:
			relay_retry=2.0;start_heat()
		if meet.settle(game.economy,game.nickname):
			stop_heat(old_id);dirty=true;announce("Соревнования: место %d · приз %d ₽. Таблица у стойки."%[int(meet.last.place),int(meet.last.paid)])
	# A live clean movement counts at the horn, without free repetitions for an unfinished phase.
	if meet.registered>=0 and meet.entered and not meet.submitted and meet.local_time()+dt>=Meet.CYCLE and game.mounted and game.active:
		meet.record_set(game.station_id,game.exercise,game.mass,game.grip,game.reps)
	if meet.advance(dt,game.economy,game.nickname):
		stop_heat(old_id);dirty=true;upgrade_at_boundary();announce("Открыта регистрация: %s. Стойка соревнований у восточной аллеи."%("три упражнения" if meet is Series else ("зал" if meet.is_gym() else "воркаут")))
	elif prev<Meet.REGISTRATION and meet.local_time()>=Meet.REGISTRATION and meet.registered>=0:
		announce("Твой старт! %s · один чистый подход."%str(data().station_name))
	if dirty and game.save_game():dirty=false
func mount_if_entered(sid:int)->bool:
	if meet.field.is_empty() or not meet.start_attempt(sid):return false
	if meet is Series and not game.save_game():
		meet.entered=false;return false
	game.exercise=meet.ex();game.mass=meet.kg();game.grip=0
	if meet.is_gym():
		game.bench_weight=game.mass;game.bench_stack=preload("res://plate_load.gd").for_weight(game.mass)
	game.mount_here();game.message="Раунд %d/3: один чистый подход."%(meet.round_index+1) if meet is Series else "Соревновательная попытка: один чистый подход.";game.save_game()
	return true
func finish(sid:int,movement:int,weight:float,grip:int,clean:int,hold:float=0.)->void:
	if meet is Series:
		if (meet as Series).record_result(sid,movement,weight,grip,clean,hold):dirty=true
	elif meet.record_set(sid,movement,weight,grip,clean):dirty=true
func locked()->bool:return meet.entered and not meet.submitted and not meet.finalized
