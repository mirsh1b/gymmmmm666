extends SceneTree
# Focused counterexamples for the real career. Only this test bench sets
# congestion, decision cadence and angles; the A/B observation sets none of them.
const Startup=preload("res://startup.gd")
const Slots=preload("res://save_slots.gd")
const Rounds=preload("res://npc/neighborhood_rounds.gd")
const Crowd=preload("res://npc_crowd.gd")
const District=preload("res://district_map.gd")
class NetSink extends Node:
	var packet:Dictionary={}
	func can_send_snapshot()->bool:return true
	func send(data:Dictionary)->int:packet=data;return OK
class Owner extends Node:
	var online_connection:Node
var tests:=0
var bad:=0
func ck(value:bool,note:String)->void:
	tests+=1
	if not value:bad+=1;printerr("FAIL ",note)
func _initialize()->void:call_deferred("run")
func ready_case(c,i:int)->void:
	var a:Dictionary=c.agents[i]
	a.pos=c.local_point(i,false);a.phase="rest";a.social_kind="";a.social_next="";a.path=[]
	a.speech_left=0.;a.life.look_left=0.;a.life.training_left=350.;a.life.breaks=1+posmod(i*7,4)
	c.human_points={}
func isolated_profile()->bool:
	var env_name:="APPDATA" if OS.get_name()=="Windows" else "XDG_DATA_HOME"
	var env_root:=OS.get_environment(env_name)
	if env_root.is_empty():return false
	var root_dir:=env_root.replace("\\","/").simplify_path().trim_suffix("/")
	var folder:=OS.get_user_data_dir().replace("\\","/").simplify_path().trim_suffix("/")
	if not root_dir.is_absolute_path() or not folder.begins_with(root_dir+"/"):return false
	for part in root_dir.split("/",false):
		# The CI uses mktemp, while a manual dedicated root can use the exact name.
		if part=="dvor-npc-qa" or part.begins_with("dvor-npc-qa."):return true
	var audit_name:=folder.get_file()
	var audit_pattern:=RegEx.create_from_string("^DvorAudit_[0-9a-f]{32}$")
	return (audit_pattern.search(audit_name)!=null
		and root_dir.get_file()=="data"
		and root_dir.get_base_dir().get_file().begins_with("dvor-audit-project-")
		and bool(ProjectSettings.get_setting("application/config/use_custom_user_dir",false))
		and String(ProjectSettings.get_setting("application/config/custom_user_dir_name",""))==audit_name)
func run()->void:
	if DisplayServer.get_name()!="headless" or not isolated_profile():
		printerr("Needs headless plus an isolated dvor-npc-qa.<name> data root.");quit(2);return
	var app:=Startup.new();var d:="user://rounds_contract_%d"%OS.get_process_id()
	app.store=Slots.new(d,d+"/unused.json");root.add_child(app);await process_frame;await app.start_slot(0,"Сосед")
	var g=app.game;if not is_instance_valid(g):ck(false,"fresh career");quit(1);return
	g.set_process(false);g.set_physics_process(false)
	var c=g.npc_crowd
	var id:=14;var a:Dictionary=c.agents[id]
	ready_case(c,id)
	var stats:Array=c.profiles.duplicate(true);var cash:int=g.economy.balance
	var player:Vector3=g.athlete.position
	var ok:=Rounds.try_depart(c,id);ck(ok,"ordinary eligible resident can depart")
	var first:=str(a.social_next);ck(first=="visit:fruit_s","Aleksey's first habitual stop")
	var start:Vector3=a.pos
	ck(start==c.local_point(id,false) and a.path[-1]==Rounds.VIEW.fruit_s[0],"reserves a real physical destination without moving")
	var world:Array=JSON.parse_string(JSON.stringify(c.checkpoint_data()))
	var repl:=Crowd.new();repl.owner_game=g;repl.become_authority(c.profiles,world)
	ck(repl.agents.size()==30 and repl.profiles.size()==30,"published checkpoint retains the full roster")
	var ra:Dictionary=repl.agents[id]
	ck(ra.social_next==first and ra.phase=="social_walk" and ra.pos.distance_to(start)<.00001 and ra.path==a.path,"saved outbound intention resumes at its original physical position")
	var moved:=0.;var peak:=0.;var arrived:=false;var seen_back:=false;var returned:=false
	for frame in range(60*185):
		var prev:Vector3=ra.pos
		# Normal social step, normal nav, all other resident bodies remain solid.
		repl.social_tick(id,1./60.,[])
		var step:float=prev.distance_to(ra.pos);moved+=step;peak=maxf(step,peak)
		if ra.social_next==first and ra.phase=="social":arrived=true
		if str(ra.social_next).begins_with("back:"):seen_back=true
		if seen_back and str(ra.social_next).is_empty():
			returned=ra.pos.distance_to(repl.local_point(id,false))<.15 or ra.pos.distance_to(repl.local_point(id,true))<.15
			break
		if ra.phase=="rest":break
	ck(arrived and seen_back and returned and moved>4. and peak<.15,"restored visitor walks, stops and returns without snapping")
	print("RESUME id=",id," metres=",moved," peak_step_m=",peak," returned=",returned)
	# Rewind the same genuine arrival checkpoint and let a real human position
	# request the display before the normal dwell expires. Only this fixture
	# controls the human point; the visitor must use the ordinary outbound path.
	repl.become_authority(c.profiles,world)
	ra=repl.agents[id]
	for frame in range(60*80):
		repl.social_tick(id,1./60.,[])
		if ra.phase=="social" or ra.phase=="rest":break
	ck(ra.social_next==first and ra.phase=="social","courtesy fixture actually arrived at the display")
	var offer:Vector3=ra.pos
	repl.human_points={"solo":offer+Vector3.RIGHT*.87}
	for frame in 50:
		repl.social_tick(id,1./60.,[])
		if str(ra.social_next).begins_with("back:"):break
	ck(str(ra.social_next).begins_with("back:") and ra.phase=="social_walk" and Vector3(ra.pos).distance_to(offer)<.00001 and not ra.path.is_empty(),"steps aside onto an actual home route before normal dwell ends, not a snap")
	ck(repl.human_points.solo==offer+Vector3.RIGHT*.87,"never displaces approaching person")
	repl.free()
	# Prevent casual scripts from taking an occupied view or a resident needed
	# for a paid/eligible workout. Neither success nor failure pays anything.
	ready_case(c,id);c.human_points={"solo":Rounds.VIEW.fruit_s[0]}
	ck(Rounds.try_depart(c,id) and a.social_next=="visit:plaza_map","person at the primary viewing slot triggers one real alternate")
	ready_case(c,id);c.human_points={"host":Rounds.VIEW.fruit_s[0],"guest":Rounds.VIEW.plaza_map[0]}
	ck(not Rounds.try_depart(c,id) and a.phase=="rest" and a.path.is_empty() and a.station==-1,"both real people occupy targets; no acquisition or remote reward")
	ready_case(c,id);var peer:Dictionary=c.agents[16];var peer_before:=peer.duplicate(true)
	peer.phase="social_walk";peer.path=[Rounds.VIEW.fruit_s[0]]
	ck(Rounds.try_depart(c,id) and a.social_next=="visit:plaza_map","another resident's inbound path reserves its own footprint")
	c.agents[16]=peer_before
	ready_case(c,id);a.talk_role="host"
	ck(not Rounds.try_depart(c,id),"existing dialogue wins");a.erase("talk_role")
	ready_case(c,id);a.life.training_left=5.
	ck(not Rounds.try_depart(c,id),"imminent scheduled training wins")
	ready_case(c,id);c.authority=false
	ck(not Rounds.try_depart(c,id) and a.path.is_empty(),"guest does not schedule an outing");c.authority=true
	for mode in [1,2]:
		ready_case(c,id);g.yard.weather.mode=mode
		ck(not Rounds.try_depart(c,id),"no new outdoor itinerary during adverse weather "+str(mode))
	g.yard.weather.mode=0
	ready_case(c,id);ck(Rounds.try_depart(c,id),"fresh route before player interrupt")
	var pos_before:Vector3=a.pos
	var result:String=c.begin_player_talk(id,"solo",a.pos+Vector3.BACK)
	ck(result.is_empty() and a.social_next=="" and a.phase=="social" and a.social_kind=="player_chat" and a.pos==pos_before,"nearby player's real talk API interrupts immediately without teleport")
	c.end_player_talk(id,"solo")
	ready_case(c,id);a.life.breaks+=4+posmod(id+c.Life.temperament(c.profiles[id]),4)
	ck(Rounds.try_depart(c,id) and a.social_next=="visit:plaza_map","next completed cadence selects his second, distinct habit")
	ready_case(c,28);var street:Vector3=c.agents[28].pos
	ck(District.zone_at(street)!="street" and Rounds.at_home(c,28,District.zone_at(street),"street"),"street resident's existing physical home sits on a named-zone boundary")
	c.agents[28].pos=District.ANCHORS.north_square
	ck(not Rounds.at_home(c,28,"north_square","street"),"an unrelated off-route neighbourhood still needs a true return trip")
	ck(c.profiles==stats and player==g.athlete.position and cash==g.economy.balance,"identity/statistics/rewards/player preserved by all controlled itinerary operations")
	# Reproduce the actual narrow south-court encounter (round 33117, slot 24).
	# The old separation search picked a free point and moved a body there in one frame.
	var walker:Dictionary=c.agents[24];var old_walker:=walker.duplicate(true)
	var exact_contact:=Vector3(.490497,0,32.45876)
	walker.pos=exact_contact;walker.phase="social_walk";walker.station=-1;walker.social_kind="lookaround";walker.social_next="visit:gate_map";walker.seat=-1;walker.path=[Rounds.VIEW.gate_map[0]];walker.speed=.2
	c.human_points={"solo":exact_contact+Vector3.RIGHT*.66}
	c.update_traffic();c.resolve_court_crowding()
	ck(walker.pos==exact_contact and not walker.path.is_empty() and walker.social_next=="visit:gate_map","court separation chooses a direction, never relocates the visitor")
	ck(c.traffic[24].length()<=.421,"steering stays within the established pedestrian bound")
	c.advance_path(24,1./60.,c.Life.walk_speed(c.profiles[24],24,true))
	ck(Vector3(walker.pos).distance_to(exact_contact)<.08 and c.human_points.solo==exact_contact+Vector3.RIGHT*.66,"next actual step remains bounded and does not displace the player")
	c.agents[24]=old_walker;c.human_points={}
	# Older five-row and thirty-row checkpoints have no social_next marker.
	var full:Array=JSON.parse_string(JSON.stringify(c.checkpoint_data()))
	for row in full:row.erase("social_next")
	for count in [5,30]:
		var old:=Crowd.new();old.become_authority(c.profiles.slice(0,count),full.slice(0,count))
		ck(old.agents.size()==30 and old.profiles.size()==30,"old roster migrates to existing 30 slots")
		for n in count:
			ck(old.profiles[n].name==c.profiles[n].name and old.profiles[n].records==c.profiles[n].records and old.agents[n].social_next=="","legacy profile stayed intact and has no invented outgoing job")
		old.free()
	# Cover both host bounds with benign rotations, including the checkpoint
	# limit beyond the natural topology measured in the exact A/B.
	var holder:=Owner.new();var sink:=NetSink.new();holder.online_connection=sink
	var raw:=[0.,-19.99,20.,-20.,21.35,-26.2,-100.,-103.72,1.1e7]
	var saved_holder:Node=c.owner_game;c.owner_game=holder;c.online=true
	for n in raw.size():c.agents[n].yaw=raw[n]
	var cp_before:Array=c.checkpoint_data()
	c.persist()
	var packet:Dictionary=sink.packet
	ck(packet.get("type")=="npc_update" and packet.states.size()==30,"ordinary owner publication captured")
	for n in raw.size():
		var v:float=raw[n];var dst:float=packet.states[n][3];var saved:float=packet.checkpoint[n].yaw
		ck(absf(angle_difference(v,dst))<.0000001 and absf(dst)<=20.0,"accepted equivalent heading")
		ck(float(c.agents[n].yaw)==v and float(cp_before[n].yaw)==v,"publisher never changes original simulation or disk checkpoint")
		if absf(v)<=20.:ck(dst==v,"previously valid motion transmitted byte-equivalent")
		if v>=-100. and v<=1e7:ck(saved==v,"already valid checkpoint yaw preserved verbatim")
		else:ck(absf(saved)<=PI and absf(angle_difference(saved,v))<.0000001,"only previously rejected checkpoint yaw canonicalized on wire")
	ck(c.checkpoint_data()==cp_before,"all local checkpoint data exactly unchanged by wire publication")
	c.online=false;c.owner_game=saved_holder;holder.free();sink.free()
	print("ROUND_CONTRACT checks=",tests," failures=",bad," fresh/5/30, resume, collision/alternate, stale-slot cleanup, adverse weather, player and authority precedence, twin wire bounds")
	app.queue_free();await process_frame;quit(1 if bad else 0)
