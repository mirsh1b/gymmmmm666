extends RefCounted
## Ephemeral route observer for the optional weekly routine mode.
## Existing player walk/steering/MovementGuard remains the only movement authority.
## No input injection, positions, mount/occupancy, scores, records or saves are written.
const Stations=preload("res://station_layout.gd")
const District=preload("res://district_map.gd")
const Balance=preload("res://training_balance.gd")
const Program=preload("res://core/personal_training_program.gd")
const Steering=preload("res://locomotion_steering.gd")
const Athlete=preload("res://athlete.gd")
const Population=preload("res://district_population.gd")
const FLOOR=[1,14,15,16]
const FLOOR_PHASES=["walk","mount","train","exit","failed","fall"]
const APPROACH=[
	Vector3(0,0,1.25),Vector3(-.25,0,1.25),Vector3(.25,0,1.25),
	Vector3(0,0,1.45),Vector3(-.35,0,1.35),Vector3(.35,0,1.35),
	Vector3(-.55,0,.95),Vector3(.55,0,.95)
]
const ARRIVE_DISTANCE:=.18
const ARRIVE_SPEED:=.12
const WAYPOINT_DISTANCE:=.19
const STOP_DISTANCE:=.12
const STALL_SECONDS:=2.5
const STATIC_STEP:=.125
const MAX_CANDIDATES:=64
var path:Array[Vector3]=[]
var cursor:=0
var station:=-2 # -1 is the real F exercise, -2 is no route.
var target:=Vector3.ZERO
var exercise:=-1
var age:=0.
var deadline:=0.
var best_leg:=INF
var stall:=0.
var check_clock:=0.

func clear()->void:
	path.clear();cursor=0;station=-2;target=Vector3.ZERO;exercise=-1
	age=0.;deadline=0.;best_leg=INF;stall=0.;check_clock=0.
static func number(v:Variant)->bool:return (v is int or v is float) and is_finite(float(v))
static func decode_point(v:Variant)->Vector3:
	if v is Vector3 and v.is_finite():return v
	if v is Array and v.size()==3 and number(v[0]) and number(v[1]) and number(v[2]):return Vector3(float(v[0]),float(v[1]),float(v[2]))
	return Vector3(INF,INF,INF)
static func row_allowed(g:Node,row:Dictionary)->bool:
	for k in ["ex","kg","grip","target","sets"]:
		if not row.has(k):return false
	var raw:Dictionary={"ex":row.ex,"kg":row.kg,"grip":row.grip,"target":row.target,"sets":row.sets}
	if not Program.valid_row(raw):return false
	var ex:=int(row.ex);var kg:=float(row.kg)
	if not row.get("timed") is bool or bool(row.timed)!=(ex==9 or ex in Balance.STATICS):return false
	# Physical load eligibility is stricter than a valid saved prescription.
	# Follow the current game's existing weight_available mastery rule.
	if kg>0. and ex in [0,2,3,4] and (ex>=g.mastered.size() or not bool(g.mastered[ex])):return false
	return true

static func can_route(g:Node)->bool:
	if not is_instance_valid(g) or not g.session_ready or g.returning_to_menu or not is_instance_valid(g.athlete) or not is_instance_valid(g.npc_crowd):return false
	if g.mounted or g.dismounting or g.watch_id>=0 or g.death_time>0. or g.slip_time>0. or g.collision_fall_time>=0. or g.wardrobe_open or g.modal_ui_open() or g.pause_interface_active():return false
	if (is_instance_valid(g.load_workbench) and g.load_workbench.visible) or g.npc_crowd.duel_active() or g.sport_meet.locked() or g.sport_meet.meet.can_attempt():return false
	if is_instance_valid(g.online_connection) and (g.online_connection.reconnecting or not g.online_connection.ready_online):return false
	if not g.npc_crowd.authority and (not g.npc_crowd.online or not is_instance_valid(g.online_connection) or g.online_connection.npc_checkpoint.size()!=Population.COUNT):return false
	return true

static func station_free(g:Node,sid:int,ex:int)->bool:
	var family:=Stations.family(ex)
	if sid<0 or family<0 or Stations.station_type(sid)!=family:return false
	if g.all_occupied_stations().has(sid) or g.npc_crowd.meet_lane_reserved(sid) or approaching_resident(g,sid):return false
	if g.sport_meet.waiting_family()==family:return false
	var meet=g.sport_meet.meet
	if is_instance_valid(meet) and int(meet.registered)>=0 and not bool(meet.finalized) and int(meet.station)==sid:return false
	return true

# The manual E prompt intentionally permits a lane before an NPC mounts;
# auto instead yields a resident who has already planned that station.
# This is an observation only, never a station reservation by the player.
static func approaching_resident(g:Node,sid:int)->bool:
	var c=g.npc_crowd
	var rows:Array=[]
	if c.authority:rows=c.agents
	elif c.online and is_instance_valid(g.online_connection) and g.online_connection.ready_online:
		rows=g.online_connection.npc_checkpoint
	if rows.size()!=Population.COUNT:return true
	for raw in rows:
		if not raw is Dictionary or not number(raw.get("station")) or not raw.get("phase") is String:return true
		var candidate:=int(raw.station)
		var absent:Variant=raw.get("population_absent",false)
		if not absent is bool or candidate!=raw.station or candidate< -1 or candidate>=Stations.TYPES.size():return true
		if not absent and candidate==sid and raw.phase=="walk":return true
	return false

static func other_e_target(g:Node,p:Vector3)->bool:
	return p.distance_to(g.yard.locker_position+Vector3(0,0,-.65))<1.05 or not District.shop_at(p).is_empty() or District.competition_at(p)

static func precise_static(g:Node,a:Vector3,b:Vector3)->bool:
	if not a.is_finite() or not b.is_finite() or not District.contains_resident(a) or not District.contains_resident(b):return false
	var n:=maxi(1,ceili(a.distance_to(b)/STATIC_STEP))
	for i in range(1,n+1):
		var p:=a.lerp(b,float(i)/n)
		if g.walk_static_blocked(p) or g.yard.park.constrain(p).distance_squared_to(p)>.000001:return false
	return true

static func station_goal(g:Node,sid:int,p:Vector3)->bool:
	return p.is_finite() and District.contains_resident(p) and Stations.nearest(p)==sid and not other_e_target(g,p) and not g.walk_static_blocked(p) and not g.walk_blocked(p) and g.yard.park.constrain(p).distance_squared_to(p)<.000001

static func floor_claimed(g:Node,p:Vector3)->bool:
	var c=g.npc_crowd
	var net=g.online_connection
	var rows:Array=[]
	if c.authority:
		rows=c.agents
		if rows.size()!=Population.COUNT:return true
	elif c.online and is_instance_valid(net) and net.ready_online:
		rows=net.npc_checkpoint
		if rows.size()!=Population.COUNT:return true
	else:return true
	for raw in rows:
		if not raw is Dictionary:return true
		if not number(raw.get("station")) or not number(raw.get("ex")) or not raw.get("phase") is String or not raw.get("path") is Array:return true
		var sid:=int(raw.station);var ex:=int(raw.ex)
		var absent:Variant=raw.get("population_absent",false)
		if not absent is bool or sid!=raw.station or ex!=raw.ex or sid< -1 or sid>=Stations.TYPES.size() or ex<0 or ex>=34:return true
		var point:=decode_point(raw.get("pos"))
		if not point.is_finite():return true
		if absent or sid>=0 or ex not in FLOOR or str(raw.phase) not in FLOOR_PHASES:continue
		var walk_path:Array=raw.path
		if raw.phase=="walk" and not walk_path.is_empty():point=decode_point(walk_path[-1])
		elif str(raw.phase) in ["fall","exit"]:point=decode_point(raw.get("exit_from"))
		if not point.is_finite() or Vector2(point.x-p.x,point.z-p.z).length()<1.6:return true
	if is_instance_valid(net) and net.ready_online:
		for role in net.players:
			if role==net.role:continue
			var state:Variant=net.players[role]
			if not state is Array or state.size()!=19:return true
			if not number(state[4]) or not number(state[5]) or int(state[4])!=state[4] or int(state[5])!=state[5]:return true
			if int(state[4])==1 and int(state[5]) in FLOOR:
				var peer:=decode_point([state[0],state[1],state[2]])
				if not peer.is_finite() or Vector2(peer.x-p.x,peer.z-p.z).length()<1.6:return true
	return false

static func floor_goal(g:Node,p:Vector3)->bool:
	if not p.is_finite() or District.zone_at(p)!="workout" or not g.npc_crowd.floor_spot_allowed(p) or floor_claimed(g,p) or not g.floor_training_safe(p):return false
	# F reserves no numbered lane. Guard the real visible body space too,
	# including idle walkers: the closing-gap movement guard alone can allow
	# escape from an existing overlap, which is not a safe place to start F.
	for actor in g.npc_crowd.actors:
		if is_instance_valid(actor) and actor.visible and Vector2(actor.position.x-p.x,actor.position.z-p.z).length()<1.6:return false
	for peer in g.remote_players.values():
		if is_instance_valid(peer) and peer.visible and Vector2(peer.position.x-p.x,peer.position.z-p.z).length()<1.6:return false
	return true

static func route_to(g:Node,start:Vector3,goal:Vector3)->Array[Vector3]:
	var result:Array[Vector3]=[]
	if precise_static(g,start,goal):
		result.append(goal);return result
	var raw:Array=g.npc_crowd.route(start,goal)
	if raw.is_empty():return result
	var prior:=start
	for value in raw:
		if not value is Vector3 or not value.is_finite():return []
		var point:Vector3=value
		if point.distance_to(prior)<.02:continue
		if not precise_static(g,prior,point):return []
		result.append(point);prior=point
	if prior.distance_to(goal)>.015:
		if not precise_static(g,prior,goal):return []
		result.append(goal)
	elif result.is_empty():result.append(goal)
	else:
		var predecessor:Vector3=start if result.size()==1 else result[-2]
		if not precise_static(g,predecessor,goal):return []
		result[-1]=goal
	return result

static func distance_of(start:Vector3,points:Array[Vector3])->float:
	var total:=0.;var prior:=start
	for point in points:total+=prior.distance_to(point);prior=point
	return total

static func failure(message:String)->Dictionary:
	return {"ok":false,"station":-2,"target":Vector3.ZERO,"error":message}
static func excluded_floor(avoid:Array,p:Vector3)->bool:
	for v in avoid:
		if v is Vector3 and v.distance_to(p)<.30:return true
	return false

func plan(g:Node,row:Dictionary,avoid:Array=[])->Dictionary:
	clear()
	if not can_route(g):return failure("Тренировка сейчас недоступна.")
	if not row_allowed(g,row):return failure("Нельзя выставить нужное упражнение, хват или вес.")
	if manual_input(g):return failure("Ручное управление.")
	var start:Vector3=g.athlete.position
	if not District.contains_resident(start) or g.walk_static_blocked(start):return failure("Нет безопасного пути от текущей позиции.")
	g.npc_crowd.prepare_navigation()
	if not g.npc_crowd.navigation_ready:return failure("Маршрут площадки ещё не готов.")
	exercise=int(row.ex)
	var candidates:Array=[]
	var ordered_index:=0
	if exercise in FLOOR:
		for value in g.npc_crowd.training_spots:
			var p:=decode_point(value)
			if not excluded_floor(avoid,p) and floor_goal(g,p):
				candidates.append({"sid":-1,"point":p,"distance":start.distance_to(p),"order":ordered_index});ordered_index+=1
		if not excluded_floor(avoid,start) and floor_goal(g,start):
			candidates.append({"sid":-1,"point":start,"distance":0.,"order":ordered_index})
	else:
		for sid in Stations.TYPES.size():
			if avoid.has(sid) or not station_free(g,sid,exercise):continue
			if station_goal(g,sid,start):
				candidates.append({"sid":sid,"point":start,"distance":0.,"order":ordered_index});ordered_index+=1
			for offset in APPROACH:
				var p:Vector3=Stations.center(sid)+offset
				if station_goal(g,sid,p):
					candidates.append({"sid":sid,"point":p,"distance":start.distance_to(p),"order":ordered_index});ordered_index+=1
	candidates.sort_custom(func(a,b):
		if not is_equal_approx(float(a.distance),float(b.distance)):return float(a.distance)<float(b.distance)
		if int(a.sid)!=int(b.sid):return int(a.sid)<int(b.sid)
		return int(a.order)<int(b.order))
	var length:=INF
	for item in candidates.slice(0,MAX_CANDIDATES):
		if float(item.distance)>length+.0001:break
		var candidate:Vector3=item.point
		var candidate_path:=route_to(g,start,candidate)
		if candidate_path.is_empty():continue
		var candidate_length:=distance_of(start,candidate_path)
		if candidate_length<length-.0001:
			length=candidate_length;station=int(item.sid);target=candidate;path=candidate_path
	if station==-2:clear();return failure("Пока нет свободного доступного снаряда или площадки.")
	deadline=clampf(length/.55+12.,12.,110.)
	return {"ok":true,"station":station,"target":target,"error":"","path_length":length}

static func manual_input(g:Node)->bool:
	return Steering.read_axes().length_squared()>0. or Input.is_physical_key_pressed(KEY_SHIFT) or Input.is_physical_key_pressed(KEY_E) or Input.is_physical_key_pressed(KEY_F) or Input.is_physical_key_pressed(KEY_SPACE) or g.effort_touch or g.control_touch

func invalid(message:String)->Dictionary:
	return {"move":Vector2.ZERO,"arrived":false,"invalid":true,"error":message,"station":station,"target":target}
func output(move:Vector2,arrived:=false)->Dictionary:
	return {"move":move,"arrived":arrived,"invalid":false,"error":"","station":station,"target":target}
func intent(g:Node,dt:float)->Dictionary:
	if station==-2 or path.is_empty():return invalid("Маршрут не выбран.")
	if not can_route(g) or not is_finite(dt) or dt<=0. or dt>.25:return invalid("Автомаршрут остановлен.")
	if manual_input(g):return invalid("Ручное управление.")
	if station>=0 and not station_free(g,station,exercise):return invalid("Снаряд уже занят.")
	var pos:Vector3=g.athlete.position
	if not District.contains_resident(pos) or g.walk_static_blocked(pos):return invalid("Персонаж покинул безопасный проход.")
	age+=dt;check_clock+=dt
	if age>deadline:return invalid("Не удалось добраться до снаряда.")
	if check_clock>=.25:
		check_clock=0.
		if station==-1 and not floor_goal(g,target):return invalid("Площадка уже занята или небезопасна.")
		if station>=0 and not station_goal(g,station,target):return invalid("Подход к снаряду закрыт.")
	var d_final:=Vector2(pos.x-target.x,pos.z-target.z).length()
	if d_final<=ARRIVE_DISTANCE and g.net_walk_speed<=ARRIVE_SPEED and g.collision_recoil_velocity.length()<=ARRIVE_SPEED:
		if station>=0 and Stations.nearest(pos)==station and station_free(g,station,exercise) and not other_e_target(g,pos) and not g.locker_near() and g.station_open_for_training:
			return output(Vector2.ZERO,true)
		if station==-1 and floor_goal(g,pos):return output(Vector2.ZERO,true)
	# Move to the next safe segment only, never relocate the player node.
	while cursor<path.size()-1:
		var close:=pos.distance_to(path[cursor])
		if close>WAYPOINT_DISTANCE:break
		if not precise_static(g,pos,path[cursor+1]):
			if close<.08:return invalid("Проход перекрыт.")
			break
		cursor+=1;best_leg=INF;stall=0.
	var final_leg:=cursor==path.size()-1
	var delta:=path[cursor]-pos;var world:=Vector2(delta.x,delta.z);var distance:=world.length()
	if final_leg and distance<=STOP_DISTANCE:
		# Actual player inertia brakes through walk_step; don't emit E until
		# the character really stands at the correct prompt. If the exact
		# prompt still cannot be used after braking, bound the failed stop.
		if g.net_walk_speed<=ARRIVE_SPEED:
			stall+=dt
			if stall>STALL_SECONDS:return invalid("Подход достигнут, но занять его нельзя.")
		return output(Vector2.ZERO)
	if distance<.0001:return output(Vector2.ZERO)
	if distance+.015<best_leg:best_leg=distance;stall=0.
	else:stall+=dt
	if stall>STALL_SECONDS:return invalid("Путь перекрыт, выбираем другой подход.")
	var margin:=.075 if final_leg else .07
	var desired:=minf(Athlete.WALK_SPEED,sqrt(2.*2.8*maxf(.0,distance-margin)))
	var magnitude:=clampf(desired/Athlete.WALK_SPEED,.06,1.)
	return output(world.normalized()*magnitude)
