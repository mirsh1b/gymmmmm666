extends SceneTree
# Exercise and technique are different axes: old IDs, saves, competitions stay valid.
const Athlete=preload("res://athlete.gd")
const Game=preload("res://game.gd")
const Slots=preload("res://save_slots.gd")
const Book=preload("res://record_book.gd")
const T=preload("res://exercise_variants.gd")
var failures := 0
var checks := 0
var max_error := 0.0

class MenuFixture extends Game:
	func save_game() -> bool: return true # This test never writes to the player.
	func refresh_hud() -> void: pass # The actual button callback below is still used.
func _initialize() -> void: call_deferred("_run")
func check(ok: bool,msg: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		if failures<=15: push_error(msg)

func _run() -> void:
	var g := Game.new() # Do not mount Game or read a real player profile.
	check(g.Balance.EXERCISE_COUNT==34,"The exercise wire IDs did not grow")
	for ex: int in [0,1,4,5]:
		g.exercise=ex
		g.selected_technique_for=ex
		g.selected_technique=0
		var regulation_key:=g.record_key()
		for variation in range(1,T.LABELS[ex].size()):
			g.selected_technique=variation
			check(g.current_technique()==variation and g.record_key()!=regulation_key,"Distinct variant PB")
			check(g.demand()>0 and g.weights().size()==6,"Valid effort and fatigue model")
			check(g.timed_technique()==(ex==4 or T.is_hold(ex,variation)),"Correct timed/repetition mode")
			if ex==5 and variation==4:
				g.strength.fill(180.0)
				g.reset_set()
				check(g.height==0.0,"No free time credited at the start of support")
				for tick in range(300): g.static_step(1.0/60.0,true,false)
				check(g.hold_time>2.0 and g.reps==0 and not g.records.has(regulation_key),"Timed support credited only to itself")
	check(not T.gate(4,1,[false,false,false,false,false,false]).is_empty(),"Newcomer cannot choose back lever")
	check(T.gate(4,1,[true,true,true,true,true,true]).is_empty(),"Skilled athlete can choose back lever")
	var empty: Array=[]
	empty.resize(34)
	empty.fill(false)
	check(not T.advanced_gate(4,empty,{}).is_empty(),"Straight front lever requires preparation")
	check(T.advanced_gate(4,empty,{"4:0":2.5}).is_empty(),"Old recorded advanced skill is not relocked")
	for id in [1,3,5,10,14]: empty[id]=true
	for id in [4,15,16,20]: check(T.advanced_gate(id,empty,{}).is_empty(),"Basic prerequisites unlock advanced exercise")
	# Take the real version-11 save/check/load path with a private temporary directory.
	var location: String="user://exercise_variants_%d_%d"%[OS.get_process_id(),Time.get_ticks_usec()]
	var store:=Slots.new(location,location.path_join("legacy.json"))
	g.save_store=store
	g.slot_index=0
	g.records={"5:0":8.0,"variation:5:4:0":13.6,"variation:5:1:5":7.0}
	check(g.save_game(),"Exercise records saved through actual game snapshot")
	var reload:=Game.new()
	reload.slot_index=0
	reload.save_store=store
	reload.load_game()
	check(reload.records==g.records and reload.mastered.size()==34,"Old and new record namespaces survive a disk round trip")
	var rows:=T.journal_rows(reload.records)
	check(rows[5].size()==2 and rows[5][0].id==1 and rows[5][0].kg==2.5,"Journal recognizes variant and extra weight")
	check(Book.record_rows(reload.records).size()==1,"Canonical record tables and ranking exclude variants")
	check(T.journal_rows({"variation:5:9:0":99,"variation:5:1:2":"x"}).is_empty(),"Corrupted unknown techniques are skipped")
	store.delete_slot(0)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(location))
	reload.free()
	g.free()
	var menu := MenuFixture.new()
	menu.npc_crowd=menu.NPCCrowd.new()
	var button := Button.new()
	button.pressed.connect(menu.change_grip)
	menu.exercise=0
	for expected: Array in [[1,0],[2,0],[0,1],[0,0]]:
		button.pressed.emit()
		check(menu.grip==expected[0] and menu.current_technique()==expected[1],"Existing grip order plus narrow")
	menu.exercise=1
	button.pressed.emit()
	button.pressed.emit()
	button.pressed.emit()
	check(menu.current_technique()==0 and menu.message.contains("Освой"),"Locked clap is skipped")
	menu.mastered[1]=true
	for expected in [1,2,3]:
		button.pressed.emit()
		check(menu.current_technique()==expected,"Qualified athlete can select the complete floor cycle")
	menu.sport_meet.meet.entered=true
	check(menu.current_technique()==0,"Competition uses only regulation forms")
	button.pressed.emit()
	check(menu.selected_technique==3,"Tournament freezes selection")
	button.free()
	menu.npc_crowd.free()
	menu.free()
	var a:=Athlete.new()
	root.add_child(a)
	for amount: float in [0.0,1.6]:
		a.set_height_cm(167 if amount==0.0 else 195)
		var muscles: Array=[amount,amount,amount,amount,amount,amount]
		for ex: int in [0,1,4,5]:
			for v in range(T.LABELS[ex].size()):
				a.walk(0.0,0.0,muscles)
				a.training_variant=v
				var min_gap := INF
				var hand_lift := 0.0
				for tick in range(60):
					var p:=minf(float(tick)/35.0,1.0)
					a.pose(ex,p,0.0,1.0,15.0 if ex in [0,5] else 0.0,muscles,0,false,1.0,1.0/60,ex)
					var pose: Dictionary=a.last_pose
					var hand: Vector3=pose.hands[0]
					for contact_error in a.anatomical_model.last_target_errors:
						max_error=maxf(max_error,float(contact_error)*a.stature_scale)
					var gap: float=Vector3(pose.hands[1]).distance_to(hand)
					min_gap=minf(min_gap,gap)
					hand_lift=maxf(hand_lift,hand.y)
					check(Vector3(pose.hip).is_finite() and hand.is_finite(),"Finite pose")
					if ex==0 or ex==4:check(absf(hand.y*a.stature_scale-2.65)<0.001,"Horizontal bar contact")
					if ex==0 and v==1:check(absf(gap-0.36)<0.001,"Narrow pronated grip")
					if ex==5:check(absf(hand.y*a.stature_scale-1.20)<0.001 and absf(gap*a.stature_scale-0.70)<0.001,"Parallel rails stay fixed")
					if ex==1 and v!=3:check(absf(hand.y-0.052)<0.001,"Planted push-up palms")
					if v!=0 and tick>=20:
						var gait: Dictionary=pose.get("gait",{})
						check(gait.get("technique_effort",[])==T.workload(ex,v,[]),"Visual and game muscle groups agree")
						if ex==1 and v==1:
							check(Vector3(gait.tool_axes[0]).x>0.4 and Vector3(gait.tool_axes[1]).x< -0.4,"Diamond fingers face inward")
					if tick==59:
						if ex==1 and v==1:check(gap<0.24,"Diamond hand spacing")
						if ex==1 and v==2:check(gap>0.70,"Wide hand spacing")
						if ex==1 and v==3:check(hand_lift>0.18 and min_gap<0.05 and absf(hand.y-0.052)<0.001,"Clap takes off, touches and replants")
						if ex==4:check((Vector3(pose.ankles[0]).z-Vector3(pose.hip).z)*(1 if v==1 else -1)>0.6,"Front and back lever extend opposite ways")
						if ex==5 and v==3:check(absf(Vector3(pose.ankles[0]).y-Vector3(pose.hip).y)<0.10,"L-sit reaches horizontal")
						if ex==5 and v==4:check(Vector3(pose.hip).y-Vector3(pose.ankles[0]).y>0.65,"Straight-arm support keeps legs below hips")
				await process_frame
	check(max_error<0.008,"Actual skinned palms stay within 8 mm of each target")
	a.queue_free()
	await process_frame
	print("Exercise variants: ",checks," checks, max IK target error=",max_error," m, failures=",failures)
	quit(0 if failures==0 else 1)
