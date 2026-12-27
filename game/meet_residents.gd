extends RefCounted
# One field of real residents per courtyard. The descriptor lives in the existing
# replicated/saved crowd checkpoint; it never creates an NPC or simulates a score.
const Layout=preload("res://station_layout.gd")
const Train=preload("res://npc_training.gd")
const Origins=preload("res://npc_origins.gd")
const Events=preload("res://district_events.gd")
const Series=preload("res://sport_series_rules.gd")
const LOADS:=[35.0,70.0,120.0]
const CLASS_RESERVE:=[1.24,1.53,1.88]
const LIVE_PHASES:=["walk","mount","train","failed","fall"]
const MAX_SCORE:=10000
const MAX_ID:=1000000000

static func integer(v:Variant,low:int,high:int)->bool:
	return (v is int or v is float) and is_finite(float(v)) and float(v)==floorf(float(v)) and float(v)>=low and float(v)<=high

static func rules(tier:int,ex:int,kg:float,player:int)->bool:
	return tier>=0 and tier<3 and ex in [0,6] and Layout.station_type(player)==ex and is_finite(kg) and kg==(0.0 if ex==0 else float(LOADS[tier]))

static func valid(raw:Variant,n:int)->bool:
	if not raw is Dictionary or not raw.get("scope") is String or raw.scope.is_empty() or raw.scope.length()>128:return false
	if not raw is Dictionary or not integer(raw.get("event_id"),1,MAX_ID) or not raw.get("active") is bool:return false
	var series:bool=raw.get("mode","")=="series_v1"
	if not integer(raw.get("tier"),0,2) or not integer(raw.get("ex"),0,21 if series else 6) or not integer(raw.get("player_station"),0,Layout.CENTERS.size()-1):return false
	var kg:Variant=raw.get("kg")
	if not (kg is float or kg is int):return false
	if series:
		if not integer(raw.get("series_id"),1,Series.MAX_EVENT) or not integer(raw.get("round"),0,2) or not raw.get("series_active") is bool:return false
		if int(raw.event_id)!=Series.heat_id(int(raw.series_id),int(raw.round)) or int(raw.ex) not in Series.POOLS[int(raw.tier)] or float(kg)!=Series.kg(int(raw.tier),int(raw.ex)) or Layout.station_type(int(raw.player_station))!=Layout.family(int(raw.ex)):return false
	elif not rules(raw.tier,raw.ex,float(kg),raw.player_station):return false
	if not raw.get("lanes") is Array or raw.lanes.is_empty() or raw.lanes.size()>3:return false
	var ids:Array=[];var stations:Array=[int(raw.player_station)]
	for row in raw.lanes:
		if not row is Dictionary or not integer(row.get("id"),0,n-1) or not integer(row.get("station"),0,Layout.CENTERS.size()-1):return false
		var raw_score:Variant=row.get("score")
		if series:
			if not row.get("attempted") is bool:return false
			if not (raw_score is int or raw_score is float) or not is_finite(float(raw_score)) or float(raw_score)<0. or float(raw_score)>Series.MAX_SCORE:return false
		elif not integer(raw_score,0,MAX_SCORE):return false
		if not row.get("done") is bool:return false
		if int(row.id) in ids or int(row.station) in stations or Layout.station_type(int(row.station))!=(Layout.family(int(raw.ex)) if series else int(raw.ex)):return false
		ids.append(int(row.id));stations.append(int(row.station))
	return true

static func state(c:Node)->Dictionary:
	if c.agents.is_empty():return {}
	return c.agents[0].get("meet_field",{})

static func scope(c:Node)->String:
	if is_instance_valid(c.owner_game) and c.owner_game.has_method("competition_scope"):
		return str(c.owner_game.competition_scope())
	# Isolated test worlds and pre-integration local games.
	return "" if c.online else "solo"

static func sync_scope(c:Node)->void:
	var f:=state(c)
	if f.is_empty():return
	var current:=scope(c)
	# No world identity yet during a network handshake: don't discard the lease.
	if not current.is_empty() and f.get("scope","")!=current:
		# The roster file is shared by offline slots. Only detach the foreign
		# scoreboard: active repetitions, paths, positions, progression survive.
		c.agents[0].erase("meet_field")

static func active(c:Node)->bool:
	var f:=state(c)
	return bool(f.get("active",false)) or (not c.online and f.get("mode","")=="series_v1" and bool(f.get("series_active",false)))

static func protected(c:Node,id:int)->bool:
	var field:=state(c)
	var lease:bool=not c.online and field.get("mode","")=="series_v1" and bool(field.get("series_active",false))
	if not field.get("active",false) and not lease:return false
	for lane in field.lanes:
		if int(lane.id)==id and (lease or not lane.done):return true
	return false

static func series_waiting(c:Node,id:int)->bool:
	var f:=state(c)
	if c.online or f.get("mode","")!="series_v1" or not bool(f.get("series_active",false)):return false
	for lane in f.lanes:
		if int(lane.id)==id:return bool(lane.done) or not bool(f.active)
	return false

static func measure(a:Dictionary,f:Dictionary)->float:
	if f.get("mode","")=="series_v1":return Series.score(int(f.ex),int(a.get("reps",0)),float(a.get("hold",0.)))
	return float(clampi(int(a.get("reps",0)),0,MAX_SCORE))

static func attempted(a:Dictionary,lane:Dictionary,f:Dictionary)->bool:
	return bool(lane.get("attempted",false)) or (live_match(a,lane,f) and (float(a.get("work_time",0.))>0. or int(a.get("reps",0))>0 or float(a.get("hold",0.))>0.))

static func live_match(a:Dictionary,lane:Dictionary,f:Dictionary)->bool:
	return int(a.get("station",-1))==int(lane.station) and int(a.get("ex",-1))==int(f.ex) and float(a.get("kg",-1.0))==float(f.kg) and int(a.get("grip",-1))==0 and a.get("phase","") in LIVE_PHASES and not a.get("population_absent",false)

static func finalize(c:Node,id:int)->void:
	var f:=state(c)
	if not f.get("active",false):return
	for lane in f.lanes:
		if int(lane.id)!=id or lane.done:continue
		var a:Dictionary=c.agents[id]
		var measured:float=measure(a,f) if live_match(a,lane,f) else float(lane.score)
		lane.score=measured if f.get("mode","")=="series_v1" else int(measured)
		if f.get("mode","")=="series_v1":lane.attempted=attempted(a,lane,f)
		lane.done=true
		c.network_clock=c.NETWORK_INTERVAL
		return

static func scores(rows:Array,profiles:Array,event_id:int,validated:bool=false,expected_scope:String="")->Array:
	if rows.is_empty() or not rows[0] is Dictionary or profiles.size()!=rows.size():return []
	var raw:Variant=rows[0].get("meet_field")
	if not raw is Dictionary or (not validated and not valid(raw,rows.size())) or int(raw.get("event_id",-1))!=event_id:return []
	if not expected_scope.is_empty() and raw.get("scope","")!=expected_scope:return []
	var out:Array=[]
	for lane in raw.lanes:
		var id:int=lane.id
		if not rows[id] is Dictionary or not profiles[id] is Dictionary:return []
		var a:Dictionary=rows[id]
		var live:bool=raw.active and not lane.done and live_match(a,lane,raw)
		var count:float=measure(a,raw) if live else float(lane.score)
		var result:Dictionary={"id":id,"name":Origins.display_name(profiles[id],id),"station":int(lane.station),"score":count if raw.get("mode","")=="series_v1" else int(count),"done":not live}
		if raw.get("mode","")=="series_v1":result["attempted"]=attempted(a,lane,raw)
		out.append(result)
	return out

static func start(c:Node,event_id:int,tier:int,ex:int,kg:float,player_station:int,series_id:int=0,round_index:int=-1,wanted:Array=[],cards:Array=[])->bool:
	var multi:=series_id>0
	if not c.authority or not c.navigation_ready or c.agents.is_empty() or c.agents.size()!=c.profiles.size() or event_id<=0 or event_id>MAX_ID:return false
	if multi:
		if c.online or tier<0 or tier>2 or round_index<0 or round_index>=3 or series_id>Series.MAX_EVENT or event_id!=Series.heat_id(series_id,round_index) or Series.clean_cards(cards,tier).is_empty() or ex!=int(cards[round_index].exercise) or kg!=float(cards[round_index].kg) or Layout.station_type(player_station)!=Layout.family(ex):return false
		if round_index>0 and wanted.is_empty():return false
	elif not rules(tier,ex,kg,player_station):return false
	var current_scope:=scope(c)
	if current_scope.is_empty() or current_scope.length()>128:return false
	sync_scope(c)
	var prev:=state(c)
	if prev.get("event_id",0)==event_id:
		return prev.get("active",false) and int(prev.tier)==tier and int(prev.ex)==ex and float(prev.kg)==kg and int(prev.player_station)==player_station
	var continuing:bool=multi and prev.get("mode","")=="series_v1" and int(prev.get("series_id",0))==series_id and bool(prev.get("series_active",false))
	if prev.get("active",false) or event_id<int(prev.get("event_id",0)) or c.world_duel_active() or (active(c) and not continuing):return false
	if multi and continuing:
		var retained:Array=[]
		for lane in prev.lanes:retained.append(int(lane.id))
		if wanted!=retained:return false
	var used:Array=[]
	var game:Node=c.owner_game
	if is_instance_valid(game):
		if game.has_method("remote_occupied_stations"):used=game.remote_occupied_stations()
		if "mounted" in game and game.mounted and game.station_id>=0:used.append(game.station_id)
	for a in c.agents:
		if int(a.station)>=0 and not a.get("population_absent",false):used.append(int(a.station))
	if player_station in used:return false
	used.append(player_station)
	var candidates:Array=[]
	for i in range(c.agents.size()):
		var a:Dictionary=c.agents[i]
		var p:Dictionary=c.profiles[i]
		if multi and not wanted.is_empty() and not wanted.has(i):continue
		if a.phase not in ["rest","social","social_walk"] or (a.phase!="rest" and a.social_kind not in ["lookaround","stroll","breathe"]):continue
		if a.get("away",false) or a.get("population_absent",false) or (c.protected_resident(i) and not (continuing and wanted.has(i))) or int(a.station)>=0 or int(a.seat)>=0 or int(a.get("party_id",0))>0 or a.get("challenge",false):continue
		if float(a.life.look_left)>0.0 or a.social_kind=="invite" or Events.reserved(c,i) or not Train.can_train(p,ex,kg):continue
		if multi and wanted.is_empty():
			var rested:=p.duplicate(true);rested.fatigue=[0.,0.,0.,0.,0.,0.];rested.grip_fatigue=0.;rested.power_fatigue=0.
			if not cards.all(func(spec):return Train.can_train(rested,int(spec.exercise),float(spec.kg))):continue
		# Strength/current fatigue only choose the entrants. Distance breaks close
		# ties; rankings always come from a completed movement, not this fit.
		var fit:=absf(Train.reserve(p,ex,kg)-float(CLASS_RESERVE[tier]))+Vector3(a.pos).distance_to(Layout.center(player_station))*.001
		candidates.append({"id":i,"fit":fit})
	if multi and not wanted.is_empty():
		candidates.sort_custom(func(x,y):return wanted.find(int(x.id))<wanted.find(int(y.id)))
	else:candidates.sort_custom(func(x,y):return int(x.id)<int(y.id) if x.fit==y.fit else x.fit<y.fit)
	var lanes:Array=[];var paths:Array=[]
	for entry in candidates:
		var i:int=entry.id
		var station:int=c.pick_station(ex,i,used,multi)
		if station<0:continue
		var approach:=Layout.center(station)+Vector3(0,0,1.25)
		var path:Array=c.route(c.agents[i].pos,approach)
		if path.is_empty() or Vector3(path[-1]).distance_to(approach)>.08:continue
		lanes.append({"id":i,"station":station,"score":0,"done":false})
		paths.append(path);used.append(station)
		var limit:int=2 if multi and cards.any(func(spec):return int(spec.exercise)==6) else 3
		if lanes.size()>=limit:break
	if lanes.is_empty() or (multi and not wanted.is_empty() and lanes.size()!=wanted.size()):return false
	var field:={"scope":current_scope,"event_id":event_id,"tier":tier,"ex":ex,"kg":kg,"player_station":player_station,"lanes":lanes,"active":true}
	if multi:
		field.merge({"mode":"series_v1","series_id":series_id,"round":round_index,"series_active":true})
		for lane in lanes:lane["attempted"]=false
	if not valid(field,c.agents.size()):return false
	# All routes, roster entries, IDs and equipment reservations passed before
	# taking anybody out of leisure. The existing crowd now walks/mounts/ticks.
	c.agents[0].meet_field=field
	for k in range(lanes.size()):
		begin_lane(c,lanes[k],field,paths[k])
	c.network_clock=c.NETWORK_INTERVAL
	return true

static func begin_lane(c:Node,lane:Dictionary,f:Dictionary,path:Array)->void:
	var i:int=int(lane.id);var a:Dictionary=c.agents[i];var p:Dictionary=c.profiles[i]
	var ex:int=int(f.ex);var kg:float=float(f.kg)
	c.release_pair(i)
	a.merge({"station":int(lane.station),"ex":ex,"kg":kg,"grip":0,"path":path,"phase":"walk","reps":0,"hold":0.0,"blend":0.0,"height":0.0,"speed":0.0,"air":-1.0,"intensity":3,"target":60,"seat":-1,"social_kind":"","social_target":-1,"challenge":false},true)
	a.life.look_left=0.0;a.life.observed=-1
	a.life.record_before=c.record_value(p,a)
	Train.reset_set(a);a.duration=Train.duration(p,ex,kg)
	a.effort_mode="failure"
	c.say(i,"Моя дорожка №%d. Иду на старт."%Layout.number(int(lane.station)),3.0)

# A blocked walk is not a workout attempt. Retry only the same registered
# NPC with **zero** score and no actual movement yet. A completed, failed or
# partial real workout can never be reset or repeated for the score.
static func retry_unstarted(c:Node,event_id:int)->bool:
	var f:=state(c)
	if c.online or not c.authority or not f.get("active",false) or f.get("mode","")!="series_v1" or int(f.event_id)!=event_id:return false
	var changed:=false
	for lane in f.lanes:
		if not lane.done or lane.attempted or float(lane.score)!=0.0:continue
		var id:int=int(lane.id);var a:Dictionary=c.agents[id]
		if a.phase!="rest" or int(a.station)>=0 or bool(a.get("away",false)) or bool(a.get("population_absent",false)) or not Train.can_train(c.profiles[id],int(f.ex),float(f.kg)):continue
		var used:Array=[int(f.player_station)]
		for other in f.lanes:
			if int(other.id)!=id:used.append(int(other.station))
		if is_instance_valid(c.owner_game) and c.owner_game.mounted and int(c.owner_game.station_id)>=0:used.append(int(c.owner_game.station_id))
		var station:int=c.pick_station(int(f.ex),id,used,true)
		if station<0:continue
		var target:=Layout.center(station)+Vector3(0,0,1.25)
		var path:Array=c.route(a.pos,target)
		if path.is_empty() or Vector3(path[-1]).distance_to(target)>.08:continue
		lane.station=station;lane.done=false
		begin_lane(c,lane,f,path);changed=true
	if changed:c.network_clock=c.NETWORK_INTERVAL
	return changed

static func close(c:Node,event_id:int,keep_series:bool=false)->void:
	var f:=state(c)
	if not c.authority or int(f.get("event_id",-1))!=event_id:return
	if not f.get("active",false):
		if f.get("mode","")=="series_v1" and not keep_series:f.series_active=false
		return
	for lane in f.lanes:
		if lane.done:continue
		var i:int=lane.id;var a:Dictionary=c.agents[i]
		finalize(c,i)
		# Release unstarted approaches. Never cut a mounted athlete's real set,
		# dismount or earned progression short when the scoreboard closes.
		if a.phase=="walk" and a.station==lane.station:c.abandon_walk(i)
	f.active=false
	if f.get("mode","")=="series_v1":f.series_active=keep_series
	c.network_clock=c.NETWORK_INTERVAL
