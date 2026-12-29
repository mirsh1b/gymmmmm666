extends SceneTree
## Detached malformed-record controls and two real NPC clean-work routes,
## followed by the production paired social approach, six timed speech turns,
## and release. No fabricated record is inserted into the live roster.
const Game=preload("res://game.gd")
const Crowd=preload("res://npc_crowd.gd")
const Slots=preload("res://save_slots.gd")
const Bank=preload("res://npc_conversation_bank.gd")
const Facts=preload("res://npc/paired_record_chat.gd")
const Disk=preload("res://npc_disk_save.gd")
const DT=1./60.
var tests:=0
var fails:=0
var baseline:=false
func _initialize()->void:call_deferred("run")
func ck(ok:bool,why:String)->void:
	tests+=1
	if not ok:fails+=1;printerr("FAIL ",why)
func sample(records:Dictionary)->Dictionary:return {"records":records,"style":0,"home":"workout"}
func exact(ra:Dictionary,rb:Dictionary,ex:int,kg:float,grip:int,own:float,peer:float)->void:
	var a:=sample(ra);var b:=sample(rb)
	var f:=Facts.common(a,b,1)
	ck(not f.is_empty() and f.get("a")==own and f.get("b")==peer and Facts.key(f.condition)=="%d:%d:%d"%[ex,roundi(kg*2.),grip],"Exact common conditions, own and partner are not swapped")
	if f.is_empty():return
	ck(Facts.line(1,a,b,1,0.).contains(Facts.result_text(ex,peer)) and Facts.line(2,a,b,1,0.).contains(Facts.result_text(ex,own)),"Correct speaking profile's real mark")
func detached()->void:
	exact({"23:71":5,"23:76":12},{"23:71":8,"23:78":100},23,35.5,0,5,8)
	exact({"24:48":7},{"24:48":10},24,24.,0,7,10)
	exact({"27:40":8},{"27:40":4},27,20.,0,8,4)
	exact({"0:0:2":12},{"0:0:2":8},0,0.,2,12,8)
	exact({"9:0":7.125},{"9:0":9.999},9,0.,0,7.125,9.999)
	ck(Facts.condition_text({"ex":23,"kg":35.5,"grip":0}).contains("35,5 кг всего"),"Whole EZ bar exact mass")
	ck(Facts.condition_text({"ex":24,"kg":24.,"grip":0}).contains("по 24 кг на гантель"),"Per-hand dumbbell weight")
	ck(Facts.condition_text({"ex":27,"kg":20.,"grip":0}).contains("одна гантель 20 кг"),"Single dumbbell, not a fictional pair")
	ck(Facts.condition_text({"ex":0,"kg":0.,"grip":2}).contains("обратный хват"),"Exact recorded pull-up grip")
	ck(Facts.result_text(9,7.125)=="7,1 с" and Facts.result_text(9,9.999)=="9,9 с","Seconds never rounded upward or confused with reps")
	for pair:Array in [[{"0:0:1":12},{"0:0:2":12}],[{"23:71":3},{"23:76":3}],[{"6:995":12},{"6:995":12}],[{"24:5":10},{"24:5":10}],[{"23:71":4.5},{"23:71":4.5}],[{"9:0":1.99},{"9:0":1.99}],[{"0:1:0":20},{"0:1:0":20}],[{"0:0":NAN},{"0:0":20}],[{}, {"9:0":10}]]:
		var a:=sample(pair[0]);var b:=sample(pair[1])
		ck(Facts.common(a,b,1).is_empty(),"No comparison from mismatched, nonexistent, non-finite, partial or missing records")
		for turn in range(6):
			ck(Bank.paired_line(10,turn,a,b,1,.25)==Bank.line(10,turn,a if turn%2==0 else b,.25),"No-match fallback is the original exact line")
	var left:=sample({"9:0":10,"23:71":5});var right:=sample({"23:71":8,"9:0":7})
	var before:=[left.duplicate(true),right.duplicate(true)]
	var x:=Facts.common(left,right,1);var y:=Facts.common(left,right,2)
	ck(not x.is_empty() and not y.is_empty() and Facts.key(x.condition)!=Facts.key(y.condition) and Facts.common(left,right,3)==x,"Existing chat serial rotates exact canonical intersection")
	for topic in range(Bank.TOPICS.size()):
		for turn in range(6):
			var line:=Bank.paired_line(topic,turn,left,right,2,.75)
			ck(not line.is_empty() and line.length()<=160,"All existing wire-bounded paired turns remain valid")
			if topic!=10 or turn>=4:
				ck(line==Bank.line(topic,turn,left if turn%2==0 else right,.75),"All unrelated topics and endings unchanged exactly")
	ck([left,right]==before and Bank.count_unique()==6144,"Read-only contextualization preserves original 6144 lines and both detached ledgers")

func start_hang(c:Crowd,id:int)->bool:
	var p:Dictionary=c.profiles[id];var a:Dictionary=c.agents[id]
	p.cursor=Crowd.Origins.plan(p).find(9);p.goal_cursor=0
	if p.cursor<0:return false
	c.begin_plan(id,[])
	ck(a.ex==9 and a.phase=="walk" and a.kg==0.,"Canonical resident plan selects its real unweighted hang")
	return a.ex==9 and a.phase=="walk" and a.kg==0.

# Track actual simulated failure while it is live; exit intentionally
# clears a.failed. Never substitute a final-state flag for a real fall.
func settle_rest(c:Crowd,id:int,max_frames:int=10800)->Dictionary:
	var a:Dictionary=c.agents[id];var witness:={"finished":false,"fall":false,"failed":false,"hold":0.,"reps":0}
	for i in range(max_frames):
		c.simulate(DT,[])
		witness.fall=bool(witness.fall) or a.phase=="fall"
		witness.failed=bool(witness.failed) or bool(a.failed) or a.phase=="failed"
		witness.hold=maxf(float(witness.hold),float(a.hold));witness.reps=maxi(int(witness.reps),int(a.reps))
		if a.phase=="rest":
			a.timer=10000.;witness.finished=true;return witness
	return witness

func earn_hang(c:Crowd,id:int)->bool:
	if not start_hang(c,id):return false
	var a:Dictionary=c.agents[id];var p:Dictionary=c.profiles[id]
	var old_sets:int=p.sets
	var w:=settle_rest(c,id)
	var recorded:float=p.records.get("9:0",0.);var credit:float=a.credited_hold
	# The real record is captured each valid hold frame, while adaptation
	# credits complete two-second units. The final clean fraction is not
	# a second training dose and is never rounded up in dialogue.
	var ok:=bool(w.finished) and recorded>=2. and recorded==float(a.hold) and recorded==float(w.hold) and credit>=2. and recorded>=credit and recorded-credit<2.+.00001 and int(p.sets)==old_sets+1
	print("PAIRED_CHAT_HANG id=",id," name=",p.name," actual hold=",a.hold," journal=",recorded," credited seconds=",credit," complete=",w.finished," fall=",w.fall)
	ck(ok,"Real physical approach/hold/exit adds exact clean journal mark, only completed two-second units credited")
	return ok

func stable_profiles(c:Crowd)->Array:
	# These fields decay through the existing walk/rest recovery regardless
	# of speech. Neighbor acquaintance is the only expected lasting change.
	var out:Array=c.profiles.duplicate(true)
	for p:Dictionary in out:
		for k in ["fatigue","grip_fatigue","power_fatigue","recent","recent_grip","recent_power","local_pump","neighbors"]:p.erase(k)
	return out
func neighbor_rows(c:Crowd)->Array:
	var out:Array=[]
	for p:Dictionary in c.profiles:out.append(p.neighbors.duplicate(true))
	return out
func player_disk(g:Game)->Dictionary:
	ck(g.save_game(),"Actual synthetic player career write")
	var path:=g.save_store.path_for(g.slot_index);var raw:=FileAccess.get_file_as_string(path);var data:Dictionary=g.save_store.read_slot(g.slot_index)
	# Re-stringifying a parsed JSON object changes integer/float spelling.
	# Compare the actual on-disk bytes instead, replacing exactly one
	# ordinary timestamp without touching any other persisted byte.
	var marker:="\"saved_at\":\"%s\""%str(data.get("saved_at",""))
	ck(not data.is_empty() and not raw.is_empty() and JSON.parse_string(raw)==data and data.get("saved_at") is String and raw.count(marker)==1,"Actual player save bytes readable; exactly one normal timestamp")
	var normalized:=raw.replace(marker,"\"saved_at\":\"\"")
	data.erase("saved_at")
	return {"data":data,"raw":normalized}
func disk_and_wire(c:Crowd,label:String)->void:
	var data:Dictionary={"profiles":c.profiles,"checkpoint":c.checkpoint_data()}
	var path:=ProjectSettings.globalize_path("user://paired-record-%s.json"%label)
	ck(c.valid_profiles(c.profiles) and c.authority and not c.online and c.agents.size()==30,"Actual thirty authoritative profiles and existing local schema")
	ck(Disk.write(path,data)==OK,"Actual isolated NPC checkpoint disk writer")
	var raw:=FileAccess.get_file_as_string(path)
	ck(raw==JSON.stringify(data,"",true,true) and Disk.read(path) is Dictionary,"NPC save raw bytes and readback canonical")
	var states:=c.snapshots();var valid:=states.size()==30
	for state in states:valid=valid and state is Array and state.size()==19
	ck(valid,"Existing actual 19-field motion packets for all thirty residents")
	var wire:=FileAccess.open("user://paired-record-wire-%s.json"%label,FileAccess.WRITE)
	ck(wire!=null,"Isolated existing wire-shape evidence file")
	if wire!=null:
		wire.store_string(JSON.stringify({"profiles":c.profiles,"checkpoint":data.checkpoint,"states":states},"",true,true));wire.close()
	print("PAIRED_CHAT_DISK ",label," raw_sha=",raw.sha256_text()," profiles_sha=",JSON.stringify(c.profiles,"",true,true).sha256_text()," poses_sha=",JSON.stringify(states,"",true,true).sha256_text()," path=",path)
func isolated_profile()->bool:
	var data:=OS.get_environment("APPDATA" if OS.get_name()=="Windows" else "XDG_DATA_HOME").replace("\\","/").simplify_path().trim_suffix("/")
	var folder:=OS.get_user_data_dir().replace("\\","/").simplify_path().trim_suffix("/")
	if data.is_empty() or not data.is_absolute_path() or not folder.begins_with(data+"/"):return false
	for part in data.split("/",false):
		if part=="dvor-npc-chat-qa" or part.begins_with("dvor-npc-chat-qa."):return true
	var audit:=RegEx.create_from_string("^DvorAudit_[0-9a-f]{32}$")
	var name:=folder.get_file();var project:=ProjectSettings.globalize_path("res://").replace("\\","/").simplify_path().trim_suffix("/")
	return (audit.search(name)!=null and data.get_file()=="data"
		and data.get_base_dir().get_file().begins_with("dvor-audit-project-")
		and project==data.get_base_dir().path_join("project")
		and bool(ProjectSettings.get_setting("application/config/use_custom_user_dir",false))
		and String(ProjectSettings.get_setting("application/config/custom_user_dir_name",""))==name)
func run()->void:
	detached()
	if DisplayServer.get_name()!="headless" or not isolated_profile():
		printerr("Use an isolated headless dvor-npc-chat-qa.<unique> data root or project_audit.");quit(2);return
	baseline=OS.get_cmdline_user_args().has("--baseline")
	seed(7082)
	var g:=Game.new();g.save_store=Slots.new("user://npc-paired-facts-%d"%OS.get_process_id(),"");g.slot_index=-1
	root.add_child(g);g.set_process(false);g.set_physics_process(false)
	for frame in range(3):await process_frame
	var c:Crowd=g.npc_crowd
	c.set_process(false);c.local_storage=false
	c.render_roster(c.profiles,c.snapshots())
	for agent:Dictionary in c.agents:
		agent.phase="rest";agent.timer=10000.;agent.station=-1;agent.social_kind="";agent.speech_left=0.;agent.social_cooldown=0.;agent.life.look_left=0.
	var a:Dictionary=c.agents[0];var b:Dictionary=c.agents[1];var p:Dictionary=c.profiles[0];var q:Dictionary=c.profiles[1]
	ck(c.profiles.size()==30 and c.actors.size()==30 and p.records.is_empty() and q.records.is_empty(),"Real fresh thirty resident models and profiles, no seeded records")
	# A failed first genuine grip attempt is not an earned conversational fact.
	if not start_hang(c,0):quit(1);return
	for frame in range(10800):
		c.simulate(DT,[])
		if a.phase=="mount":break
	ck(a.phase=="mount","Failed control reaches the genuine station mount")
	var original_grip:float=p.grip;p.grip=1.
	var old_fail:int=p.failures;var old_deaths:int=p.deaths;var old_sets:int=p.sets
	var failed:=settle_rest(c,0)
	ck(failed.finished and failed.fall and failed.failed and failed.hold==0. and failed.reps==0 and a.credited_hold==0. and int(p.failures)==old_fail+1 and int(p.deaths)==old_deaths+1 and p.records.is_empty() and int(p.sets)==old_sets and Facts.common(p,q,1).is_empty(),"Real grip fall during mount increments canonical failure and death once, no record/rep/hold/set")
	print("PAIRED_CHAT_FAILED live=",failed," failure_delta=",int(p.failures)-old_fail," fall_delta=",int(p.deaths)-old_deaths)
	p.grip=original_grip
	for i in range(60*24):c.simulate(DT,[])
	if not earn_hang(c,0) or not earn_hang(c,1):quit(1);return
	for i in range(60*24):c.simulate(DT,[])
	var facts:=Facts.common(p,q,1)
	ck(not facts.is_empty() and facts.condition.ex==9 and facts.a==float(p.records["9:0"]) and facts.b==float(q.records["9:0"]),"The two actual resident PBs now share exact conditions")
	# Set the fixture meeting location, not the actual conversation phase.
	# The real seek_chat route and arrival reserve both participants and face them.
	for i in range(2,30):c.agents[i].pos=Vector3(32,0,35)
	a.pos=Vector3(0,0,5.);b.pos=Vector3(0,0,7.2)
	for person:Dictionary in [a,b]:
		person.timer=10000.;person.social_cooldown=0.;person.speech_left=0.;person.life.look_left=0.
	var prior:=stable_profiles(c);var neighbors:=neighbor_rows(c);var expected_neighbors:Array=neighbors.duplicate(true)
	expected_neighbors[0]["1"]=mini(10000,int(expected_neighbors[0].get("1",0))+1)
	expected_neighbors[1]["0"]=mini(10000,int(expected_neighbors[1].get("0",0))+1)
	g.slot_index=0;g.nickname="QA NPC";var save_before:=player_disk(g)
	var cash:int=g.economy.balance;var start_pos:Vector3=a.pos;var start_count:int=a.life.chat_count;var partner_count:int=b.life.chat_count
	ck(c.seek_chat(0) and a.phase=="social_walk" and int(a.social_target)==1 and b.social_kind=="chat_wait","Actual pair reserves both and approaches via social route")
	ck(neighbor_rows(c)==neighbors,"No acquaintance or record invented before physical arrival")
	# Select a known input seed for the existing record-topic roll, not a forced
	# topic/control-flow branch. No extra production RNG call is introduced.
	var seed_state:=-1
	for candidate in range(1,100000,97):
		var probe:={"rng":candidate}
		if Bank.pick_topic(p,q,Crowd.Life.roll(probe),int(a.get("chat_topic",-1)))==10:
			seed_state=candidate;break
	ck(seed_state>0,"Fixture seed reaches an existing records topic")
	if seed_state<=0:quit(1);return
	a.life.rng=seed_state
	var sample_a:={"rng":a.life.rng};var sample_b:={"rng":b.life.rng}
	Crowd.Life.roll(sample_a) # The original topic selection.
	var expected_old:Array=[];var expected_new:Array=[]
	for i in range(6):
		var roll:=Crowd.Life.roll(sample_a if i%2==0 else sample_b)
		var old:=Bank.line(10,i,p if i%2==0 else q,roll)
		var fresh:=Bank.paired_line(10,i,p,q,start_count+1,roll)
		if i==0 and int(expected_neighbors[0]["1"])<=1:
			old=str(q.name)+", привет! "+old;fresh=str(q.name)+", привет! "+fresh
		expected_old.append(old);expected_new.append(fresh)
	var speech:Array=[];var speakers:Array=[];var turn:=0;var released:=false;var turn_frames:Array=[]
	# Continue both baseline and candidate to the same fixed elapsed time.
	# Once the real pair has released, keep them in rest (same recovery rate
	# as actual chatting), preventing unrelated later conversations/training.
	for i in range(60*70):
		c.simulate(DT,[])
		if int(a.life.chat_turn)>turn:
			turn=int(a.life.chat_turn)
			var speaker:=0 if turn%2==1 else 1
			speakers.append(speaker);speech.append(str(c.agents[speaker].speech));turn_frames.append(i)
			ck(float(c.agents[1-speaker].speech_left)<=.01,"One active speaker at a time")
			ck(str(c.agents[speaker].speech).length()<=180 and not str(c.agents[speaker].speech).is_empty(),"Actual authority speech satisfies existing wire bounds")
			ck(absf(float(a.chat_next)-float(a.social_time)-Bank.duration(speech[-1])-.38)<.00001,"Original exact line-duration plus .38s cadence")
			if turn==1:
				ck(Vector3(a.pos).distance_to(start_pos)>.2 and Vector3(a.pos).distance_to(Vector3(b.pos))<=2.0 and neighbor_rows(c)==expected_neighbors,"Physical arrival and only canonical mutual acquaintance increment")
			if turn==6:
				ck(a.life.rng==sample_a.rng and b.life.rng==sample_b.rng,"Exactly original topic-plus-six RNG consumptions")
				disk_and_wire(c,"mid")
		if turn==6 and a.social_target==-1 and b.social_target==-1 and not released:
			released=true
			ck(a.phase=="rest" and b.phase=="rest" and a.station==-1 and b.station==-1 and a.life.chat_turn==0 and b.life.chat_turn==0,"Normal completion releases the same existing pair reservation")
			a.timer=10000.;b.timer=10000.
	ck(released and speakers==[0,1,0,1,0,1] and int(a.chat_topic)==10,"Real six alternating turns and release on original records topic")
	ck(int(a.life.chat_count)==start_count+1 and int(b.life.chat_count)==partner_count+1 and neighbor_rows(c)==expected_neighbors,"Exactly one canonical paired memory each, every other acquaintance unchanged")
	if speech.size()==6:
		ck(speech==(expected_old if baseline else expected_new),"Exact actual old and contextual speech branches, unchanged endings")
		if not baseline:
			ck(speech[0].contains(Facts.condition_text(facts.condition)) and speech[1].contains(Facts.result_text(9,facts.b)) and speech[2].contains(Facts.result_text(9,facts.a)),"Actual pair states canonical condition, partner mark and own mark on correct turns")
			ck(speech[0]!=expected_old[0] and speech[1]!=expected_old[1] and speech[2]!=expected_old[2] and speech[4]==expected_old[4] and speech[5]==expected_old[5],"Only the intended topic's contextual lines differ from original authored speech")
		for i in range(6):print("PAIRED_CHAT_LIVE turn=",i," speaker=",speakers[i]," frame=",turn_frames[i]," ",speech[i])
	ck(stable_profiles(c)==prior and g.economy.balance==cash,"All thirty real persistent ability, records, career, cursors and player relations unchanged; only ordinary recovery and mutual memory permitted")
	var save_after:=player_disk(g)
	ck(save_after==save_before,"Actual player career saved data identical except ordinary saved_at timestamp")
	print("PAIRED_CHAT_PLAYER_SAVE digest=",str(save_after.raw).sha256_text())
	print("PAIRED_CHAT_STABLE digest=",JSON.stringify(stable_profiles(c),"",true,true).sha256_text()," neighbors=",JSON.stringify(neighbor_rows(c),"",true,true).sha256_text())
	disk_and_wire(c,"end")
	g.slot_index=-1;g.free()
	print("PAIRED_RECORD_CHAT ",tests," checks, ",fails," failures")
	quit(1 if fails else 0)
