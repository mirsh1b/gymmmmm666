extends SceneTree
# Run: godot --headless --path . --script res://tools/training_balance_test.gd
const Balance = preload("res://training_balance.gd")
const Book = preload("res://record_book.gd")
const Game = preload("res://game.gd")
const NPCTraining = preload("res://npc_training.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)

func _run() -> void:
	check(Balance.strength_stimulus(0.3) < Balance.endurance_stimulus(0.3), "Light exercise should favor endurance")
	check(Balance.strength_stimulus(0.9) > Balance.strength_stimulus(0.5), "Heavy exercise should develop strength")
	check(Balance.strength_gain(90.0, 32.0, 10.0) < Balance.strength_gain(32.0, 32.0, 10.0), "Advanced athlete must progress more slowly")
	check(is_equal_approx(Balance.strength_gain(32.0,32.0,10.0),0.79 * 1.25),"Beginner credited adaptation is exactly 25 percent faster")
	check(is_equal_approx(Balance.strength_gain(102.0,32.0,10.0),(0.009+0.070/(1.0+70.0/17.0))*13.0 * 1.25),"Late taper preserved on the 1.25x adaptation rate")
	check(is_equal_approx(Balance.endurance_gain(32,32,1),0.072*1.25) and is_equal_approx(Balance.muscle_gain(0,1),0.00016*1.25) and is_equal_approx(Balance.attribute_gain(32,32,1,0.13,35),0.13*1.25), "Single clean-work rate for endurance, anatomy and attributes")
	check(Balance.pull_set_fatigue(0)==1.0 and Balance.pull_set_fatigue(14)==1.0 and Balance.pull_set_fatigue(20)>0.98 and Balance.pull_set_fatigue(20)<1.0 and is_equal_approx(Balance.pull_set_fatigue(30),0.70) and is_equal_approx(Balance.pull_set_fatigue(300),0.70), "Sustained pulls keep a positive capped cost and the first 15 reps remain unchanged")
	var paired: Array=[]
	for rep_count in [0,30]:
		var player:=Game.new()
		player.exercise=0
		player.reps=rep_count
		player.consume(0.1,player.weights(),1.0,true)
		player.grip_step(0.1,true)
		var p: Dictionary=NPCTraining.create_roster()[0]
		p.fatigue.fill(0.0)
		p.grip_fatigue=0.0
		var a: Dictionary={"ex":0,"kg":0.0,"grip":0,"transition":false,"velocity":0.0,"sway":0.0}
		NPCTraining.reset_set(a)
		a.reps=rep_count
		NPCTraining.consume(p,a,0.1,1.0,true)
		NPCTraining.grip_step(p,a,0.1,true)
		paired.append([player.fatigue[0],player.grip_fatigue,p.fatigue[0],p.grip_fatigue,player.pending_work.duplicate(),player.pending_grip,a.pending_s.duplicate(),a.pending_grip])
		player.free()
	for i in range(4):
		check(is_equal_approx(float(paired[1][i]),0.70*float(paired[0][i])),"Player and NPC use the same local muscle and grip fatigue scaling")
	check(paired[0].slice(4)==paired[1].slice(4),"Late-set efficiency must never mint extra credited dose")
	for progress in range(1,201):
		check(Balance.strength_gain(32.0+progress,32.0,1.0)<=Balance.strength_gain(31.0+progress,32.0,1.0),"Strength returns still diminish")
		check(Balance.endurance_gain(32.0+progress,32.0,1.0)<=Balance.endurance_gain(31.0+progress,32.0,1.0),"Endurance returns still diminish")
	var old_strength: float=30.0
	var new_strength: float=30.0
	var old_dose_count: int=0
	var new_dose_count: int=0
	while old_strength<116.0:
		old_strength+=0.009+0.070/(1.0+(old_strength-30.0)/17.0)
		old_dose_count+=1
	while new_strength<116.0:
		new_strength+=Balance.strength_gain(new_strength,30.0,1.0)
		new_dose_count+=1
	check(new_dose_count<old_dose_count*0.90,"Less credited work needed for late milestone")
	print("Strength +86: old dose ",old_dose_count,", new dose ",new_dose_count)
	check(Balance.muscle_gain(0.8, 10.0) < Balance.muscle_gain(0.0, 10.0), "Muscle growth must diminish with development")
	check(Balance.reserve_factor(48.0) < Balance.reserve_factor(0.0), "Repeated local loading must reduce adaptation")
	check(Balance.dose_decay(10.0, 60.0) < 10.0, "Training saturation should recover over time")
	check(is_equal_approx(Balance.mastery_gain(0, 2700.0), 50.0), "Ninety-minute mastery reaches 50 percent after 45 minutes of productive work")
	check(is_equal_approx(Balance.mastery_gain(7, 5400.0), 100.0), "Tricks also need 90 productive minutes for full mastery")
	check(is_equal_approx(Balance.mastery_gain(0, 10800.0), 100.0), "Mastery is capped at 100 percent")
	check(is_equal_approx(Balance.mastery_gain(-1, 5400.0), 0.0), "Invalid exercise cannot award mastery")
	check(is_equal_approx(Balance.legacy_mastery_seconds(0, 100.0), 250.0), "Legacy rep mastery migrates to estimated work time")
	check(is_equal_approx(Balance.legacy_mastery_seconds(3, 100.0), 200.0), "Legacy hold mastery migrates to estimated work time")
	check(is_equal_approx(Balance.legacy_mastery_seconds(7, 100.0), 48.0), "Legacy trick mastery migrates to estimated work time")
	for exercise in range(Balance.EXERCISE_COUNT):
		check(is_equal_approx(Balance.mastery_gain(exercise, Balance.MASTERY_FULL_SECONDS), 100.0), "Every exercise shares the 90-minute mastery target")
	var g := Game.new()
	g.exercise = 0
	g.consume(1.0, g.weights(), 1.0, true)
	check(float(g.earned_work[0]) == 0.0 and float(g.earned_endurance[0]) == 0.0 and float(g.earned_growth[0]) == 0.0, "Partial rep must not award any adaptation")
	g.credit_work(3.2)
	check(float(g.earned_work[0]) > 0.0 and float(g.earned_endurance[0]) > 0.0 and float(g.earned_growth[0]) > 0.0, "Clean rep credits separate training channels")
	var old_dose := float(g.recent_dose[0])
	g.reset_set()
	check(is_equal_approx(float(g.recent_dose[0]), old_dose), "Ending a set must not clear training saturation")
	check(float(g.earned_growth[0]) == 0.0 and float(g.pending_endurance[0]) == 0.0, "Reset should discard old set dose")
	check(is_equal_approx(g.pending_mastery_seconds, 0.0), "Abandoned work must not leak into mastery")
	g.exercise = 0
	g.consume(90.0, g.weights(), 1.0, true)
	check(is_equal_approx(g.pending_mastery_seconds, 90.0), "One consume frame credits productive time only once")
	g.credit_mastery()
	check(is_equal_approx(float(g.mastery_work_seconds[0]), 90.0), "Only credited productive seconds are saved")
	check(is_equal_approx(float(g.mastery[0]), Balance.mastery_gain(0, 90.0)), "Ninety productive seconds use the shared mastery curve")
	g.credit_work(3.2)
	check(is_equal_approx(g.pending_mastery_seconds, 0.0), "Crediting the clean unit clears its pending time")
	g.consume(30.0, g.weights(), 1.0, false)
	check(is_equal_approx(g.pending_mastery_seconds, 0.0), "Idle or unproductive time does not build mastery")
	g.reset_set()
	g.exercise = 3
	g.consume(2.0, g.weights(), 1.0, true)
	g.hold_time = 2.0
	g.credit_hold()
	check(is_equal_approx(float(g.mastery_work_seconds[3]), 2.0), "Valid static hold credits its actual work time")
	var npc: Dictionary=NPCTraining.create_roster()[0]
	var npc_action: Dictionary={"ex":0,"kg":0.0,"grip":0,"transition":false}
	NPCTraining.reset_set(npc_action)
	NPCTraining.consume(npc,npc_action,2.0,1.0,true)
	check(is_equal_approx(float(npc_action.pending_mastery_seconds),2.0), "NPC productive work is timed once per frame")
	NPCTraining.credit(npc,npc_action,3.2,1.0)
	check(is_equal_approx(float(npc.mastery_work_seconds[0]),2.0), "NPC mastery stores actual productive time")
	check(is_equal_approx(float(npc.mastery[0]),Balance.mastery_gain(0,2.0)), "NPC mastery uses the shared five-hour curve")
	var legacy_mastery: Array=[]
	legacy_mastery.resize(Balance.EXERCISE_COUNT)
	legacy_mastery.fill(0.0)
	legacy_mastery[0]=100.0
	var legacy_npc: Dictionary={"mastery":legacy_mastery}
	NPCTraining.migrate(legacy_npc)
	check(is_equal_approx(float(legacy_npc.mastery_work_seconds[0]),250.0), "Old NPC saves rebase rep mastery to estimated work time")
	g.free()
	var rows := Book.record_rows({"0:0": 4.0, "0:0:0": 5.0, "0:5:1": 3.0, "4:0": 6.25, "6:200": 1.0, "bad": 99.0, "99:0": 1.0})
	check(rows.size() == 4, "Book should deduplicate old standard grip and ignore invalid entries")
	if rows.size() == 4:
		check(float(rows[0]["value"]) == 5.0, "Migration should keep the highest record")
		check(float(rows[1]["kg"]) == 2.5 and int(rows[1]["grip"]) == 1, "Book should decode additional weight and grip")
		check(float(rows[2]["value"]) == 6.25, "Book should preserve static hold time")
		check(float(rows[3]["kg"]) == 100.0, "Book should decode total bench weight")
	var competitors: Array = [
		{"name":"Ты","records":{"0:0:0":10.0,"6:200":1.0},"mass":75.0,"human":true},
		{"name":"Друг · слот 1","records":{"0:10:0":12.0,"1:0":20.0,"6:240":2.0},"mass":90.0,"human":true},
		{"name":"NPC","records":{"5:0":8.0},"mass":70.0,"human":false},
		{"name":"NPC без рекордов","mass":65.0,"human":false}
	]
	var board: Dictionary=Book.compact_rankings(competitors)
	check(board.has(Book.BODY_MASS_RANK) and board[Book.BODY_MASS_RANK].size()==4, "Body-mass board includes every human and NPC profile")
	check(str(board[Book.BODY_MASS_RANK][0]["name"])=="Друг · слот 1" and is_equal_approx(float(board[Book.BODY_MASS_RANK][0]["value"]),90.0), "Body-mass ranking sorts all participants by current mass")
	var pullup_rows: Array=board[0]
	check(pullup_rows.size()==2 and float(pullup_rows[0]["value"])==10.0 and not bool(pullup_rows[1]["has_record"]), "Added-weight pull-ups are excluded while the partner remains visible")
	check(board.has(1) and board[1].size()==2 and str(board[1][0]["name"])=="Друг · слот 1", "Selected exercise boards include the partner and a no-record row for the host")
	check(not board.has(7) and not board.has(10), "Unselected exercises are not added to the leaderboard")
	check(board.has(6) and is_equal_approx(float(board[6][0]["value"]),120.0), "Bench ranking uses the heaviest saved load")
	# Instantiate the actual UI to catch initialization/rendering regressions.
	var book := Book.new()
	root.add_child(book)
	book.open_book({"0:0:0": 5.0, "3:0": 10.0})
	check(book.visible and book.rows.size() == 2, "Book should open populated")
	book.select_page(Book.RECORDS)
	book.change_search("уголок")
	check(book.list.get_child_count() == 1, "Exercise filter should hide unrelated rows")
	book.open_book({})
	check(book.rows.is_empty(), "Empty save should render without errors")
	book.open_book({}, {}, competitors, [], [], {"mass":75.0}, Book.RANKING)
	check(book.rank_exercise.item_count==Book.MAIN_EXERCISES.size()+1 and not book.load_filter.visible, "Leaderboard remains minimal and has no load filter")
	book.rank_exercise.select(book.rank_exercise.item_count-1)
	book.rebuild_loads()
	check(book.rank_exercise.get_selected_id()==Book.BODY_MASS_RANK, "Body-mass leaderboard is selectable in the ranking page")
	check(book.list.get_child_count()>0, "Body-mass leaderboard renders in the actual diary UI")
	book.queue_free()
	if failures == 0:
		print("Training balance and record book tests OK")
	quit(0 if failures == 0 else 1)
