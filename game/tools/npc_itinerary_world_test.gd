extends SceneTree
# Real Game, real yard, 30 canonical NPC controllers; no assigned reps,
# records, route completion, cursor or fake arrival. Long sim is accelerated
# via the same Crowd.simulate substeps; native captures are viewport originals
# at actual event state, not a claim of 900 wall-clock seconds.
const Game=preload("res://game.gd")
const Crowd=preload("res://npc_crowd.gd")
const Slots=preload("res://save_slots.gd")
const It=preload("res://npc/resident_itinerary.gd")
const District=preload("res://district_map.gd")
const Layout=preload("res://station_layout.gd")
const DiskSave=preload("res://npc_disk_save.gd")
const DT:=1.0/60.0
var checks:=0
var bad:=0
var captures:Dictionary={}

func ck(ok:bool,msg:String)->void:
	checks+=1
	if not ok:
		bad+=1
		push_error(msg)

func _initialize()->void:call_deferred("run")

func small(a:Dictionary,p:Dictionary)->Dictionary:
	var s:Variant=a.get("itinerary_v1",{})
	if not s is Dictionary:s={}
	return {"pos":a.pos,"phase":a.phase,"stage":s.get("stage",""),"session":s.get("session",0),"token":s.get("controller_token",""),"visits":int(p.visits),"cursor":int(p.cursor),"goal":int(p.goal_cursor),"sets":int(p.sets)}

func capture(g:Game,kind:String,id:int)->void:
	# Optional real native QA viewport only. The runner supplies a private
	# output folder; never write to an actual career or label headless images
	# as native. Capture position/identity from the real controller.
	if DisplayServer.get_name()=="headless" or captures.has(kind):return
	var out:=OS.get_environment("NPC_ITINERARY_CAPTURE")
	if out.is_empty():return
	captures[kind]=true
	g.npc_crowd._render_local_roster(true)
	# Existing game camera points to real resident location; use the actual
	# observed viewport, not a substitute model/scene.
	g.yard.target=Vector3(g.npc_crowd.agents[id].pos)+Vector3(0,1.3,0)
	await process_frame
	await RenderingServer.frame_post_draw
	var image:=root.get_texture().get_image()
	if is_instance_valid(image) and not image.is_empty():
		var file:=out.path_join("%s-resident-%02d.png"%[kind,id])
		ck(image.save_png(file)==OK,"Native original "+kind)
		print("NPC_NATIVE ",kind," id=",id," pos=",g.npc_crowd.agents[id].pos," file=",file)

func append_diff(out:Array,path:String,before:Variant,after:Variant)->void:
	if out.size()>=120 or before==after:return
	var previous:=out.size()
	if before is Dictionary and after is Dictionary:
		for key in before:
			if not after.has(key):out.append({"path":path+"."+str(key),"before":before[key],"after":"<missing>"})
			else:append_diff(out,path+"."+str(key),before[key],after[key])
			if out.size()>=120:return
		for key in after:
			if not before.has(key):out.append({"path":path+"."+str(key),"before":"<missing>","after":after[key]})
			if out.size()>=120:return
	elif before is Array and after is Array:
		if before.size()!=after.size():out.append({"path":path+".size","before":before.size(),"after":after.size()})
		for i in range(mini(before.size(),after.size())):
			append_diff(out,path+"["+str(i)+"]",before[i],after[i])
			if out.size()>=120:return
	else:
		out.append({"path":path,"before_type":type_string(typeof(before)),"after_type":type_string(typeof(after)),"before":before,"after":after})
		return
	if out.size()==previous:
		# Distinguish a deep container comparison from an actual unequal
		# canonical leaf. Diagnostics only; the original strict gate stays.
		out.append({"path":path,"before_type":type_string(typeof(before)),"after_type":type_string(typeof(after)),"before_json_sha":JSON.stringify(before,"",true,true).sha256_text(),"after_json_sha":JSON.stringify(after,"",true,true).sha256_text()})

# Actual pinned Windows Godot parser witness 52491965278/18132442196:
# all 56 profile changes were <=1 ULP; selected tiny accumulated work
# decimal parser residual max 55 ULP at .000225... but only 1.49e-18
# absolute. Every value matched independent legacy restore exactly.
# The tolerance applies ONLY before->actual decoded JSON and must also
# match parsing that exact scalar. Restore after decoding is exact.
const PARSER_REL:=2.3e-16
const PARSER_ABS:=1.0e-17

func numeric_leaf(v:Variant)->bool:
	return (v is int or v is float) and is_finite(float(v))

func semantic_exact(a:Variant,b:Variant)->bool:
	# JSON has one numeric type; migration may retype exact integral values.
	# Non-numeric types, shape, keys, strings, bools and values are exact.
	if a is int or a is float:return numeric_leaf(a) and numeric_leaf(b) and float(a)==float(b)
	if typeof(a)!=typeof(b):return false
	if a is Dictionary:
		if a.size()!=b.size():return false
		for k in a:
			if not b.has(k) or not semantic_exact(a[k],b[k]):return false
		return true
	if a is Array:
		if a.size()!=b.size():return false
		for i in range(a.size()):
			if not semantic_exact(a[i],b[i]):return false
		return true
	return a==b

func parser_roundtrip(a:Variant,b:Variant)->bool:
	if a is int or a is float:
		if not numeric_leaf(a) or not numeric_leaf(b):return false
		# Must be exactly the actual Godot decoder's scalar result, not a
		# freely adjustable epsilon. Integral counters never round.
		var exact_parser:Variant=JSON.parse_string(JSON.stringify(a,"",true,true))
		if not semantic_exact(exact_parser,b):return false
		var x:=float(a);var y:=float(b)
		if a is int or x==floorf(x):return x==y
		return absf(x-y)<=PARSER_REL*maxf(absf(x),absf(y))+PARSER_ABS
	if typeof(a)!=typeof(b):return false
	if a is Dictionary:
		if a.size()!=b.size():return false
		for k in a:
			if not b.has(k) or not parser_roundtrip(a[k],b[k]):return false
		return true
	if a is Array:
		if a.size()!=b.size():return false
		for i in range(a.size()):
			if not parser_roundtrip(a[i],b[i]):return false
		return true
	return a==b

func disk_gate_negatives()->void:
	ck(semantic_exact({"cursor":2,"token":"a","value":1.0},{"cursor":2.0,"token":"a","value":1}),"Exact JSON numeric type boundary only")
	ck(not semantic_exact({"cursor":2,"token":"a"},{"cursor":3,"token":"a"}) and not parser_roundtrip({"cursor":2},{"cursor":3.0}),"Negative counter mutant rejected exactly")
	ck(not semantic_exact({"phase":"walk"},{"phase":"train"}) and not parser_roundtrip({"phase":"walk"},{"phase":"train"}),"Negative phase/token string mutant rejected")
	ck(not semantic_exact({"x":1},{"x":1,"extra":false}) and not parser_roundtrip([1,2],[1,2,3]),"Negative shape mutant rejected")
	ck(not parser_roundtrip(0.0002250257610527215,0.0002250257611) and not parser_roundtrip(40.0,40.00000000001) and not parser_roundtrip(INF,INF) and not semantic_exact(NAN,NAN),"Negative float overshoot/nonfinite rejected")
	var sample:=0.0002250257610527215
	ck(parser_roundtrip(sample,JSON.parse_string(JSON.stringify(sample,"",true,true))),"Actual scalar parser control within observed tiny bound")

func disk_actor(a:Dictionary)->Dictionary:
	var fields:Dictionary={}
	for k in ["phase","pos","yaw","station","ex","kg","grip","target","effort_mode","bad_unit","failed","reps","hold","credited_hold","work_time","timer","height","blend","path","exit_from","exit_to","collision_velocity","air","unit","velocity","sway","form","control","technique","down","stop","earned_s","earned_e","earned_g","earned_grip","earned_power","pending_s","pending_e","pending_g","pending_grip","pending_power","pending_mastery_seconds","life","itinerary_v1"]:
		fields[k]=a.get(k)
	# Exact inherited old restore defaults challenge=false even when absent.
	# No active challenge can be accepted as ordinary itinerary work.
	fields.challenge=a.get("challenge",false)
	return fields.duplicate(true)

func decoded_disk_actor(c:Crowd,a:Dictionary)->Dictionary:
	var result:=disk_actor(a)
	for k in ["pos","exit_from","exit_to","collision_velocity"]:
		result[k]=c.decode_vector(result[k])
	var path:Array=[]
	for point in result.path:path.append(c.decode_vector(point))
	result.path=path
	return result

func canonical_actor_sha(c:Crowd,id:int)->String:
	var row:Dictionary=c.checkpoint_data()[id].duplicate(true)
	# Old parent has no itinerary contract; candidate verifies it exactly
	# against its own decoded token below. Motion is presentation-only.
	row.erase("itinerary_v1");row.erase("motion")
	return JSON.stringify(row,"",true,true).sha256_text()

func disk_roundtrip(c:Crowd,id:int,label:String)->void:
	var before:=small(c.agents[id],c.profiles[id])
	var actor_before:=disk_actor(c.agents[id])
	var earned:Array=c.agents[id].earned_s.duplicate()
	var reps:int=int(c.agents[id].reps)
	var profiles:Array=c.profiles.duplicate(true)
	var checkpoint:Array=c.checkpoint_data()
	var payload:Dictionary={"profiles":profiles,"checkpoint":checkpoint}
	var target:=ProjectSettings.globalize_path("user://itinerary_world_%d_%s.json"%[OS.get_process_id(),label])
	var result:=DiskSave.write(target,payload)
	ck(result==OK,"Actual isolated disk checkpoint "+label)
	var saved:Variant=DiskSave.read(target)
	if not saved is Dictionary:
		ck(false,"Actual checkpoint readable")
		return
	print("NPC_DISK ",label," sha256=",FileAccess.get_file_as_string(target).sha256_text()," id=",id)
	var raw_serializer_exact:bool=FileAccess.get_file_as_string(target)==JSON.stringify(payload,"",true,true)
	var decoded_profiles:Array=saved.profiles.duplicate(true)
	var decoded_actor:=decoded_disk_actor(c,saved.checkpoint[id])
	var decoded_diff:Array=[]
	append_diff(decoded_diff,"profiles",profiles,decoded_profiles)
	c.become_authority(saved.profiles,saved.checkpoint)
	var after:=small(c.agents[id],c.profiles[id])
	var actor_after:=disk_actor(c.agents[id])
	var restored_diff:Array=[]
	var actor_diff:Array=[]
	var summary_diff:Array=[]
	append_diff(restored_diff,"profiles",profiles,c.profiles)
	append_diff(actor_diff,"agent",actor_before,actor_after)
	append_diff(summary_diff,"summary",before,after)
	# Exact actual disk input and post-restore snapshot remain available even
	# if the original composite gate fails; no alternate synthetic result.
	var after_target:=target.get_basename()+"_after.json"
	ck(DiskSave.write(after_target,{"profiles":c.profiles,"checkpoint":c.checkpoint_data()})==OK,"Actual isolated post-restore checkpoint "+label)
	print("NPC_DISK_COMPARE ",label," id=",id," decode_profiles_eq=",decoded_profiles==profiles," restored_profiles_eq=",c.profiles==profiles," summary_eq=",after==before," earned_eq=",c.agents[id].earned_s==earned," reps_eq=",int(c.agents[id].reps)==reps)
	print("NPC_DISK_PROFILE_SHA ",label," before=",JSON.stringify(profiles,"",true,true).sha256_text()," decoded=",JSON.stringify(decoded_profiles,"",true,true).sha256_text()," after=",JSON.stringify(c.profiles,"",true,true).sha256_text())
	print("NPC_DISK_DECODE_DIFF ",label," ",JSON.stringify(decoded_diff,"",true,true))
	print("NPC_DISK_RESTORE_DIFF ",label," ",JSON.stringify(restored_diff,"",true,true))
	print("NPC_DISK_ACTOR_DIFF ",label," ",JSON.stringify(actor_diff,"",true,true))
	print("NPC_DISK_SUMMARY_DIFF ",label," ",JSON.stringify(summary_diff,"",true,true))
	var profiles_parse_ok:=parser_roundtrip(profiles,decoded_profiles)
	var actor_parse_ok:=parser_roundtrip(actor_before,decoded_actor)
	var profiles_restore_ok:=semantic_exact(decoded_profiles,c.profiles)
	var actor_restore_ok:=semantic_exact(decoded_actor,actor_after)
	var earned_restore_ok:=semantic_exact(decoded_actor.earned_s,actor_after.earned_s) and parser_roundtrip(earned,decoded_actor.earned_s)
	var ordinary_challenge_ok:bool=not bool(actor_before.challenge) and not bool(decoded_actor.challenge) and not bool(actor_after.challenge)
	print("NPC_DISK_PARSER_GATE ",label," raw=",raw_serializer_exact," profiles_parse=",profiles_parse_ok," actor_parse=",actor_parse_ok," profiles_restore=",profiles_restore_ok," actor_restore=",actor_restore_ok," earned_restore=",earned_restore_ok," challenge=",ordinary_challenge_ok)
	print("NPC_DISK_CANONICAL_ACTOR_SHA ",label," id=",id," sha=",canonical_actor_sha(c,id))
	ck(raw_serializer_exact and profiles_parse_ok and actor_parse_ok and profiles_restore_ok and actor_restore_ok and earned_restore_ok and ordinary_challenge_ok and after==before and int(c.agents[id].reps)==reps,"Actual mid-route/work disk reload keeps earned and pointer once after proved inherited scalar JSON parse "+str(id))

func legacy_checkpoint_tests(c:Crowd)->void:
	# Detached copies of genuine current world state: malformed optional
	# never erases a resident or earned profile; online deliberately never
	# activates this v1. This is not a two-client/server physics witness.
	var profiles:Array=c.profiles.duplicate(true)
	var cp:Array=JSON.parse_string(JSON.stringify(c.checkpoint_data(),"",true,true))
	var bounded:=JSON.stringify(cp,"",true,true).to_utf8_buffer().size()<600000
	for row in cp:bounded=bounded and row.size()<=100 and row.life.size()<=16
	ck(bounded,"Actual 30-resident checkpoint retains old agent/life/JSON bounds")
	var id:=-1
	for i in range(cp.size()):
		if cp[i].get("itinerary_v1") is Dictionary:
			id=i;break
	ck(id>=0,"Actual routine optional state exists for legacy/malformed tests")
	if id<0:return
	var malformed:Array=cp.duplicate(true)
	malformed[id].itinerary_v1={"v":99,"controller_token":"bad"}
	var legacy_local:=Crowd.new()
	legacy_local.become_authority(profiles,malformed)
	ck(legacy_local.profiles==profiles and legacy_local.agents.size()==30 and not legacy_local.agents[id].has("itinerary_v1"),"Invalid optional dropped without dropping canonical resident/profile")
	# Older checkpoint without optional must not inherit anything live.
	var old:Array=cp.duplicate(true)
	var had_live:=false
	for a in legacy_local.agents:had_live=had_live or a.has("itinerary_v1")
	for row in old:row.erase("itinerary_v1")
	legacy_local.restore_checkpoint(old)
	var missing:=true
	for a in legacy_local.agents:missing=missing and not a.has("itinerary_v1")
	ck(had_live and missing,"No stale token inherited from absent old checkpoint")
	legacy_local.free()
	var online:=Crowd.new()
	online.online=true
	online.become_authority(profiles,cp)
	var unchanged:bool=online.profiles==profiles and online.agents.size()==30 and online.snapshots().size()==30
	for row in online.agents:
		unchanged=unchanged and not row.has("itinerary_v1") and row.life.size()<=16
	for pose in online.snapshots():
		unchanged=unchanged and pose.size()==19
	ck(unchanged,"Online legacy optional stripped; actual profiles and 19-field pose schema unchanged")
	online.free()

func integrated_and_population(c:Crowd)->void:
	# Full owner step (not only simulate) also runs parties, district events,
	# notices, population and real presentation. No forced event or score.
	var prior:Array=[]
	for i in range(30):prior.append(small(c.agents[i],c.profiles[i]))
	var settled:=0
	var events:Dictionary={}
	for tick in range(20*90):
		c.step(0.05,[])
		if c.agents[0].get("district_event") is Dictionary:
			events[str(c.agents[0].district_event.get("stage",""))]=true
		for i in range(30):
			var a:Dictionary=c.agents[i]
			var s:Variant=a.get("itinerary_v1",{})
			if not s is Dictionary:s={}
			var p:Dictionary=c.profiles[i]
			if int(p.cursor)!=int(prior[i].cursor) or int(p.goal_cursor)!=int(prior[i].goal):
				var credit:bool=float(a.credited_hold)>=2.0 if Crowd.Train.is_hold(int(a.ex)) else int(a.reps)>0
				ck(prior[i].stage=="work_active" and s.get("stage")=="work_exit" and credit and s.get("last_settled")==s.get("serial"),"Full owner step still settles genuine ordinary work only")
				settled+=1
			prior[i]=small(a,p)
	ck(c.population_count(c.agents)==30,"Full owner step retains all 30")
	print("NPC_FULL_STEP sim_seconds=90 settled=",settled," event_stages=",events.keys())
	# The existing population slider, not a new away/home mechanic, is
	# allowed to remove actors. It must clear optional transient routes.
	ck(c.request_population(1),"Existing actual authoritatively editable population slider")
	for tick in range(10*180):
		if c.population_count(c.agents)==1:break
		c.step(0.10,[])
	ck(c.population_count(c.agents)==1,"Existing population reduction settles active apparatus first")
	var cleared:=true
	for a in c.agents:
		if bool(a.get("population_absent",false)):
			var s:Variant=a.get("itinerary_v1",{})
			if s is Dictionary and not s.is_empty():
				cleared=cleared and s.get("controller_token")==""
	ck(cleared,"No stale optional work token on intentionally removed residents")
	ck(c.request_population(30) and c.population_count(c.agents)==30,"Existing population restoration returns all residents")
	for a in c.agents:
		ck(District.contains_resident(a.pos) and not bool(a.away),"Actual restored resident remains in-map")
	legacy_checkpoint_tests(c)

func run()->void:
	var path:=OS.get_user_data_dir().replace("\\","/")
	if not (path.get_file().begins_with("DvorAudit_") or "/dvor-npc-itinerary-qa." in path):
		printerr("Use private dvor-npc-itinerary-qa.<unique> data root")
		quit(2);return
	if DisplayServer.get_name()!="headless" and not OS.get_cmdline_user_args().has("--benchmark"):
		printerr("Native run requires --benchmark and private QA data")
		quit(2);return
	disk_gate_negatives()
	seed(884)
	var g:=Game.new()
	g.save_store=Slots.new("user://itinerary_world_%d"%OS.get_process_id(),"")
	g.slot_index=-1
	root.add_child(g)
	g.set_process(false);g.set_physics_process(false)
	var c:Crowd=g.npc_crowd
	c.set_process(false)
	c.human_points.clear()
	ck(c.agents.size()==30 and c.profiles.size()==30 and c.population_count(c.agents)==30,"Thirty actual Game residents")
	var initial:Array=[]
	var last:Array=[]
	var walk_distance:Array=[]
	for i in range(30):
		initial.append(c.agents[i].pos)
		last.append(small(c.agents[i],c.profiles[i]))
		walk_distance.append(0.0)
	var seen:Dictionary={}
	var moved:Dictionary={}
	var trained:Dictionary={}
	var by_zone:Dictionary={}
	var civil_trained:Dictionary={}
	var civil_return:Dictionary={}
	var browsed:Dictionary={}
	var visits:=0
	var authored:=0
	var goal_marks:=0
	var support_sets:=0
	var wrong_zone:=0
	var early_civil:=0
	var invalid:=0
	var saved_route:=false
	var saved_work:=false
	var current_tick:=0
	var preempt:Dictionary={}
	var tried:Dictionary={}
	var preempt_done:=false
	var original_player:Vector3=g.athlete.position
	for tick in range(60*900):
		current_tick=tick
		# After the unchanged 240s baseline, let the real player E action
		# take a naturally approaching NPC's apparatus before the NPC mounts.
		if tick>=60*240 and preempt.is_empty() and not preempt_done and not g.mounted:
			for i in range(30):
				var a:Dictionary=c.agents[i]
				var p:Dictionary=c.profiles[i]
				var s:Variant=a.get("itinerary_v1",{})
				var sid:int=int(a.station)
				if not s is Dictionary or s.get("stage")!="work_route" or a.phase!="walk" or sid<0 or tried.has(s.get("controller_token","")):continue
				var goal:=Layout.center(sid)+Vector3.BACK*1.25
				if Vector3(a.pos).distance_to(goal)<1.8:continue
				tried[s.controller_token]=true
				# Private test player's start position only; never move the
				# resident, grant a rep, empty its route or force the set.
				g.athlete.position=Layout.center(sid)+Vector3.BACK
				g.walk_pos=g.athlete.position
				g.toggle_mount()
				if g.mounted and g.station_id==sid:
					preempt={"id":i,"station":sid,"tick":tick,"token":s.controller_token,"cursor":p.cursor,"goal":p.goal_cursor,"sets":p.sets,"visits":p.visits,"records":p.records.duplicate(true),"training":p.training}
					c.collect_humans()
					break
				g.athlete.position=original_player
				g.walk_pos=original_player
		var humans:Array=g.remote_occupied_stations()
		if g.mounted:humans.append(g.station_id)
		c.simulate(DT,humans)
		if not preempt.is_empty() and tick>int(preempt.tick):
			var id:int=preempt.id
			var a:Dictionary=c.agents[id]
			var p:Dictionary=c.profiles[id]
			var s:Variant=a.get("itinerary_v1",{})
			ck(a.phase=="rest" and int(a.station)==-1 and s is Dictionary and s.get("controller_token")!=preempt.token and p.cursor==preempt.cursor and p.goal_cursor==preempt.goal and p.sets==preempt.sets and p.visits==preempt.visits and p.records==preempt.records and p.training==preempt.training,"Actual human E preempts walk without invented NPC work/visit/cursor")
			print("NPC_PREEMPT resident=",id," station=",preempt.station," token=",preempt.token)
			g.toggle_mount()
			for k in range(60):
				if g.dismounting:g.dismount_step(DT)
			ck(not g.mounted,"Actual player E returns the contested apparatus")
			g.athlete.position=original_player
			g.walk_pos=original_player
			c.human_points.clear()
			preempt_done=true
			preempt={}
		var restore_id:=-1
		for i in range(30):
			var a:Dictionary=c.agents[i];var p:Dictionary=c.profiles[i]
			var s:Variant=a.get("itinerary_v1",{})
			if not s is Dictionary:s={}
			var prior:Dictionary=last[i]
			var pos:Vector3=a.pos
			var zone:=District.zone_at(pos)
			if not District.contains_resident(pos) or bool(a.get("away",false)) or bool(a.get("population_absent",false)):invalid+=1
			if s.get("stage")=="arrival_route" and (prior.stage!="arrival_route" or prior.session!=s.get("session")):walk_distance[i]=0.0
			elif prior.stage=="arrival_route":walk_distance[i]=float(walk_distance[i])+pos.distance_to(prior.pos)
			var vd:=int(p.visits)-int(prior.visits)
			if vd!=0:
				visits+=vd
				ck(vd==1 and prior.stage=="arrival_route" and s.get("stage")=="warmup" and float(walk_distance[i])>0.08 and float(s.get("route_motion",0.0))>=It.MIN_ROUTE_MOTION and pos.distance_to(It.route_goal(s))<=0.08 and zone==s.get("zone"),"Actual nonzero walked arrival once "+str(i))
				if not captures.has("arrival"):await capture(g,"arrival",i)
			var cd:=int(p.cursor)-int(prior.cursor)
			var gd:=int(p.goal_cursor)-int(prior.goal)
			if cd!=0 or gd!=0:
				var work:Dictionary=s.get("work",{})
				var hold:bool=Crowd.Train.is_hold(int(a.ex))
				var credit:bool=float(a.credited_hold)>=2.0 if hold else int(a.reps)>0
				ck(prior.stage=="work_active" and s.get("stage")=="work_exit" and credit and s.get("last_settled")==s.get("serial"),"Only canonical settled actual ordinary units move cursor/goal "+str(i))
				ck(gd==1 and cd in [0,1],"No duplicate cursor/goal")
				if cd==1:
					authored+=1
					ck(It.corresponding(int(work.authored),int(a.ex),str(work.source)),"Corresponding authored slot only")
				else:support_sets+=1
				goal_marks+=gd
				if not captures.has("settled"):await capture(g,"settled",i)
			if str(a.phase) in ["mount","train","failed"] and not Crowd.Life.training_zone(zone):wrong_zone+=1
			if str(a.phase)=="social" and not Crowd.Life.allows(str(a.social_kind),zone):wrong_zone+=1
			if tick<60*240:
				if str(a.phase) in ["social","social_walk"]:seen[str(a.social_kind)]=true
				if str(a.phase)=="social":
					if not by_zone.has(zone):by_zone[zone]={}
					by_zone[zone][str(a.social_kind)]=true
				if pos.distance_to(initial[i])>1.0:moved[i]=true
				if float(p.training)>0.0:trained[i]=true
				if Crowd.Life.home(p) in Crowd.Life.CIVIL and str(a.phase)=="train":early_civil+=1
			elif Crowd.Life.home(p) in Crowd.Life.CIVIL:
				if str(a.phase)=="train":civil_trained[i]=true
				elif civil_trained.has(i) and zone==Crowd.Life.home(p):civil_return[i]=true
			if s.get("stage")=="browse" and str(a.phase)=="social" and zone in ["grocery","sports"]:
				if not browsed.has(i):
					ck(District.shop_at(pos)==zone and float(s.get("route_motion",0.0))>=It.MIN_ROUTE_MOTION,"Actual store browse uses reachable physical shop")
				browsed[i]=true
				if not captures.has("browse"):await capture(g,"browse",i)
			if restore_id<0 and not saved_route and s.get("stage")=="arrival_route" and float(walk_distance[i])>0.15:
				saved_route=true;restore_id=i
			elif restore_id<0 and not saved_work and s.get("stage")=="work_active" and (int(a.reps)>0 or float(a.credited_hold)>=2.0):
				saved_work=true;restore_id=i
			last[i]=small(a,p)
		if restore_id>=0:
			disk_roundtrip(c,restore_id,"route" if c.agents[restore_id].phase=="social_walk" else "work")
			for j in range(30):last[j]=small(c.agents[j],c.profiles[j])
		if tick==60*240-1:
			ck(trained.size()>=8 and seen.size()>=8 and moved.size()==30,"Existing 240s actual life thresholds")
			ck(seen.has("stroll") and seen.has("stretch") and by_zone.has("peace_park") and by_zone.peace_park.has("sit") and by_zone.has("mobility_walk") and by_zone.mobility_walk.has("stretch"),"Existing social/park/mobility witnesses")
			ck(early_civil==0,"No ordinary early civilian workout")
	ck(invalid==0 and wrong_zone==0,"All30 present, finite, correct activity zones for 900 actual sim seconds")
	ck(saved_route and saved_work and visits>0 and authored>0 and goal_marks>0 and support_sets>0,"Real arrival, active restore, settled authored and support/goal witnesses")
	ck(not civil_trained.is_empty() and not civil_return.is_empty() and not browsed.is_empty(),"Actual later civilian trip and return, shop browse")
	ck(preempt_done,"Actual player E preempted naturally approaching ordinary NPC")
	integrated_and_population(c)
	print("NPC ITINERARY WORLD: ",checks," checks, ",bad," failures; ticks=",current_tick+1," visits=",visits," authored=",authored," goals=",goal_marks," support=",support_sets," browse=",browsed.size()," civil_trip=",civil_trained.size()," civil_return=",civil_return.size()," trained240=",trained.size()," activities240=",seen.size())
	g.free()
	quit(1 if bad else 0)
