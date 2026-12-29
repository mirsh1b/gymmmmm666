extends SceneTree
## Actual game, thirty resident models and authoritative walking routes.
## --baseline runs the untouched navigation.gd before the first-segment reuse.
## Counts real calls to the unchanged static Game oracle; never estimates FPS.
const Game=preload("res://game.gd")
const Crowd=preload("res://npc_crowd.gd")
const Slots=preload("res://save_slots.gd")
const District=preload("res://district_map.gd")
const Disk=preload("res://npc_disk_save.gd")
const DT:=1./60.
const FRAMES:=360
class CountedGame extends Game:
	var static_queries:=0
	func walk_static_blocked(p:Vector3)->bool:
		static_queries+=1
		return super.walk_static_blocked(p)
class LegacyOwner extends Node:
	var actual:CountedGame
	var calls:=0
	var block_second:=false
	func walk_blocked(p:Vector3)->bool:
		calls+=1
		if block_second and calls==2:return true
		return actual.walk_static_blocked(p)
var game:CountedGame
var crowd:Crowd
var baseline:=false
var checks:=0
var failures:=0
func _initialize()->void:call_deferred("run")
func ck(ok:bool,why:String)->void:
	checks+=1
	if not ok:
		failures+=1
		if failures<15:push_error(why)
func isolated_profile()->bool:
	var data:=OS.get_environment("APPDATA" if OS.get_name()=="Windows" else "XDG_DATA_HOME").replace("\\","/").simplify_path().trim_suffix("/")
	var folder:=OS.get_user_data_dir().replace("\\","/").simplify_path().trim_suffix("/")
	if data.is_empty() or not data.is_absolute_path() or not folder.begins_with(data+"/"):return false
	for part in data.split("/",false):
		if part=="dvor-lookahead-qa" or part.begins_with("dvor-lookahead-qa."):return true
	var audit:=RegEx.create_from_string("^DvorAudit_[0-9a-f]{32}$")
	var name:=folder.get_file();var project:=ProjectSettings.globalize_path("res://").replace("\\","/").simplify_path().trim_suffix("/")
	return (audit.search(name)!=null and data.get_file()=="data"
		and data.get_base_dir().get_file().begins_with("dvor-audit-project-")
		and project==data.get_base_dir().path_join("project")
		and bool(ProjectSettings.get_setting("application/config/use_custom_user_dir",false))
		and String(ProjectSettings.get_setting("application/config/custom_user_dir_name",""))==name)
func begin_hash()->HashingContext:
	var h:=HashingContext.new();h.start(HashingContext.HASH_SHA256);return h
func pose_data()->Array:
	var out:Array=[]
	for resident in crowd.actors:
		if not is_instance_valid(resident):out.append([]);continue
		var actor=resident.actor;var m=actor.anatomical_model;var driver:Array=[];var rendered:Array=[]
		for i in m.rig.get_bone_count():driver.append(m.rig.get_bone_pose(i))
		for i in m.cz_d7_visual.render_rig.get_bone_count():rendered.append(m.cz_d7_visual.render_rig.get_bone_pose(i))
		out.append([resident.position,actor.rotation,actor.walk_phase,resident.visual_speed,actor.last_gait_ankles,driver,rendered])
	return out
func route_population()->void:
	# Use actual public landmarks and the normal social path planner, not
	# overwritten checkpoints or simulated route progress. All models exist.
	var destinations:Array=[Vector3(-25,0,-18),Vector3(25,0,18),District.GATE,Vector3(0,0,-24),Vector3(-25,0,20),Vector3(25,0,-14)]
	var accepted:=0
	for i in crowd.agents.size():
		for offset in destinations.size():
			var target:Vector3=destinations[(i+offset)%destinations.size()]
			if Vector3(crowd.agents[i].pos).distance_to(target)<5.:continue
			if crowd.social_route(i,target,"stroll",2.):accepted+=1;break
	ck(accepted==30,"All thirty actual residents accepted real path planner routes")
func live_witness()->void:
	route_population();var prior: Array=[game.growth,game.physique,game.strength,game.fatigue,game.records,game.economy.balance,game.nutrition.kcal].duplicate(true)
	var authority:=begin_hash();var poses:=begin_hash();var initial:=game.static_queries;var spent:=0;var walk_frames:=0;var moved:=0
	var states:Dictionary={};var initial_positions:Array=[]
	for a in crowd.agents:initial_positions.append(a.pos)
	for frame in FRAMES:
		var t0:=Time.get_ticks_usec();crowd.step(DT,[]);spent+=Time.get_ticks_usec()-t0
		for i in crowd.agents.size():
			var a:Dictionary=crowd.agents[i];var phase:String=str(a.phase);states[phase]=int(states.get(phase,0))+1
			if phase in ["walk","social_walk"]:walk_frames+=1
			if not is_instance_valid(crowd.actors[i]):continue
			var resident=crowd.actors[i];resident.set_process(false);resident._process(DT);resident.actor.anatomical_model.finish_pose_frame();resident.actor.anatomical_model.wait_tissue()
		# Full-precision sorted actual serialized checkpoint/profile/records and
		# pose packets every tick, plus exact bone poses at a fixed cadence.
		authority.update(JSON.stringify([crowd.checkpoint_data(),crowd.profiles,crowd.snapshots(),crowd.occupied()],"",true,true).to_utf8_buffer())
		if frame%15==0 or frame==FRAMES-1:poses.update(var_to_bytes(pose_data()))
	for i in crowd.agents.size():
		if Vector3(crowd.agents[i].pos).distance_to(initial_positions[i])>.10:moved+=1
	ck(walk_frames>FRAMES*10 and moved>=20,"Genuine sustained walking for all thirty planned routes, most moved")
	ck(crowd.actors.size()==30 and crowd.profiles.size()==30 and crowd.authority,"All thirty real NPC actors/authority preserved")
	ck(prior==[game.growth,game.physique,game.strength,game.fatigue,game.records,game.economy.balance,game.nutrition.kcal],"NPC walk never changes the player's career or wallet")
	var count:=game.static_queries-initial
	print("NPC_LOOKAHEAD_LIVE frames=",FRAMES," agents=",crowd.agents.size()," walking_actor_frames=",walk_frames," moved=",moved," static_queries=",count," per_frame=",float(count)/FRAMES," step_usec=",spent," phases=",states)
	print("NPC_LOOKAHEAD_AUTHORITY_DIGEST ",authority.finish().hex_encode()," POSE_DIGEST ",poses.finish().hex_encode())
	# Actual same-format disk checkpoint writer and readback, not a local mock.
	var path:=ProjectSettings.globalize_path("user://npc-lookahead-%d.json"%OS.get_process_id())
	var data:Dictionary={"profiles":crowd.profiles,"checkpoint":crowd.checkpoint_data()}
	ck(Disk.write(path,data)==OK,"Actual isolated checkpoint writer")
	var raw:=FileAccess.get_file_as_string(path);ck(raw==JSON.stringify(data,"",true,true) and Disk.read(path) is Dictionary,"Serialized checkpoint exact bytes and readable data")
	print("NPC_LOOKAHEAD_SAVE_DIGEST ",raw.sha256_text())
	DirAccess.remove_absolute(path)
func setup_edge(pos:Vector3,points:Array,speed:float=1.)->void:
	var a:Dictionary=crowd.agents[0]
	a.pos=pos;a.phase="walk";a.station=-1;a.social_kind="";a.seat=-1;a.path=points.duplicate();a.speed=speed;a.erase("walk_stall");a.away=false
func edge_witness()->void:
	# Controlled boundary cases after the live benchmark, in the same actual
	# real Yard and authority with everyone else moved out of the query.
	for i in range(1,crowd.agents.size()):crowd.agents[i].away=true
	crowd.human_points.clear();crowd.traffic.clear();crowd.world_duel.clear()
	var start:=Vector3(0,0,19);var short:=start+Vector3.RIGHT*.04
	ck(not game.walk_static_blocked(start) and not game.walk_static_blocked(short),"Actual free walkway for one-segment edge")
	setup_edge(start,[short]);game.static_queries=0;crowd.advance_path(0,.1,1.)
	var n:=game.static_queries
	ck(n==(2 if baseline else 1) and crowd.agents[0].pos==short,"Only the already validated exact first static lookup is redundant")
	print("NPC_LOOKAHEAD_ONE_SEGMENT calls=",n)
	# A legacy owner might expose a dynamic walk_blocked query, so preserve
	# both original calls there even if the coordinates coincide.
	var legacy:=LegacyOwner.new();legacy.actual=game;crowd.owner_game=legacy
	setup_edge(start,[short]);crowd.advance_path(0,.1,1.)
	ck(legacy.calls==2 and crowd.agents[0].pos==short,"Legacy fallback retains both queried segments and exact movement")
	legacy.calls=0;legacy.block_second=true;setup_edge(start,[short]);crowd.advance_path(0,.1,1.)
	ck(legacy.calls==2 and crowd.agents[0].pos==start,"A stateful legacy second-query denial still stops movement; never reused")
	crowd.owner_game=game;legacy.free()
	# A new, genuinely registered obstacle changes subsequent segments and
	# later frames. The first open segment remains valid, the second is not.
	var first:=start+Vector3.RIGHT*.08;var next:=start+Vector3.RIGHT*.65;var obstruction:=start+Vector3.RIGHT*.55
	ck(not game.walk_static_blocked(first) and not game.walk_static_blocked(obstruction),"Actual unmodified road open before dynamic change")
	game.yard.park.obstacle(obstruction,Vector2(.02,.02))
	ck(game.walk_static_blocked(obstruction) and not game.walk_static_blocked(first),"Actual changed static geometry visible to the original oracle")
	setup_edge(start,[first,next],3.);crowd.advance_path(0,.2,3.)
	ck(crowd.agents[0].pos==first and crowd.agents[0].path[0]==next,"Second segment checked anew, blocked corner is not traversed")
	# Next tick starts from a newly blocked goal; ordinary replan/abandon
	# conditions continue to run and never step into the solid rectangle.
	crowd.advance_path(0,.1,1.);ck(not game.walk_static_blocked(crowd.agents[0].pos),"Replan/abandon after dynamic obstacle stays outside actual solid")
	var replan:Array=[crowd.agents[0].pos,crowd.agents[0].path.duplicate(),crowd.agents[0].phase,crowd.agents[0].speed]
	game.yard.park.obstacles.pop_back();ck(not game.walk_static_blocked(obstruction),"Removed obstruction immediately restores actual static query")
	setup_edge(first,[next],3.);crowd.advance_path(0,.2,3.)
	ck(Vector3(crowd.agents[0].pos).distance_to(first)>.03,"Next frame checks changed open route, not stale cached denial")
	# Player/peer contacts are not static and must still block closing gap.
	var target:=start+Vector3.RIGHT*.18;var person:=start+Vector3.RIGHT*.65
	setup_edge(start,[target]);crowd.human_points={"guest":person};crowd.advance_path(0,.2,1.)
	ck(Vector3(crowd.agents[0].pos).distance_to(person)>=.64-.00001,"Actual human/guest body cannot be entered despite clear scenery")
	var human_result:Vector3=crowd.agents[0].pos;crowd.human_points.clear()
	setup_edge(start,[target]);crowd.agents[1].away=false;crowd.agents[1].pos=person;crowd.advance_path(0,.2,1.)
	ck(Vector3(crowd.agents[0].pos).distance_to(person)>=.64-.00001,"Actual resident body still prevents closing approach")
	var edge:=begin_hash();edge.update(var_to_bytes([replan,human_result,crowd.agents[0].pos,crowd.agents[0].path,crowd.agents[0].phase]));print("NPC_LOOKAHEAD_EDGE_DIGEST ",edge.finish().hex_encode())
func run()->void:
	if not isolated_profile():printerr("Dedicated dvor-lookahead-qa or project_audit private profile required");quit(2);return
	baseline=OS.get_cmdline_user_args().has("--baseline")
	seed(4722026);game=CountedGame.new();game.save_store=Slots.new("user://npc_lookahead_%d"%OS.get_process_id(),"");game.slot_index=-1;root.add_child(game)
	game.set_process(false);game.set_physics_process(false);crowd=game.npc_crowd
	if not game.session_ready or not is_instance_valid(crowd):ck(false,"Actual game initialized");game.queue_free();await process_frame;quit(2);return
	crowd.local_storage=false;crowd.set_process(false);crowd.render_roster(crowd.profiles,crowd.snapshots());ck(crowd.actors.size()==30,"All real resident models exist")
	game.athlete.position=District.GATE;game.walk_pos=District.GATE;crowd.collect_humans()
	for resident in crowd.actors:
		if is_instance_valid(resident):resident.set_process(false);resident.actor.anatomical_model.parallel_pose=false;resident.actor.anatomical_model.parallel_tissue=false
	live_witness();edge_witness()
	print("NPC_STATIC_LOOKAHEAD checks=",checks," failures=",failures)
	game.queue_free();await process_frame;quit(1 if failures else 0)
