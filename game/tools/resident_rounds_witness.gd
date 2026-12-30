extends SceneTree
## Same observation on #778 and candidate. The pedestrian and all thirty residents
## come from a fresh real Startup career. No NPC is repositioned or given a route.
const Startup=preload("res://startup.gd")
const Slots=preload("res://save_slots.gd")
const District=preload("res://district_map.gd")
const FPS=30
# Coordinates measured from the real fruit bins, shop counter, tournament board
# and two existing campus maps. Observation below does not depend on route tags.
const VIEW=[
	[Vector3(-6.40,0,16.3),Vector3(-7.70,0,16.3)],
	[Vector3(-6.40,0,21.7),Vector3(-7.70,0,21.7)],
	[Vector3(11.25,0,17.4),Vector3(13.40,0,17.7)],
	[Vector3(11.25,0,20.6),Vector3(13.40,0,20.3)],
	[Vector3(15.85,0,2.55),District.EVENT_BOARD],
	[Vector3(15.85,0,5.45),District.EVENT_BOARD],
	[Vector3(-4.3,0,32.45),Vector3(-4.3,0,31.)],
	[Vector3(4.,0,16.45),Vector3(4.,0,15.)]
]
var bad:=0
var checks:=0
func ck(value:bool,note:String)->void:
	checks+=1
	if not value:
		bad+=1
		printerr("FAIL ",note)
func _initialize()->void:call_deferred("run")
func run()->void:
	if DisplayServer.get_name()!="headless" or not OS.get_user_data_dir().replace("\\","/").contains("/dvor-npc-qa."):
		printerr("Needs headless plus an isolated dvor-npc-qa.<name> data root.");quit(2);return
	var after:=OS.get_cmdline_user_args().has("--expect-outings")
	var trace_path:=OS.get_environment("DVOR_ROUNDS_TRACE")
	var trace_rows:=[]
	seed(781613)
	var directory:="user://rounds_%d"%OS.get_process_id()
	var app:=Startup.new(); app.store=Slots.new(directory,directory+"/unused.json")
	root.add_child(app);await process_frame;await app.start_slot(0,"Сосед")
	var g=app.game
	ck(is_instance_valid(g) and g.session_ready,"actual Startup → fresh slot")
	if not is_instance_valid(g):app.queue_free();await process_frame;quit(1);return
	g.set_process(false);g.set_physics_process(false)
	var c=g.npc_crowd
	ck(c.authority and not c.online and c.agents.size()==30,"solo authority, 30 ordinary residents")
	var initial_player:Vector3=g.athlete.position
	var initial_money:int=g.economy.balance
	c.collect_humans()
	var previous:=[];var in_view:=[];var visits:Dictionary={};var places:Dictionary={};var memory:Dictionary={}
	var dist_all:Array=[];var start_pos:Array=[];var tags:=[];var returning:Dictionary={};var individual_rounds:Dictionary={}
	var peak_outbound:=0.;var peak_return:=0.;var outward_frames:=0;var return_frames:=0;var returns:=0;var due:=0;var bodies_bad:=0;var moved_past:=[];var samples:=0
	for i in 30:
		var pos:Vector3=c.agents[i].pos
		previous.append(pos);start_pos.append(pos);in_view.append(-1.);dist_all.append(0.);tags.append("");moved_past.append(false)
	ck(c.profiles[27].name=="Юрий" and c.profiles[28].name=="Василий" and c.profiles[29].name=="Пётр","legacy resident indices and identities")
	for mark in VIEW:
		ck(not g.walk_static_blocked(mark[0]),"authored observation point physically open %s"%str(mark[0]))
	var simulation_seed:=94771
	var optional_seed:=OS.get_environment("DVOR_ROUNDS_SEED")
	if optional_seed.is_valid_int():simulation_seed=int(optional_seed)
	seed(simulation_seed)
	for frame in range(FPS*225):
		# Use production traffic, occupancy, path integration and social logic.
		# Weather stays at the career's initial clear setting, game time is not fast-forwarded.
		c.simulate(1./FPS,g.remote_occupied_stations())
		if not trace_path.is_empty() and frame%FPS==0:
			var sample:=[]
			for idx in range(10,30):
				var r:Dictionary=c.agents[idx];var pt:Vector3=r.pos
				sample.append([snappedf(pt.x,.01),snappedf(pt.z,.01),str(r.phase),str(r.social_kind),str(r.social_next),snappedf(float(r.yaw),.01)])
			trace_rows.append(sample)
		for i in range(10,30):
			var a:Dictionary=c.agents[i]
			var pos:Vector3=a.pos
			var step:float=pos.distance_to(previous[i])
			dist_all[i]+=step
			if pos.distance_to(start_pos[i])>4.:moved_past[i]=true
			var tag:=str(a.get("social_next",""))
			if step>.21 and (not tag.is_empty() or not str(tags[i]).is_empty()):
				print("ROUND_CONTINUITY id=",i," tick=",frame," old_tag=",tags[i]," tag=",tag," phase=",a.phase," previous=",previous[i]," next=",pos," step=",step)
			if tag.begins_with("visit:") or str(tags[i]).begins_with("visit:"):
				peak_outbound=maxf(peak_outbound,step);outward_frames+=1
			if tag.begins_with("back:") or str(tags[i]).begins_with("back:"):
				peak_return=maxf(peak_return,step);return_frames+=1
			if tag.begins_with("visit:") and not str(tags[i]).begins_with("visit:"):due+=1
			if tag.begins_with("back:") and not str(tags[i]).begins_with("back:"):
				returning[i]=Vector3(a.path[-1]) if not a.path.is_empty() else Vector3.INF
			if str(tags[i]).begins_with("back:") and not tag.begins_with("back:") and returning.has(i):
				if pos.distance_to(returning[i])<.15:
					returns+=1
					individual_rounds[i]=true
				returning.erase(i)
			if not District.contains_resident(pos) or bool(a.away):bodies_bad+=1
			previous[i]=pos;tags[i]=tag
			if frame%5!=0:continue
			samples+=1
			var spot:=-1
			if str(a.phase)=="social" and str(a.social_kind)=="lookaround" and float(a.speed)<.10:
				for n in VIEW.size():
					var goal:Vector3=VIEW[n][0];var focus:Vector3=VIEW[n][1]
					var diff:=focus-pos
					if pos.distance_to(goal)<.15 and absf(angle_difference(float(a.yaw),atan2(-diff.x,-diff.z)))<.15:
						spot=n;break
			if spot<0:in_view[i]=-1.;continue
			if float(in_view[i])<0:in_view[i]=0.
			in_view[i]+=5./FPS
			if float(in_view[i])>=2.0 and float(in_view[i])<2.+5./FPS:
				visits[i]=int(visits.get(i,0))+1;places[spot]=int(places.get(spot,0))+1
				if not memory.has(i):memory[i]=[]
				memory[i].append([spot,roundi(frame/float(FPS))])
	ck(bodies_bad==0,"all simulated residents remain present and within the playable campus")
	ck(initial_player.is_equal_approx(g.athlete.position) and initial_money==g.economy.balance,"no player movement or money change")
	if after:
		ck(visits.size()>=4 and places.size()>=4,"natural visits: several independent residents actually stop facing different fixtures")
		ck(returns>=3 and individual_rounds.size()>=3,"completed on-foot outings and returns to original home markers")
		ck(peak_outbound<.21 and peak_return<.21,"no jump on either leg including transition")
	else:
		ck(due==0 and returns==0,"#778 controls: no new outing is tagged")
	# Persist precisely the production transport snapshot used by the unchanged host validator.
	if not trace_path.is_empty():
		var names:=[]
		for i in range(10,30):names.append(c.profiles[i].name)
		var tf=FileAccess.open(trace_path,FileAccess.WRITE)
		if tf:
			tf.store_string(JSON.stringify({"site_bounds":[-38,-32,38,36],"start_slot":10,"sample_hz":1,"names":names,"frames":trace_rows}))
			tf.close()
	var out:=OS.get_environment("DVOR_ROUNDS_CHECKPOINT")
	if not out.is_empty():
		var file=FileAccess.open(out,FileAccess.WRITE)
		if file:file.store_string(JSON.stringify({"checkpoint":c.checkpoint_data(),"profiles":c.profiles,"states":c.snapshots()}));file.close()
	print("ROUND_OBS ",JSON.stringify({"seconds":225,"simulation_seed":simulation_seed,"fps_step":FPS,"observations":samples,"departures":due,"face_visits":visits,"seen_places":places,"visits_detail":memory,"completed_returns":returns,"returners":individual_rounds.keys(),"walk_frames":outward_frames,"return_frames":return_frames,"max_step_m":peak_outbound,"max_return_step_m":peak_return,"civilian_walked_m":dist_all.slice(10),"moved_over_4m":moved_past.count(true),"out_of_bounds":bodies_bad,"player_coins":g.economy.balance,"checks":checks,"failures":bad}))
	app.queue_free();await process_frame;quit(1 if bad else 0)
