extends SceneTree
# Simulated long-term credited workload, actual Game set settlement and
# isolated persistence. Does not pretend to be a manual playthrough.
const Game=preload("res://game.gd")
const Slots=preload("res://save_slots.gd")
const Movement=preload("res://movement_guard.gd")
const Balance=preload("res://training_balance.gd")
var failures: int=0
func same_numeric_stats(a: Array,b: Array) -> bool:
	if a.size()!=b.size():
		return false
	for i in range(a.size()):
		if not is_equal_approx(float(a[i]),float(b[i])):
			return false
	return true

func _initialize() -> void:
	call_deferred("_run")
func check(ok: bool,msg: String) -> void:
	if not ok:
		failures+=1
		push_error(msg)
func _run() -> void:
	var obstacle:=Rect2(0.4,-0.5,0.16,1.0)
	var blocked:=func(v: Vector3): return obstacle.has_point(Vector2(v.x,v.z))
	var clamp_world:=func(v: Vector3): return Vector3(clampf(v.x,-3,3),v.y,clampf(v.z,-3,3))
	var moved: Vector3=Movement.move(Vector3.ZERO,Vector3(1.2,0,0),blocked,clamp_world)
	check(moved.x<0.4 and moved.x>0.2,"Swept walking cannot tunnel through thin wall")
	var diagonal: Vector3=Movement.move(Vector3(0.32,0,-0.25),Vector3(0.3,0,0.65),blocked,clamp_world)
	check(diagonal.z>0.25 and not blocked.call(diagonal),"Diagonal movement slides along wall")
	check(diagonal.distance_to(Vector3(0.32,0,-0.25))<=Vector3(0.3,0,0.65).length()+0.001,"No speed bonus from slide")
	var directory: String="user://release_soak_%d_%d"%[OS.get_process_id(),Time.get_ticks_usec()]
	var store:=Slots.new(directory,directory.path_join("legacy.json"))
	var g:=Game.new()
	g.save_store=store
	var first: Array=g.strength.duplicate()
	g.capture_progress(true)
	var clean_units: int=0
	for set_index in range(240):
		g.exercise=[0,1,5,6][set_index%4]
		g.mass=40.0 if g.exercise==6 else 0.0
		g.reset_set()
		g.active=true
		# Work units are credited deliberately; actual movement timing is
		# covered separately by gameplay/performance and animation tests.
		var count: int=3+set_index%7
		for i in range(count):
			g.consume(1.2,g.weights(),1.0,true)
			g.power_work(0.2,1.0,1.1)
			if g.uses_grip():
				g.grip_step(0.1,true)
			g.credit_work(3.2)
			g.reps+=1
			g.record_clean_rep()
			g.credit_mastery()
			g.update_record(float(g.reps))
			clean_units+=1
		g.total_training+=60.1
		g.finish_set()
		g.resting=true
		g.recover_step(35.0)
		g.decay_training_dose(35.0)
		for i in range(6):
			check(is_finite(float(g.strength[i])) and float(g.strength[i])>=float(first[i]),"Finite nondecreasing strength")
			check(float(g.growth[i])>=0.0 and float(g.growth[i])<=Balance.MAX_GROWTH,"Growth in range")
			check(float(g.recent_dose[i])>=0.0 and float(g.recent_dose[i])<=48.0,"Dose in range")
	check(float(g.strength[0])>float(first[0])+1.0,"Long session rewards training")
	check(g.progress_history.size()==180 and float(g.progress_history[0][0])==0.0,"Bounded history retains baseline")
	check(g.total_training>14400.0,"Four simulated hours")
	g.slot_index=0
	check(g.save_game(),"Long save succeeds")
	var expected_strength: Array=g.strength.duplicate()
	var expected_history: Array=g.progress_history.duplicate(true)
	var loaded:=Game.new()
	loaded.save_store=store
	loaded.slot_index=0
	loaded.load_game()
	for i in range(6):
		check(is_equal_approx(float(loaded.strength[i]),float(expected_strength[i])),"Strength round trip")
	check(loaded.progress_history.size()==expected_history.size(),"History round trip")
	check(is_equal_approx(loaded.total_training,g.total_training),"Training time round trip")
	check(loaded.records==g.records,"Records round trip")
	# An active set must still checkpoint committed stats and elapsed training.
	# The in-flight set itself is not restored as a completed/credited set.
	g.session_ready=true
	g.active=true
	g.fatigue[0]=42.0
	g.total_training+=17.5
	var committed_strength: Array=g.strength.duplicate()
	g.autosave_clock=29.0
	check(not g.advance_autosave(0.9),"Autosave waits for the full 30-second interval")
	check(g.advance_autosave(0.2),"Active workout autosaves without waiting for set completion")
	check(is_equal_approx(float(store.read_slot(0).get("training",0.0)),g.total_training),"Active workout elapsed time is durable")
	check(is_equal_approx(float(store.read_slot(0).get("fatigue",[0.0])[0]),42.0),"Active workout fatigue is durable")
	check(same_numeric_stats(store.read_slot(0).get("strength",[]),committed_strength),"Autosave never awards unfinished set progress")
	check(is_equal_approx(g.autosave_clock,0.0),"Successful autosave resets its interval")
	var crash_recovery:=Game.new()
	crash_recovery.save_store=store
	crash_recovery.slot_index=0
	crash_recovery.load_game()
	check(is_equal_approx(crash_recovery.total_training,g.total_training),"Abrupt restart recovers the latest autosaved time")
	check(same_numeric_stats(crash_recovery.strength,committed_strength) and is_equal_approx(float(crash_recovery.fatigue[0]),42.0),"Abrupt restart recovers committed stats without inventing an active set")
	check(not crash_recovery.active,"Interrupted set is not resumed as completed work")
	crash_recovery.free()
	g.active=false
	# Partial set must not grant stats even after hundreds of prior sets.
	var before: Array=loaded.strength.duplicate()
	loaded.slot_index=-1
	loaded.reset_set()
	loaded.active=true
	loaded.consume(1.0,loaded.weights(),1.0,true)
	loaded.finish_set()
	check(loaded.strength==before,"Uncredited work never improves strength")
	# Verify backup recovery and bounded old visual data.
	var legacy: Dictionary=store.read_slot(0)
	legacy.growth=[4.0,Balance.MAX_GROWTH*0.9,0.5,0.0,0.0,0.0]
	legacy.fatigue=[150.0,0.0,0.0,0.0,0.0,0.0]
	check(store.write_slot(0,legacy)==OK,"Legacy save fixture")
	loaded.slot_index=0
	loaded.load_game()
	check(is_equal_approx(float(loaded.growth[0]),Balance.MAX_GROWTH) and float(loaded.fatigue[0])==100.0,"Old out-of-range values clamp to current progression bounds")
	check(is_equal_approx(float(loaded.growth[1]),Balance.MAX_GROWTH*0.9),"Valid advanced muscle growth survives reload")
	var file:=FileAccess.open(store.path_for(0),FileAccess.WRITE)
	file.store_string("truncated")
	file.close()
	loaded.load_game()
	check(is_equal_approx(float(loaded.strength[0]),float(expected_strength[0])),"Backup recovery after damaged primary")
	check(store.read_slot(1).is_empty(),"Save slot isolation")
	print("Release soak: sets=240 clean units=",clean_units," simulated training seconds=",g.total_training," history=",expected_history.size()," strength=",expected_strength," failures=",failures)
	g.free()
	loaded.free()
	store.delete_slot(0)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(directory))
	quit(0 if failures==0 else 1)
