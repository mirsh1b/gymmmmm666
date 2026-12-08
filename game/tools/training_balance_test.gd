extends SceneTree
# Run: godot --headless --path . --script res://tools/training_balance_test.gd
const Balance = preload("res://training_balance.gd")
const Book = preload("res://record_book.gd")
const Game = preload("res://game.gd")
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
	check(is_equal_approx(Balance.strength_gain(32.0,32.0,10.0),0.79),"Beginner gain unchanged")
	check(is_equal_approx(Balance.strength_gain(102.0,32.0,10.0),(0.009+0.070/(1.0+70.0/17.0))*13.0),"Late strength gain +30 percent")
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
	g.free()
	var rows := Book.record_rows({"0:0": 4.0, "0:0:0": 5.0, "0:5:1": 3.0, "4:0": 6.25, "6:200": 1.0, "bad": 99.0, "99:0": 1.0})
	check(rows.size() == 4, "Book should deduplicate old standard grip and ignore invalid entries")
	if rows.size() == 4:
		check(float(rows[0]["value"]) == 5.0, "Migration should keep the highest record")
		check(float(rows[1]["kg"]) == 2.5 and int(rows[1]["grip"]) == 1, "Book should decode additional weight and grip")
		check(float(rows[2]["value"]) == 6.25, "Book should preserve static hold time")
		check(float(rows[3]["kg"]) == 100.0, "Book should decode total bench weight")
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
	book.queue_free()
	if failures == 0:
		print("Training balance and record book tests OK")
	quit(0 if failures == 0 else 1)
