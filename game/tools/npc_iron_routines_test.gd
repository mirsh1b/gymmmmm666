extends SceneTree
## Actual resident planning, campus routes, rendered equipment and normal payout.
## Fixtures select the next program slot and hold other residents in a long rest;
## they never edit the three athletes' fitness, weights, reps, pose or ledger.
const Game=preload("res://game.gd")
const Train=preload("res://npc_training.gd")
const Crowd=preload("res://npc_crowd.gd")
const Slots=preload("res://save_slots.gd")
const Iron=preload("res://free_weights.gd")
const Layout=preload("res://station_layout.gd")
const Plates=preload("res://plate_load.gd")
const STEP=1.0/30.0
var checks:=0
var errors:=0
func ck(ok:bool,msg:String)->void:
	checks+=1
	if not ok:errors+=1;push_error(msg)
func check_rack(g:Game,kg:float,carried:int)->void:
	var stock=g.yard.specialty.dumbbells
	var visible_total:=0
	var right_pairs:bool=stock.pairs.size()==Iron.DB_LOADS.size()
	for mass:float in Iron.DB_LOADS:
		var pair:Array=stock.pairs[mass]
		var visible:=0
		for bell:Node3D in pair:
			if bell.is_visible_in_tree():visible+=1
			right_pairs=right_pairs and float(bell.get_meta("dumbbell_kg"))==mass
		visible_total+=visible
		right_pairs=right_pairs and pair.size()==2 and visible==(2-carried if mass==kg else 2)
	ck(right_pairs and visible_total==36-carried,"Only matching hand castings leave the 36-bell rack; visible="+str(visible_total))
func _initialize()->void:call_deferred("run")
# Never construct the resident roster under a personal profile.
# Accept only a dedicated test root or project_audit.py's private custom profile.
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
	if not isolated_profile():printerr("Dedicated dvor-npc-qa or project_audit private profile required");quit(2);return
	seed(7082)
	var g:=Game.new()
	g.save_store=Slots.new("user://npc_iron_%d"%OS.get_process_id(),"")
	g.slot_index=-1
	root.add_child(g)
	g.set_process(false);g.set_physics_process(false)
	var c:Crowd=g.npc_crowd
	ck(c.agents.size()==30 and c.profiles.size()==30 and c.navigation_ready,"Actual 30-person campus and routes")
	if OS.get_cmdline_user_args().has("--daily"):
		daily(g,c)
		return
	for a:Dictionary in c.agents:a.timer=10000.0
	var changed:=0
	for p:Dictionary in c.profiles:
		var authored:Array=Train.Origins.plan(p)
		if authored.any(func(x):return int(x)>=22):changed+=1
	ck(changed==3,"Exactly three tailored programs use the new equipment")
	for row in [[2,22],[3,23],[4,25]]:
		var i:=int(row[0]);var ex:=int(row[1]);var p:Dictionary=c.profiles[i];var a:Dictionary=c.agents[i]
		var plan:Array=Train.Origins.plan(p);p.cursor=plan.find(ex);p.goal_cursor=0
		var saved_cursor:=int(p.cursor)
		var preferred:=c.pick_station(ex,i,[])
		ck(preferred>=0,"reachable authored station "+str(ex))
		if preferred<0:continue
		# Human claims the preferred station using the production E/mount entry.
		g.athlete.position=Layout.center(preferred)+Vector3.BACK;g.walk_pos=g.athlete.position
		g.toggle_mount();ck(g.mounted and g.station_id==preferred,"Player physically claims preferred station")
		var human:Array=g.remote_occupied_stations();if g.mounted:human.append(g.station_id)
		var prior_sets:=int(p.sets);var before:Array=p.physique.groups.duplicate();var old_money:=g.economy.balance
		c.begin_plan(i,human)
		if ex==22:
			ck(a.phase=="walk" and int(a.station)!=preferred and Layout.station_type(int(a.station))==22,"Occupied squat rack skipped in favour of another squat rack")
		else:
			ck(a.phase=="rest" and a.station==-1 and int(p.cursor)==saved_cursor and int(p.goal_cursor)==0 and a.timer>=3.0,"Busy single-family station: waits for same program slot without reserving")
			ck(int(p.sets)==prior_sets and p.physique.groups==before and p.records.is_empty(),"Waiting creates no record or development")
		g.toggle_mount();for t in range(50):
			if g.dismounting:g.dismount_step(STEP)
		ck(not g.mounted,"Human released apparatus normally")
		g.walk_pos=Vector3(0,0,9);g.athlete.position=g.walk_pos;c.collect_humans()
		if ex!=22:c.begin_plan(i,[])
		if str(a.phase)!="walk":ck(false,"No route into authored exercise %d %s"%[ex,a.phase]);continue
		var station:=int(a.station);var kg:=float(a.kg)
		ck(int(a.ex)==ex and Train.actual_load(ex,kg) and kg>=Train.minimum_load(ex),"Planned a real selectable load")
		ck(not c.occupied().has(station) and c.pick_station(ex,(i+1)%30,[])!=station,"Walk reserves apparatus against another resident before taking implement")
		var start:Vector3=a.pos;var dist:=0.;var prev:Vector3=start;var footframes:=0;var low:=false;var high:=false;var mounted:=false;var paid:=false;var shown:=false;var snapshot:Dictionary={};var partial:Dictionary={}
		for tick in range(5400):
			var previous_phase:=str(a.phase)
			if previous_phase=="walk" and float(a.speed)>0.05:footframes+=1
			c.simulate(STEP,[])
			if previous_phase=="walk":dist+=prev.distance_to(a.pos)
			prev=a.pos
			if a.phase=="mount":mounted=true
			if a.phase=="train":
				if float(a.height)<0.02:low=true
				if float(a.height)>0.98:high=true
				if partial.is_empty() and int(a.reps)==0 and a.height>0.15 and a.height<0.8:
					partial={"profiles":c.profiles.duplicate(true),"checkpoint":c.checkpoint_data()}
				if not shown and float(a.work_time)>0.5:
					c.render_roster(c.profiles,c.snapshots());var model=c.actors[i]
					for t in 24:model._process(STEP)
					g.update_racks()
					ck(c.occupied().has(station) and Layout.remote_station(c.snapshots()[i])==station,"Actual mount/host reservation and projected station")
					if ex==22:ck(model.actor.bar.visible and Plates.matches(g.yard.squat_return_display.remembered.get(station,null),kg),"Observed carried squat bar and rack weights agree")
					else:
						var props=model.actor.hand_equipment
						ck(is_instance_valid(props) and props.visible and props.active_ex==ex,"Live special apparatus held by actual resident")
						if is_instance_valid(props) and ex==23:
							ck(props.scott.visible and not props.displayed.is_empty() and is_equal_approx(Iron.scott_total(props.displayed),kg),"Rendered EZ plate pairs add up to exactly the selected mass")
						elif is_instance_valid(props):
							ck(props.db[0].is_visible_in_tree() and props.db[1].is_visible_in_tree() and props.heads.all(func(head):return float(head.get_meta("casting_kg",-1.))==kg),"Pair of canonical castings in resident hands")
							check_rack(g,kg,2)
					shown=true
			if int(a.reps)>0 and not paid:
				ck(mounted and low and high and float(p.mastery_work_seconds[ex])>0.0,"Earned first clean complete cycle only after both extrema")
				paid=true;snapshot={"profiles":c.profiles.duplicate(true),"checkpoint":c.checkpoint_data()}
			if a.phase=="rest":break
		ck(footframes>0 and dist>0.5 and shown and paid,"Actual gait, mount and clean completed unit ex=%d phase=%s frames=%d dist=%.2f attempted=%s"%[ex,a.phase,footframes,dist,a.life.attempts])
		ck(a.phase=="rest" and int(a.station)==-1 and not c.occupied().has(station),"Normal exit releases station")
		ck(int(p.sets)==prior_sets+1 and p.physique.groups!=before and float(p.records.get("%d:%d"%[ex,roundi(kg*2.)],0.))>=1. and g.economy.balance==old_money,"No paid set without a rep; earned actual growth and matching load-specific PB, no currency")
		if ex==25:
			c.render_roster(c.profiles,c.snapshots())
			for t in 24:c.actors[i]._process(STEP)
			g.update_racks();check_rack(g,kg,0)
		if not snapshot.is_empty():
			var path:=ProjectSettings.globalize_path("user://npc_iron_%d_%d.json"%[OS.get_process_id(),ex]);ck(Crowd.DiskSave.write(path,snapshot)==OK,"Physical disk save")
			var read:Dictionary=Crowd.DiskSave.read(path);var restored:=Crowd.new();restored.become_authority(read.profiles,read.checkpoint)
			var rp:Dictionary=restored.profiles[i];var ra:Dictionary=restored.agents[i]
			ck(restored.valid_profiles(restored.profiles) and restored.profiles.size()==30 and is_equal_approx(ra.kg,kg) and int(ra.ex)==ex and int(ra.reps)==int(snapshot.checkpoint[i].reps) and rp.records==snapshot.profiles[i].records and is_equal_approx(rp.mastery_work_seconds[ex],snapshot.profiles[i].mastery_work_seconds[ex]),"Actual disk + authority handoff did not repay or reset load or score")
			restored.free()
		if not partial.is_empty():
			var path:=ProjectSettings.globalize_path("user://npc_iron_partial_%d_%d.json"%[OS.get_process_id(),ex]);ck(Crowd.DiskSave.write(path,partial)==OK,"Wrote real mid-stroke save")
			var read:Dictionary=Crowd.DiskSave.read(path);var resumed:=Crowd.new();resumed.become_authority(read.profiles,read.checkpoint)
			var ra:Dictionary=resumed.agents[i];var rp:Dictionary=resumed.profiles[i]
			ck(ra.ex==ex and ra.phase=="train" and ra.reps==0 and ra.kg==kg and rp.records==partial.profiles[i].records,"Restoring partial stroke gives no immediate work or score")
			for tick in range(600):
				resumed.simulate(STEP,[])
				if int(ra.reps)>0 or str(ra.phase) in ["rest","failed","fall"]:break
			ck(int(ra.reps)==1 and float(rp.records.get("%d:%d"%[ex,roundi(kg*2.)],0.))==1.0,"Restored actual partial stroke reaches exactly its first PB through normal simulation")
			resumed.free()
		else:ck(false,"Observed a partial stroke to persist")
		a.timer=10000.0
		print("IRON ",p.name," ex=",ex," kg=",kg," station=",station," walked_m=",dist," reps=",a.reps)
	# Rejected impossible mass or early intervention must not create even one earned unit.
	for ex:int in [22,23,25]:
		var p:Dictionary=c.profiles[2].duplicate(true);var a:Dictionary=c.agents[2].duplicate(true);a.ex=ex;a.kg=0.0;a.reps=0
		Train.reset_set(a);var old:Dictionary=p.records.duplicate();var groups:Array=p.physique.groups.duplicate();var work:Array=p.mastery_work_seconds.duplicate()
		ck(Train.tick(p,a,STEP)=="failed","Impossible mass rejected before effort")
		a.kg=Train.minimum_load(ex);a.height=1.0 if ex==22 else 0.0
		for tick in 5:Train.tick(p,a,STEP)
		Train.discard(a);Train.apply_earned(p,a)
		ck(a.reps==0 and p.records==old and p.physique.groups==groups and p.mastery_work_seconds==work,"Partial abandoned stroke not paid")
	g.free();print("NPC iron routines: %d checks, %d failures"%[checks,errors]);quit(1 if errors else 0)

# Longer opt-in: zero program or life edits. All 30 use their ordinary live
# policy, fatigue and actual campus navigation from a fresh synthetic world.
func daily(g:Game,c:Crowd)->void:
	var target:={2:22,3:23,4:25}
	var witnessed:={}
	c.collect_humans()
	for frame in range(60*1800):
		c.simulate(Crowd.MAX_STEP,[])
		if frame%30!=0:continue
		for i:int in target:
			if witnessed.has(i):continue
			var a:Dictionary=c.agents[i];var p:Dictionary=c.profiles[i]
			if int(a.ex)!=int(target[i]) or a.reps<=0:continue
			var key:="%d:%d"%[a.ex,roundi(a.kg*2.)]
			if float(p.records.get(key,0))<=0.0:continue
			ck(Train.actual_load(a.ex,a.kg) and float(p.mastery_work_seconds[a.ex])>0.0,"Daily scheduler completed genuine canonical-load rep")
			witnessed[i]={"at":frame/60.,"kg":a.kg,"reps":a.reps,"sets":p.sets,"pb":key}
			print("AUTO_IRON ",p.name," ",witnessed[i])
		if witnessed.size()==3:break
		if frame%7200==0:print("DAILY t=",frame/60.," cursor=",[c.profiles[2].cursor,c.profiles[3].cursor,c.profiles[4].cursor])
	ck(witnessed.size()==3,"Ordinary full crowd independently entered and performed all three programs")
	g.free();print("Autonomous NPC iron: ",witnessed," failures=",errors);quit(1 if errors else 0)
