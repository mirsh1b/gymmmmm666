extends SceneTree
# An authentic scheduled approach, then the existing human-occupancy signal.
# This test measures actual imported hands and feet, not pose target vectors.
const Game=preload("res://game.gd")
const Crowd=preload("res://npc_crowd.gd")
const Remote=preload("res://remote_athlete.gd")
const Slots=preload("res://save_slots.gd")
const Layout=preload("res://station_layout.gd")
const DT=1./60.
var checks:=0
var bad:=0
func ck(ok:bool,msg:String)->void:
	checks+=1
	if not ok:
		bad+=1
		if bad<15:printerr("FAIL "+msg)
func _initialize()->void:call_deferred("run")
func draw(c,i:int,state:Array)->Dictionary:
	var r=c.actors[i];var agent:Dictionary=c.agents[i]
	r.set_social(agent,true);r.set_npc_snapshot(state,c.profiles[i].name,"",true,false);r.pose_interval=0.;r._process(DT)
	var cz=r.actor.anatomical_model.cz_d7_visual
	cz.render_rig.force_update_all_bone_transforms()
	var q:={"visual":r.visual_mount,"root":r.global_position,"prop":r.actor.bar.visible}
	if is_instance_valid(r.actor.hand_equipment):q.prop=q.prop or r.actor.hand_equipment.visible
	for bone in ["Hand.L","Hand.R","Foot.L","Foot.R"]:
		var idx:int=cz.source_id(bone);q[bone]=(cz.render_rig.global_transform*cz.render_rig.get_bone_global_pose(idx)).origin
	return q
func packet_cases(c,i:int,state:Array)->void:
	var actual:Dictionary=c.agents[i]
	var saved:={"profiles":c.profiles.duplicate(true),"checkpoint":c.checkpoint_data()}
	var path:=ProjectSettings.globalize_path("user://contact_%d.json"%OS.get_process_id())
	ck(Crowd.DiskSave.write(path,saved)==OK,"Save actual interrupted checkpoint")
	var read:Dictionary=Crowd.DiskSave.read(path);var cp:Dictionary=read.checkpoint[i]
	var xyz:=Vector3(float(state[0]),float(state[1]),float(state[2]))
	var cap:=Remote.interrupted_mount_cap(actual,xyz)
	ck(cap>=0. and cap<.12 and is_equal_approx(Remote.interrupted_mount_cap(cp,xyz),cap),"Guest encoded triples/load match actual reached contact")
	for missing in [null,[0,0],[0,NAN,0],['0',0,0],false]:
		var broken:=cp.duplicate(true);broken.exit_from=missing
		ck(Remote.interrupted_mount_cap(broken,xyz)<0.,"Damaged old encoding bypasses special transition")
	var legacy:=cp.duplicate(true);legacy.erase("exit_to");ck(Remote.interrupted_mount_cap(legacy,xyz)<0.,"Missing legacy data preserves previous path")
	var completed:=cp.duplicate(true);completed.exit_from=Layout.center(int(actual.station))
	ck(Remote.interrupted_mount_cap(completed,xyz)<0.,"Normal complete mount has no new cap")
	var remote:=Remote.new();root.add_child(remote);remote.npc_identity=i;remote.set_social(cp,true)
	remote.set_npc_snapshot(state,c.profiles[i].name,"",false,true,1.65,1000,1);remote._process(DT)
	ck(is_equal_approx(remote.visual_mount,cap),"First guest frame after restoring mid-exit begins at reached pose")
	var before:float=remote.visual_mount
	for t in 12:remote._process(DT)
	ck(remote.visual_mount<=before+.000001,"Replaying sparse guest checkpoint cannot reach farther")
	remote.free()
func run()->void:
	var path:=OS.get_user_data_dir().replace("\\","/")
	if not (path.get_file().begins_with("DvorAudit_") or "/dvor-workout-qa." in path or "/dvor-npc-card-qa." in path):
		printerr("Use a named synthetic dvor-npc-card-qa.<unique> data root or project_audit.");quit(2);return
	if DisplayServer.get_name()!="headless" and not OS.get_cmdline_user_args().has("--benchmark"):
		printerr("Run headless or pass --benchmark, not a normal career.");quit(2);return
	seed(8751)
	var g:=Game.new();g.slot_index=-1;g.save_store=Slots.new("user://contact_world_%d"%OS.get_process_id(),"")
	root.add_child(g);g.set_process(false);g.set_physics_process(false)
	var c:Crowd=g.npc_crowd;c.render_roster(c.profiles,c.snapshots())
	var started:={};var families:={};var ended:={};var last:={};var normal:={};var normal_end:=false;var packed:=false
	var base_cash:int=g.economy.balance
	ck(c.profiles.size()==30 and c.agents.size()==30,"Real 30-resident schedule")
	for tick in 15000:
		var humans:=[]
		for i in c.agents.size():
			var a:Dictionary=c.agents[i]
			if a.station<0 or a.phase!="mount" or a.ex not in [0,5,6]:continue
			if normal.is_empty() and not started.has(i) and families.has(a.ex):
				normal={"id":i,"sid":a.station,"ex":a.ex,"trained":false,"exited":false,"samples":0}
			if not last.has(i):continue
			if a.blend>=.15 and a.blend<.19 and not families.has(a.ex) and not started.has(i):
				families[a.ex]=i;humans.append(a.station)
				started[i]={"ex":a.ex,"sid":a.station,"before":last[i],"prev":last[i],"ledger":c.profiles[i].records.duplicate(true),"sets":c.profiles[i].sets,"growth":c.profiles[i].growth.duplicate(),"mastery":c.profiles[i].mastery_work_seconds.duplicate(),"max_wrist":0.,"max_foot":0.,"peak":float(last[i].visual),"frames":0}
		c.simulate(DT,humans)
		var frames:Array=[]
		for i in c.agents.size():
			var a:Dictionary=c.agents[i]
			if a.phase=="walk" and a.station>=0 and a.ex in [0,5,6] and not families.has(a.ex) and a.pos.distance_to(Layout.center(int(a.station))+Vector3.BACK*1.25)<1.9:
				if frames.is_empty():frames=c.snapshots()
				last[i]=draw(c,i,frames[i])
			if started.has(i) and not ended.has(i):
				var t:Dictionary=started[i]
				if a.phase=="exit":
					if frames.is_empty():frames=c.snapshots()
					var q:=draw(c,i,frames[i]);var p:Dictionary=t.prev
					ck(a.station==t.sid and c.occupied().has(t.sid),"Reservation held through genuine exit")
					ck(float(q.visual)<=float(p.visual)+.000001,"No forward contact gain in withdrawing frame")
					ck(q.root.distance_to(p.root)<.008,"Root retreats continuously, independently of pose")
					for side in ["L","R"]:
						t.max_wrist=maxf(t.max_wrist,float(q["Hand."+side].y)-float(t.before["Hand."+side].y))
						t.max_foot=maxf(t.max_foot,Vector2(q["Foot."+side].x,q["Foot."+side].z).distance_to(Vector2(t.before["Foot."+side].x,t.before["Foot."+side].z)))
					ck(not q.prop,"No implement attaches on early retreat")
					t.prev=q;t.peak=maxf(t.peak,q.visual);t.frames+=1
					if not packed:packet_cases(c,i,frames[i]);packed=true
				elif a.phase=="rest":
					ck(a.station==-1 and t.frames>=35 and t.max_wrist<.025 and t.max_foot<.13,"Measured D7 hands and feet withdraw, not a completed apparatus pose")
					ck(c.profiles[i].sets==t.sets and c.profiles[i].records==t.ledger and c.profiles[i].growth==t.growth and c.profiles[i].mastery_work_seconds==t.mastery and a.reps==0 and g.economy.balance==base_cash,"No rep, paid dose, or player reward invented")
					print("WITHDRAW ",c.profiles[i].name," ex ",t.ex," visual ",t.before.visual," -> peak ",t.peak," wristRise ",t.max_wrist," footTravel ",t.max_foot," samples ",t.frames)
					ended[i]=true
			elif not normal.is_empty() and normal.id==i and not normal_end:
				if a.phase in ["mount","train","exit"]:
					if frames.is_empty():frames=c.snapshots()
					var prev:float=c.actors[i].visual_mount;var q:=draw(c,i,frames[i])
					if a.phase=="train":normal.trained=true
					if normal.trained and a.phase=="exit":
						normal.exited=true;normal.samples+=1
						ck(Remote.interrupted_mount_cap(a,q.root)<0. and is_equal_approx(q.visual,Remote.settle_channel(prev,float(frames[i][12]),1.-exp(-DT*14.))),"Normal completed exit remains original settle channel on every frame")
				elif a.phase=="rest" and normal.exited:
					ck(normal.samples>=35 and int(a.station)==-1,"Ordinary fully mounted set releases at existing endpoint")
					print("NORMAL EXIT ",i," ex ",normal.ex," reps ",a.reps," original settle frames ",normal.samples)
					if int(a.reps)>0:normal_end=true
					else:normal={} # An honest failed set is not a successful-set control.
			elif a.phase=="mount" and a.station>=0 and a.ex in [0,5,6] and not families.has(a.ex) and is_instance_valid(c.actors[i]):
				if frames.is_empty():frames=c.snapshots()
				last[i]=draw(c,i,frames[i])
		if ended.size()==3 and normal_end:break
	ck(ended.size()==3 and normal_end and packed,"Real pull-up, dips, bench interruption, normal exit and persisted guest")
	print("NPC INTERRUPTED MOUNT ",checks," checks, ",bad," failures");g.free();quit(1 if bad else 0)
