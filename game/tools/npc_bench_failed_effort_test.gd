extends SceneTree
# Real strength-limited sets without editing NPC attributes, fatigue or score.
const Game=preload("res://game.gd")
const Slots=preload("res://save_slots.gd")
const Train=preload("res://npc_training.gd")
const Crowd=preload("res://npc_crowd.gd")
const Layout=preload("res://station_layout.gd")
const Remote=preload("res://remote_athlete.gd")
const STEP:=1./60.
var checks:=0
var bad:=0
func ck(ok:bool,reason:String)->void:
	checks+=1
	if not ok:
		bad+=1
		if bad<16:printerr("FAIL "+reason)
func _initialize()->void:call_deferred("run")
func ask(g:Node,c:Node,id:int,kg:float)->bool:
	for actor in c.actors:
		if is_instance_valid(actor):actor._process(STEP)
	var origin:Vector3=c.actors[id].position
	var found:=false
	for delta in [Vector3.BACK,Vector3.RIGHT,Vector3.FORWARD,Vector3.LEFT]:
		var place:Vector3=origin+delta*1.12
		if g.walk_static_blocked(place):continue
		g.walk_pos=place;g.athlete.position=place;g.refresh_hud()
		if g.nearby_npc()==id:found=true;break
	if not found:return false
	for pressed in [true,false]:
		var key:=InputEventKey.new();key.physical_keycode=KEY_G;key.keycode=KEY_G;key.pressed=pressed
		Input.parse_input_event(key);Input.flush_buffered_events();g._physics_process(STEP)
	g.update_player_conversation(.20)
	if not g.npc_dialogue.visible or g.npc_dialogue.target_id!=id:return false
	g.npc_dialogue.select_sport(6);g.npc_dialogue.bench_input.value=kg;g.npc_dialogue.send.pressed.emit()
	return c.duel_active() and int(c.duel.id)==id and is_equal_approx(float(c.duel.kg),kg)
func observe(r:Node,a:Dictionary,p:Dictionary,s:Array,dt:float)->Dictionary:
	r.set_social(a,true);r.actor.set_muscle_power(p.power)
	r.set_npc_snapshot(s,p.name,"",true,false,Train.ratio(p,a.ex,a.kg,a.grip));r.pose_interval=0.;r._process(dt)
	var cz=r.actor.anatomical_model.cz_d7_visual;cz.render_rig.force_update_all_bone_transforms()
	var real_kg:=20.
	for plate in r.actor.plates:
		if plate.visible:real_kg+=float(plate.get_meta("casting_kg",-100.))
	var q:={"bar":r.actor.bar.global_position,"shown":r.actor.bar.visible,"origin":r.bench_return_height,"root":r.global_position,"raw":s[6],"visual":r.visual_height,"axis":r.actor.bar.global_basis.x.normalized(),"kg":real_kg,"palm":r.actor.anatomical_model.last_target_errors.duplicate(),"d7_error":cz.max_primary_origin_error,"d7_held":cz.consecutive_held}
	for side in ["L","R"]:
		var id:int=cz.source_id("Hand."+side);q[side]=(cz.render_rig.global_transform*cz.render_rig.get_bone_global_pose(id)).origin
	return q
func restore_guest(c:Node,id:int,s:Array,prior:Dictionary,dt:float)->void:
	var path:=ProjectSettings.globalize_path("user://bench_failed_%d.json"%OS.get_process_id())
	ck(Crowd.DiskSave.write(path,{"profiles":c.profiles,"checkpoint":c.checkpoint_data()})==OK,"Save actual failing set")
	var saved:Dictionary=Crowd.DiskSave.read(path);var cp:Dictionary=saved.checkpoint[id]
	# Decode the actual disk checkpoint into a fresh authority object, not
	# just a surrogate presentation packet. The old private duel lease may
	# expire normally; the physical failed set still owns the station.
	var reloaded:=Crowd.new();reloaded.local_storage=false
	reloaded.become_authority(saved.profiles,saved.checkpoint)
	var restored:Dictionary=reloaded.agents[id]
	ck(restored.phase=="failed" and bool(restored.failed) and is_equal_approx(float(restored.height),float(cp.height)) and is_equal_approx(float(restored.timer),float(cp.timer)) and int(restored.reps)==int(cp.reps) and int(restored.station)==int(cp.station) and restored.has("motion") and reloaded.occupied().has(int(restored.station)),"Real authority decoder restores genuine failure and reservation from disk")
	ck(reloaded.profiles[id].records==saved.profiles[id].records and reloaded.profiles[id].growth==saved.profiles[id].growth and reloaded.profiles[id].mastery_work_seconds==saved.profiles[id].mastery_work_seconds,"Cold reload has the exact previously earned ledger")
	var avatar:=Remote.new();root.add_child(avatar);avatar.npc_identity=id
	avatar.set_social(restored,true);avatar.set_npc_snapshot(reloaded.snapshots()[id],"","",true,false,Train.ratio(reloaded.profiles[id],6,float(s[9]),int(s[10])))
	avatar._process(dt);ck(avatar.bench_return_height<0.,"Cold local reloaded presenter does not invent an unwitnessed failed press")
	avatar.free();reloaded.free()
	var r:=Remote.new()
	root.add_child(r);r.npc_identity=id;r.set_social(cp,true);r.pose_interval=0.
	var ratio:=Train.ratio(saved.profiles[id],6,float(s[9]),int(s[10]))
	r.set_npc_snapshot(s,"","",false,false,ratio,2000,1);r._process(dt)
	ck(r.bench_return_height<0.,"Cold guest from real checkpoint must not invent a missed effort")
	r.free()
	r=Remote.new();root.add_child(r);r.npc_identity=id;r.pose_interval=0.
	r.set_social(prior.data,true);r.set_npc_snapshot(prior.packet,"","",false,false,prior.ratio,2000,1)
	# A guest may observe the same last genuine mounted frame during a packet
	# delay. Fully show that bar first, rather than inventing a visible lift
	# from a brand-new view which has only begun its entry animation.
	for _warm in ceili(.60/dt):r._process(dt)
	ck(r.actor.bar.visible and r.bench_witness_height>.025,"Observed guest genuinely holds loaded implement before delayed failure")
	var prior_height:float=r.visual_height
	r.set_social(cp,true);r.set_npc_snapshot(s,"","",false,false,ratio,2350,1);r._process(dt)
	ck(r.bench_return_height>0. and r.bench_return_height<=float(prior.packet[6])+.001 and is_equal_approx(r.bench_return_height,prior_height),"Witnessed genuine guest height only")
	var last_bar:Vector3=r.actor.bar.global_position;var saw_descent:=false
	for _frame in ceili((.70-float(cp.timer))/dt):
		r._process(dt)
		ck(r.actor.bar.visible and r.actor.bar.global_position.y<=last_bar.y+.004 and is_equal_approx(r.bench_return_height,prior_height),"Sparse guest packet does not launch a new lift or drop the apparatus")
		saw_descent=saw_descent or r.actor.bar.global_position.y<last_bar.y-.0005
		last_bar=r.actor.bar.global_position
	ck(saw_descent,"Sparse guest progresses rather than waiting motionless on one packet")
	r.set_npc_snapshot(s,"","",false,false,ratio,2800,2);r._process(dt)
	ck(r.bench_return_height<0.,"New network epoch cannot inherit a prior-set observation")
	r.free()
	# The far quality tier really draws at 8 Hz; sparse packets must not
	# prolong the apparent effort into the existing physical exit.
	r=Remote.new();root.add_child(r);r.npc_identity=id
	r.set_social(prior.data,true);r.set_npc_snapshot(prior.packet,"","",false,false,prior.ratio,2000,1)
	for _warm in ceili(.60/dt):r._process(dt)
	var drawn_before:float=r.actor.bar.global_position.y
	r.pose_interval=1./8.
	r.set_social(cp,true);r.set_npc_snapshot(s,"","",false,false,ratio,2350,1)
	var last_y:=drawn_before
	for _frame in ceili((.80-float(cp.timer))/dt):
		r._process(dt)
		ck(r.actor.bar.visible and r.actor.bar.global_position.y<=last_y+.004,"Coarse genuine guest presentation never releases or lifts the loaded rod")
		last_y=r.actor.bar.global_position.y
	ck(r.bench_return_time>=.72 and r.actor.bar.global_position.y<drawn_before-.025,"Coarse guest finishes return before existing exit")
	r.free()

func trial(hz:int,invited:bool)->void:
	seed(24187 if invited else 8751)
	var g:=Game.new();g.slot_index=-1;g.save_store=Slots.new("user://effort_%d_%s"%[hz,invited],"")
	root.add_child(g);g.set_process(false);g.set_physics_process(false)
	var c:Crowd=g.npc_crowd;c.render_roster(c.profiles,c.snapshots())
	var id:=17 if invited else 0;var kg:=87.5 if invited else 62.5;var dt:=1./float(hz)
	if invited and not ask(g,c,id,kg):ck(false,"Real G invitation required");g.free();return
	var prev:={};var prior:={};var first:={};var prev_y:=0.;var peak_step:=0.;var freeze_y:=Vector3.ZERO;var holding:=false
	var marked:=false;var packed:=false;var bottom_time:=-1.;var walked:=false;var frames:=0;var finished:=false
	var saved_reps:=0;var record:={};var ledger:Array=[];var fatigue_origin:=-1.;var cash:int=g.economy.balance;var entry:=Vector3.ZERO;var capture_accum:=0.
	for tick in 16000:
		c.simulate(STEP,[])
		var a:Dictionary=c.agents[id];var p:Dictionary=c.profiles[id]
		if a.phase=="walk" and a.station>=0 and a.pos.distance_to(Layout.center(int(a.station))+Vector3.BACK*1.25)<1.9:walked=true
		if not walked or a.ex!=6 or a.station<0:continue
		if ledger.is_empty() and a.phase=="mount" and is_equal_approx(float(a.kg),kg):
			ledger=[p.growth.duplicate(true),p.mastery_work_seconds.duplicate(),p.strength.duplicate(),p.endurance.duplicate(),p.grip,p.grip_endurance,p.power,p.sets]
			fatigue_origin=float(p.fatigue.max())
		if marked and a.phase=="exit":
			ck(ledger==[p.growth,p.mastery_work_seconds,p.strength,p.endurance,p.grip,p.grip_endurance,p.power,p.sets] and float(p.fatigue.max())>fatigue_origin,"A genuine uncompleted effort charges fatigue, no skill/strength/paid growth or set")
			ck(a.reps==saved_reps and p.records==record and g.economy.balance==cash,"No score, record or wallet created by a failed contraction")
			ck(not invited or is_equal_approx(float(c.duel.npc_score),float(saved_reps)),"Real duel scoreboard uses only completed reps")
			finished=true;break
		if a.phase not in ["walk","mount","train","failed"]:continue
		capture_accum+=STEP
		if capture_accum+.0000001<dt:continue
		var packet:Array=c.snapshots()[id]
		var pre_hash:=hash([a,p,c.occupied(),g.economy.balance]) if a.phase=="failed" else 0
		while capture_accum+.0000001>=dt:
			capture_accum-=dt
			var q:=observe(c.actors[id],a,p,packet,dt)
			if a.phase=="train":
				prev=q
				if not a.down and a.height>.025:prior={"packet":packet.duplicate(true),"data":a.duplicate(true),"ratio":Train.ratio(p,6,a.kg,a.grip)}
			elif a.phase=="failed" and is_equal_approx(float(a.kg),kg):
				if not marked:
					ck(not prev.is_empty() and not prior.is_empty(),"Witness actual approach and ascending bar")
					if prev.is_empty() or prior.is_empty():g.free();return
					ck(Train.ratio(p,6,a.kg,a.grip)<.97 and a.height>.025 and not a.down and a.reps==0,"Actual low-force incomplete upward press, not lost grip/form or a manufactured rep")
					first=q;marked=true;entry=prev.bar;saved_reps=a.reps;record=p.records.duplicate(true);prev_y=q.bar.y
				if not packed and a.timer>=.34:restore_guest(c,id,packet,prior,dt);packed=true
				ck(q.shown and a.station>=0 and c.occupied().has(a.station) and q.root.distance_to(Layout.center(int(a.station)))<.002,"Actual loaded bar stays visible/held at the original reserved station")
				ck(q.origin>0. and q.origin<=float(prior.packet[6])+.002 and absf(float(q.raw)-float(a.height))<.00001,"No raised rep height or altered canonical snapshot")
				ck(q.bar.y<=float(entry.y)+.007 and q.bar.y<=prev_y+.004,"Rod never rises back above witnessed effort")
				ck(q.L.distance_to(q.bar)<.65 and q.R.distance_to(q.bar)<.65 and (q.L-q.bar).cross(q.axis).length()<.11 and (q.R-q.bar).cross(q.axis).length()<.11,"Both imported wrists stay on their anatomical offset beside the actual bar axis")
				ck(float(q.palm[0])<.008 and float(q.palm[1])<.008 and q.d7_error<.004 and q.d7_held==0,"Actual D7 wrists, palms and solver reach, no guarded/frozen pose")
				ck(is_equal_approx(float(q.kg),kg),"Visible cast plate denominations sum to the actual total weight")
				if frames>0:peak_step=maxf(peak_step,prev.bar.distance_to(q.bar))
				if a.timer>=.12 and a.timer<=.44 and q.bar.distance_to(first.bar)>.006:holding=true
				if a.timer>=.48 and a.timer<=.53:freeze_y=q.bar
				if a.timer>=.72 and bottom_time<0.:bottom_time=a.timer
				prev=q;prev_y=q.bar.y;frames+=1
		if a.phase=="failed":ck(hash([a,p,c.occupied(),g.economy.balance])==pre_hash,"Rendering, save and guest replay do not touch authority")
	ck(marked and finished and packed and walked and holding and bottom_time>=.72 and bottom_time<.79 and frames>=hz*.7,"True failed motion and recovery complete before the unmodified exit")
	ck(not prev.is_empty() and freeze_y.distance_to(prev.bar)>.002 and peak_step<1.90*dt+.001,"Return still progressing after half a second, bounded actual rod speed")
	print("FAILED BENCH ",hz,"Hz ",c.profiles[id].name," ",kg," kg, ",frames," failed frames, max actual rod step ",peak_step,"m, paid reps ",saved_reps)
	g.free()
# Canonical ordinary outcomes with real authored routines: a full successful
# Stas set, a separate Ilya failure despite strong reserve, and an interrupted
# real mount. All render through the original channel, not the effort envelope.
func controls(hz:int)->void:
	seed(8751)
	var g:=Game.new();g.slot_index=-1;g.save_store=Slots.new("user://effort_control_%d"%hz,"")
	root.add_child(g);g.set_process(false);g.set_physics_process(false)
	var c:Crowd=g.npc_crowd;c.render_roster(c.profiles,c.snapshots())
	var dt:=1./float(hz);var complete:={};var marks:={};var early_id:=-1;var early_sid:=-1
	var counts:={"success":0,"form":0,"early":0};var capture:=0.;var early_done:=false
	for tick in 9500:
		var humans:=[]
		# Interrupt a real non-subject bench entry once through the occupation input.
		if early_id<0 and counts.success>0 and counts.form>0:
			for i in c.agents.size():
				var a:Dictionary=c.agents[i]
				if i not in [0,3,6] and a.ex==6 and a.phase=="mount" and a.blend>=.15 and a.station>=0 and marks.has(i):
					early_id=i;early_sid=int(a.station);humans.append(early_sid);break
		c.simulate(STEP,humans)
		capture+=STEP
		if capture+.0000001<dt:continue
		while capture+.0000001>=dt:
			capture-=dt
			var packets:Array=[]
			for i in c.agents.size():
				var a:Dictionary=c.agents[i];var p:Dictionary=c.profiles[i]
				if i in complete:continue
				if a.ex!=6 or a.station<0:continue
				if a.phase=="walk" and a.pos.distance_to(Layout.center(int(a.station))+Vector3.BACK*1.25)<1.9:marks[i]=true
				if not marks.has(i) or a.phase not in ["walk","mount","train","failed","exit"]:continue
				if i not in [3,6,early_id] and a.phase not in ["walk","mount"]:continue
				if packets.is_empty():packets=c.snapshots()
				var q:=observe(c.actors[i],a,p,packets[i],dt)
				if i==early_id and a.phase=="exit":
					ck(q.origin<0. and a.reps==0 and a.station==early_sid,"Interrupted approach is not muscular failure");counts.early+=1
					if a.timer>=.55:early_done=true;complete[i]=1
				elif i==6 and a.phase=="train":
					ck(q.origin<0. and is_equal_approx(q.visual, float(a.height)),"Ordinary working rep uses the exact original height channel")
				elif i==6 and a.phase=="exit" and a.reps>0 and not a.failed:
					ck(q.origin<0. and is_equal_approx(q.visual,float(a.height)),"Successful set unchanged");counts.success+=1
					if a.timer>=.55:complete[i]=1
				elif i==3 and a.phase=="failed" and Train.ratio(p,6,a.kg,a.grip)>=.97:
					ck(q.origin<0. and is_equal_approx(q.visual,float(a.height)),"Genuine high-reserve form failure unchanged");counts.form+=1
					if a.timer>=.69:complete[i]=1
		if counts.success>0 and counts.form>0 and early_done:break
	ck(counts.success>0 and counts.form>0 and early_done and counts.early>0,"Real ordinary success, independent form fault and interrupted exit witnessed")
	print("FAILURE CONTROLS ",hz," Hz ordinary/strong/early=",counts)
	g.free()
func run()->void:
	var userpath:=OS.get_user_data_dir().replace("\\","/")
	if not (userpath.get_file().begins_with("DvorAudit_") or "/dvor-npc-card-qa." in userpath) or DisplayServer.get_name()!="headless":
		printerr("Dedicated synthetic dvor-npc-card-qa.<unique> data root and headless mode required.");quit(2);return
	var args:=OS.get_cmdline_user_args()
	var rates:Array=[int(args[0])] if args.size()>0 and args[0].is_valid_int() else [30,60,120]
	for hz in rates:
		trial(int(hz),false);trial(int(hz),true);controls(int(hz))
	print("NPC BENCH FAILED EFFORT ",checks," checks, ",bad," failures");quit(1 if bad else 0)
