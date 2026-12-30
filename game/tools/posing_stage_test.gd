extends SceneTree
## Isolated actual Startup -> saved slot -> Game, physical E edges and real NPC routes.
const Startup=preload("res://startup.gd")
const Slots=preload("res://save_slots.gd")
const Place=preload("res://world/posing_stage.gd")
const Motion=preload("res://athlete_modules/posing_motion.gd")
const D7=preload("res://tools/d7_render_contract.gd")
var checks:=0
var failures:=0
func _initialize()->void:call_deferred("run")
func ck(ok:bool,msg:String)->bool:
	checks+=1
	if not ok:failures+=1;printerr("FAIL "+msg)
	return ok
func settle(n:=4)->void:
	for i in n:await process_frame
func tap(g:Node,code:Key)->void:
	for down in [true,false]:
		var ev:=InputEventKey.new();ev.keycode=code;ev.physical_keycode=code;ev.pressed=down
		Input.parse_input_event(ev);Input.flush_buffered_events()
		g._physics_process(1./60.)
func fixture(g:Node,p:Vector3)->void:
	g.walk_pos=p;g.athlete.position=p;g.athlete.rotation.y=PI
	g.net_walk_speed=0.0;g.walk_angular_velocity=0.0
	g.refresh_hud()
func run()->void:
	var data:=OS.get_environment("XDG_DATA_HOME").replace("\\","/")
	var appdata:=OS.get_environment("APPDATA").replace("\\","/")
	var user:=OS.get_user_data_dir().replace("\\","/")
	if not ((data.contains("pose4") and user.begins_with(data+"/")) or (appdata.contains("DvorPoseAudit") and user.begins_with(appdata+"/"))):
		printerr("Refusing nonprivate user-data root ",user);quit(2);return
	seed(20261230)
	var app:=Startup.new()
	var folder:="user://pose_stage_fixture_%d"%OS.get_process_id()
	app.store=Slots.new(folder,folder.path_join("unused.json"))
	root.add_child(app);await settle();await app.start_slot(0,"Позинг QA")
	var g=app.game
	if not ck(is_instance_valid(g) and g.session_ready and g.athlete.anatomical_model.d7_ready(),"Startup actual Game with D7"):quit(1);return
	g.set_process(false);g.set_physics_process(false)
	var c=g.npc_crowd
	ck(c.authority and c.navigation_ready,"Actual local authority and route grid")
	ck(c.request_population(7),"Seven real residents")
	await settle()
	# Controlled initial fixture only: actors still travel via their own path
	# and the regular simulation. No arrivals or positions are forced.
	var starting:Dictionary={}
	for i in range(7):
		var a:Dictionary=c.agents[i]
		var point:=Vector3(-15.4+float(i)*1.8,0,-23.8+(float(i%2)*0.45))
		ck(not g.walk_static_blocked(point),"Free starting location %d"%i)
		a.pos=point;a.phase="rest";a.timer=30.;a.social_kind="";a.station=-1;a.speed=0.;a.away=false;a.path=[]
		starting[i]=point
	for p in Place.SPOTS+Place.AUDIENCE+[Place.CENTER]:
		ck(not g.walk_static_blocked(p),"Real stage mark walkable "+str(p))
	fixture(g,Place.CENTER)
	var old_outfit:Array=[2,4,1,1]
	g.outfit=old_outfit.duplicate()
	g.athlete.anatomical_model.set_outfit(old_outfit)
	var wallet:int=g.economy.balance
	ck(g.save_game(),"Actual fixture saved")
	var old_training:float=g.total_training
	var old_records:Dictionary=g.records.duplicate(true)
	var old_profile:Dictionary=g.physique.duplicate(true)
	ck(g.posing.near(g) and g.counter_button.visible,"Visible actual stage entrance button")
	tap(g,KEY_E)
	ck(g.posing.active and g.athlete.anatomical_model.posing_attire,"Physical E starts real activity and temporary attire")
	ck(g.outfit==old_outfit and g.athlete.anatomical_model.outfit==old_outfit and g.athlete.anatomical_model.visual_outfit()==Motion.OUTFIT,"Actual underlying outfit preserved")
	ck(g.athlete.anatomical_model.cz_d7_visual.briefs_materials.size()==3,"Real D7 fitted athletic brief surfaces retained")
	ck(g.athlete.anatomical_model.cz_d7_visual.skin_material.get_shader_parameter("pants")==false,"Stage removes long pants")
	var unique:Dictionary={}
	var max_hand:=0.
	var max_foot:=0.
	# Every profile uses real body pose solver, not only synthetic target vectors.
	var test_actor=preload("res://athlete.gd").new()
	root.add_child(test_actor)
	for profile in [[167,0.,26.],[176,0.6,18.],[190,1.6,9.]]:
		var growth:Array=[];growth.resize(6);growth.fill(profile[1])
		test_actor.set_height_cm(profile[0])
		test_actor.anatomical_model.set_physique({"fat":profile[2]},growth)
		test_actor.walk(0.,0.,growth)
		var m:=Motion.new()
		for id in 12:
			for step in 10:m.render(test_actor,id,.1,growth,PI)
			test_actor.anatomical_model.finish_pose_frame();test_actor.anatomical_model.wait_tissue()
			var model=test_actor.anatomical_model
			var rig:Skeleton3D=model.rig
			var real:Skeleton3D=model.cz_d7_visual.render_rig
			rig.force_update_all_bone_transforms();real.force_update_all_bone_transforms()
			var finite:=true
			var values: Array=[test_actor.rotation.y]
			for b in rig.get_bone_count():
				var tx:=rig.get_bone_global_pose(b)
				finite=finite and tx.origin.is_finite() and tx.basis.is_finite()
				values.append(tx)
			for b in real.get_bone_count():
				var tx:=real.get_bone_global_pose(b)
				finite=finite and tx.origin.is_finite() and tx.basis.is_finite()
			ck(finite and rig.get_bone_count()==44 and real.get_bone_count()==39,"Real D7 finite pose %s / %d"%[str(profile),id])
			unique[hash(values)]=true
			for err in model.last_target_errors:max_hand=maxf(max_hand,float(err))
			for err in model.last_foot_errors:max_foot=maxf(max_foot,float(err))
			print("POSE_ID ",id," profile=",profile," hand_error=",model.last_target_errors," foot_error=",model.last_foot_errors)
			ck(not test_actor.bar.visible and not test_actor.hanging.visible and not test_actor.vest.visible,"No phantom equipment")
		test_actor.walk(.1,0.,growth)
		ck(test_actor.motion_mode==-1,"Normal locomotion restored after posing")
	ck(unique.size()==36,"36 distinct all-profile skeletal states")
	ck(max_hand<=0.02 and max_foot<=0.002,"Actual hand/foot reach bound")
	print("POSE_BOUNDS max_hand_m=",max_hand," max_foot_m=",max_foot)
	test_actor.queue_free()
	# User's actual input and wallet code, exact ten-second threshold under
	# manually stepped real scene time, not a manipulated timer.
	tap(g,KEY_RIGHT)
	ck(g.posing.pose_id==1,"Actual right key selects next pose")
	tap(g,KEY_LEFT)
	ck(g.posing.pose_id==0,"Actual left key selects previous pose")
	g.posing.attendance(g,1.6) # method caps each frame; below test integrates actual slices
	for ticks in 220:
		g.posing.attendance(g,.1)
		c.simulate(.1,[])
		if ticks<105:g._physics_process(.1)
		if ticks==98:ck(g.economy.balance==wallet,"No payout before ten seconds")
	var performers:=0;var viewers:=0
	for i in range(7):
		var a:Dictionary=c.agents[i]
		if str(a.phase)=="social":
			if str(a.social_kind)=="pose_stage":performers+=1
			elif str(a.social_kind)=="pose_watch":viewers+=1
			if str(a.social_kind) in ["pose_stage","pose_watch"]:
				ck(Vector3(a.pos).distance_to(starting[i])>0.2,"Actually walked to stage %d"%i)
		print("POSE_NPC ",i," ",a.phase," ",a.social_kind," pos=",a.pos)
	ck(performers==4 and viewers==3,"Four real NPC performers and three spectators simultaneously")
	ck(g.posing.active and g.economy.balance==wallet+2,"Player is fifth athlete; single earned ten-second payout")
	ck(g.save_store.read_slot(0).economy.balance==wallet+2,"Wallet actual persisted payout")
	ck(g.Cosmetics.clean(g.save_store.read_slot(0).outfit)==old_outfit,"Persisted outfit untouched during performance")
	ck(g.total_training==old_training and g.records==old_records and g.physique==old_profile,"No training or record reward from posing")
	c._render_local_roster(true)
	await settle(3)
	for i in range(7):
		var a:Dictionary=c.agents[i]
		if str(a.social_kind)=="pose_stage" and str(a.phase)=="social":
			var actor=c.actors[i]
			actor._process(.1)
			ck(actor.stage_costume and actor.actor.anatomical_model.posing_attire and actor.actor.motion_mode==Motion.MODE and actor.actor.anatomical_model.d7_ready(),"NPC real D7 performer %d"%i)
	# Exiting, starting again, and reloading can't pay leftover time.
	tap(g,KEY_E)
	ck(not g.posing.active and not g.athlete.anatomical_model.posing_attire and g.athlete.anatomical_model.visual_outfit()==old_outfit,"Exit restores clothes")
	ck(g.economy.balance==wallet+2,"No bonus on stage exit")
	tap(g,KEY_E)
	ck(g.posing.active and g.posing.bank<.1,"New show starts fresh")
	# Explicit sleep/reopen is represented by actual new Startup session.
	g.save_game();app.end_game();await settle(3);await app.start_slot(0)
	g=app.game
	if not ck(is_instance_valid(g) and g.session_ready,"Actual reopened same saved slot"):quit(1);return
	g.set_process(false);g.set_physics_process(false)
	ck(not g.posing.active and not g.athlete.anatomical_model.posing_attire and g.outfit==old_outfit and g.athlete.anatomical_model.visual_outfit()==old_outfit,"Reload restores regular outfit; no active show")
	ck(g.economy.balance==wallet+2,"No duplicate or offline credit after reload")
	fixture(g,Place.CENTER)
	tap(g,KEY_E)
	ck(g.posing.active and g.posing.bank<.1,"Re-entry no carried time")
	g.athlete.anatomical_model.set_tournament_attire(true)
	ck(g.athlete.anatomical_model.tournament_attire and g.athlete.anatomical_model.posing_attire,"Separate flag for tournament bare torso")
	g.athlete.anatomical_model.set_tournament_attire(false)
	tap(g,KEY_E)
	ck(g.athlete.anatomical_model.visual_outfit()==old_outfit,"Both override flags independent")
	print("POSE_END checks=",checks," failures=",failures)
	app.queue_free();await settle();quit(1 if failures else 0)
