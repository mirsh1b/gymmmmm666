extends RefCounted
## Offline adapter to existing NPC route/pose/training authority.
const It=preload("res://npc/resident_itinerary.gd")
const Life=preload("res://npc_life.gd")
const Train=preload("res://npc_training.gd")
const Social=preload("res://npc_social.gd")
const Origins=preload("res://npc_origins.gd")
const District=preload("res://district_map.gd")
const Layout=preload("res://station_layout.gd")
const Balance=preload("res://training_balance.gd")
const Progress=preload("res://progression.gd")
const Meet=preload("res://meet_residents.gd")
const Events=preload("res://district_events.gd")
const ResidentEvents=preload("res://npc/resident_events.gd")

static func state(c,i:int)->Dictionary:
	if c.online or i<0 or i>=c.agents.size(): return {}
	var a:Dictionary=c.agents[i]
	var s:Variant=a.get("itinerary_v1")
	return s if s is Dictionary and s.get("v")==It.VERSION and s.get("owner_epoch")==-1 else {}

static func _special(c,i:int)->bool:
	var a:Dictionary=c.agents[i]
	return bool(a.get("population_absent",false)) or bool(a.get("challenge",false)) or Meet.protected(c,i) or Events.reserved(c,i) or (c.world_duel_active() and int(c.world_duel.get("id",-1))==i) or not str(a.get("talk_role","")).is_empty() or float(a.get("collision_fall",-1.0))>=0.0

static func _lesson_active(c,i:int)->bool:
	var lesson:Variant=c.agents[i].get("resident_lesson")
	return lesson is Dictionary and float(lesson.get("left",0))>0.0 and ResidentEvents.rookie(c.profiles[i],int(lesson.get("ex",-1)))

static func external(c,i:int)->bool:
	return _special(c,i) or c.agents[i].get("resident_lesson") is Dictionary

static func restore_raw(c,i:int,a:Dictionary,global_row:Dictionary)->void:
	# Before legacy checkpoint repair drops challenge/duel markers.
	if c.online:
		a.erase("itinerary_v1")
		return
	var s:=It.clean(a.get("itinerary_v1"),i)
	if s.is_empty():
		a.erase("itinerary_v1")
		return
	var special:=bool(a.get("challenge",false)) or a.get("resident_lesson") is Dictionary
	var duel:Variant=global_row.get("duel_state",{})
	if duel is Dictionary and int(duel.get("id",-1))==i and duel.get("phase","") not in ["","done","cancelled"]: special=true
	var meet:Variant=global_row.get("meet_field",{})
	if meet is Dictionary and (bool(meet.get("active",false)) or bool(meet.get("series_active",false))) and meet.get("lanes") is Array:
		for lane in meet.lanes:
			if lane is Dictionary and int(lane.get("id",-1))==i: special=true
	var event:Variant=global_row.get("district_event",{})
	if event is Dictionary and event.get("stage") not in ["idle","result"] and event.get("ids",[]) is Array and i in event.get("ids",[]): special=true
	if s.stage in It.WORK_STAGES and (special or not It.restorable_work(s,c.profiles[i],a)): It.detach(s)
	a.itinerary_v1=s

static func restore(c,i:int)->void:
	var a:Dictionary=c.agents[i]
	if c.online:
		a.erase("itinerary_v1")
		return
	var s:=It.clean(a.get("itinerary_v1"),i)
	if s.is_empty():
		a.erase("itinerary_v1")
		return
	if s.stage in It.WORK_STAGES and (external(c,i) or not It.restorable_work(s,c.profiles[i],a)):
		It.detach(s)
	a.itinerary_v1=s
	reconcile(c,i)

static func ensure(c,i:int)->Dictionary:
	var s:=state(c,i)
	var a:Dictionary=c.agents[i]
	if s.is_empty() and not c.online and a.phase=="rest" and not external(c,i):
		s=It.fresh(i,a.life.get("rng"))
		a.itinerary_v1=s
	return s

static func reconcile(c,i:int)->void:
	var s:=state(c,i)
	if s.is_empty(): return
	var a:Dictionary=c.agents[i]
	var phase:=str(a.phase)
	var kind:=str(a.get("social_kind",""))
	if s.stage not in ["idle","leisure_ready"] and external(c,i):
		It.detach(s)
		return
	match str(s.stage):
		"arrival_route","browse_route":
			var expected: String="warmup" if s.stage=="arrival_route" else "lookaround"
			if phase!="social_walk" or kind!=expected or not _path_end(s,a): It.route_aborted(s)
		"warmup":
			if phase!="social" or kind!="warmup" or not It.route_endpoint(s,a.pos): It.detach(s)
		"browse":
			if phase!="social" or kind!="lookaround" or not It.route_endpoint(s,a.pos): It.detach(s)
		"work_route","work_active","work_exit":
			var phase_ok:bool=(s.stage=="work_route" and phase in ["walk","mount"]) or (s.stage=="work_active" and phase in ["train","failed","fall"]) or (s.stage=="work_exit" and phase=="exit")
			if not phase_ok or str(s.controller_token)!=It.token(s):
				if s.stage=="work_route" and not str(s.controller_token).is_empty(): It.work_aborted(s,str(s.controller_token))
				else: It.detach(s)
			elif s.stage=="work_route" and phase=="walk" and not _path_end(s,a):
				# A replaced approach may still lead to valid old ordinary
				# work. Don't hijack that controller, but don't credit this intent.
				It.detach(s)

static func population_changed(c,i:int)->void:
	var s:=state(c,i)
	if not s.is_empty() and s.stage!="idle": It.detach(s)

static func _path_end(s:Dictionary,a:Dictionary)->bool:
	if a.path.is_empty(): return It.route_endpoint(s,a.pos)
	return a.path[-1] is Vector3 and It.route_endpoint(s,a.path[-1])

static func _exact_activity(c,i:int,s:Dictionary,kind:String,goal:Vector3,zone:String)->bool:
	var a:Dictionary=c.agents[i]
	if not c.navigation_ready or not is_instance_valid(c.owner_game): return false
	if c._path_blocked(goal) or c.court_clearance(i,goal,true)<0.76: return false
	var points:Array=c.route(a.pos,goal)
	if not It.route_intent(s,kind,a.pos,goal,points,zone): return false
	a.station=-1
	a.path=points
	a.phase="social_walk"
	a.social_kind="warmup" if kind=="arrival" else "lookaround"
	a.social_duration=Life.duration(str(a.social_kind),a.life,c.profiles[i])
	a.social_time=0.0
	a.speed=0.0
	return true

static func _warmup(c,i:int,s:Dictionary)->bool:
	var p:Dictionary=c.profiles[i]
	var slot:=It.plan_slot(p)
	if slot.is_empty(): return false
	var ex:int=slot.authored
	# All actual loaded iron has a gym family; all real floor, bar,
	# dip and ring stations are physically on the workout court.
	var zone: String="gym" if ex==6 or ex in range(22,28) else "workout"
	var center:Vector3=District.ANCHORS[zone]
	# Deterministic nearby stand points; never reserve the future apparatus.
	for n in range(9):
		var k:int=posmod(i*3+int(s.session)+int(s.retries)*4+n,9)
		var point:=center+Vector3((posmod(k,3)-1)*1.25,0,(floori(float(k)/3.)-1)*1.20)
		if District.zone_at(point)!=zone or c.floor_spot_index(point)>=0: continue
		if _exact_activity(c,i,s,"arrival",point,zone): return true
	return false

static func _browse(c,i:int,s:Dictionary)->bool:
	if posmod(i+int(s.session),3)!=0: return false
	var zone: String="grocery" if posmod(i+int(s.session)+int(s.retries),2)==0 else "sports"
	var center:Vector3=District.SHOP_POINTS[zone]
	for n in range(5):
		var point:=center+Vector3(0,0,float(posmod(i+n+int(s.retries)*2,5)-2)*0.46)
		if District.shop_at(point)!=zone: continue
		if _exact_activity(c,i,s,"browse",point,zone): return true
	return false

# null = caller performs existing ordinary leisure action, not legacy plan
# selection. A bool is handled. Call only at existing safe social boundary.
static func boundary(c,i:int,humans:Array)->Variant:
	if c.online or not c.authority: return null
	var a:Dictionary=c.agents[i]
	var p:Dictionary=c.profiles[i]
	# Detached old controller fixtures have no physical scenery/grid;
	# defer normally rather than inventing a route or touching its plan.
	if not c.navigation_ready or not is_instance_valid(c.owner_game):
		a.timer=3.0
		return false
	if _special(c,i):
		a.timer=2.0
		return false
	if a.get("resident_lesson") is Dictionary:
		# A valid lesson has its own existing controller/work class; an
		# expired/ineligible one may continue ordinary leisure until removal.
		if _lesson_active(c,i):
			c.begin_plan(i,humans)
			return true
		return null
	var s:=ensure(c,i)
	if s.is_empty(): return null
	var regular:=Life.training_regular(p)
	var home:=Life.home(p)
	var zone:=District.zone_at(a.pos)
	if s.stage=="idle":
		# Retain a saved in-progress leisure allowance from the old policy.
		# The existing real leisure/weather selection below consumes it.
		if regular and int(a.life.leisure_left)>0:
			a.life.leisure_left=maxi(0,int(a.life.leisure_left)-1)
			return null
		if not regular and zone!=home:
			if c.social_route(i,c.local_point(i,false),"stroll",2.0): return true
			a.timer=3.0
			return false
		var due:bool=(regular and (int(s.session)>0 or i%3==0 or int(a.rest_count)>0) and Life.fatigue(p)<48.0) or (not regular and float(a.life.training_left)<=0.0 and Life.fatigue(p)<35.0)
		if not due: return null
		if not It.begin_session(s,Life.quota(p,i)): return null
		a.life.attempts=0
	if s.stage=="arrival_ready":
		if int(s.retries)<It.MAX_RETRIES and _warmup(c,i,s): return true
		if It.blocked(s): It.defer(s)
		a.timer=It.range_float(s,3.0,7.0)
		return false
	if s.stage=="recovery":
		if Life.fatigue(p)>=48.0:
			a.timer=Life.rest_seconds(p,a.life)
			return false
		It.recovered(s)
	if s.stage=="work_ready":
		if Life.fatigue(p)>=48.0:
			a.timer=Life.rest_seconds(p,a.life)
			return false
		# Natural offline decisions never fall through the old planner. Its
		# explicit API remains for online, valid lessons and legacy fixtures.
		if c.talk_busy(i) or not plan(c,i,humans):
			a.timer=2.0
			return false
		return true
	if s.stage=="leisure_ready":
		if int(s.retries)<It.MAX_RETRIES and _browse(c,i,s): return true
		# Unreachable optional shopping is not a permanent diversion.
		# Normal local leisure still follows; no fabricated arrival.
		if int(s.retries)>=It.MAX_RETRIES: It.leisure_done(s)
		if not regular and zone!=home:
			if c.social_route(i,c.local_point(i,false),"stroll",2.0): return true
		return null
	# Interrupted/corrupt transient cannot fabricate a visit or work receipt.
	It.detach(s)
	return null

static func _candidate(list:Array,ex:int,source:String,kg:float=-1.0)->void:
	if ex<0 or ex>=Balance.EXERCISE_COUNT: return
	for item in list:
		if int(item.ex)==ex: return
	list.append({"ex":ex,"source":source,"kg":kg})

static func plan(c,i:int,humans:Array)->bool:
	var a:Dictionary=c.agents[i]
	var p:Dictionary=c.profiles[i]
	var s:=state(c,i)
	if not c.authority or not c.navigation_ready or not is_instance_valid(c.owner_game) or s.is_empty() or s.stage!="work_ready" or external(c,i): return false
	var slot:=It.plan_slot(p)
	if slot.is_empty():
		It.defer(s)
		a.timer=3.0
		return true
	var candidates:Array=[]
	if bool(slot.goal_due):
		var goal:Array=Social.goal(p)
		var ex:int=int(goal[0])
		var kg:float=float(goal[1])
		if Train.can_train(p,ex,kg) and (kg<=0.0 or Train.weight_unlocked(p,ex)):
			_candidate(candidates,ex,"goal",kg)
		else:
			var support:Array=Social.SUPPORT.get(ex,[ex,0,1])
			for item in support: _candidate(candidates,int(item),"support")
	var authored:int=int(slot.authored)
	var selected:=authored
	if authored in Balance.FRONT_VARIANTS:
		var index:=Balance.FRONT_VARIANTS.find(authored)
		while index>0 and (not Train.can_train(p,int(Balance.FRONT_VARIANTS[index]),0.0) or Progress.best(p.records,int(Balance.FRONT_VARIANTS[index-1]),0.0)<5.0): index-=1
		selected=int(Balance.FRONT_VARIANTS[index])
	_candidate(candidates,selected,"authored" if selected==authored else "progression")
	if int(s.retries)>=It.MAX_RETRIES:
		var deferred_candidates:=candidates.duplicate()
		candidates.clear()
		var plan_rows:Array=Origins.plan(p)
		for j in range(1,plan_rows.size()):
			_candidate(candidates,int(plan_rows[(int(slot.cursor)+j)%plan_rows.size()]),"other")
		for ex in [0,5,6]: _candidate(candidates,ex,"support")
		for candidate in deferred_candidates: _candidate(candidates,int(candidate.ex),str(candidate.source),float(candidate.kg))
	for candidate in candidates:
		var ex:int=candidate.ex
		if not Train.can_train(p,ex,Train.minimum_load(ex)): continue
		var sid:int=-1 if Train.is_floor(ex) else c.pick_station(ex,i,humans)
		if not Train.is_floor(ex) and sid<0: continue
		var floor_point:Variant=c.floor_training_point(i) if Train.is_floor(ex) else null
		if Train.is_floor(ex) and floor_point==null: continue
		var dest:Vector3=floor_point if Train.is_floor(ex) else Layout.center(sid)+Vector3(0,0,1.25)
		var points:Array=c.route(a.pos,dest)
		if not It.route_matches(a.pos,dest,points,District.zone_at(dest)): continue
		var effort:=Train.effort_mode(p,It.roll(s))
		var intensity:=Train.effort_intensity(p,effort,It.roll(s))
		var grip:=It.range_int(s,0,2) if ex==0 and int(p.style)!=0 else 0
		var kg:=Train.load_for(p,ex,intensity,grip)
		if float(candidate.kg)>=0.0 and Train.actual_load(ex,float(candidate.kg)) and Train.reserve(p,ex,float(candidate.kg),grip)>=1.05: kg=float(candidate.kg)
		if Train.reserve(p,ex,kg,grip)<(0.94 if intensity==3 else 1.05): continue
		var n:int
		if Train.is_hold(ex): n=It.range_int(s,6,14) if intensity==0 else (It.range_int(s,4,10) if intensity==1 else It.range_int(s,2,7))
		elif ex in [7,8]: n=1
		elif intensity==0: n=It.range_int(s,12,20)
		elif intensity==1: n=It.range_int(s,8,15) if int(p.style)==3 else It.range_int(s,6,12)
		elif intensity==2: n=It.range_int(s,3,6)
		else: n=It.range_int(s,1,3)
		if effort=="easy" and ex not in [7,8]: n=maxi(2,roundi(float(n)*0.55))
		var actual:Dictionary={"phase":"walk","ex":ex,"kg":kg,"grip":grip,"intensity":intensity,"station":sid,"target":n,"effort_mode":effort,"life":a.life}
		actual.bad_unit=It.roll(s)<Train.risk(p,actual)
		# Check the complete intent before touching the real actor. Shared
		# reset uses the NEW exercise and erases the token; install only this
		# just-validated ordinary token again in the same synchronous decision.
		var t:=It.lock_work(s,p,str(candidate.source),actual,a.pos,dest,points)
		if t.is_empty(): continue
		a.ex=ex;a.kg=kg;a.grip=grip;a.intensity=intensity
		Train.reset_set(a)
		s.controller_token=t
		a.merge(actual,true)
		a.path=points
		a.reps=0
		a.hold=0.0
		a.blend=0.0
		a.life.record_before=c.record_value(p,a)
		a.challenge=false
		a.duration=Train.duration(p,ex,kg)
		return true
	if int(s.retries)>=It.MAX_RETRIES: It.defer(s)
	else: It.blocked(s)
	a.timer=It.range_float(s,3.0,7.0)
	return true

static func route_continue(c,i:int,dt:float)->bool:
	var s:=state(c,i)
	if s.is_empty() or s.stage not in ["arrival_route","browse_route","work_route"]: return true
	var a:Dictionary=c.agents[i]
	if external(c,i) or not _path_end(s,a): return true
	if not It.route_timed_out(s,It.remaining_path(a.pos,a.path),dt): return true
	# Release only the unstarted ordinary route. Existing Navigation clears
	# the station/path/phase at the actual current position; no work payout.
	if s.stage=="work_route": It.work_aborted(s,str(s.controller_token))
	else: It.route_aborted(s)
	c.abandon_walk(i)
	return false

static func social_motion(c,i:int,before:Vector3,dt:float)->void:
	var s:=state(c,i)
	if s.is_empty() or s.stage not in ["arrival_route","browse_route"]: return
	var a:Dictionary=c.agents[i]
	if a.phase=="social_walk" and _path_end(s,a) and not external(c,i):
		It.route_motion(s,before,a.pos,dt)

static func social_arrival(c,i:int)->bool:
	var s:=state(c,i)
	if s.is_empty() or s.stage not in ["arrival_route","browse_route"]: return true
	var a:Dictionary=c.agents[i]
	var p:Dictionary=c.profiles[i]
	var result:Dictionary={} if external(c,i) else It.arrived(s,a.pos)
	if result.is_empty():
		It.route_aborted(s)
		a.phase="rest"
		a.social_kind=""
		a.path=[]
		a.speed=0.0
		a.timer=2.0
		return false
	if result.visit:
		if It.integer(p.get("visits"),0,It.MAX_COUNTER-1): p.visits=int(p.visits)+1
		a.visit_left=100.0+float((i*37+int(a.life.breaks)*13)%95)
		if not Life.training_regular(p): a.life.training_left=Life.training_interval(p,a.life)
	return true

static func social_done(c,i:int,kind:String)->void:
	var s:=state(c,i)
	if s.is_empty(): return
	if s.stage=="warmup" and kind=="warmup" and not external(c,i) and It.route_endpoint(s,c.agents[i].pos): It.warmup_done(s)
	elif s.stage=="browse" and kind=="lookaround" and not external(c,i) and It.route_endpoint(s,c.agents[i].pos): It.leisure_done(s)
	elif s.stage=="leisure_ready": It.leisure_done(s)

static func work_reached(c,i:int)->void:
	var s:=state(c,i)
	if s.is_empty() or s.stage!="work_route": return
	var a:Dictionary=c.agents[i]
	if external(c,i) or not It.route_endpoint(s,a.pos) or not It.same_work(s.work,a): It.detach(s)

static func started(c,i:int)->void:
	var s:=state(c,i)
	if s.is_empty() or s.stage!="work_route": return
	if external(c,i) or not It.work_started(s,str(s.controller_token),c.profiles[i],c.agents[i]): It.detach(s)

static func witness(c,i:int)->Dictionary:
	var s:=state(c,i)
	if s.is_empty() or s.stage not in ["work_route","work_active"]: return {}
	var a:Dictionary=c.agents[i]
	var w:Dictionary={"token":s.controller_token,"life":{"attempts":a.life.attempts},"external":external(c,i)}
	for key in ["phase","ex","kg","grip","station","intensity","target","effort_mode","bad_unit","reps","credited_hold","failed"]: w[key]=a.get(key)
	return w

static func finish(c,i:int,w:Dictionary)->void:
	var s:=state(c,i)
	if s.is_empty() or w.is_empty(): return
	if w.external:
		It.detach(s)
		return
	if s.stage=="work_route":
		if not It.work_aborted(s,str(w.token)): It.detach(s)
		return
	var p:Dictionary=c.profiles[i]
	var result:=It.settle(s,str(w.token),p,w)
	if result.is_empty():
		It.detach(s)
		return
	if result.advance_cursor and int(p.cursor)==int(result.cursor_before): p.cursor=int(p.cursor)+1
	if result.advance_goal and int(p.goal_cursor)==int(result.goal_before): p.goal_cursor=int(p.goal_cursor)+1

static func exited(c,i:int)->void:
	var s:=state(c,i)
	if s.is_empty() or s.stage!="work_exit": return
	if not It.exited(s,str(s.controller_token)): It.detach(s)
