extends RefCounted
## Pure optional ordinary-resident itinerary. Existing controller/owner owns
## position, apparatus, actual clean units, profile writes and recovery.
## No second simulation, no rewards, no new wire pose or off-map presence.
const Origins = preload("res://npc_origins.gd")
const Balance = preload("res://training_balance.gd")
const Layout = preload("res://station_layout.gd")
const District = preload("res://district_map.gd")
const Plates = preload("res://plate_load.gd")
const Progress = preload("res://progression.gd")
const VERSION := 1
const MOD := 2147483647
const MAX_COUNTER := 1000000000
const MAX_RETRIES := 3
const STALL_SECONDS := 10.0
const ROUTE_PROGRESS_M := 0.30
const MAX_ROUTE_SECONDS := 180.0
const MIN_ROUTE_START := 0.18 # avoid counting a nearby already-present resident as a fresh trip
const MIN_ROUTE_MOTION := 0.04 # metres actually stepped by Navigation; not distance assigned at intent
const MAX_ROUTE_MOTION := 4.0 # a bounded witness, not a travel-distance statistic
const STAGES := ["idle","arrival_ready","arrival_route","warmup","work_ready","work_route","work_active","work_exit","recovery","leisure_ready","browse_route","browse"]
const WORK_STAGES := ["work_route","work_active","work_exit"]
const SOURCES := ["authored","progression","goal","support","other"]
const EFFORTS := ["easy","balanced","failure"]
const RESULTS := ["","credited","partial","zero","aborted","deferred"]
const KEYS := ["v","slot","owner_epoch","rng","session","serial","stage","quota","started","credited","retries","visited","route","zone","route_motion","work","controller_token","last_settled","last_result","route_watch"]
const WORK_KEYS := ["cursor","goal_cursor","authored","source","sets_before","attempts_before","ex","kg2","grip","station","target","intensity","effort","bad_unit"]

static func integer(raw: Variant, lo: int, hi: int) -> bool:
	return (raw is int or raw is float) and is_finite(float(raw)) and float(raw)==floorf(float(raw)) and float(raw)>=lo and float(raw)<=hi

static func finite(raw: Variant) -> bool:
	return (raw is int or raw is float) and is_finite(float(raw))

static func keys(raw: Dictionary, expected: Array) -> bool:
	if raw.size()!=expected.size(): return false
	for key in expected:
		if not raw.has(key): return false
	return true

static func fresh(slot: int, legacy_rng: Variant, epoch: int=-1) -> Dictionary:
	if slot<0 or slot>=30 or epoch!=-1: return {} # v1 is deliberately offline-only
	var seed_value: int=int(legacy_rng) if integer(legacy_rng,1,MOD-1) else (slot+1)*7919+113
	var rng:=maxi(1,(seed_value+(slot+1)*104729)%MOD)
	return {"v":VERSION,"slot":slot,"owner_epoch":epoch,"rng":rng,"session":0,"serial":0,"stage":"idle","quota":0,"started":0,"credited":0,"retries":0,"visited":false,"route":[],"zone":"","route_motion":0.0,"work":{},"controller_token":"","last_settled":0,"last_result":"","route_watch":[]}

static func roll(s: Dictionary) -> float:
	# Adapter only calls on a validated local state. No global scene RNG.
	s.rng=maxi(1,(int(s.rng)*48271)%MOD)
	return float(s.rng)/float(MOD)

static func range_int(s: Dictionary, lo: int, hi: int) -> int:
	return lo+mini(hi-lo,floori(roll(s)*float(hi-lo+1)))

static func range_float(s: Dictionary, lo: float, hi: float) -> float:
	return lerpf(lo,hi,roll(s))

static func plan_slot(p: Dictionary) -> Dictionary:
	var plan: Array=Origins.plan(p)
	if plan.is_empty() or not integer(p.get("cursor"),0,MAX_COUNTER-1) or not integer(p.get("goal_cursor"),0,MAX_COUNTER-1): return {}
	var cursor:=int(p.cursor)
	var ex: Variant=plan[cursor%plan.size()]
	if not integer(ex,0,Balance.EXERCISE_COUNT-1): return {}
	return {"cursor":cursor,"goal_cursor":int(p.goal_cursor),"authored":int(ex),"goal_due":(int(p.goal_cursor)+1)%3==0}

static func corresponding(authored: int, selected: int, source: String) -> bool:
	if source=="authored": return authored==selected
	if source!="progression": return false
	var authored_index:=Balance.FRONT_VARIANTS.find(authored)
	var selected_index:=Balance.FRONT_VARIANTS.find(selected)
	# Only an explicitly prescribed lower step in this same progression family.
	return authored_index>0 and selected_index>=0 and selected_index<authored_index

static func legal_load(ex: int, kg2: int) -> bool:
	if ex<0 or ex>=Balance.EXERCISE_COUNT or kg2<0 or kg2>1050: return false
	var kg:=float(kg2)*0.5
	if ex==6: return Plates.representable(kg)
	if ex>=22: return Progress.valid_new_load(ex,kg)
	return kg<=Balance.max_weight(ex) and kg2%5==0

static func spec(actual: Dictionary) -> Dictionary:
	if not integer(actual.get("ex"),0,Balance.EXERCISE_COUNT-1) or not finite(actual.get("kg")): return {}
	var ex:=int(actual.ex)
	var kg:float=float(actual.kg)
	if kg<0.0 or kg>525.0 or kg*2.0!=floorf(kg*2.0): return {}
	var kg2:=int(kg*2.0)
	if not legal_load(ex,kg2) or not integer(actual.get("grip"),0,2 if ex==0 else 0): return {}
	if not integer(actual.get("station"),-1,Layout.TYPES.size()-1): return {}
	var sid:=int(actual.station)
	if sid==-1:
		if not (ex==1 or ex in Balance.FLOOR_STATICS): return {}
	elif Layout.station_type(sid)!=Layout.family(ex): return {}
	if not integer(actual.get("target"),1,60) or not integer(actual.get("intensity"),0,3) or actual.get("effort_mode") not in EFFORTS or not actual.get("bad_unit") is bool: return {}
	return {"ex":ex,"kg2":kg2,"grip":int(actual.grip),"station":sid,"target":int(actual.target),"intensity":int(actual.intensity),"effort":str(actual.effort_mode),"bad_unit":actual.bad_unit}

static func same_work(work: Dictionary, actual: Dictionary) -> bool:
	var a:=spec(actual)
	if a.is_empty() or work.is_empty(): return false
	for key in a:
		if key!="bad_unit" and work.get(key)!=a[key]: return false # risk is redrawn on genuine later units
	return true

static func token(s: Dictionary) -> String:
	return "%d:%d:%d" % [int(s.slot),int(s.session),int(s.serial)]

static func begin_session(s: Dictionary, quota: int) -> bool:
	if s.stage!="idle" or quota<1 or quota>4 or int(s.session)>=MAX_COUNTER: return false
	s.session=int(s.session)+1
	s.stage="arrival_ready"
	s.quota=quota
	s.started=0
	s.credited=0
	s.retries=0
	s.visited=false
	s.route=[]
	s.zone=""
	s.route_motion=0.0
	s.route_watch=[]
	s.work={}
	s.controller_token=""
	s.last_result=""
	return true

static func point_ok(p: Vector3) -> bool:
	return District.contains_resident(p) and absf(p.y)<=0.05

static func route_matches(from: Vector3, goal: Vector3, points: Array, zone: String) -> bool:
	if not point_ok(from) or not point_ok(goal) or District.zone_at(goal)!=zone or points.is_empty() or points.size()>450: return false
	for raw in points:
		if not raw is Vector3 or not point_ok(raw): return false
	return Vector3(points[-1]).distance_to(goal)<=0.08

static func route_goal(s: Dictionary) -> Vector3:
	if s.route is Array and s.route.size()==3: return Vector3(float(s.route[0]),float(s.route[1]),float(s.route[2]))
	return Vector3.INF

static func remaining_path(from:Vector3, points:Array)->float:
	var length:=0.0
	var previous:=from
	for raw in points:
		var next:Vector3=raw
		length+=previous.distance_to(next)
		previous=next
	return length

static func _start_watch(s:Dictionary, remaining:float)->void:
	# [age, seconds without net route progress, best remaining, hard age].
	# A full length budget cannot be renewed by oscillation or an A* replan.
	s.route_watch=[0.0,0.0,remaining,clampf(16.0+remaining/0.55,24.0,MAX_ROUTE_SECONDS)]

static func route_timed_out(s:Dictionary, remaining:float, dt:float)->bool:
	if s.stage not in ["arrival_route","browse_route","work_route"] or not finite(remaining) or remaining<0.0 or not finite(dt) or dt<=0.0 or dt>0.25: return false
	if s.get("route_watch",[]).is_empty(): _start_watch(s,remaining) # legacy optional checkpoint
	var watch:Array=s.route_watch
	watch[0]=minf(MAX_ROUTE_SECONDS,float(watch[0])+dt)
	watch[1]=minf(STALL_SECONDS,float(watch[1])+dt)
	# Backtracking and traffic steering do not count as progress. Measuring
	# the remaining polyline, rather than direct endpoint distance, permits
	# a legal detour around a building or apparatus.
	if remaining<=float(watch[2])-ROUTE_PROGRESS_M:
		watch[2]=remaining
		watch[1]=0.0
	return remaining>0.035 and (float(watch[1])>=STALL_SECONDS or float(watch[0])>=float(watch[3]))

static func _set_route(s: Dictionary, goal: Vector3, zone: String) -> void:
	s.route=[goal.x,goal.y,goal.z]
	s.zone=zone
	s.route_motion=0.0

static func _clear_route(s: Dictionary) -> void:
	s.route=[]
	s.zone=""
	s.route_motion=0.0
	s.route_watch=[]

static func route_intent(s: Dictionary, kind: String, from: Vector3, goal: Vector3, points: Array, zone: String) -> bool:
	# Adapter supplies an exact actual Navigation.route result, never a guess.
	if kind=="arrival":
		if s.stage!="arrival_ready" or zone not in ["gym","workout"] or from.distance_to(goal)<=MIN_ROUTE_START: return false
	elif kind=="browse":
		if s.stage!="leisure_ready" or zone not in ["grocery","sports"] or District.shop_at(goal)!=zone or from.distance_to(goal)<=MIN_ROUTE_START: return false
	else: return false
	if not route_matches(from,goal,points,zone): return false
	_set_route(s,goal,zone)
	_start_watch(s,remaining_path(from,points))
	s.stage=kind+"_route"
	return true

static func route_endpoint(s: Dictionary, actual: Vector3) -> bool:
	return point_ok(actual) and District.zone_at(actual)==str(s.zone) and actual.distance_to(route_goal(s))<=0.08

static func route_motion(s: Dictionary, before: Vector3, after: Vector3, dt:float) -> bool:
	# Adapter observes before/after the existing Navigation.advance_path call;
	# no waypoint assignment, phase switch, crowd repair or save load counts.
	if s.stage not in ["arrival_route","browse_route"] or not point_ok(before) or not point_ok(after) or not is_finite(dt) or dt<=0.0 or dt>0.25: return false
	var moved:=before.distance_to(after)
	if not is_finite(moved) or moved>5.5*dt+0.001: return false
	s.route_motion=minf(MAX_ROUTE_MOTION,float(s.route_motion)+moved)
	return true

static func arrived(s: Dictionary, actual: Vector3) -> Dictionary:
	if s.stage not in ["arrival_route","browse_route"] or float(s.route_motion)<MIN_ROUTE_MOTION or not route_endpoint(s,actual): return {}
	if s.stage=="browse_route" and District.shop_at(actual)!=str(s.zone): return {}
	var visit:bool=s.stage=="arrival_route" and not bool(s.visited)
	if s.stage=="arrival_route":
		s.visited=true
		s.stage="warmup"
	else: s.stage="browse"
	s.retries=0
	s.route_watch=[]
	# Owner increments the existing visits field only on this one true result.
	return {"visit":visit,"stage":s.stage}

static func warmup_done(s: Dictionary) -> bool:
	# Invoked only after real ordinary social timer completion, not at route start.
	if s.stage!="warmup" or not s.visited: return false
	_clear_route(s)
	s.stage="work_ready"
	return true

static func blocked(s: Dictionary) -> bool:
	if s.stage not in ["arrival_ready","work_ready","leisure_ready"]: return false
	s.retries=mini(MAX_RETRIES,int(s.retries)+1)
	return int(s.retries)>=MAX_RETRIES

static func route_aborted(s: Dictionary) -> bool:
	if s.stage not in ["arrival_route","browse_route"]: return false
	s.stage="arrival_ready" if s.stage=="arrival_route" else "leisure_ready"
	_clear_route(s)
	s.last_result="aborted"
	blocked(s)
	return true

static func lock_work(s: Dictionary, p: Dictionary, source: String, actual: Dictionary, from: Vector3, goal: Vector3, points: Array) -> String:
	if s.stage!="work_ready" or not s.visited or int(s.started)>=int(s.quota) or int(s.serial)>=MAX_COUNTER or source not in SOURCES or actual.get("phase")!="walk": return ""
	var slot:=plan_slot(p)
	var a:=spec(actual)
	var zone:=District.zone_at(goal)
	if slot.is_empty() or a.is_empty() or zone not in ["gym","workout"] or not route_matches(from,goal,points,zone): return ""
	if not integer(p.get("sets"),0,MAX_COUNTER-1) or not actual.get("life") is Dictionary or not integer(actual.life.get("attempts"),0,MAX_COUNTER-1): return ""
	if source=="goal" and not slot.goal_due: return ""
	if source in ["authored","progression"] and not corresponding(int(slot.authored),int(a.ex),source): return ""
	var w:=a.duplicate(true)
	w.merge({"cursor":slot.cursor,"goal_cursor":slot.goal_cursor,"authored":slot.authored,"source":source,"sets_before":int(p.sets),"attempts_before":int(actual.life.attempts)},true)
	s.serial=int(s.serial)+1
	s.work=w
	s.controller_token=token(s)
	s.stage="work_route"
	_set_route(s,goal,zone)
	_start_watch(s,remaining_path(from,points))
	return s.controller_token

static func _bound(s: Dictionary, t: String, actual: Dictionary) -> bool:
	return not t.is_empty() and t==s.controller_token and t==token(s) and same_work(s.work,actual)

static func _baseline(work: Dictionary, p: Dictionary, actual: Dictionary) -> bool:
	return integer(p.get("sets"),int(work.sets_before),int(work.sets_before)) and actual.get("life") is Dictionary and integer(actual.life.get("attempts"),int(work.attempts_before),int(work.attempts_before))

static func work_started(s: Dictionary, t: String, p: Dictionary, actual: Dictionary) -> bool:
	# Canonical mount->train transition, not walk/mount/intent.
	if s.stage!="work_route" or actual.get("phase")!="train" or int(s.started)>=int(s.quota) or not _bound(s,t,actual) or not _baseline(s.work,p,actual): return false
	s.stage="work_active"
	s.started=int(s.started)+1
	s.retries=0
	s.route_watch=[]
	return true

static func work_aborted(s: Dictionary, t: String) -> bool:
	if s.stage!="work_route" or t.is_empty() or t!=s.controller_token: return false
	s.work={}
	s.controller_token=""
	s.stage="work_ready"
	s.last_result="aborted"
	_clear_route(s)
	# The original planning fallback receives one bounded attempt at the
	# retry ceiling; another unstarted abort must release this session.
	if int(s.retries)>=MAX_RETRIES: defer(s)
	else: blocked(s)
	return true

static func settle(s: Dictionary, t: String, p: Dictionary, actual: Dictionary) -> Dictionary:
	# Only ordinary canonical finish after actual controller adaptation.
	# Capture the actual observed fields before adaptation if it mutates them.
	if s.stage!="work_active" or actual.get("phase") not in ["train","failed","fall"] or not _bound(s,t,actual) or int(s.last_settled)>=int(s.serial) or not _baseline(s.work,p,actual): return {}
	if not integer(actual.get("reps"),0,100000) or not finite(actual.get("credited_hold")) or float(actual.credited_hold)<0 or not actual.get("failed") is bool: return {}
	var w:Dictionary=s.work
	var hold:bool=int(w.ex)==9 or int(w.ex) in Balance.STATICS
	var credit:bool=float(actual.credited_hold)>=2.0 if hold else int(actual.reps)>0
	var slot:=plan_slot(p)
	var same_cursor:bool=not slot.is_empty() and int(slot.cursor)==int(w.cursor) and int(slot.goal_cursor)==int(w.goal_cursor) and int(slot.authored)==int(w.authored)
	var next_cursor:bool=credit and same_cursor and corresponding(int(w.authored),int(w.ex),str(w.source))
	var next_goal:bool=credit and same_cursor
	if credit: s.credited=int(s.credited)+1
	s.last_settled=s.serial
	s.last_result="partial" if credit and actual.failed else ("credited" if credit else "zero")
	s.stage="work_exit"
	# Owner applies only these two exact guarded profile cursor updates, after
	# ordinary Train.apply_earned. Nothing here changes stats or currency.
	return {"credited":credit,"advance_cursor":next_cursor,"advance_goal":next_goal,"cursor_before":w.cursor,"goal_before":w.goal_cursor,"serial":s.serial,"result":s.last_result}

static func exited(s: Dictionary, t: String) -> bool:
	# Adapter confirms actual equipment exit (or unmounted floor set return).
	if s.stage!="work_exit" or t.is_empty() or t!=s.controller_token or int(s.last_settled)!=int(s.serial): return false
	s.work={}
	s.controller_token=""
	_clear_route(s)
	s.stage="leisure_ready" if int(s.started)>=int(s.quota) else "recovery"
	return true

static func recovered(s: Dictionary) -> bool:
	# Adapter observes existing rest timer/readiness; never resets fatigue.
	if s.stage!="recovery": return false
	s.stage="work_ready"
	return true

static func defer(s: Dictionary) -> bool:
	if s.stage not in ["arrival_ready","work_ready","recovery","leisure_ready"]: return false
	s.stage="leisure_ready"
	s.retries=0 # Optional leisure gets its own finite budget.
	s.last_result="deferred"
	_clear_route(s)
	return true

static func leisure_done(s: Dictionary) -> bool:
	# A finished actual social/browse activity (or bounded safe defer).
	if s.stage not in ["leisure_ready","browse"]: return false
	s.stage="idle"
	_clear_route(s)
	return true

static func reset_controller(s: Dictionary) -> void:
	# Called by the shared Train.reset_set for every mode. A real ordinary
	# assignment then installs a fresh token AFTER reset. Old modes don't.
	if s.get("v")==VERSION: s.controller_token=""

static func detach(s: Dictionary) -> void:
	# Optional observation lost/overwritten. Existing actual workout continues.
	# No receipt, no cursor or visit, no forced exit/ordinary adaptation.
	s.controller_token=""
	s.work={}
	_clear_route(s)
	s.stage="leisure_ready" if int(s.session)>0 and s.stage!="idle" else "idle"
	s.last_result="deferred"

static func _clean_work(raw: Variant) -> Dictionary:
	if not raw is Dictionary or not keys(raw,WORK_KEYS): return {}
	for name in ["cursor","goal_cursor","sets_before","attempts_before"]:
		if not integer(raw.get(name),0,MAX_COUNTER-1): return {}
	if not integer(raw.authored,0,Balance.EXERCISE_COUNT-1) or raw.source not in SOURCES or not integer(raw.kg2,0,1050): return {}
	var a:=spec({"ex":raw.ex,"kg":float(raw.kg2)*0.5,"grip":raw.grip,"station":raw.station,"target":raw.target,"intensity":raw.intensity,"effort_mode":raw.effort,"bad_unit":raw.bad_unit})
	if a.is_empty() or (raw.source in ["authored","progression"] and not corresponding(int(raw.authored),int(a.ex),str(raw.source))): return {}
	if raw.source=="goal" and (int(raw.goal_cursor)+1)%3!=0: return {}
	a.merge({"cursor":int(raw.cursor),"goal_cursor":int(raw.goal_cursor),"authored":int(raw.authored),"source":str(raw.source),"sets_before":int(raw.sets_before),"attempts_before":int(raw.attempts_before)},true)
	return a

static func clean(raw: Variant, slot: int) -> Dictionary:
	# Adapter restores only this optional field; malformed/unknown is dropped
	# without rejecting the existing roster or changing canonical earned work.
	if not raw is Dictionary or not (keys(raw,KEYS) or keys(raw,KEYS.slice(0,KEYS.size()-1))) or not integer(raw.v,VERSION,VERSION) or not integer(raw.slot,slot,slot) or slot<0 or slot>=30 or not integer(raw.owner_epoch,-1,-1): return {}
	if raw.stage not in STAGES or raw.last_result not in RESULTS or not raw.visited is bool or not raw.controller_token is String or raw.controller_token.length()>64 or not raw.zone is String or not raw.route is Array or not raw.work is Dictionary: return {}
	if not integer(raw.rng,1,MOD-1) or not integer(raw.session,0,MAX_COUNTER) or not integer(raw.serial,0,MAX_COUNTER) or not integer(raw.last_settled,0,int(raw.serial)): return {}
	if not integer(raw.quota,0,4) or not integer(raw.started,0,int(raw.quota)) or not integer(raw.credited,0,int(raw.started)) or not integer(raw.retries,0,MAX_RETRIES): return {}
	if not finite(raw.route_motion) or float(raw.route_motion)<0.0 or float(raw.route_motion)>MAX_ROUTE_MOTION: return {}
	var s:Dictionary=raw.duplicate(true)
	var watch:Variant=raw.get("route_watch",[])
	if not watch is Array or watch.size() not in [0,4]: return {}
	if not watch.is_empty():
		if raw.stage not in ["arrival_route","browse_route","work_route"]: return {}
		for value in watch:
			if not finite(value) or float(value)<0.0: return {}
		if float(watch[0])>MAX_ROUTE_SECONDS or float(watch[1])>STALL_SECONDS or float(watch[2])>100000.0 or float(watch[3])<24.0 or float(watch[3])>MAX_ROUTE_SECONDS: return {}
	s.route_watch=watch.duplicate()
	for name in ["v","slot","owner_epoch","rng","session","serial","last_settled","quota","started","credited","retries"]: s[name]=int(s[name])
	if s.session==0 and (s.stage!="idle" or s.quota!=0 or s.serial!=0 or s.visited): return {}
	if s.session>0 and s.quota<1: return {}
	if s.stage in ["arrival_ready","arrival_route"] and s.visited: return {}
	if s.stage in ["warmup","work_ready","work_route","work_active","work_exit","recovery"] and not s.visited: return {}
	if s.stage in (["arrival_route","warmup","browse_route","browse"]+WORK_STAGES):
		if raw.route.size()!=3: return {}
		for x in raw.route:
			if not finite(x): return {}
		var point:=route_goal(raw)
		if not point_ok(point) or District.zone_at(point)!=s.zone: return {}
		if s.stage in ["browse_route","browse"]:
			if s.zone not in ["grocery","sports"] or District.shop_at(point)!=s.zone: return {}
		elif s.zone not in ["gym","workout"]: return {}
		s.route=[point.x,point.y,point.z]
	elif not s.route.is_empty() or s.zone!="": return {}
	if s.stage in ["warmup","browse"] and float(s.route_motion)<MIN_ROUTE_MOTION: return {}
	if s.stage not in ["arrival_route","warmup","browse_route","browse"] and float(s.route_motion)!=0.0: return {}
	if s.stage in WORK_STAGES:
		s.work=_clean_work(raw.work)
		if s.work.is_empty() or s.serial<1 or s.controller_token!=token(s): return {}
		if s.stage=="work_exit":
			if s.last_settled!=s.serial or s.started<1: return {}
		elif s.last_settled>=s.serial: return {}
		if s.stage=="work_route" and s.started>=s.quota: return {}
		if s.stage=="work_active" and s.started<1: return {}
	elif not s.work.is_empty() or s.controller_token!="": return {}
	return s

static func restorable_work(s: Dictionary, p: Dictionary, actual: Dictionary) -> bool:
	# Offline restore only. New online itinerary is disabled; never rebind an
	# unknown/old owner. Call before old restore sanitizes challenge/duel flags.
	if s.stage not in WORK_STAGES or s.get("owner_epoch")!=-1 or not _bound(s,token(s),actual): return false
	if bool(actual.get("challenge",false)) or actual.get("resident_lesson") is Dictionary: return false
	var phase: String=str(actual.get("phase",""))
	if s.stage=="work_route" and phase not in ["walk","mount"]: return false
	if s.stage=="work_active" and phase not in ["train","failed","fall"]: return false
	if s.stage=="work_exit":
		# Ordinary finish already committed the cursor. Only physical exit
		# remains; never replay settlement on loading an exiting checkpoint.
		return phase=="exit" and int(s.last_settled)==int(s.serial) and actual.get("life") is Dictionary and integer(actual.life.get("attempts"),int(s.work.attempts_before)+1,int(s.work.attempts_before)+1) and integer(p.get("sets"),int(s.work.sets_before),int(s.work.sets_before)+1)
	var current:=plan_slot(p)
	return _baseline(s.work,p,actual) and not current.is_empty() and int(current.cursor)==int(s.work.cursor) and int(current.goal_cursor)==int(s.work.goal_cursor) and int(current.authored)==int(s.work.authored)
