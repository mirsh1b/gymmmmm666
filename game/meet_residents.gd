extends RefCounted
# One field of real residents per courtyard. The descriptor lives in the existing
# replicated/saved crowd checkpoint; it never creates an NPC or simulates a score.
const Layout=preload("res://station_layout.gd")
const Train=preload("res://npc_training.gd")
const Origins=preload("res://npc_origins.gd")
const Events=preload("res://district_events.gd")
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
	if not integer(raw.get("tier"),0,2) or not integer(raw.get("ex"),0,6) or not integer(raw.get("player_station"),0,Layout.CENTERS.size()-1):return false
	var kg:Variant=raw.get("kg")
	if not (kg is float or kg is int) or not rules(raw.tier,raw.ex,float(kg),raw.player_station):return false
	if not raw.get("lanes") is Array or raw.lanes.is_empty() or raw.lanes.size()>3:return false
	var ids:Array=[];var stations:Array=[int(raw.player_station)]
	for row in raw.lanes:
		if not row is Dictionary or not integer(row.get("id"),0,n-1) or not integer(row.get("station"),0,Layout.CENTERS.size()-1):return false
		if not integer(row.get("score"),0,MAX_SCORE) or not row.get("done") is bool:return false
		if int(row.id) in ids or int(row.station) in stations or Layout.station_type(int(row.station))!=int(raw.ex):return false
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
	return bool(state(c).get("active",false))

static func protected(c:Node,id:int)->bool:
	var field:=state(c)
	if not field.get("active",false):return false
	for lane in field.lanes:
		if int(lane.id)==id and not lane.done:return true
	return false

static func live_match(a:Dictionary,lane:Dictionary,f:Dictionary)->bool:
	return int(a.get("station",-1))==int(lane.station) and int(a.get("ex",-1))==int(f.ex) and float(a.get("kg",-1.0))==float(f.kg) and int(a.get("grip",-1))==0 and a.get("phase","") in LIVE_PHASES and not a.get("population_absent",false)

static func finalize(c:Node,id:int)->void:
	var f:=state(c)
	if not f.get("active",false):return
	for lane in f.lanes:
		if int(lane.id)!=id or lane.done:continue
		var a:Dictionary=c.agents[id]
		lane.score=clampi(int(a.reps),0,MAX_SCORE) if live_match(a,lane,f) else int(lane.score)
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
		var count:int=clampi(int(a.get("reps",0)),0,MAX_SCORE) if live else int(lane.score)
		out.append({"id":id,"name":Origins.display_name(profiles[id],id),"station":int(lane.station),"score":count,"done":not live})
	return out

static func start(c:Node,event_id:int,tier:int,ex:int,kg:float,player_station:int)->bool:
	if not c.authority or not c.navigation_ready or c.agents.is_empty() or c.agents.size()!=c.profiles.size() or event_id<=0 or event_id>MAX_ID or not rules(tier,ex,kg,player_station):return false
	var current_scope:=scope(c)
	if current_scope.is_empty() or current_scope.length()>128:return false
	sync_scope(c)
	var prev:=state(c)
	if prev.get("event_id",0)==event_id:
		return prev.get("active",false) and int(prev.tier)==tier and int(prev.ex)==ex and float(prev.kg)==kg and int(prev.player_station)==player_station
	if prev.get("active",false) or event_id<int(prev.get("event_id",0)) or c.world_duel_active():return false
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
		if a.phase not in ["rest","social","social_walk"] or (a.phase!="rest" and a.social_kind not in ["lookaround","stroll","breathe"]):continue
		if a.get("away",false) or a.get("population_absent",false) or c.protected_resident(i) or int(a.station)>=0 or int(a.seat)>=0 or int(a.get("party_id",0))>0 or a.get("challenge",false):continue
		if float(a.life.look_left)>0.0 or a.social_kind=="invite" or Events.reserved(c,i) or not Train.can_train(p,ex,kg):continue
		# Strength/current fatigue only choose the entrants. Distance breaks close
		# ties; rankings always come from a completed movement, not this fit.
		var fit:=absf(Train.reserve(p,ex,kg)-float(CLASS_RESERVE[tier]))+Vector3(a.pos).distance_to(Layout.center(player_station))*.001
		candidates.append({"id":i,"fit":fit})
	candidates.sort_custom(func(x,y):return int(x.id)<int(y.id) if x.fit==y.fit else x.fit<y.fit)
	var lanes:Array=[];var paths:Array=[]
	for entry in candidates:
		var i:int=entry.id
		var station:int=c.pick_station(ex,i,used)
		if station<0:continue
		var approach:=Layout.center(station)+Vector3(0,0,1.25)
		var path:Array=c.route(c.agents[i].pos,approach)
		if path.is_empty() or Vector3(path[-1]).distance_to(approach)>.08:continue
		lanes.append({"id":i,"station":station,"score":0,"done":false})
		paths.append(path);used.append(station)
		if lanes.size()>=3:break
	if lanes.is_empty():return false
	var field:={"scope":current_scope,"event_id":event_id,"tier":tier,"ex":ex,"kg":kg,"player_station":player_station,"lanes":lanes,"active":true}
	if not valid(field,c.agents.size()):return false
	# All routes, roster entries, IDs and equipment reservations passed before
	# taking anybody out of leisure. The existing crowd now walks/mounts/ticks.
	c.agents[0].meet_field=field
	for k in range(lanes.size()):
		var i:int=lanes[k].id
		var a:Dictionary=c.agents[i];var p:Dictionary=c.profiles[i]
		c.release_pair(i)
		a.merge({"station":lanes[k].station,"ex":ex,"kg":kg,"grip":0,"path":paths[k],"phase":"walk","reps":0,"hold":0.0,"blend":0.0,"height":0.0,"speed":0.0,"air":-1.0,"intensity":3,"target":60,"seat":-1,"social_kind":"","social_target":-1,"challenge":false},true)
		a.life.look_left=0.0;a.life.observed=-1
		a.life.record_before=c.record_value(p,a)
		Train.reset_set(a)
		a.duration=Train.duration(p,ex,kg)
		a.effort_mode="failure" # the ordinary training simulator stops at real failure or its safety time
		c.say(i,"Моя дорожка №%d. Иду на старт."%Layout.number(lanes[k].station),3.0)
	c.network_clock=c.NETWORK_INTERVAL
	return true

static func close(c:Node,event_id:int)->void:
	var f:=state(c)
	if not c.authority or not f.get("active",false) or int(f.event_id)!=event_id:return
	for lane in f.lanes:
		if lane.done:continue
		var i:int=lane.id;var a:Dictionary=c.agents[i]
		finalize(c,i)
		# Release unstarted approaches. Never cut a mounted athlete's real set,
		# dismount or earned progression short when the scoreboard closes.
		if a.phase=="walk" and a.station==lane.station:c.abandon_walk(i)
	f.active=false
	c.network_clock=c.NETWORK_INTERVAL
