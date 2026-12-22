extends SceneTree
const Yard = preload("res://yard.gd")
const Crowd = preload("res://npc_crowd.gd")
const Life = preload("res://npc_life.gd")
const Invitation = preload("res://npc_invitation.gd")
const District = preload("res://district_map.gd")
const Stations = preload("res://station_layout.gd")
const Remote = preload("res://remote_athlete.gd")
var failures := 0

class MockGame extends Node:
	var yard: Node
	var athlete: Node3D
	var online_connection: Node
	func walk_blocked(p: Vector3) -> bool:
		return yard.park.blocked(p) or Stations.blocked(p)

func _initialize() -> void:
	call_deferred("_run")

func check(value: bool,message: String) -> void:
	if not value:
		failures+=1
		push_error(message)

func test_invitation() -> void:
	var invite := Invitation.new()
	check(invite.cooldown>=120.0 and invite.cooldown<=180.0,"Quiet initial period")
	check(not invite.open({"id":0}),"No offer during initial grace")
	invite.tick(180.0)
	check(invite.ready() and invite.open({"id":0,"ex":0,"kg":0.0,"shared":true}),"Single real offer")
	check(not invite.open({"id":1}),"No simultaneous offers")
	invite.tick(12.0)
	check(not invite.can_accept(),"Expired offer cannot be accepted by a late UI event")
	check(invite.remaining==0.0 and invite.close().id==0,"Offer expires without action")
	check(invite.cooldown>=228.0 and not invite.ready(),"Ignoring starts global cooldown")
	invite.tick(420.0)
	check(invite.ready() and invite.open({"id":1}),"Future offer allowed")
	invite.close()
	check(not invite.ready(),"Declining also starts global cooldown")
	check(Invitation.available_state({"phase":"rest","station":-1}),"Idle resident available")
	check(not Invitation.available_state({"phase":"train","station":0}),"No mid-set invitations")
	check(not Invitation.available_state({"phase":"rest","collision_fall":0.2}),"No invitation during knockdown")
	check(not Invitation.available_state({"phase":"social","social_kind":"chat"}),"No interruption of NPC chat")
	check(not Invitation.available_state({"phase":"rest","away":true}),"Absent residents cannot invite")
	check(Invitation.available_state({"phase":"social","social_kind":"invite"},true),"Own invitation stays available")
	check(not Invitation.available_state({"phase":"social","social_kind":"invite"}),"Other invitation not stolen")
	check(not Invitation.available_state({"phase":"rest","talk_role":"guest"}),"No interruption of remote player dialogue")
	check(not Invitation.available_state({"phase":"rest","seat":0}),"Seated NPC cannot invite")
	var stale: Dictionary={"phase":"social","social_kind":"invite","life":{"look_left":12.0,"look_role":"host"},"speech_left":2.0}
	Invitation.clear_stale_hold(stale)
	check(stale.phase=="rest" and stale.social_kind=="" and stale.life.look_left==0.0 and stale.speech_left==0.0,"Private invitation cannot survive save or authority handoff")
	var idle: Dictionary={"phase":"social","social_kind":"water"}
	Invitation.clear_stale_hold(idle)
	check(idle.social_kind=="water","Unrelated social activity preserved")

func _run() -> void:
	test_invitation()
	seed(884)
	var game:=MockGame.new()
	root.add_child(game)
	game.yard=Yard.new()
	game.add_child(game.yard)
	game.athlete=Node3D.new()
	game.add_child(game.athlete)
	var crowd:=Crowd.new()
	game.add_child(crowd)
	crowd.setup(game)
	crowd.set_process(false)
	check(crowd.agents.size()==30,"30 real residents")
	for bad in ["patrol","arena_watch","shadowbox","argument","not-a-live-action"]:
		for zone in District.ZONES:
			check(not Life.allows(bad,zone),"No retired/unknown action in any campus zone")
	for center in crowd.BENCHES:
		check(game.yard.park.blocked(center) and not game.walk_blocked(center+Vector3(0,0,0.68)),"Actual solid seat with clear approach")
	check(Life.quota(crowd.profiles[5],5)>Life.quota(crowd.profiles[14],14),"Sports and civilian training quotas differ")
	check(Life.temperament(crowd.profiles[15])!=Life.temperament(crowd.profiles[16]),"Personalities affect choices")
	var a: Dictionary=crowd.agents[0]
	var other: Dictionary=crowd.agents[1]
	for i in range(30):
		crowd.agents[i].phase="rest"
		crowd.agents[i].timer=999.0
		if i>=2:
			crowd.agents[i].pos=Vector3(32,0,35)
	a.pos=Vector3(0,0,6)
	other.pos=Vector3(0,0,8)
	check(crowd.seek_chat(0),"Two available residents can arrange a meeting")
	check(a.phase=="social_walk" and other.social_kind=="chat_wait","Conversation waits for physical arrival")
	check(Life.familiar(crowd.profiles[0],1)==0,"No invented acquaintance before arrival")
	for i in range(60*4):
		crowd.simulate(1.0/60.0,[])
		if a.social_kind=="chat" and a.phase=="social":
			break
	check(a.phase=="social" and other.social_kind=="chat","Both residents entered conversation")
	check(Life.familiar(crowd.profiles[0],1)==1 and Life.familiar(crowd.profiles[1],0)==1,"Mutual real acquaintance")
	check(Vector3(a.pos).distance_to(Vector3(other.pos))<2.0,"Talk only when close")
	for i in range(60*10):
		crowd.simulate(1.0/60.0,[])
		if int(a.life.chat_turn)>=2:
			break
	check(int(a.life.chat_turn)>=2 and float(other.speech_left)>0.0 and float(a.speech_left)<=0.1,"Conversation alternates speakers")
	var checkpoint: Array=JSON.parse_string(JSON.stringify(crowd.checkpoint_data()))
	var replacement:=Crowd.new()
	replacement.become_authority(crowd.profiles,checkpoint)
	var restored: Dictionary=replacement.agents[0].life
	for key in a.life:
		var expected: Variant=a.life[key]
		var actual: Variant=restored.get(key)
		if expected is int or expected is float:
			check(is_equal_approx(float(actual),float(expected)),"Handoff keeps life field "+str(key))
		else:
			check(actual==expected,"Handoff keeps life field "+str(key))
	check(replacement.profiles[0].neighbors==crowd.profiles[0].neighbors,"Acquaintances survive handoff")
	check(replacement.pair_valid(0,1),"Paired conversation survives handoff")
	replacement.free()
	crowd.release_pair(0)
	check(other.phase=="rest" and int(other.social_target)==-1,"Interrupted chat releases partner")
	a.phase="rest"
	a.social_kind=""
	a.timer=30.0
	a.life.look_left=0.0
	a.life.notice_left=0.0
	a.speech_left=0.0
	other.life.notice_left=999.0
	crowd.human_points={"solo":Vector3(a.pos)+Vector3(0,0,1.0)}
	var meetings: float=crowd.profiles[0].relations.solo.meetings
	crowd.notice_players()
	check(float(a.life.look_left)>0.0 and float(a.speech_left)>0.0,"Resident notices nearby player")
	check(crowd.profiles[0].relations.solo.meetings==meetings,"Ambient greeting cannot farm relationship")
	crowd.notice_players()
	check(float(crowd.player_notice.solo)>0.0,"Global greeting cooldown")
	a.phase="walk"
	a.life.look_left=0.0
	crowd.update_traffic()
	check(crowd.traffic[0].length()<=0.421,"Avoidance is bounded")
	a.pos=Vector3(0,0,6)
	other.pos=Vector3(0,0,6.65)
	crowd.human_points.clear()
	check(not crowd.pedestrian_clear(0,a.pos,Vector3(0,0,6.10)),"NPC cannot enter occupied body shell")
	check(crowd.pedestrian_clear(0,a.pos,Vector3(0,0,5.90)),"NPC can retreat from contact")
	a.pos=Vector3(0,0,6.30)
	check(crowd.pedestrian_clear(0,a.pos,Vector3(0,0,6.20)),"Existing overlap can separate")
	a.station=0
	a.path=[Vector3(0,0,6.65)]
	a.phase="walk"
	a.speed=0.0
	for frame in range(720):
		if a.phase!="walk":
			break
		crowd.advance_path(0,1.0/60.0,1.25)
	check(a.phase=="rest" and a.station==-1 and a.path.is_empty(),"Blocked route releases station without teleport")

	# Run an actual four-minute district without forcing sets or activities.
	crowd.human_points.clear()
	crowd.become_authority([])
	var seen: Dictionary={}
	var trained: Dictionary={}
	var moves: Dictionary={}
	var by_zone: Dictionary={}
	var civilian_workouts:=0
	var wrong_zone:=0
	var initial: Array=[]
	for agent in crowd.agents:
		initial.append(agent.pos)
	for frame in range(60*240):
		crowd.simulate(1.0/60.0,[])
		if frame%30!=0:
			continue
		for i in range(30):
			var agent: Dictionary=crowd.agents[i]
			var p: Dictionary=crowd.profiles[i]
			var pos: Vector3=agent.pos
			check(pos.is_finite() and not bool(agent.away),"Residents remain present and finite")
			if str(agent.phase) in ["social","social_walk"]:
				seen[str(agent.social_kind)]=true
			var zone:=District.zone_at(pos)
			if str(agent.phase) in ["mount","train","failed"] and not Life.training_zone(zone):
				wrong_zone+=1
			if str(agent.phase)=="social":
				if not Life.allows(str(agent.social_kind),zone):
					wrong_zone+=1
				if not by_zone.has(zone):
					by_zone[zone]={}
				by_zone[zone][str(agent.social_kind)]=true
			if Life.home(p) in Life.CIVIL and str(agent.phase)=="train":
				civilian_workouts+=1
			if float(p.training)>0.0:
				trained[i]=true
			if pos.distance_to(initial[i])>1.0:
				moves[i]=true
	print("Living district sample: ",seen.keys()," training=",trained.size()," moving=",moves.size())
	check(seen.size()>=8,"Diverse spontaneous activities")
	check(not seen.has("patrol") and not seen.has("arena_watch") and seen.has("stroll") and seen.has("stretch") and not seen.has("shadowbox"),"Role-specific routines occur naturally")
	check(trained.size()>=8,"Sport residents still take real training sets")
	check(civilian_workouts==0,"Civilians primarily use their leisure zones in first four minutes")
	check(wrong_zone==0,"No training or restricted social activities in wrong zones")
	check(by_zone.has("peace_park") and by_zone.peace_park.has("sit"),"Park benches actually used")
	check(by_zone.has("mobility_walk") and by_zone.mobility_walk.has("stretch"),"Athletes stretch in the mobility area")
	print("Zone activities: ",by_zone)
	check(moves.size()==30,"Everyone moves through the district")
	check(crowd.profiles.size()==30,"Roster never replaced")

	# Exercise all new social presentation channels on a real model.
	var actor:=Remote.new()
	root.add_child(actor)
	actor.set_process(false)
	var snapshot: Array=crowd.snapshots()[0]
	snapshot[4]=0
	snapshot[11]=0
	snapshot[15]=-1
	snapshot[16]=0.0
	for kind in ["stretch","water","phone","sit","chat","chat_wait","coach","spectate","warmup","lookaround","breathe","stroll"]:
		actor.set_social({"phase":"social","social_kind":kind,"social_time":0.0,"social_duration":10.0,"speech_left":2.0,"away":false})
		actor.set_npc_snapshot(snapshot,"Test","NPC",true)
		for frame in range(40):
			actor._process(1.0/60.0)
			for value in [actor.actor.last_pose.hip,actor.actor.last_pose.shoulder,actor.actor.last_pose.head]+actor.actor.last_pose.hands+actor.actor.last_pose.ankles:
				check(Vector3(value).is_finite(),"Finite social animation")
		if kind=="phone" or kind=="water":
			check(is_instance_valid(actor.social_prop) and actor.social_prop.visible,"Real activity prop")
		elif is_instance_valid(actor.social_prop):
			check(not actor.social_prop.visible,"No stale props")
	actor.set_social({"phase":"rest","social_kind":"","away":false})
	actor._process(1.0/60.0)
	check(actor.actor.motion_mode==-1,"Normal locomotion resumes after social pose")
	actor.queue_free()
	game.queue_free()
	await process_frame
	print("Living district tests: ",failures," failures")
	quit(0 if failures==0 else 1)
