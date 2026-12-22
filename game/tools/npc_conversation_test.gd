extends SceneTree
const Game=preload("res://game.gd")
const Slots=preload("res://save_slots.gd")
const Bank=preload("res://npc_conversation_bank.gd")
const Layout=preload("res://station_layout.gd")
var failures:=0
func _initialize() -> void:
	call_deferred("_run")
func check(v: bool,msg: String) -> void:
	if not v:
		failures+=1
		push_error(msg)
func _run() -> void:
	check(Bank.count_unique()==6144,"6144 unique rendered lines")
	for topic in range(Bank.TOPICS.size()):
		for turn in range(6):
			for i in range(48):
				var line:=Bank.line(topic,turn,{},float(i)/48.0)
				check(not line.is_empty() and line.length()<=160,"valid bounded dialogue")
	var dir:="user://conversation_test_%d" % OS.get_process_id()
	var store:=Slots.new(dir)
	var g:=Game.new()
	g.slot_index=0
	g.save_store=store
	g.save_game()
	root.add_child(g)
	for i in range(4):
		await process_frame
	g.set_process(false)
	g.set_physics_process(false)
	var c=g.npc_crowd
	for i in range(30):
		var agent: Dictionary=c.agents[i]
		agent.phase="rest"
		agent.timer=999.0
		agent.station=-1
		agent.social_kind=""
		agent.speech_left=0.0
		if i>=2:
			agent.pos=Vector3(32,0,35)
	var a: Dictionary=c.agents[0]
	var b: Dictionary=c.agents[1]
	a.pos=Vector3(0,0,6)
	b.pos=Vector3(0,0,7.2)
	a.social_target=1
	b.social_target=0
	a.phase="social"
	b.phase="social"
	a.social_kind="chat"
	b.social_kind="chat_wait"
	check(c.arrive_chat(0),"physical pair starts dialogue")
	var last_turn:=0
	var seen: Array=[]
	var speakers: Array=[]
	for i in range(60*60):
		c.simulate(1.0/60.0,[])
		if int(a.life.chat_turn)>last_turn:
			last_turn=int(a.life.chat_turn)
			var speaker:=0 if last_turn%2==1 else 1
			speakers.append(speaker)
			seen.append(str(c.agents[speaker].speech))
			check(float(c.agents[1-speaker].speech_left)<=0.01,"only one speaker at a time")
		if speakers.size()==6:
			break
	check(speakers==[0,1,0,1,0,1],"six alternating turns")
	check(seen.size()==6 and seen[0]!=seen[1],"distinct lines")
	c.release_pair(0)
	a.phase="rest"
	a.social_kind=""
	a.pos=Vector3(0,0,6)
	g.athlete.position=Vector3(0,0,7.1)
	c.collect_humans()
	check(c.begin_player_talk(0,"solo",g.athlete.position).is_empty(),"player starts conversation")
	check(c.talk_ready(0) and a.station==-1 and a.phase=="social","player conversation freezes routine")
	check(not c.begin_player_talk(0,"guest",g.athlete.position).is_empty(),"second speaker rejected")
	var training: float=c.profiles[0].training
	for i in range(60*5):
		c.simulate(1.0/60.0,[])
	check(c.talk_ready(0) and c.profiles[0].training==training,"training remains paused during conversation")
	check(not c.apply_talk_action(0,"solo","line",g.athlete.position,"old line").is_empty(),"Retired text command cannot speak for an NPC")
	c.render_roster(c.profiles,c.snapshots())
	check(float(a.speech_left)<=0 and str(a.speech).is_empty(),"No retired player greeting or legacy text in invite")
	var visible_before: bool=c.actors[0].visible
	var pose_before: float=c.actors[0].pose_interval
	var tag_before: String=c.actors[0].tag.text
	c.render_roster(c.profiles,c.snapshots(),[],false)
	check(c.actors.size()==30 and c.actors[0].visible==visible_before and c.actors[0].pose_interval==pose_before and c.actors[0].tag.text==tag_before,"metadata-free render preserves all residents and current pose quality")
	check(c.can_converse(0,g.athlete.position,4.8)==(not c.conversation_data(0).is_empty() and c.actors[0].position.distance_to(g.athlete.position)<=4.8),"lightweight conversation range check matches full data")
	# Scene processing was deliberately paused while fast-forwarding the residents.
	# Let the production pose presenter consume its latest authoritative snapshot.
	c.actors[0]._process(1.0/60.0)
	check(c.actors[0].position.distance_to(a.pos)<0.02 and c.can_converse(0,g.athlete.position,4.8),"Rendered available athlete is physically in range")
	g.npc_dialogue.open_for(0,c.conversation_data.bind(0),true)
	check(g.npc_dialogue.waiting,"dialogue waits for authority")
	g.update_player_conversation(0.1)
	check(not g.npc_dialogue.waiting and g.npc_dialogue.visible,"UI confirms exclusive NPC")
	g.npc_dialogue.select_sport(4)
	check(g.npc_dialogue.sports.size()==3 and g.npc_dialogue.selected_ex==4 and not g.npc_dialogue.send.disabled,"Only sports are selectable; selection is not a request")
	g.npc_dialogue.close_dialogue()
	check(not c.talk_busy(0) and a.phase=="rest","closing releases NPC")
	check(not c.apply_talk_action(0,"solo","keep",g.athlete.position).is_empty() and not c.talk_busy(0),"An expired heartbeat cannot recreate a closed invite")
	# Conversation requests must not interrupt a real approach.
	a.phase="train"
	a.station=0
	a.pos=Layout.center(0)
	a.reps=0
	a.hold=0.0
	g.athlete.position=Layout.center(0)+Vector3(0,0,1.3)
	c.collect_humans()
	check(not c.begin_player_talk(0,"solo",g.athlete.position).is_empty(),"Request does not interrupt mounted set")
	check(a.phase=="train" and a.station==0 and not c.talk_busy(0),"Training reservation retained")
	a.phase="rest"
	a.station=-1
	a.pos=g.athlete.position+Vector3(0,0,0.9)
	check(c.begin_player_talk(0,"solo",g.athlete.position).is_empty(),"Talk after set ends")
	check(c.talk_ready(0),"Standing conversation after set")
	for i in range(60*11):
		c.simulate(1.0/60.0,[])
	check(not c.talk_busy(0),"lease expires without heartbeat")
	g.queue_free()
	await process_frame
	store.delete_slot(0)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(dir))
	print("Conversation tests: ",failures," failures; unique phrases ",Bank.count_unique())
	quit(0 if failures==0 else 1)
