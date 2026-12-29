extends SceneTree
# Pure itinerary contract. Synthetic transition inputs here are NOT physical
# NPC/controller results; separate actual Game long-run is mandatory.
const It = preload("res://npc/resident_itinerary.gd")
const Origins = preload("res://npc_origins.gd")
const Balance = preload("res://training_balance.gd")
const Layout = preload("res://station_layout.gd")
const District = preload("res://district_map.gd")
var checks:=0
var bad:=0

func ck(ok:bool,msg:String)->void:
	checks+=1
	if not ok:
		bad+=1
		push_error(msg)

func profile(slot:int,cursor:int=0,goal:int=0)->Dictionary:
	return {"origin_slot":slot,"cursor":cursor,"goal_cursor":goal,"sets":0,"visits":11,"records":{"0:0:0":2.0},"strength":[32.,30.,28.,30.,28.,30.],"fatigue":[0.,0.,0.,0.,0.,0.]}

func actual(ex:int,sid:int,kg:float=0.,attempts:int=0)->Dictionary:
	return {"phase":"walk","ex":ex,"kg":kg,"grip":0,"station":sid,"target":5,"intensity":1,"effort_mode":"balanced","bad_unit":false,"life":{"attempts":attempts},"reps":0,"hold":0.,"credited_hold":0.,"failed":false,"challenge":false}

func approach(sid:int)->Vector3:
	return Layout.center(sid)+Vector3(0,0,1.25) if sid>=0 else Layout.FLOOR_POINTS[0]

func lock(s:Dictionary,p:Dictionary,source:String,a:Dictionary)->String:
	var goal:=approach(int(a.station))
	var t:=It.lock_work(s,p,source,a,Vector3(0,0,6),goal,[goal])
	ck(not t.is_empty(),"latched exact synthetic route witness")
	return t

func start(s:Dictionary,p:Dictionary,t:String,a:Dictionary)->void:
	ck(not It.work_started(s,t,p,a),"walk/mount is not a started set")
	a.phase="train"
	ck(It.work_started(s,t,p,a) and not It.work_started(s,t,p,a),"one genuine controller start marker")

func apply_adapter(p:Dictionary,a:Dictionary,r:Dictionary)->void:
	# Simulates only the two explicitly allowed cursor updates + existing
	# finish counters. The real adapter must witness actual Train.apply_earned.
	if r.advance_cursor and int(p.cursor)==int(r.cursor_before): p.cursor+=1
	if r.advance_goal and int(p.goal_cursor)==int(r.goal_before): p.goal_cursor+=1
	a.life.attempts+=1
	if int(a.reps)>0 or float(a.hold)>=2.0: p.sets+=1
	a.phase="exit"

func trace_motion(s:Dictionary,from:Vector3,goal:Vector3)->void:
	# Synthetic pure-transition witness; real Game test measures physical steps.
	var n:=maxi(1,ceili(from.distance_to(goal)/0.07))
	for k in range(n):
		var before:=from.lerp(goal,float(k)/float(n))
		var after:=from.lerp(goal,float(k+1)/float(n))
		ck(It.route_motion(s,before,after,1.0/60.0),"bounded movement witness")

func warmed(slot:int,quota:int=3)->Dictionary:
	var s:=It.fresh(slot,7919)
	ck(It.begin_session(s,quota) and not It.begin_session(s,quota),"one explicit session")
	var goal:=Vector3(-5,0,6);var from:=Vector3(-6,0,6)
	ck(It.route_intent(s,"arrival",from,goal,[goal],"workout"),"exact arrival route")
	ck(It.arrived(s,goal).is_empty(),"empty path or direct position assignment is not walked arrival")
	trace_motion(s,from,goal)
	var r:=It.arrived(s,goal)
	ck(r.get("visit",false) and It.arrived(s,goal).is_empty(),"physical arrival visit once")
	ck(It.warmup_done(s) and not It.warmup_done(s),"real warmup completion once")
	return s

func schema_tests()->void:
	var seen:Dictionary={}
	for i in range(30):
		var s:=It.fresh(i,(i+1)*7919+113)
		ck(not seen.has(s.rng),"distinct resident ordinary-stream seed "+str(i));seen[s.rng]=true
		var copy:=It.clean(JSON.parse_string(JSON.stringify(s,"",true,true)),i)
		ck(copy==s and not copy.is_empty(),"fresh optional JSON roundtrip "+str(i))
		var next:=It.range_int(s,1,20)
		ck(next==It.range_int(copy,1,20) and s.rng==copy.rng,"exact deterministic saved decision stream")
		var p:=profile(i);var before:=p.duplicate(true);var slot:=It.plan_slot(p)
		ck(not slot.is_empty() and slot.authored==Origins.plan(p)[0] and p==before,"read-only exact authored slot "+str(i))
	seed(673);var expected:=randf()
	seed(673);var own:=It.fresh(0,137);It.roll(own);It.range_int(own,0,2);It.range_float(own,3.,7.)
	ck(randf()==expected,"ordinary stream does not consume global RNG")
	ck(It.fresh(0,1,0).is_empty(),"new itinerary explicitly offline only")
	ck(It.clean(null,0).is_empty() and It.clean({},0).is_empty(),"old optional absent")
	var s:=It.fresh(0,137)
	for pair in [["v",2],["slot",1],["owner_epoch",8],["rng",0],["rng",NAN],["quota",5],["started",1],["stage","away"],["route",[0,0,0]],["route_motion",NAN],["route_motion",1.0],["controller_token","stale"]]:
		var broken:Dictionary=s.duplicate(true);broken[pair[0]]=pair[1]
		ck(It.clean(broken,0).is_empty(),"reject malformed optional "+str(pair))
	ck(It.legal_load(6,70) and It.legal_load(22,40) and not It.legal_load(6,71) and not It.legal_load(22,0),"actual represented iron loads only")

func route_tests()->void:
	var s:=It.fresh(3,123)
	ck(It.begin_session(s,4),"valid 4-set regular quota")
	var goal:=Vector3(-5,0,6);var from:=Vector3(-6,0,6)
	ck(not It.route_intent(s,"arrival",goal,goal,[goal],"workout"),"no zero-distance artificial arrival")
	ck(not It.route_intent(s,"arrival",from,goal,[goal+Vector3(.11,0,0)],"workout"),"no nearby fallback endpoint")
	ck(not It.route_intent(s,"arrival",from,goal,[goal],"gym"),"actual zone must match")
	ck(not It.route_intent(s,"arrival",from,Vector3(50,0,0),[Vector3(50,0,0)],"workout"),"no off-map route")
	ck(It.route_intent(s,"arrival",from,goal,[goal],"workout"),"normal exact route")
	ck(It.arrived(s,goal+Vector3(.12,0,0)).is_empty() and not s.visited,"unreached destination no visit")
	ck(It.route_aborted(s) and s.stage=="arrival_ready" and not s.visited,"blocked approach no visit")
	ck(It.route_intent(s,"arrival",from,goal,[goal],"workout"),"retry same session")
	ck(not It.route_motion(s,from,goal,1.0/60.0) and It.arrived(s,goal).is_empty(),"single teleport-sized step cannot fabricate a visit")
	trace_motion(s,from,goal)
	var current:=It.clean(JSON.parse_string(JSON.stringify(s,"",true,true)),3)
	ck(not current.is_empty() and current.route_motion==s.route_motion,"actual route motion survives optional JSON")
	var r:=It.arrived(s,goal)
	ck(r.get("visit") and s.visited and It.warmup_done(s),"only actual arrival plus warmup")
	ck(not It.blocked(s) and not It.blocked(s) and It.blocked(s) and It.blocked(s)==true and s.retries==3,"bounded route retry")
	ck(It.defer(s) and s.stage=="leisure_ready","unready authored slot deferred, no fake set")
	var shop:Vector3=District.SHOP_POINTS.grocery
	ck(It.route_intent(s,"browse",goal,shop,[shop],"grocery"),"actual grocery browse destination")
	trace_motion(s,goal,shop)
	r=It.arrived(s,shop)
	ck(not r.get("visit",true) and r.stage=="browse" and It.leisure_done(s),"browse no sport visit or fake sale")
	ck(s.stage=="idle" and s.started==0 and s.credited==0,"no invented sets")

func settle_tests()->void:
	var p:=profile(0,2,0) # exact authored pull-up after push-up/hang
	var s:=warmed(0,3)
	var before:=p.duplicate(true)
	var a:=actual(5,1)
	var g:=approach(1)
	ck(It.lock_work(s,p,"authored",a,Vector3(0,0,6),g,[g]).is_empty(),"unrelated dip cannot become authored pull-up")
	a=actual(0,0)
	var aborted:=lock(s,p,"authored",a)
	ck(It.work_aborted(s,aborted) and s.started==0 and p==before,"mount/route abort no cursor or attempt")
	var t:=lock(s,p,"authored",a)
	ck(t!=aborted and not It.work_started(s,aborted,p,a),"burn old unstarted token")
	start(s,p,t,a)
	a.bad_unit=true # real per-unit risk can change, not the identity spec
	a.reps=2;a.failed=true;a.phase="failed"
	var r:=It.settle(s,t,p,a)
	ck(r.credited and r.advance_cursor and r.advance_goal and r.result=="partial" and p==before,"actual clean prefix of corresponding failed set advances once only via adapter")
	ck(It.settle(s,t,p,a).is_empty(),"no duplicate settle")
	apply_adapter(p,a,r)
	ck(p.cursor==3 and p.goal_cursor==1 and p.sets==1 and p.records==before.records and p.strength==before.strength,"only named simulated cursor/old finish counters")
	var restored:=It.clean(JSON.parse_string(JSON.stringify(s,"",true,true)),0)
	ck(not restored.is_empty() and It.restorable_work(restored,p,a),"settled exiting checkpoint resumes physical exit only")
	ck(not It.exited(s,aborted) and It.exited(s,t) and It.recovered(s),"actual exit/rest gate")
	a=actual(5,1,0.,1)
	t=lock(s,p,"support",a);start(s,p,t,a);a.reps=3
	r=It.settle(s,t,p,a)
	ck(r.credited and not r.advance_cursor and r.advance_goal,"unrelated support no authored advance")
	apply_adapter(p,a,r);It.exited(s,t);It.recovered(s)
	ck(p.cursor==3 and p.goal_cursor==2,"every third real credited ordinary work can divert")
	a=actual(9,0,0.,2)
	t=lock(s,p,"goal",a);start(s,p,t,a);a.hold=3.0;a.credited_hold=2.01
	r=It.settle(s,t,p,a)
	ck(r.credited and not r.advance_cursor and r.advance_goal,"real goal diversion, pending authored slot intact")
	apply_adapter(p,a,r)
	ck(It.exited(s,t) and s.stage=="leisure_ready" and s.started==3 and s.credited==3 and p.cursor==3 and p.goal_cursor==3,"actual 3-set session exhausted; no extra attempt")
	ck(It.leisure_done(s) and s.stage=="idle","safe leisure return")

func hold_restore_tests()->void:
	var p:=profile(0,1) # authored hang
	var s:=warmed(0,1)
	var a:=actual(9,0)
	var t:=lock(s,p,"authored",a);start(s,p,t,a)
	a.hold=8.;a.reps=99;a.credited_hold=0.
	var r:=It.settle(s,t,p,a)
	ck(not r.credited and not r.advance_cursor and not r.advance_goal and s.started==1,"raw hold/reps never count in hold without canonical 2s credit")
	apply_adapter(p,a,r);It.exited(s,t);It.leisure_done(s)
	s=warmed(0,1);a=actual(9,0,0.,1)
	t=lock(s,p,"authored",a);start(s,p,t,a);a.credited_hold=2.03;a.hold=2.03
	var saved:=It.clean(JSON.parse_string(JSON.stringify(s,"",true,true)),0)
	ck(not saved.is_empty() and It.restorable_work(saved,p,a),"active same offline checkpoint resumes once")
	a.challenge=true
	ck(not It.restorable_work(saved,p,a),"legacy duel challenge cannot borrow ordinary token")
	a.challenge=false;a.life.attempts+=1
	ck(not It.restorable_work(saved,p,a) and It.settle(saved,t,p,a).is_empty(),"stale baseline after other finish rejected")
	a.life.attempts-=1
	It.reset_controller(saved)
	ck(It.settle(saved,t,p,a).is_empty() and It.clean(saved,0).is_empty(),"generic shared reset burns ordinary token")
	r=It.settle(s,t,p,a)
	ck(r.credited and r.advance_cursor,"genuine paid hold chunk counts authored slot")
	ck(It.settle(s,t,p,a).is_empty(),"no repeated hold receipt")
	ck(JSON.stringify(s,"",true,true).length()<1200,"bounded optional state packet footprint")

func progression_tests()->void:
	var actual_ex:int=Balance.FRONT_VARIANTS[0]
	var authored:int=Balance.FRONT_VARIANTS[1]
	ck(It.corresponding(authored,actual_ex,"progression") and not It.corresponding(actual_ex,authored,"progression"),"only declared lower same-family progression")
	ck(not It.corresponding(authored,0,"progression") and not It.corresponding(authored,actual_ex,"support"),"unrelated/support never consumes authored")
	var p:=profile(1,Origins.plan(profile(1)).find(authored))
	ck(int(p.cursor)>=0,"authored progression in real origins")
	var s:=warmed(1,1);var a:=actual(actual_ex,0)
	var t:=lock(s,p,"progression",a);start(s,p,t,a);a.credited_hold=2.06;a.hold=2.06
	var r:=It.settle(s,t,p,a)
	ck(r.credited and r.advance_cursor,"genuine explicitly prescribed regression advances corresponding unit")

func route_watchdog_tests()->void:
	var s:=It.fresh(0,123)
	var from:=Vector3(-6,0,6);var goal:=Vector3(-5,0,6)
	ck(It.begin_session(s,1) and It.route_intent(s,"arrival",from,goal,[goal],"workout"),"watchdog route initialized")
	var timeout:=false
	for tick in range(39): timeout=It.route_timed_out(s,1.0 if tick%2==0 else .96,.25) or timeout
	ck(not timeout and It.route_timed_out(s,1.0,.25),"oscillating without net polyline progress times out after 10s")
	ck(It.route_aborted(s) and s.retries==1 and not s.visited and s.route_motion==0.0 and s.route_watch.is_empty(),"unreached timeout releases without invented visit/motion")
	# A valid long detour progressively reduces remaining polyline distance.
	ck(It.route_intent(s,"arrival",from,goal,[Vector3(-6,0,8),Vector3(-5,0,8),goal],"workout"),"detour route")
	for tick in range(20):
		ck(not It.route_timed_out(s,5.0-.12*float(tick),.25),"actual net geometric progress does not time out")
	var restored:=It.clean(JSON.parse_string(JSON.stringify(s,"",true,true)),0)
	ck(restored.route_watch==s.route_watch,"current hard age and progress witness survives ordinary checkpoint")
	var legacy:=s.duplicate(true);legacy.erase("route_watch")
	var migrated:=It.clean(legacy,0)
	ck(not migrated.is_empty() and migrated.route_watch.is_empty() and not It.route_timed_out(migrated,2.0,.25),"old optional route checkpoint lazily receives finite watch")
	for mutant in [[1.0,2.0,3.0],[181.0,0.0,3.0,30.0],[0.0,11.0,3.0,30.0],[0.0,0.0,-3.0,30.0],[0.0,0.0,3.0,0.0],[0.0,0.0,NAN,30.0]]:
		var invalid:=s.duplicate(true);invalid.route_watch=mutant
		ck(It.clean(invalid,0).is_empty(),"malformed progress witness rejected")
	# Hard age cannot be extended by occasional progress or path replans.
	var long:=It.fresh(0,456);It.begin_session(long,1);It.route_intent(long,"arrival",from,goal,[goal],"workout")
	var left:=100.0;long.route_watch=[0.0,0.0,left,24.0]
	for tick in range(95):
		left-=.31
		ck(not It.route_timed_out(long,left,.25),"hard budget not early")
	left-=.31
	ck(It.route_timed_out(long,left,.25),"hard route age remains finite even with periodic progress")
	var p:=profile(0,2);var work:=warmed(0,1);var original:=p.duplicate(true)
	var a:=actual(0,0)
	for retry in range(It.MAX_RETRIES+1):
		var token:=lock(work,p,"authored",a)
		ck(It.work_aborted(work,token) and work.started==0 and work.credited==0 and p==original and work.controller_token=="","unstarted blocked work burns token without earned/cursor mutation")
	ck(work.stage=="leisure_ready" and work.retries==0,"one bounded fallback at retry ceiling then finite optional leisure")

func _initialize()->void:
	schema_tests()
	route_tests()
	route_watchdog_tests()
	settle_tests()
	hold_restore_tests()
	progression_tests()
	print("NPC ITINERARY MODEL: ",checks," checks, ",bad," failures")
	quit(1 if bad else 0)
