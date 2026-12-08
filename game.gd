extends Node3D

const Yard = preload("res://yard.gd")
const Athlete = preload("res://athlete.gd")
const NAMES = ["Подтягивания", "Отжимания", "Выход силой", "Уголок в висе", "Передний вис"]
const MUSCLES = ["Спина", "Грудь", "Плечи", "Сгибатели рук", "Трицепсы", "Кор"]
const HINTS = [
	"Пробел — тяни вверх. Shift — гаси раскачку. Отпусти пробел для плавного опускания в полный вис.",
	"Пробел — жми вверх. Shift — держи корпус ровным. Опускайся до нижней точки.",
	"Пробел — высокая тяга. Когда перекладина у нижней части груди, нажми Shift, продолжая усилие.",
	"Пробел — подними ноги. Удерживай усилие; Shift — поправь форму, когда ноги опускаются.",
	"Пробел — подними прямое тело. Shift — поправь горизонталь. Слабая спина не даст войти в положение."
]
const SAVE_PATH = "user://workout_save.json"

var strength: Array = [32.0, 30.0, 28.0, 30.0, 28.0, 30.0]
var endurance: Array = [32.0, 42.0, 32.0, 32.0, 42.0, 26.0]
var fatigue: Array = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
var work: Array = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
var records: Dictionary = {}
var mastered: Array = [false, false, false, false, false]
var exercise := 0
var mass := 0.0
var height := 0.0
var sway := 0.0
var form := 1.0
var velocity := 0.0
var reps := 0
var hold_time := 0.0
var best_hold := 0.0
var hold_broken := false
var reached_top := false
var transitioned := false
var active := false
var failed := false
var technique := 1.0
var first_tired := -1
var effort_touch := false
var control_touch := false
var previous_control := false
var message := "Выбери упражнение и начинай."
var total_training := 0.0
var yard: Node3D
var athlete: Node3D
var status: Label
var counter: Label
var hint: Label
var goal: Label
var weight_text: Label
var stats: Array[Label] = []
var bars: Array[ProgressBar] = []
var load_bars: Array[ProgressBar] = []
var load_label: Label
var last_load: Array = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
var exercise_buttons: Array[Button] = []
var minus: Button
var plus: Button
var hud_timer := 0.0

func _ready() -> void:
	load_game()
	yard = Yard.new()
	add_child(yard)
	athlete = Athlete.new()
	add_child(athlete)
	build_hud()
	refresh_hud()

func weights() -> Array:
	match exercise:
		0: return [0.90, 0.02, 0.22, 0.83, 0.02, 0.22]
		1: return [0.02, 0.77, 0.26, 0.02, 0.75, 0.30]
		2:
			if transitioned:
				return [0.10, 0.55, 0.48, 0.12, 0.98, 0.38]
			return [1.0, 0.04, 0.40, 0.95, 0.06, 0.48]
		3: return [0.18, 0.01, 0.22, 0.08, 0.01, 1.0]
		_: return [1.0, 0.05, 0.60, 0.35, 0.10, 0.86]

func capacity(w: Array) -> float:
	var result := 1000.0
	for i in range(6):
		if float(w[i]) >= 0.48:
			result = minf(result, float(strength[i]) * (1.0 - float(fatigue[i]) * 0.005) / float(w[i]))
	return result

func demand() -> float:
	var required := 0.0
	match exercise:
		0: required = 25.0
		1: required = 18.0
		2: required = 49.0 if transitioned else 52.0
		3: required = 24.0
		4: required = 67.0
	return required * (1.0 + mass / 65.0)

func consume(delta: float, w: Array, factor: float) -> void:
	for i in range(6):
		var load := float(w[i]) * factor * delta
		work[i] += load
		var cost := load * 145.0 / maxf(float(endurance[i]), 1.0)
		if exercise == 0:
			cost *= 1.45
		elif exercise == 1:
			cost *= 0.85
		fatigue[i] = minf(100.0, float(fatigue[i]) + cost)
		if fatigue[i] >= 75.0 and first_tired == -1:
			first_tired = i

func _physics_process(delta: float) -> void:
	var effort := Input.is_physical_key_pressed(KEY_SPACE) or effort_touch
	var control := Input.is_physical_key_pressed(KEY_SHIFT) or control_touch
	var tap := control and not previous_control
	previous_control = control
	if effort and not active and not failed:
		active = true
		message = "Подход начат"
	if active and not failed:
		total_training += delta
		if exercise >= 3:
			static_step(delta, effort, tap)
		else:
			dynamic_step(delta, effort, tap)
	elif failed:
		height = move_toward(height, 0.0, delta * 1.4)
	athlete.pose(exercise, height, sway, form, mass, strength)
	hud_timer += delta
	if hud_timer >= 0.1:
		hud_timer = 0.0
		refresh_hud()

func dynamic_step(dt: float, effort: bool, tap: bool) -> void:
	var w := weights()
	var ratio := capacity(w) / demand()
	if exercise == 2 and not transitioned and tap:
		if height < 0.43:
			fail("Слишком рано: грудь упёрлась в перекладину.")
			return
		if height > 0.61 or velocity <= 0.0:
			fail("Опоздал с переходом.")
			return
		if not effort:
			fail("Переход без тяги: потеря высоты.")
			return
		transitioned = true
		message = "Переход! Продолжай дожим."
	elif tap:
		sway *= 0.18
		technique = minf(1.0, technique + 0.08)
	if effort:
		if reached_top:
			message = "Верхняя точка. Отпусти усилие."
			consume(dt, w, 0.28)
			return
		if exercise == 2 and not transitioned and height >= 0.62:
			fail("Опоздал с переходом: потерял высоту.")
			return
		if ratio < 0.87:
			var limit := clampf(ratio * 0.61, 0.05, 0.52)
			if exercise == 2 and transitioned:
				limit = 0.66
			if height >= limit or ratio < 0.28:
				fail("Не хватило силы трицепсов для дожима." if exercise == 2 and transitioned else "Не хватило высоты / силы.")
				return
		var speed := clampf((ratio - 0.64) * 1.15, 0.12, 1.0) / (1.0 + mass / 40.0)
		velocity = move_toward(velocity, speed, dt * 3.8)
		height += velocity * dt
		sway = clampf(sway + dt * (0.32 + velocity * 0.25), 0.0, 1.0)
		consume(dt, w, (1.0 + mass / 65.0) * (1.0 + sway * 0.55))
		if exercise == 2 and not transitioned and height >= 0.43:
			message = "Перекладина у груди — переход!"
		if height >= 1.0:
			height = 1.0
			reached_top = true
			if sway > 0.78:
				technique = 0.65
			message = "Верхняя точка. Плавно опускайся."
	else:
		velocity = move_toward(velocity, -0.75, dt * 2.8)
		if tap:
			velocity = maxf(velocity, -0.52)
		height = maxf(0.0, height + velocity * dt)
		if height > 0.0:
			consume(dt, w, 0.16 + sway * 0.16)
		if height <= 0.0:
			if reached_top:
				if technique >= 0.80 and sway <= 0.84:
					reps += 1
					update_record(float(reps))
					message = "Чистый повтор!"
				else:
					message = "Повтор не засчитан: раскачка."
			elif exercise == 2 and transitioned:
				message = "Незавершённый дожим."
			reached_top = false
			transitioned = false
			sway = 0.0
			technique = 1.0
			velocity = 0.0

func static_step(dt: float, effort: bool, tap: bool) -> void:
	var w := weights()
	var ratio := capacity(w) / demand()
	if not effort:
		if height > 0.95:
			hold_broken = true
		height = move_toward(height, 0.0, dt * 1.1)
		if height <= 0.0:
			hold_time = 0.0
			hold_broken = false
			form = 1.0
		return
	if height < 0.99:
		if ratio < 0.85 and height >= ratio * 0.68:
			fail("Не хватило силы для входа в статику.")
			return
		height = minf(1.0, height + dt * clampf(ratio * 0.75, 0.16, 1.1))
		consume(dt, w, 0.8)
		return
	var tired := 0.0
	for i in range(6):
		tired = maxf(tired, float(fatigue[i]) * float(w[i]))
	form -= dt * (0.035 + tired * 0.0025 + maxf(0.0, 1.0 - ratio) * 0.12)
	if tap and form > 0.65:
		form = minf(1.0, form + 0.12)
		consume(0.35, w, 1.7)
	consume(dt, w, 0.73 * (1.0 + mass / 65.0))
	if form < 0.90:
		if not hold_broken:
			message = "Форма нарушена — рекорд остановлен."
		hold_broken = true
	if not hold_broken:
		hold_time += dt
		best_hold = maxf(best_hold, hold_time)
		update_record(best_hold)
		message = "Держи горизонталь. Корректируй до нарушения формы."
	if form < 0.58 or ratio < 0.43:
		fail("Удержание сорвано: мышцы устали.")

func fail(reason: String) -> void:
	message = reason + " Заверши подход или отдохни."
	failed = true

func record_key() -> String:
	return str(exercise) + ":" + str(roundi(mass * 2.0))

func update_record(value: float) -> void:
	var key := record_key()
	records[key] = maxf(float(records.get(key, 0.0)), value)
	if mass == 0.0:
		var thresholds := [5.0, 10.0, 1.0, 5.0, 3.0]
		if value >= thresholds[exercise]:
			mastered[exercise] = true

func finish_set() -> void:
	if active:
		last_load = work.duplicate()
		var total := 0.0
		for i in range(6):
			total += float(work[i])
			var load := float(work[i])
			var heavy := demand() / maxf(1.0, float(strength[i]))
			strength[i] += minf(load, 26.0) * (0.022 + 0.030 * minf(heavy, 1.8)) / (1.0 + float(strength[i]) / 160.0)
			endurance[i] += minf(load, 45.0) * (0.028 + 0.012 * minf(float(reps) / 5.0 + best_hold / 8.0, 2.0))
		if first_tired < 0 and total > 0.0:
			var highest := 0.0
			for i in range(6):
				if float(fatigue[i]) > highest:
					highest = float(fatigue[i])
					first_tired = i
		load_label.text = "Последний подход · лимит: " + (MUSCLES[first_tired] if first_tired >= 0 else "нет")
		message = "Подход завершён. Прогресс сохранён."
	reset_set()
	save_game()

func reset_set() -> void:
	active = false
	failed = false
	height = 0.0
	velocity = 0.0
	sway = 0.0
	form = 1.0
	reps = 0
	hold_time = 0.0
	best_hold = 0.0
	reached_top = false
	transitioned = false
	hold_broken = false
	technique = 1.0
	first_tired = -1
	work = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]

func rest() -> void:
	finish_set()
	fatigue = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	message = "Отдых завершён. Мышцы восстановлены."
	save_game()
	refresh_hud()

func choose(index: int) -> void:
	finish_set()
	exercise = index
	mass = 0.0
	yard.target = Vector3(0, 0.85, 0.9) if exercise == 1 else Vector3(0, 1.65, 0)
	message = "Готов к подходу."
	refresh_hud()

func change_weight(direction: int) -> void:
	if not mastered[exercise]:
		message = "Сначала освой упражнение без веса."
		return
	finish_set()
	mass = clampf(mass + direction * 2.5, 0.0, 30.0)
	refresh_hud()

func save_game() -> void:
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify({"strength": strength, "endurance": endurance, "fatigue": fatigue, "records": records, "mastered": mastered, "training": total_training}))

func load_game() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if file == null:
		return
	var data = JSON.parse_string(file.get_as_text())
	if data is Dictionary:
		for key in ["strength", "endurance", "fatigue", "mastered"]:
			if data.has(key) and data[key] is Array and data[key].size() == (5 if key == "mastered" else 6):
				set(key, data[key])
		if data.get("records", {}) is Dictionary:
			records = data.get("records", {})
		total_training = float(data.get("training", 0.0))

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		if is_instance_valid(load_label):
			finish_set()

func label(parent: Node, value: String, size: int = 16) -> Label:
	var l := Label.new()
	l.text = value
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", Color("#e5edf0"))
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(l)
	return l

func button(parent: Node, value: String, callback: Callable) -> Button:
	var b := Button.new()
	b.text = value
	b.custom_minimum_size = Vector2(0, 36)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(callback)
	parent.add_child(b)
	return b

func panel(root: Control, anchor: Vector4, offsets: Vector4) -> VBoxContainer:
	var p := PanelContainer.new()
	root.add_child(p)
	p.anchor_left = anchor.x
	p.anchor_top = anchor.y
	p.anchor_right = anchor.z
	p.anchor_bottom = anchor.w
	p.offset_left = offsets.x
	p.offset_top = offsets.y
	p.offset_right = offsets.z
	p.offset_bottom = offsets.w
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.055, 0.085, 0.105, 0.94)
	style.set_corner_radius_all(12)
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 12
	style.content_margin_bottom = 12
	p.add_theme_stylebox_override("panel", style)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	p.add_child(v)
	return v

func build_hud() -> void:
	var canvas := CanvasLayer.new()
	add_child(canvas)
	var root := Control.new()
	canvas.add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var left := panel(root, Vector4(0, 0, 0, 0), Vector4(16, 16, 260, 16))
	label(left, "ДВОР / ТРЕНИРОВКА", 20)
	for i in range(5):
		exercise_buttons.append(button(left, NAMES[i], choose.bind(i)))
	goal = label(left, "", 15)
	var row := HBoxContainer.new()
	left.add_child(row)
	minus = button(row, "−", change_weight.bind(-1))
	weight_text = label(row, "0 кг", 17)
	weight_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	plus = button(row, "+", change_weight.bind(1))
	button(left, "Завершить подход", finish_set)
	button(left, "Отдых / восстановить", rest)
	var right := panel(root, Vector4(1, 0, 1, 0), Vector4(-285, 16, -16, 16))
	label(right, "МЫШЦЫ", 20)
	label(right, "Сила / выносливость · усталость", 13)
	for i in range(6):
		stats.append(label(right, "", 14))
		var bar := ProgressBar.new()
		bar.max_value = 100
		bar.show_percentage = false
		bar.custom_minimum_size.y = 7
		right.add_child(bar)
		bars.append(bar)
	load_label = label(right, "Нагрузка последнего подхода", 14)
	for i in range(6):
		var line := HBoxContainer.new()
		right.add_child(line)
		var l := label(line, MUSCLES[i], 11)
		l.custom_minimum_size.x = 94
		var bar := ProgressBar.new()
		bar.max_value = 30
		bar.show_percentage = false
		bar.custom_minimum_size.y = 6
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(bar)
		load_bars.append(bar)
	var bottom := panel(root, Vector4(0.5, 1, 0.5, 1), Vector4(-345, -196, 345, -16))
	counter = label(bottom, "", 23)
	status = label(bottom, "", 17)
	hint = label(bottom, "", 14)
	var controls := HBoxContainer.new()
	bottom.add_child(controls)
	var e := button(controls, "Усилие [Пробел]", func(): pass)
	var c := button(controls, "Контроль [Shift]", func(): pass)
	e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	e.button_down.connect(func(): effort_touch = true)
	e.button_up.connect(func(): effort_touch = false)
	c.button_down.connect(func(): control_touch = true)
	c.button_up.connect(func(): control_touch = false)
	label(bottom, "Камера: удерживай правую кнопку мыши и вращай.", 12)

func refresh_hud() -> void:
	var record := float(records.get(record_key(), 0.0))
	if exercise < 3:
		counter.text = "%s  ·  %d повт.  /  рекорд %d" % [NAMES[exercise], reps, roundi(record)]
	else:
		counter.text = "%s  ·  %.1f с  /  рекорд %.1f с" % [NAMES[exercise], hold_time, record]
	status.text = message
	hint.text = HINTS[exercise]
	goal.text = ("Цель: чистый выход силой" if not mastered[2] else "Выход силой освоен!") + "\nТренировка: %.1f мин" % (total_training / 60.0)
	weight_text.text = "%.1f кг" % mass if mastered[exercise] else "Вес закрыт"
	minus.disabled = not mastered[exercise] or mass <= 0.0
	plus.disabled = not mastered[exercise] or mass >= 30.0
	for i in range(5):
		exercise_buttons[i].disabled = i == exercise
	for i in range(6):
		stats[i].text = "%s  %d / %d" % [MUSCLES[i], roundi(float(strength[i])), roundi(float(endurance[i]))]
		bars[i].value = float(fatigue[i])
		load_bars[i].value = float(last_load[i])
