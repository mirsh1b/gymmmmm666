extends SceneTree
## Real E-mounted local actor, actual autonomous planner, and actual Remote
## renderer replay of the same private packets. Visual presence, never a new
## inventory or a claim that the existing attachment jump is animated.
const MAIN=preload("res://main.tscn")
const Slots=preload("res://save_slots.gd")
const Stations=preload("res://station_layout.gd")
const Iron=preload("res://free_weights.gd")
const Plates=preload("res://plate_load.gd")
const Remote=preload("res://remote_athlete.gd")
const Online=preload("res://online_client.gd")
const Crowd=preload("res://npc_crowd.gd")
const Train=preload("res://npc_training.gd")
const Observer=preload("res://world/bench_prop_visibility.gd")
var g;var app;var net;var dt:=1./60.;var sid:=2;var bad:=0;var checks:=0
var local_frames:=0;var peer_frames:=0;var npc_frames:=0;var guest_frames:=0;var failed_frames:=0
var packets:Dictionary={};var recording:=false;var stage:="";var phases:Dictionary={};var serial:=0
func ck(ok:bool,msg:String)->void:
	checks+=1
	if not ok:
		bad+=1
		if bad<15:push_error(msg)
func isolated_profile()->bool:
	var env_name:="APPDATA" if OS.get_name()=="Windows" else "XDG_DATA_HOME"
	var env_root:=OS.get_environment(env_name)
	if env_root.is_empty():return false
	var data:=env_root.replace("\\","/").simplify_path().trim_suffix("/")
	var folder:=OS.get_user_data_dir().replace("\\","/").simplify_path().trim_suffix("/")
	if not data.is_absolute_path() or not folder.begins_with(data+"/"):return false
	for part in data.split("/",false):
		if part=="dvor-bench-prop-qa" or part.begins_with("dvor-bench-prop-qa."):return true
	var audit:=RegEx.create_from_string("^DvorAudit_[0-9a-f]{32}$")
	var name:=folder.get_file()
	var project:=ProjectSettings.globalize_path("res://").replace("\\","/").simplify_path().trim_suffix("/")
	return (audit.search(name)!=null and data.get_file()=="data"
		and data.get_base_dir().get_file().begins_with("dvor-audit-project-")
		and project==data.get_base_dir().path_join("project")
		and bool(ProjectSettings.get_setting("application/config/use_custom_user_dir",false))
		and String(ProjectSettings.get_setting("application/config/custom_user_dir_name",""))==name)
func _initialize()->void:call_deferred("run")
func parked(id:int)->Node3D:
	return g.yard.specialty.free_bars[id].get_node("ParkedEZ") if id==16 else g.yard.rack_bars[Stations.rack_index(id)]
func rod(actor,id:int)->Node3D:
	if id!=16:return actor.bar
	var gear=actor.hand_equipment
	if is_instance_valid(gear) and gear.active_ex==23 and is_instance_valid(gear.scott):return gear.scott
	return null
func visible(n:Node3D)->bool:return is_instance_valid(n) and n.is_visible_in_tree()
func other_racks(id:int)->void:
	for other in Observer.TARGETS:
		if other!=id and not g.all_occupied_stations().has(other):ck(visible(parked(other)),"Unrelated parked implement never disappears")
func witness(id:int,actor,label:String)->void:
	var a:=visible(parked(id));var b:=visible(rod(actor,id))
	ck(int(a)+int(b)==1,"Exactly one physical parked-or-held rod: "+label+" sid="+str(id)+" parked="+str(a)+" held="+str(b))
	other_racks(id)
func packet()->Array:
	var p:Vector3=g.athlete.global_position
	return [p.x,p.y,p.z,g.athlete.rotation.y,int(g.mounted),g.exercise,g.height,g.sway,g.form,g.mass,g.grip,int(g.bench_failed),smoothstep(0.,1.,g.mount_blend),g.growth.duplicate(),2,-1.,0.,g.reps,0.]
func local_observe()->void:
	local_frames+=1;witness(sid,g.athlete,"local "+stage)
	if g.mounted:
		ck(g.station_id==sid and not g.all_occupied_stations().has(sid),"Local mount remains same exclusive reservation")
		if sid==16:
			ck(is_equal_approx(g.mass,Iron.scott_total(g.scott_stack)),"Paid selected EZ load unchanged")
			if visible(rod(g.athlete,sid)):ck(is_equal_approx(g.athlete.hand_equipment.displayed_mass,g.mass),"Real carried EZ uses actual selected load")
		else:ck(g.yard.rack_stacks[Stations.rack_index(sid)]==g.bench_stack and Plates.matches(g.bench_stack,g.mass),"Parked/carry load remains actual selected stack")
	if g.bench_failed and g.failed:
		failed_frames+=1;ck(visible(g.athlete.bar) and not visible(parked(sid)),"Genuine strength-failed held bar remains visible")
	if recording:
		if not packets.has(sid):packets[sid]=[]
		packets[sid].append([packet(),g.station_id,g.bench_stack.duplicate(),g.scott_stack.duplicate()])
func tick(n:int,watch:=true)->void:
	for i in n:
		g._physics_process(dt);g._process(dt)
		if watch:local_observe()
func key(k:Key,on:bool)->void:
	var e:=InputEventKey.new();e.keycode=k;e.physical_keycode=k;e.pressed=on
	Input.parse_input_event(e);Input.flush_buffered_events()
func tap()->void:
	key(KEY_E,true);tick(1);key(KEY_E,false);tick(1)
func approach(id:int)->void:
	sid=id;g.walk_pos=Stations.center(id)+Vector3.BACK*1.05;g.athlete.position=g.walk_pos;g.refresh_hud();tick(4,false)
func local_route(id:int,hz:int,record:=false)->void:
	dt=1./float(hz);recording=false;approach(id);stage="early entry";tap();tick(ceili(float(hz)*.15))
	ck(g.mounted and g.mount_blend<.80 and visible(parked(id)),"Real early E retains parked rod")
	stage="early reversal";tap();tick(ceili(float(hz)*.85));ck(not g.mounted and visible(parked(id)),"Early E reversal restores without taking rod")
	approach(id);recording=record;stage="entry";tap();tick(ceili(float(hz)*.85))
	ck(g.mounted and g.mount_blend>=.999 and visible(rod(g.athlete,id)) and not visible(parked(id)),"Actual complete mount carries exactly one rod")
	if id==16:
		stage="loaded EZ";g.bench_plate_select.select(2);g.edit_bench_plates(1);tick(2)
		ck(Iron.scott_total(g.scott_stack)==g.mass and visible(rod(g.athlete,id)),"Ordinary selected EZ plates keep carried rod")
	if recording:
		# Let a real remote renderer reach the existing asymptotic mount
		# threshold against repeated fully mounted authoritative packets.
		stage="stable contact packets";tick(35)
	stage="exit";tap();tick(ceili(float(hz)*.9));recording=false
	ck(not g.mounted and g.station_id==-1 and visible(parked(id)),"Physical E release returns rod and reservation")
# Repeated actual rack updates while the real E-mounted actor has not yet
# reached the carried rod must not hide and re-show the stationary implement.
# Signal counts measure real Node3D visibility changes, not script assignments.
func stable_entry_visibility_traffic(id:int)->void:
	dt=1./60.;recording=false;approach(id);stage="entry visibility traffic";tap()
	ck(g.mounted and g.station_id==id and visible(parked(id)) and not visible(rod(g.athlete,id)),"Early E establishes real parked-only state")
	var owner:Node3D=g.yard.specialty.free_bars[id] if id==16 else parked(id)
	var changes:Array=[0]
	var count_change:=func()->void: changes[0]+=1
	owner.visibility_changed.connect(count_change)
	# No physics/pose is advanced, so all 1000 updates have identical inputs.
	var iterations:=1000
	var start_time:=Time.get_ticks_usec()
	for i in iterations:g.update_racks()
	var elapsed:=Time.get_ticks_usec()-start_time
	owner.visibility_changed.disconnect(count_change)
	print("BENCH_PROP_VISIBILITY_TRAFFIC sid=",id," updates=",iterations," signals=",changes[0]," usec=",elapsed)
	ck(changes[0]==0,"Stable parked-only state has no redundant visibility notifications")
	witness(id,g.athlete,"repeated stable entry")
	stage="entry traffic release";tap();tick(60)
	ck(not g.mounted and visible(parked(id)),"Traffic test leaves actual reservation and all stock returned")

func strength_failure()->void:
	dt=1./60.;approach(2);stage="heavy entry";tap();tick(60)
	g.bench_plate_select.select(Plates.VALUES.size()-1)
	for i in 4:g.edit_bench_plates(1)
	ck(Plates.matches(g.bench_stack,g.mass) and g.mass>=200.,"Genuine selected heavy barbell load")
	var before:Array=g.bench_stack.duplicate();var mass:float=g.mass;stage="genuine strength failure";key(KEY_SPACE,true)
	for i in 180:
		tick(1)
		if g.failed:break
	key(KEY_SPACE,false);tick(30)
	ck(g.failed and g.bench_failed and g.reps==0 and g.mass==mass and g.bench_stack==before and failed_frames>0,"Actual effort fails without fabricated rep or dropped rendering")
	stage="failed release";tap();tick(65);ck(not g.mounted and visible(parked(2)),"Failed E releases exact loaded rod normally")
func end_render_frame()->void:
	# No new manual physics/pose is advanced while the idle resample drains.
	# The real parent-child order is the one above, then deferred visibility.
	await process_frame
	if g.yard.bench_prop_visibility.queued:await process_frame
	ck(not g.yard.bench_prop_visibility.queued,"Deferred visibility resample drained before next logical pose")
func feed_peer(remote:Node3D,rec:Array)->void:
	serial+=1;var p:Array=rec[0];var actual_sid:int=rec[1]
	net.players={"guest":p};net.player_stations={"guest":actual_sid} if actual_sid>=0 else {}
	if actual_sid>=0 and Stations.rack_index(actual_sid)>=0:net.rack_stacks[Stations.rack_index(actual_sid)]=rec[2].duplicate()
	var t:=1000+serial*17
	# The real parent rack update happens before the remote child draws.
	g.update_racks();remote.set_snapshot(p,"guest",t,1,t);remote.pose_interval=0.;remote._process(1./60.)
	await end_render_frame()
func peers_test()->void:
	var remote:=Remote.new();g.add_child(remote);remote.set_process(false);g.remote_players["guest"]=remote;net.ready_online=true;net.role="host"
	remote.set_motion({"height_cm":178,"strength_ratio":1.0,"bench_entry_style":1})
	for id in [2,16]:
		var held_sample:Array=[];var saw_hold:=false
		for rec:Array in packets[id]:
			await feed_peer(remote,rec);peer_frames+=1;witness(id,remote.actor,"live peer")
			if visible(rod(remote.actor,id)):
				saw_hold=true
				if float(rec[0][12])>=.999:held_sample=rec
		ck(saw_hold and visible(parked(id)),"Real peer carried and released both types")
		if not held_sample.is_empty():
			for n in 40:await feed_peer(remote,held_sample)
			ck(visible(rod(remote.actor,id)) and not visible(parked(id)),"Unique authoritative peer replaces parked rod")
			var original_pos:Vector3=remote.global_position
			remote.global_position=Stations.center(id)+Vector3.BACK*10.;g.update_racks();await process_frame
			ck(visible(parked(id)),"Distant stale visual cannot remove parked rod");remote.global_position=original_pos
			remote.hide();g.update_racks();await process_frame
			ck(visible(parked(id)),"Hidden remote actor does not remove visible parked rod");remote.show()
			remote.network_frozen=true;g.update_racks();await process_frame
			ck(visible(parked(id)),"Frozen network visual cannot remove parked rod");remote.network_frozen=false
			# Duplicate canonical claims are rejected even when occupancy list
			# deduplicates station IDs; no unverified handoff is invented.
			net.players["second"]=held_sample[0];net.player_stations["second"]=id;g.update_racks();await process_frame
			ck(visible(parked(id)),"Ambiguous peer claim leaves real parked rod visible")
			net.players.erase("second");net.player_stations.erase("second")
			var malformed:Array=held_sample[0].duplicate(true);malformed[4]=1.7;net.players["guest"]=malformed;g.update_racks();await process_frame
			ck(visible(parked(id)),"Malformed mounted flag cannot attest ownership");net.players["guest"]=held_sample[0]
			var wrong:=2 if id==16 else 5
			net.player_stations["guest"]=wrong;g.update_racks();await process_frame
			ck(visible(parked(id)) and visible(parked(wrong)),"Wrong canonical station fails closed for both rods")
			net.players.clear();net.player_stations.clear();g.update_racks();await process_frame
			ck(visible(parked(id)),"Removed reservation never hides parked rod")
			# Reset the stale actor using actual final replay, not an invented prop.
			for n in 40:await feed_peer(remote,packets[id][-1])
	net.ready_online=false;net.players.clear();net.player_stations.clear();g.remote_players.clear();remote.queue_free();await process_frame
func draw_npc(c,i:int,snapshot:Array)->void:
	var a:Dictionary=c.agents[i];var p:Dictionary=c.profiles[i];var r=c.actors[i]
	r.set_social(a,true);r.actor.set_muscle_power(p.power)
	r.set_npc_snapshot(snapshot,p.name,"",true,false,Train.ratio(p,a.ex,a.kg,a.grip,bool(a.transition)))
	r.pose_interval=0.;r._process(1./60.)
func npc_test()->void:
	var c=g.npc_crowd;var money:int=g.economy.balance;var guest_packets:Array=[]
	# Only the time of each resident's own planned exercise is selected;
	# the planner, approach, selected load, paid work and retreat are real.
	for ex in [6,23]:
		var i:=3 if ex==23 else -1
		if i<0:
			for candidate in c.profiles.size():
				if Crowd.Origins.plan(c.profiles[candidate]).has(ex):i=candidate;break
		ck(i>=0,"Found genuine planned resident "+str(ex))
		if i<0:continue
		for a:Dictionary in c.agents:a.timer=10000.0
		var p:Dictionary=c.profiles[i];p.cursor=Crowd.Origins.plan(p).find(ex);p.goal_cursor=0
		c.begin_plan(i,[]);var a:Dictionary=c.agents[i];var id:int=a.station;var load:float=a.kg
		ck(a.ex==ex and a.phase=="walk" and id in Observer.TARGETS,"Normal resident planner chooses actual station/load")
		if a.ex!=ex or id not in Observer.TARGETS:continue
		c.render_roster(c.profiles,c.snapshots());c.actors[i].set_process(false);var warmed:=false;var saw_held:=false;var saw_exit:=false
		for t in 10800:
			c.simulate(1./60.,[])
			if a.phase=="walk" and a.pos.distance_to(Stations.center(id)+Vector3.BACK*1.25)<1.9:warmed=true
			if warmed and str(a.phase) in ["walk","mount","train","failed","exit","fall"]:
				var s:Array=c.snapshots()[i]
				g.update_racks();draw_npc(c,i,s);await end_render_frame()
				if a.phase!="walk":
					npc_frames+=1;witness(id,c.actors[i].actor,"real NPC "+str(a.phase));ck(c.occupied().has(id) and is_equal_approx(float(a.kg),load),"Actual NPC reservation and weight retained")
					saw_held=saw_held or visible(rod(c.actors[i].actor,id));saw_exit=saw_exit or a.phase=="exit"
					if ex==23 and visible(rod(c.actors[i].actor,id)):ck(is_equal_approx(c.actors[i].actor.hand_equipment.displayed_mass,load),"Real loaded NPC EZ rod")
					# Save actual Scott packets to exercise guest NPC read-only branch.
					if ex==23 and (a.phase!="train" or t%15==0):guest_packets.append([s.duplicate(true),a.duplicate(true),id,i])
			elif a.phase=="rest" and warmed:break
		g.update_racks();ck(saw_held and saw_exit and visible(parked(id)),"Actual NPC completed/failed set and returned implement")
	ck(g.economy.balance==money,"Rendering never changes player balance")
	# Same authoritative emitted Scott packets, now consumed as a guest NPC.
	# No transport is opened and no player save is touched.
	if not guest_packets.is_empty():
		var info:Array=guest_packets[0];var i:int=info[3];var id:int=info[2];var remote=c.actors[i];var old_authority:bool=c.authority;var old_online:bool=c.online
		c.authority=false;c.online=true;net.ready_online=true;net.npc_stations=[id];net.players.clear();net.player_stations.clear();var saw_guest:=false
		remote.pose_interval=0.
		for rec:Array in guest_packets:
			var s:Array=rec[0];net.npc_states=[];net.npc_states.resize(c.actors.size());net.npc_states[i]=s
			serial+=1;var t:=1000+serial*17;g.update_racks();remote.set_social(rec[1],true);remote.set_npc_snapshot(s,"Guest NPC", "",false,true,1.0,t,2);remote._process(1./60.);await end_render_frame()
			guest_frames+=1;witness(id,remote.actor,"authoritative guest NPC");saw_guest=saw_guest or visible(rod(remote.actor,id))
		net.npc_stations.clear();net.npc_states.clear();g.update_racks();await process_frame
		ck(saw_guest and visible(parked(id)),"Guest uses actual packet/rod and then releases parked identity")
		c.authority=old_authority;c.online=old_online;net.ready_online=false
func run()->void:
	if not isolated_profile():printerr("Dedicated dvor-bench-prop-qa or project_audit private profile required");quit(2);return
	seed(7082);app=MAIN.instantiate();var prefix:="user://bench_prop_%d"%Time.get_ticks_usec();app.store=Slots.new(prefix,prefix+"/legacy.json")
	ck(app.store.write_slot(0,{"nickname":"Грифы", "version":11,"height_cm":178,"yard_population":30,"strength":[35.,35.,35.,35.,35.,35.],"endurance":[80.,80.,80.,80.,80.,80.]})==OK,"Private real fixture")
	root.add_child(app);await process_frame;await app.start_slot(0,"Грифы");g=app.game;g.set_process(false);g.set_physics_process(false);g.npc_crowd.set_process(false)
	for a:Dictionary in g.npc_crowd.agents:a.timer=10000.0
	stable_entry_visibility_traffic(2);stable_entry_visibility_traffic(16)
	if OS.get_cmdline_user_args().has("--visibility-traffic-only"):
		print("BENCH_PROP_VISIBILITY_ONLY checks=",checks," failures=",bad)
		app.queue_free();await process_frame;quit(1 if bad else 0);return
	for id in [2,5,8,16]:local_route(id,60,id in [2,16])
	for hz in [30,120]:
		for id in [2,16]:local_route(id,hz)
	strength_failure()
	# A disconnected real client provides only synthetic packet fields. No
	# connect_browser/connect_to_world/send or client processing is called.
	net=Online.new();g.add_child(net);g.online_connection=net;net.set_process(false);net.ready_online=false
	await peers_test();await npc_test()
	ck(local_frames>0 and peer_frames>0 and npc_frames>0 and guest_frames>0 and failed_frames>0,"Actual local, peer, NPC, guest and failure coverage")
	print("BENCH_PROP_PRESENCE checks=",checks," failures=",bad," local_frames=",local_frames," peer_frames=",peer_frames," npc_frames=",npc_frames," guest_frames=",guest_frames," failure_frames=",failed_frames)
	app.queue_free();await process_frame;quit(1 if bad else 0)
