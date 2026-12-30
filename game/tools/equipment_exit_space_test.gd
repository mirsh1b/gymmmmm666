extends SceneTree
## Actual Startup slot and E key; fixtures control only crowd positions, not exit decisions.
const Slots=preload("res://save_slots.gd")
const Startup=preload("res://main.tscn")
const Stations=preload("res://station_layout.gd")
const DT=1./60.
var tests:=0
var failures:=0
func _initialize()->void:call_deferred("run")
func ck(ok:bool,what:String)->void:
	tests+=1
	if not ok:failures+=1;printerr("FAIL: "+what)
func key(g,keycode:Key,down:bool)->void:
	var e:=InputEventKey.new();e.physical_keycode=keycode;e.keycode=keycode;e.pressed=down
	Input.parse_input_event(e);Input.flush_buffered_events();g._physics_process(DT)
func tap(g,keycode:Key)->void:key(g,keycode,true);key(g,keycode,false)
func neutral(g)->void:
	for a in g.npc_crowd.actors:
		if is_instance_valid(a):a.hide()
func put(g,p:Vector3)->void:
	g.athlete.position=p;g.walk_pos=p;g.net_walk_speed=0.;g.walk_angular_velocity=0.
func mount(g,id:int)->void:
	put(g,Stations.center(id)+Vector3(0,0,1.10));tap(g,KEY_E)
	for i in 80:
		if not g.mounted or g.mount_blend>=1.:break
		g._physics_process(DT)
	ck(g.mounted and g.station_id==id and g.mount_blend>=1.,"physical E mounts station %d"%id)
func settle_exit(g)->void:
	for i in 85:
		if not g.dismounting:break
		g._physics_process(DT)
func private_profile()->bool:
	if DisplayServer.get_name()!="headless":return false
	var env_root:=OS.get_environment("APPDATA" if OS.get_name()=="Windows" else "XDG_DATA_HOME").replace("\\","/").simplify_path().trim_suffix("/")
	var user:=OS.get_user_data_dir().replace("\\","/").simplify_path()
	if not env_root.is_absolute_path() or not user.begins_with(env_root+"/"):return false
	for part in env_root.split("/",false):
		if part=="DvorExitAudit" or part.begins_with("DvorExitAudit-"):return true
	return false
func implement_count(g,id:int)->int:
	var rack:Node3D
	var hand:Node3D
	match Stations.station_type(id):
		6:rack=g.yard.rack_bars[Stations.rack_index(id)];hand=g.athlete.bar
		22:rack=g.yard.squat_bars[id-9];hand=g.athlete.bar
		23:
			rack=g.yard.specialty.free_bars[id].get_node("ParkedEZ")
			var gear=g.athlete.hand_equipment
			if is_instance_valid(gear) and gear.active_ex==23:hand=gear.scott
	return int(is_instance_valid(rack) and rack.is_visible_in_tree())+int(is_instance_valid(hand) and hand.is_visible_in_tree())
func run()->void:
	if not private_profile():
		printerr("Refusing nonprivate user data");quit(2);return
	seed(61742)
	var app=Startup.instantiate();var folder:="user://exit_fixture_%d"%OS.get_process_id()
	app.store=Slots.new(folder,folder.path_join("unused.json"));root.add_child(app);await process_frame
	await app.start_slot(0,"Выход QA");var g=app.game
	if not is_instance_valid(g) or not g.session_ready:printerr("Startup failed");quit(2);return
	ck(g.athlete.anatomical_model.d7_ready(),"D7 loaded through Startup")
	g.set_process(false);g.set_physics_process(false);g.npc_crowd.request_population(6);g.npc_crowd._render_local_roster(true)
	neutral(g)
	for a in g.npc_crowd.actors:
		if is_instance_valid(a):a.set_process(false)
	for a in g.npc_crowd.agents:a.station=-1;a.phase="rest";a.timer=30.
	var person=g.npc_crowd.actors[0]
	mount(g,0)
	var preferred:=Stations.center(0)+Vector3(0,0,1.25)
	person.position=preferred;person.show()
	var wallet:int=g.economy.balance;var training:float=g.total_training
	var min_gap:=g.athlete.position.distance_to(person.position) as float
	tap(g,KEY_E)
	for tick in 85:
		min_gap=minf(min_gap,g.athlete.position.distance_to(person.position))
		if not g.dismounting:break
		g._physics_process(DT)
	print("EXIT_STATIC_NPC landing=",g.athlete.position," min_gap_m=",min_gap," final_gap_m=",g.athlete.position.distance_to(person.position)," released=",not g.mounted)
	ck(not g.mounted and not g.dismounting and g.station_id==-1,"blocked front still exits to an open side")
	ck(min_gap>=0.7599,"does not pass through resident")
	ck(g.athlete.position.distance_to(person.position)>=.7599,"landing clears resident")
	ck(not g.walk_static_blocked(g.athlete.position),"landing physically walkable")
	ck(g.economy.balance==wallet and g.total_training==training,"no credit from leaving unused apparatus")
	neutral(g);mount(g,0);tap(g,KEY_E);settle_exit(g)
	ck(not g.mounted and g.athlete.position.is_equal_approx(preferred),"empty apparatus uses original exit")
	# A newcomer fills the old path *after* release begins. No teleport, no
	# intersecting them on the way to a different clear landing.
	mount(g,0);tap(g,KEY_E)
	for i in 7:g._physics_process(DT)
	person.position=preferred;person.show()
	var late_gap:=g.athlete.position.distance_to(person.position) as float
	var jump:=0.
	for i in 100:
		var prev:Vector3=g.athlete.position
		late_gap=minf(late_gap,prev.distance_to(person.position))
		if not g.dismounting:break
		g._physics_process(DT);jump=maxf(jump,g.athlete.position.distance_to(prev))
	print("EXIT_LATE_NPC min_gap_m=",late_gap," max_frame_step_m=",jump," landing=",g.athlete.position)
	ck(not g.mounted and late_gap>=.7599,"person entering during release redirects route")
	ck(jump<.12,"no teleport when redirecting during release")
	neutral(g)
	# A real RemoteAthlete consumes the regular 19-field wire pose. This
	# verifies the represented other player, not a localhost transport run.
	var peer=preload("res://remote_athlete.gd").new();g.add_child(peer)
	peer.set_snapshot([preferred.x,preferred.y,preferred.z,0.,0,-1,0.,0.,1.,0.,0,0,0.,[0.,0.,0.,0.,0.,0.],0,-1.,0.,0,0.],"guest",1000)
	g.remote_players["guest"]=peer
	ck(peer.position.is_equal_approx(preferred),"wire snapshot placed real guest at landing")
	mount(g,0);tap(g,KEY_E);settle_exit(g)
	var peer_gap:=g.athlete.position.distance_to(peer.position) as float
	print("EXIT_PEER final_gap_m=",peer_gap," released=",not g.mounted)
	ck(not g.mounted and peer_gap>=.7799,"clears LAN guest body radius")
	g.remote_players.erase("guest");peer.queue_free()
	# Completely enclosed by four visible people. A clean E settles the
	# actual practiced hang once. Do not earn/rest/lose the chosen station
	# on repeated E, do not move into a person; continue as soon as space opens.
	neutral(g);mount(g,0)
	key(g,KEY_SPACE,true)
	for i in 150:g._physics_process(DT)
	var dirty_training:float=g.total_training
	ck(g.active and dirty_training>training,"real hold started with space")
	var offsets:=[Vector3(0,0,.85),Vector3(0,0,-.85),Vector3(.85,0,0),Vector3(-.85,0,0)]
	for i in 4:
		var blocker=g.npc_crowd.actors[i];blocker.position=Stations.center(0)+offsets[i];blocker.show()
	tap(g,KEY_E);key(g,KEY_SPACE,false)
	var settled:=g.growth.duplicate() as Array
	var spent:=g.nutrition.status() as Dictionary
	var records:=g.records.duplicate(true) as Dictionary
	var wallet_now:int=g.economy.balance
	for i in 75:g._physics_process(DT)
	# A baseline which already left must not press E again and remount.
	if g.dismounting:tap(g,KEY_E)
	ck(g.dismounting and g.mounted and g.station_id==0 and not g.active,"sealed exit reserves station without continuing the set")
	ck(g.athlete.position.distance_to(Stations.center(0))<.001 and g.walk_pos.is_finite() and g.dismount_to.is_finite(),"sealed: no overlapping landing or nonfinite walking target")
	ck(g.growth==settled and g.records==records and g.nutrition.status()==spent and g.economy.balance==wallet_now and is_equal_approx(g.total_training,dirty_training),"no duplicate settlement on repeated E or while waiting")
	g.npc_crowd.actors[0].hide();settle_exit(g)
	ck(not g.mounted and not g.dismounting and g.athlete.position.is_equal_approx(preferred),"opens front slot and completes without second E")
	ck(g.growth==settled and g.records==records and g.economy.balance==wallet_now,"unblocking does not settle a second time")
	print("EXIT_ENCLOSURE saved_training=",dirty_training," final_training=",g.total_training," final_wallet=",g.economy.balance," landing=",g.athlete.position)
	neutral(g)
	# Ordinary, unoccupied equipment must keep its exact nominal output.
	var clear_ids:=0
	for id in Stations.CENTERS.size():
		mount(g,id);var wanted:=Stations.center(id)+Vector3(0,0,1.25)
		tap(g,KEY_E);settle_exit(g)
		var same:bool=g.athlete.position.is_equal_approx(wanted)
		if same:clear_ids+=1
		ck(not g.mounted and same and not g.walk_static_blocked(g.athlete.position),"clear nominal landing ID %d"%id)
	print("EXIT_CLEAR_STATIONS exact_nominal=",clear_ids,"/",Stations.CENTERS.size())
	# Repeat the obstruction over the actual 19 equipped sites, including the
	# deep Scott/bench pads and barbell racks. No mesh/AI is changed by the test.
	var cleared:=0;var least_gap:=INF;var longest:=0.;var prop_frames:=0;var prop_bad:=0
	for id in Stations.CENTERS.size():
		neutral(g);mount(g,id)
		var center:=Stations.center(id)
		person.position=center+Vector3(0,0,1.25);person.show()
		var gap:=center.distance_to(person.position);var maxstep:=0.
		tap(g,KEY_E)
		for tick in 95:
			var prev:Vector3=g.athlete.position
			if Stations.station_type(id) in [6,22,23]:
				g.update_racks()
				if g.yard.bench_prop_visibility.queued:await process_frame
				if g.yard.bench_prop_visibility.queued:await process_frame
				prop_frames+=1
				if implement_count(g,id)!=1:prop_bad+=1
			gap=minf(gap,prev.distance_to(person.position))
			if not g.dismounting:break
			g._physics_process(DT);maxstep=maxf(maxstep,g.athlete.position.distance_to(prev))
		var landed:bool=not g.mounted and not g.dismounting and g.station_id==-1
		least_gap=minf(least_gap,gap);longest=maxf(longest,maxstep)
		if landed and gap>=.7599:cleared+=1
		ck(landed and gap>=.7599,"occupied front on actual site %d"%id)
		ck(landed and not g.walk_static_blocked(g.athlete.position) and center.distance_to(g.athlete.position)<=1.65,"nearby walkable landing %d"%id)
		ck(maxstep<.12,"continuous egress translation %d"%id)
	ck(prop_frames>200 and prop_bad==0,"seven weighted apparatus each keep one visible implement during crowded exit")
	print("EXIT_IMPLEMENT frames=",prop_frames," missing_or_duplicate=",prop_bad)
	print("EXIT_OCCUPIED_STATIONS cleared=",cleared,"/",Stations.CENTERS.size()," smallest_gap_m=",least_gap," largest_step_m=",longest)
	# Hidden and non-overlapping upper-level characters do not reserve floor space.
	for mode in 2:
		neutral(g);mount(g,0);person.position=preferred+Vector3.UP*(1.0 if mode==1 else 0.);person.visible=mode==1
		tap(g,KEY_E);settle_exit(g)
		ck(not g.mounted and g.athlete.position.is_equal_approx(preferred),"ignore hidden / other level %d"%mode)
	neutral(g)
	# A manufactured obstacle is registered with the real park collision index;
	# both endpoints are clear, but the default line crosses a solid object.
	mount(g,0);var park=g.yard.park;var old_count:int=park.obstacles.size()
	park.obstacle(Stations.center(0)+Vector3(0,0,.64),Vector2(.12,.12))
	ck(not park.blocked(Stations.center(0)) and not park.blocked(preferred),"static fixture endpoints independently clear")
	tap(g,KEY_E);var crossed:=false
	for tick in 95:
		crossed=crossed or park.blocked(g.athlete.position)
		if not g.dismounting:break
		g._physics_process(DT)
	ck(not g.mounted and not crossed and not park.blocked(g.athlete.position),"real indexed obstruction checked along segment, not only landing")
	print("EXIT_OBSTACLE crossed=",crossed," final=",g.athlete.position)
	park.obstacles.resize(old_count);park.rebuild_obstacle_index()
	# Press E, change your mind before engaging: a rear approach should not
	# transport a starting athlete right through to the opposite side.
	var rear:=Stations.center(0)+Vector3(0,0,-1.22);put(g,rear);tap(g,KEY_E)
	ck(g.mounted and g.mount_blend<1.,"rear approach still entering")
	tap(g,KEY_E);settle_exit(g)
	print("EXIT_EARLY_CANCEL travel_m=",g.athlete.position.distance_to(rear)," landing=",g.athlete.position)
	ck(not g.mounted and g.athlete.position.distance_to(rear)<.02,"abort from far side returns to own feet")
	# Floor exercises keep their own origin; nobody should be moved a full
	# apparatus-length merely for standing up from a clear mat.
	var mat:Vector3=Stations.FLOOR_POINTS[1];put(g,mat);tap(g,KEY_F)
	ck(g.mounted and g.station==1,"actual F mounts clear mat");tap(g,KEY_E);settle_exit(g)
	ck(not g.mounted and g.athlete.position.is_equal_approx(mat),"clear mat returns to exact starting spot")
	# Someone stands on the old mat origin while the athlete was on the floor.
	put(g,mat);tap(g,KEY_F);person.position=mat;person.show();tap(g,KEY_E);settle_exit(g)
	ck(not g.mounted and g.athlete.position.distance_to(mat)>=.7599,"floor overlap can safely separate rather than trap the athlete")
	neutral(g)
	ck(g.save_game(),"actual save written")
	var stored:=g.save_store.read_slot(0) as Dictionary
	ck(stored.economy.balance==wallet_now and not stored.has("dismount_to"),"no position/transient fields in career slot")
	app.end_game();await process_frame;await process_frame;await app.start_slot(0);g=app.game
	ck(is_instance_valid(g) and g.session_ready and not g.mounted and not g.dismounting and g.athlete.position.is_finite(),"actual reopen: walkable normal mode")
	ck(g.economy.balance==wallet_now and is_equal_approx(g.total_training,dirty_training),"career survives reopen")
	# The regular E action must not plant an airborne athlete in a waiting
	# pose. Use an experienced test fixture; charge/release/catch by real
	# Space and Shift input and the actual exercise model, not a phase edit.
	g.set_process(false);g.set_physics_process(false);g.npc_crowd.request_population(6);g.npc_crowd._render_local_roster(true);neutral(g)
	for a in g.npc_crowd.agents:a.station=-1;a.phase="rest";a.timer=30.
	g.strength.fill(400.0);g.endurance.fill(300.0);g.grip_strength=400.0;g.explosive_power=150.0
	mount(g,0);g.choose(8);key(g,KEY_SPACE,true)
	for tick in 240:
		if g.trick_power>=.88:break
		g._physics_process(DT)
	ck(g.active and g.exercise==8 and g.trick_power>=.88,"actual advanced athlete winds up swing")
	key(g,KEY_SHIFT,true);key(g,KEY_SHIFT,false)
	for tick in 25:
		if g.athlete.position.y>=.28:break
		g._physics_process(DT)
	var airborne_y:float=g.athlete.position.y
	ck(g.trick_phase==1 and airborne_y>.20,"actual airborne phase above floor")
	var before_e:float=g.trick_time;tap(g,KEY_E)
	if g.trick_phase==1:g.rest()
	ck(not g.resting,"no active resting state while an airborne dismount is refused")
	var still_flying:bool=g.mounted and not g.dismounting and g.trick_phase==1 and g.trick_time>before_e
	ck(still_flying,"voluntary E cannot freeze or skip an airborne catch")
	var caught:=false
	if still_flying:
		for tick in 120:
			if g.trick_time/g.trick_duration()>=.80:break
			g._physics_process(DT)
		key(g,KEY_SHIFT,true);key(g,KEY_SHIFT,false);caught=g.trick_phase==2 and g.reps==1
		ck(caught,"existing catch rule still credits one actual trick")
		key(g,KEY_SPACE,false);tap(g,KEY_E);settle_exit(g)
		ck(not g.mounted and g.death_time<=0.,"regular dismount resumes after actual catch")
	else:
		# Keep the assertion count the same even on the pre-fix baseline.
		key(g,KEY_SPACE,false);ck(false,"catch skipped by legacy dismount");ck(false,"no post-catch exit possible")
	print("EXIT_AIR launch_y=",airborne_y," continued_after_E=",still_flying," caught=",caught)
	# Feed the regular client handler a station_denied event while the local
	# exit is surrounded. No second settlement and no indefinite claim.
	# The separate two-process witness exercises actual socket replication.
	settle_exit(g);neutral(g);mount(g,0)
	for i in 4:
		var blocker=g.npc_crowd.actors[i];blocker.position=Stations.center(0)+offsets[i];blocker.show();blocker.set_process(false)
	g.fatigue[0]=40.;g.rest()
	ck(not g.resting,"rest is queued, not active, until feet land")
	for tick in 46:g._physics_process(DT)
	var waiting_before:bool=g.dismounting and g.mounted
	var net=preload("res://online_client.gd").new();g.add_child(net);net.set_process(false);g.online_connection=net
	net.handle_packet({"type":"station_denied","station":0});g._process(.001)
	settle_exit(g)
	ck(not g.mounted and not g.dismounting and g.station_id==-1,"host revocation terminates even an enclosed release")
	if waiting_before:ck(g.athlete.position.is_equal_approx(Stations.center(0)),"revoked enclosed player steps down onto free current footprint")
	else:ck(false,"baseline never waited for clearance")
	ck(g.resting,"queued rest becomes active once actually off the apparatus")
	print("EXIT_REVOCATION was_waiting=",waiting_before," landed=",g.athlete.position," released=",not g.mounted)
	g.online_connection=null;net.queue_free()
	print("EQUIPMENT_EXIT checks=",tests," failures=",failures)
	app.quitting=true;app.end_game();app.queue_free();await process_frame;await process_frame;quit(0 if failures==0 else 1)
