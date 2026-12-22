extends SceneTree
# Real fresh solo yard and the ordinary NPC simulation; never set a rep or replace an opponent.
const Startup=preload("res://startup.gd")
const Slots=preload("res://save_slots.gd")
const Layout=preload("res://station_layout.gd")
const Meet=preload("res://meet_residents.gd")
const Origins=preload("res://npc_origins.gd")
const DT:=1.0/60.0
var checks:=0
var failures:=0
func expect(ok:bool,msg:String)->void:
	checks+=1
	if not ok:
		failures+=1;push_error(msg)
func _initialize()->void:call_deferred("run")
func run()->void:
	seed(92176)
	var dir:="user://meet_field_%d_%d"%[OS.get_process_id(),Time.get_ticks_usec()]
	var app:=Startup.new();app.store=Slots.new(dir,dir.path_join("legacy.json"));root.add_child(app)
	await process_frame
	await app.start_slot(0,"Тренер")
	var g=app.game
	if not is_instance_valid(g) or not g.session_ready:
		push_error("Fresh campus did not start");quit(1);return
	g.set_physics_process(false);g.set_process(false)
	var c=g.npc_crowd
	c.collect_humans()
	# Exercise the finite bound and cap/strength choices of all 3 real bench fields.
	for tier in range(3):
		var bid:int=90+tier
		var ok:bool=c.start_meet_heat(bid,tier,6,Meet.LOADS[tier],5)
		expect(ok,"At least one real available bench entrant at tier %d"%tier)
		var rows:Array=c.meet_scores(bid)
		expect(rows.size()>0 and rows.size()<=2 and rows.all(func(r):return r.station in [2,8] and c.agents[r.id].kg==Meet.LOADS[tier] and r.score==0),"Finite bench lanes and advertised weights")
		c.end_meet_heat(bid)
		expect(c.meet_scores(bid).all(func(r):return r.done and r.score==0) and not c.start_meet_heat(bid,tier,6,Meet.LOADS[tier],5),"Closing an unstarted heat releases its walks without inventing results or replay")
	var checkpoint:Array=c.checkpoint_data()
	expect(not c.start_meet_heat(100,0,6,NAN,5) and not c.start_meet_heat(100,2,6,35,5) and not c.start_meet_heat(100,0,0,0,5) and not c.start_meet_heat(-1,0,0,0,6),"Malformed conditions rejected")
	expect(c.checkpoint_data()==checkpoint,"Rejected requests do not mutate a resident")
	c.world_duel={"phase":"npc","id":0}
	expect(not c.start_meet_heat(100,0,0,0,6) and c.checkpoint_data()[0].meet_field==checkpoint[0].meet_field,"Existing genuine 1×1 cannot be replaced")
	c.world_duel.clear()
	var started:bool=c.start_meet_heat(100,0,0,0,6)
	expect(started,"Open the heat at an actual outdoor bar")
	if not started:
		app.queue_free();await process_frame;quit(1);return
	var rows:Array=c.meet_scores(100)
	var ids:Array=[];var lanes:Array=[6];var no_duplicates:=true;var names_ok:=true
	for row in rows:
		var id:int=row.id;var lane:int=row.station
		if id in ids or lane in lanes:no_duplicates=false
		ids.append(id);lanes.append(lane)
		names_ok=names_ok and row.name==Origins.display_name(c.profiles[id],id) and c.protected_resident(id) and Layout.station_type(lane)==0 and c.agents[id].phase=="walk" and not c.agents[id].path.is_empty() and row.score==0
	expect(rows.size()>=1 and rows.size()<=3 and no_duplicates and names_ok,"Present, real named opponents have distinct walkable lanes")
	expect(c.start_meet_heat(100,0,0,0,6) and c.meet_scores(100)==rows and not c.start_meet_heat(101,0,0,0,6),"Retry reuses exactly the same field")
	expect(c.invitation_busy() and not c.start_duel(ids[0],0,0,[]).is_empty() and not c.begin_player_talk(ids[0],"solo",c.agents[ids[0]].pos).is_empty(),"No invite may steal the meet's athlete or launch a simultaneous casual heat")
	expect(6 not in c.occupied() and not c.meet_lane_reserved(6) and c.meet_lane_reserved(lanes[1]) and c.pick_station(0,ids[0],[])!=6,"Player's station stays free to the player but is excluded from resident plans")
	var old_target:int=c.population_target;c.apply_population_target(1)
	expect(ids.all(func(id):return not c.agents[id].get("population_absent",false)),"Population reduction cannot despawn reserved entrants")
	c.apply_population_target(old_target)
	var pose_seen:=false;var trained:={};var measured:={};var seen_walk:=false;var frozen:=false;var seen_progress:=false;var scores_agree:=true;var stable:=true;var cp_ok:=false
	for r in rows:measured[int(r.id)]=0
	for tick in range(10080):
		c.simulate(DT,[])
		if tick%12!=0:continue
		rows=c.meet_scores(100)
		for r in rows:
			var id:int=r.id;var a:Dictionary=c.agents[id]
			if a.phase=="walk" and float(a.speed)>.05:seen_walk=true
			if a.phase=="train" and a.station==r.station:
				trained[id]=true
				if not r.done and int(a.reps)!=int(r.score):scores_agree=false
				if float(a.height)>0.05 and a.work_time>0.0:
					seen_progress=true
					if not pose_seen:
						c._render_local_roster(false)
						var actor=c.actors[id];var pose:Array=actor.snapshot
						pose_seen=actor.visible and pose.size()==19 and int(pose[4])==1 and int(pose[5])==0 and float(pose[6])>0.05 and Layout.remote_station(pose)==r.station
			if int(r.score)<int(measured[id]):stable=false
			measured[id]=int(r.score)
		if not frozen and rows.any(func(r):return not r.done and int(r.score)>=1):
			var before:Array=rows.duplicate(true)
			var cp:Array=c.checkpoint_data()
			var saved_profiles:Array=c.profiles.duplicate(true)
			cp_ok=cp[0].size()<=100 and Meet.valid(cp[0].meet_field,cp.size()) and Meet.scores(cp,saved_profiles,100)==before
			c.become_authority(saved_profiles,cp)
			frozen=before==c.meet_scores(100) and c.start_meet_heat(100,0,0,0,6)
		if not rows.is_empty() and rows.all(func(r):return r.done):break
	print("Observed real meet: ",rows)
	expect(seen_walk and not trained.is_empty() and seen_progress,"Visible residents actually walked, mounted and flexed through the real exercise")
	expect(pose_seen,"Visible in-world actor receives the mounted movement on its assigned station")
	expect(cp_ok and frozen,"Checkpoint/guest view and resumed authority retain lanes and the actual in-flight score")
	expect(scores_agree and stable and rows.any(func(r):return r.score>0) and rows.all(func(r):return r.done),"Real reps alone advance persistent scores through completion")
	var final_rows:Array=rows.duplicate(true)
	c.end_meet_heat(100)
	expect(c.meet_scores(100)==final_rows and not c.invitation_busy(),"Releasing a completed tournament cannot change its results")
	# An active lifter must continue the ordinarily earned set even if a clock closes a heat early.
	var found:=false
	var waited:=0
	for tick in range(14400):
		if tick%120==0:
			for lane in [5,2,8]:
				if c.start_meet_heat(101,0,6,35.0,lane):found=true;break
			if found:break
		c.simulate(DT,[])
		waited+=1
	print("Bench field waited for free equipment: %.1f s"%(waited*DT))
	expect(found,"A later bench heat waits for genuinely available residents and equipment without taking another set")
	var released:=false
	for tick in range(5700 if found else 0):
		c.simulate(DT,[])
		if tick%9!=0:continue
		for r in c.meet_scores(101):
			var a:Dictionary=c.agents[int(r.id)]
			if not r.done and a.phase=="train" and a.work_time>0.2:
				var work:float=a.work_time;var count:int=r.score
				c.end_meet_heat(101);c.simulate(DT,[])
				released=a.work_time>work and c.meet_scores(101).all(func(q):return q.done) and c.meet_scores(101).filter(func(q):return q.id==r.id)[0].score==count
				break
		if released:break
	expect(released,"Closing a running heat freezes its actual score without cutting the real set")
	# Desktop resident checkpoints are shared, individual careers are not.
	var foreign:Array=c.checkpoint_data()
	var historical:Array=c.profiles.duplicate(true)
	var athlete_id:int=foreign[0].meet_field.lanes[0].id
	var phase_before:String=foreign[athlete_id].phase;var work_before:float=foreign[athlete_id].work_time
	foreign[0].meet_field.scope="career:other-slot:1"
	foreign[0].meet_field.active=true
	c.become_authority(historical,foreign)
	expect(c.meet_scores(101).is_empty() and not c.invitation_busy(),"Another slot's event and G lock never leak into a new career")
	expect(c.agents[athlete_id].phase==phase_before and c.agents[athlete_id].work_time==work_before,"Detaching the old scoreboard never wipes its athlete's actual training")
	expect(not c.agents[0].has("meet_field"),"Old shared roster cannot retire the new slot's next low event ID")
	print("MEET_RESIDENTS: %d checks, %d failures"%[checks,failures])
	app.queue_free();await process_frame;quit(1 if failures else 0)
