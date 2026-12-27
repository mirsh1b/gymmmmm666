extends SceneTree
# Original real yard, real G/V and exact participant route; only fixture
# positions are controlled so before/after compare identical obstruction.
const Startup=preload("res://startup.gd")
const Slots=preload("res://save_slots.gd")
const Layout=preload("res://station_layout.gd")
const Train=preload("res://npc_training.gd")
const DT:=1./60.
var checks:=0
var bad:=0
var after:=false
var clear_case:=false
var score_case:=false
var duel_case:=false
var v_case:=false
var mid_case:=false
func ck(ok:bool,msg:String)->void:
	checks+=1
	if not ok:bad+=1;printerr("FAIL "+msg)
func _initialize()->void:call_deferred("run")
func to(g:Node,p:Vector3)->void:
	g.walk_pos=p;g.athlete.position=p;g.net_walk_speed=0.;g.refresh_hud()
func key(g:Node,k:Key,press:bool)->void:
	var input:=InputEventKey.new();input.physical_keycode=k;input.keycode=k;input.pressed=press
	Input.parse_input_event(input);Input.flush_buffered_events();g._physics_process(DT)
func tap(g:Node,k:Key)->void:key(g,k,true);key(g,k,false)
func world(g:Node,seconds:float)->void:
	for tick in range(roundi(seconds*5.)):
		for i in range(12):g._physics_process(DT)
		g._process(.20)
		for actor in g.npc_crowd.actors:
			if is_instance_valid(actor):actor._process(.20)
func walk_to(g:Node,dest:Vector3)->float:
	# Actual WASD, no fixture movement from the ready position onto the station.
	# Only the fixed camera frame is controlled for a deterministic route.
	g.yard.rendered_yaw=0.
	var start:Vector3=g.athlete.position
	var active:Array=[]
	for tick in range(240):
		var difference:Vector3=dest-g.athlete.position
		if Vector2(difference.x,difference.z).length()<.20:break
		var wanted:Array=[]
		if absf(difference.x)>.17:wanted.append(KEY_D if difference.x>0. else KEY_A)
		if absf(difference.z)>.17:wanted.append(KEY_S if difference.z>0. else KEY_W)
		for k in active:
			if not wanted.has(k):key(g,k,false)
		for k in wanted:
			if not active.has(k):key(g,k,true)
		active=wanted
		g._physics_process(DT)
	for k in active:key(g,k,false)
	for i in range(12):g._physics_process(DT)
	return start.distance_to(g.athlete.position)
func run()->void:
	after=not OS.get_cmdline_user_args().has("--baseline");clear_case=OS.get_cmdline_user_args().has("--clear");score_case=OS.get_cmdline_user_args().has("--score");duel_case=OS.get_cmdline_user_args().has("--duel");v_case=OS.get_cmdline_user_args().has("--v-blocked") or OS.get_cmdline_user_args().has("--v-mid");mid_case=OS.get_cmdline_user_args().has("--v-mid")
	seed(92176)
	var dir:="user://shared_path_%d_%d"%[OS.get_process_id(),Time.get_ticks_usec()]
	var app:=Startup.new();app.store=Slots.new(dir,dir+"/unused.json");root.add_child(app);await process_frame;await app.start_slot(0,"Тренер")
	var g=app.game
	if not is_instance_valid(g) or not g.session_ready:ck(false,"actual fresh career");quit(1);return
	g.set_process(false);g.set_physics_process(false)
	var c=g.npc_crowd
	c._render_local_roster(true)
	for a in c.actors:
		if is_instance_valid(a):a._process(DT)
	# Find an actual visible legal resident (prefer the regular #1). Prefer a
	# fixture point at the assigned apparatus entry if within talk distance.
	var target:=-1;var player_point:=Vector3.ZERO
	for id in [1,0,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19,20,21,22,23,24,25,26,27,28,29]:
		if not Train.can_train(c.profiles[id],0,0.):continue
		var point:Vector3=c.actors[id].position;var planned:int=c.pick_station(0,id,[])
		if planned<0:continue
		var approach:Vector3=Layout.center(planned)+Vector3(0,0,1.25)
		var options:Array=[approach,point+Vector3(0,0,1.1),point+Vector3(1.1,0,0),point+Vector3(-1.1,0,0),point+Vector3(0,0,-1.1)]
		for candidate in options:
			if candidate.distance_to(point)>.8 and candidate.distance_to(point)<2.35 and not g.walk_static_blocked(candidate) and c.clear_view(point,candidate):
				to(g,candidate)
				if g.nearby_npc()==id:target=id;player_point=candidate;break
		if target>=0:break
	ck(target>=0,"actual nearby NPC offers real G talk")
	if target<0:app.queue_free();await process_frame;quit(1);return
	tap(g,KEY_G);await process_frame
	for i in range(30):
		if c.talk_ready(target) and not g.npc_dialogue.waiting:break
		world(g,.20)
	ck(g.npc_dialogue.visible and g.npc_dialogue.target_id==target and not g.npc_dialogue.waiting,"physical G opens actual ready card")
	if not g.npc_dialogue.visible:app.queue_free();await process_frame;quit(1);return
	if duel_case:g.npc_dialogue.send.grab_focus()
	else:g.npc_dialogue.together.grab_focus()
	key(g,KEY_ENTER,true);key(g,KEY_ENTER,false);await process_frame
	ck(c.duel_active() and bool(c.duel.shared)==not duel_case and g.watch_id==target and int(c.duel.ex)==0,"actual shared confirmation starts NPC first turn and watch")
	if not c.duel_active():app.queue_free();await process_frame;quit(1);return
	var station:int=c.duel.station;var goal:Vector3=Layout.center(station)+Vector3(0,0,1.25);var npc_start:Vector3=c.agents[target].pos
	# Fixture exact physical blocker. No route, strength, score or NPC position altered.
	if not clear_case and not score_case:to(g,goal)
	else:
		tap(g,KEY_V)
		var point:Vector3=goal+Vector3(0,0,1.6)
		if g.walk_static_blocked(point):point=goal+Vector3(1.6,0,0)
		to(g,point)
	ck(g.watch_id==-1 if clear_case or score_case else g.watch_id==target,"V returns control only on explicit clear fixture")
	if after:ck(int(c.agents[target].intensity)==(3 if duel_case else 1),"real accepted action selects competitive versus practice intensity")
	if v_case:
		if mid_case:
			world(g,.4)
			ck(g.athlete.position.distance_to(goal)>.25 and g.athlete.position.distance_to(goal)<.75,"actual yielding in progress before V")
		var pre_v:Vector3=g.athlete.position
		tap(g,KEY_V)
		world(g,1.0)
		ck(g.watch_id==-1 and g.athlete.position.distance_to(pre_v)<.00001,"physical V immediately disables automatic spectator yielding")
		var dest:=goal+Vector3(1.45,0,0)
		if g.walk_static_blocked(dest):dest=goal+Vector3(-1.45,0,0)
		var moved:=walk_to(g,dest)
		ck(moved>(.5 if mid_case else 1.0) and g.athlete.position.distance_to(goal)>1.0,"manual WASD clears lane after V")
	var start:Vector3=g.athlete.position
	var min_gap:=INF;var max_player_move:=0.;var min_goal:=INF;var max_reps:=0;var seen_train:=false;var time:=0.;var near_frames:=0;var ended_reason:=""
	var prior_phase:=""
	var entered_pos:=Vector3.INF;var max_step:=0.;var prior_player:=start
	for tick in range(900):
		var a:Dictionary=c.agents[target]
		var phase:String=str(a.phase)
		var gap:float=Vector2(g.athlete.position.x-a.pos.x,g.athlete.position.z-a.pos.z).length()
		if phase in ["walk","mount","train","exit"]:
			min_gap=minf(min_gap,gap)
		min_goal=minf(min_goal,Vector3(a.pos).distance_to(goal))
		max_player_move=maxf(max_player_move,g.athlete.position.distance_to(start))
		max_step=maxf(max_step,g.athlete.position.distance_to(prior_player));prior_player=g.athlete.position
		if phase=="mount" and not entered_pos.is_finite():entered_pos=g.athlete.position
		if after and entered_pos.is_finite():ck(g.athlete.position.distance_to(entered_pos)<.01,"no auto displacement of spectator once athlete mounts")
		max_reps=maxi(max_reps,int(a.reps))
		seen_train=seen_train or phase=="train"
		if gap<.76:near_frames+=1
		if phase!=prior_phase:
			print("DUEL_PHASE ",time," ",phase," reps=",a.reps," fatigue=",c.profiles[target].fatigue," gripfatigue=",c.profiles[target].grip_fatigue," reserve=",Train.reserve(c.profiles[target],0,0.)," failed=",a.failed)
			prior_phase=phase
		if str(c.duel.phase) in ["ready","cancelled","done"]:
			ended_reason=str(c.duel.get("reason",""));break
		world(g,.20);time+=.20
	var state:Dictionary=c.duel.duplicate(true)
	print("SHARED_PATH_RESULT ",JSON.stringify({"mode":"after" if after else "before","clear":clear_case,"duel":duel_case,"v_manual":v_case,"max_200ms_step":max_step,"id":target,"station":station,"initial_player":str(start),"npc_start":str(npc_start),"min_gap":min_gap,"max_player_move":max_player_move,"min_goal":min_goal,"max_reps":max_reps,"seen_train":seen_train,"phase":state.get("phase"),"score":state.get("npc_score"),"reason":ended_reason,"time":time,"near_frames":near_frames,"balance":g.economy.balance,"watch_id":g.watch_id}))
	if after or clear_case or score_case:
		ck(state.get("phase")=="ready" and seen_train and float(state.get("npc_score",0.))==float(max_reps),"actual NPC exercise completes with only actual reps")
	if state.get("phase")=="ready":
		# Actual player side still uses the assigned station; no payout from shared.
		if g.watch_id>=0:tap(g,KEY_V)
		if after:
			ck(Vector3(c.agents[target].pos).distance_to(goal)>1.0,"finished NPC leaves the actual entry lane")
			if not clear_case and not v_case:ck(max_player_move>=1.0 and max_player_move<=2.1 and max_step<=.29 and min_gap>=.759,"spectator steps aside gradually with full contact shell")
			var traveled:=walk_to(g,goal)
			ck(traveled>.5 and g.athlete.position.distance_to(goal)<.60,"real WASD walk from waiting side to unblocked apparatus")
		else:to(g,goal)
		tap(g,KEY_E);ck(g.mounted and g.station_id==station and c.duel.phase=="player","actual E player mount after opponent")
		for i in range(90):g._physics_process(DT)
		var mounted_pos:Vector3=g.athlete.position
		if after:
			world(g,1.2)
			ck(g.mounted and g.athlete.position.distance_to(mounted_pos)<.015 and c.duel.phase=="player","watching partner never displaces mounted player")
		key(g,KEY_SPACE,true)
		for i in range(450):
			if g.reached_top or g.failed:break
			g._physics_process(DT)
		key(g,KEY_SPACE,false)
		for i in range(180):
			if g.reps>0 or g.failed:break
			g._physics_process(DT)
		var actual:int=g.reps;tap(g,KEY_E)
		ck(actual>0 and c.duel.phase=="done" and float(c.duel.player_score)==float(actual) and g.economy.balance==200,"score from actual player rep, no money")
	app.queue_free();await process_frame;print("SHARED PATH WITNESS ",checks," checks, ",bad," failures");quit(1 if bad else 0)
