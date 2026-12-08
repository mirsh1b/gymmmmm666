extends Control
const Balance = preload("res://training_balance.gd")
# A read-only view over the existing record dictionary. No separate save.
const EXERCISES = ["Подтягивания", "Отжимания", "Выход на две силой", "Уголок в висе", "Передний вис", "Брусья", "Жим лёжа", "180°", "360°", "Вис", "Вис в группировке", "Продв. группировка", "Вис: одна нога", "Вис: ноги врозь", "Горизонт в группировке", "Горизонт", "Стойка на руках", "Выход через одну", "Выход с раскачкой", "Выход на одной руке", "Флажок", "Подтягивания в переднем висе"]
const GRIPS = ["Обычный хват", "Широкий хват", "Обратный хват"]
var rows: Array = []
var details: Dictionary = {}
var competitors: Array = []
var mode: OptionButton
var metric: OptionButton
var load_filter: OptionButton
var load_options: Array = []
var filter: OptionButton
var list: VBoxContainer
var summary: Label

static func record_rows(records: Dictionary) -> Array:
	var unique := {}
	for key in records:
		var pieces := str(key).split(":")
		if pieces.size() < 2 or pieces.size() > 3 or not pieces[0].is_valid_int() or not pieces[1].is_valid_int():
			continue
		var ex := int(pieces[0])
		var half_kg := int(pieces[1])
		if ex < 0 or ex >= EXERCISES.size() or half_kg < 0:
			continue
		if float(half_kg) / 2.0 > Balance.max_weight(ex) or (ex == 6 and half_kg < 40):
			continue
		if pieces.size() == 3 and ex != 0:
			continue
		var grip_id := 0
		if ex == 0 and pieces.size() >= 3:
			if not pieces[2].is_valid_int():
				continue
			grip_id = int(pieces[2])
			if grip_id < 0 or grip_id >= GRIPS.size():
				continue
		var raw = records[key]
		if not (raw is float or raw is int):
			continue
		var value := float(raw)
		if not is_finite(value) or value <= 0.0:
			continue
		var normalized := "%d:%d:%d" % [ex, half_kg, grip_id]
		if not unique.has(normalized) or float(unique[normalized]["value"]) < value:
			unique[normalized] = {"ex": ex, "kg": float(half_kg) / 2.0, "grip": grip_id, "value": value}
	var result: Array = unique.values()
	result.sort_custom(func(a, b):
		if a["ex"] != b["ex"]:
			return a["ex"] < b["ex"]
		if a["grip"] != b["grip"]:
			return a["grip"] < b["grip"]
		return a["kg"] < b["kg"])
	return result

static func clean_details(raw: Variant) -> Dictionary:
	var result: Dictionary = {}
	if not raw is Dictionary:
		return result
	for key in raw:
		if not str(key).is_valid_int() or int(key)<0 or int(key)>=Balance.EXERCISE_COUNT or not raw[key] is Dictionary:
			continue
		var d: Dictionary = {}
		for field in ["reps","volume","relative","fastest","fastest_kg","hold","sets","quality","streak","best_streak","attempts"]:
			var v: Variant = raw[key].get(field)
			if (v is int or v is float) and is_finite(float(v)) and float(v)>=0.0 and float(v)<=1e9:
				d[field] = clampf(float(v),0.0,1.0) if field=="quality" else float(v)
		result[str(int(key))] = d
	return result

static func rank_records(people: Array, ex: int, kg: float, grip_id: int, by_weight: bool = false) -> Array:
	var ranked: Array = []
	for person in people:
		if not person is Dictionary or not person.get("records") is Dictionary:
			continue
		var best: float = -1.0
		for row in record_rows(person["records"]):
			if int(row["ex"])!=ex or int(row["grip"])!=grip_id:
				continue
			if by_weight:
				best = maxf(best,float(row["kg"]))
			elif is_equal_approx(float(row["kg"]),kg):
				best = maxf(best,float(row["value"]))
		if best>=0.0:
			ranked.append({"name":str(person.get("name","Спортсмен")),"value":best})
	ranked.sort_custom(func(a,b):
		if is_equal_approx(float(a["value"]),float(b["value"])):
			return str(a["name"])<str(b["name"])
		return float(a["value"])>float(b["value"]))
	return ranked

func style(bg: String, edge: String, radius: int = 12) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(bg)
	box.border_color = Color(edge)
	box.set_border_width_all(1)
	box.set_corner_radius_all(radius)
	box.content_margin_left = 16
	box.content_margin_right = 16
	box.content_margin_top = 12
	box.content_margin_bottom = 12
	return box

func text_label(parent: Node, value: String, size: int, color: String = "#f4f4f4") -> Label:
	var item := Label.new()
	item.text = value
	item.add_theme_font_size_override("font_size", size)
	item.add_theme_color_override("font_color", Color(color))
	parent.add_child(item)
	return item

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var shade := ColorRect.new()
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.0, 0.0, 0.0, 0.76)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var panel := PanelContainer.new()
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.offset_left = 100
	panel.offset_right = -100
	panel.offset_top = 38
	panel.offset_bottom = -38
	panel.add_theme_stylebox_override("panel", style("#101010", "#343434"))
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 13)
	panel.add_child(content)
	var top := HBoxContainer.new()
	content.add_child(top)
	var heading := text_label(top, "ДНЕВНИК / ЛИЧНЫЕ РЕКОРДЫ", 26)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var close := Button.new()
	close.text = "Закрыть [J]"
	close.custom_minimum_size = Vector2(135, 40)
	close.add_theme_stylebox_override("normal", style("#202020", "#555555", 8))
	close.add_theme_stylebox_override("hover", style("#383838", "#cccccc", 8))
	close.add_theme_stylebox_override("pressed", style("#171717", "#aaaaaa", 8))
	close.pressed.connect(hide)
	top.add_child(close)
	summary = text_label(content, "", 15, "#bdbdbd")
	mode = OptionButton.new()
	for title in ["Рекорды по весам","Детальные рекорды","Соревнования двора"]:
		mode.add_item(title)
	mode.item_selected.connect(func(_index: int): rebuild_loads())
	content.add_child(mode)
	filter = OptionButton.new()
	filter.custom_minimum_size.y = 42
	filter.add_item("Все упражнения")
	for title in EXERCISES:
		filter.add_item(title)
	filter.add_theme_stylebox_override("normal", style("#191919", "#444444", 8))
	filter.add_theme_stylebox_override("hover", style("#303030", "#aaaaaa", 8))
	filter.item_selected.connect(func(_index: int): rebuild_loads())
	content.add_child(filter)
	metric = OptionButton.new()
	metric.add_item("Повторы / секунды на одинаковом весе")
	metric.add_item("Максимальный вес")
	metric.item_selected.connect(func(_index: int): rebuild_loads())
	content.add_child(metric)
	load_filter = OptionButton.new()
	load_filter.item_selected.connect(func(_index: int): render_rows())
	content.add_child(load_filter)
	metric.hide()
	load_filter.hide()
	var header := HBoxContainer.new()
	content.add_child(header)
	var h := text_label(header, "УПРАЖНЕНИЕ / ВАРИАНТ", 12, "#9a9a9a")
	h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_label(header, "ЛИЧНЫЙ РЕКОРД", 12, "#9a9a9a")
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	content.add_child(scroll)
	list = VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 7)
	scroll.add_child(list)
	text_label(content, "Засчитанные повторы и чистые удержания. Каждый вес и хват — отдельный рекорд.", 13, "#999999")
	hide()

func open_book(records: Dictionary, advanced: Dictionary = {}, people: Array = []) -> void:
	rows = record_rows(records)
	details = clean_details(advanced)
	competitors = people
	mode.select(0)
	filter.select(0)
	rebuild_loads()
	show()

func set_competitors(people: Array) -> void:
	competitors = people
	if visible and mode.selected == 2:
		rebuild_loads()

func rebuild_loads() -> void:
	var board: bool = mode.selected == 2
	metric.visible = board
	load_filter.visible = board
	if board:
		if filter.selected == 0:
			filter.select(1)
		var ex: int = filter.selected-1
		var prior: Array = load_options[load_filter.selected] if load_filter.selected>=0 and load_filter.selected<load_options.size() else []
		load_options.clear()
		load_filter.clear()
		var pairs: Dictionary = {}
		var by_weight: bool = metric.selected==1
		for person in competitors:
			if not person is Dictionary or not person.get("records") is Dictionary:
				continue
			for row in record_rows(person["records"]):
				if int(row["ex"])!=ex:
					continue
				var kg: float = 0.0 if by_weight else float(row["kg"])
				var gi: int = int(row["grip"])
				pairs["%d:%d" % [roundi(kg*2.0),gi]] = [kg,gi]
		load_options = pairs.values()
		load_options.sort_custom(func(a,b): return float(a[0])<float(b[0]) if a[0]!=b[0] else int(a[1])<int(b[1]))
		for pair in load_options:
			var caption: String = "Все веса" if by_weight else ("%.1f кг" % float(pair[0]) if ex==6 or float(pair[0])>0.0 else "Свой вес")
			if ex==0:
				caption += " · "+GRIPS[int(pair[1])]
			load_filter.add_item(caption)
		if not load_options.is_empty():
			load_filter.select(maxi(0,load_options.find(prior)))
	render_rows()

func render_rows() -> void:
	for child in list.get_children():
		list.remove_child(child)
		child.queue_free()
	if mode.selected == 1:
		render_details()
		return
	if mode.selected == 2:
		render_board()
		return
	var shown := 0
	var selected := filter.selected - 1
	for row in rows:
		var ex := int(row["ex"])
		if selected >= 0 and selected != ex:
			continue
		shown += 1
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", style("#191919", "#303030", 8))
		list.add_child(card)
		var line := HBoxContainer.new()
		card.add_child(line)
		var left := VBoxContainer.new()
		left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(left)
		text_label(left, EXERCISES[ex], 18)
		var kg := float(row["kg"])
		var detail := "%.1f кг · штанга" % kg if ex == 6 else ("Свой вес" if kg == 0.0 else "+%.1f кг" % kg)
		if ex == 0:
			detail += " / " + GRIPS[int(row["grip"])]
		text_label(left, detail, 13, "#b5b5b5")
		var value := float(row["value"])
		text_label(line, "%.1f с" % value if (ex in Balance.STATICS or ex == 9) else "%d повт." % roundi(value), 24)
	summary.text = "%d рекордов · показано %d" % [rows.size(), shown]
	if shown == 0:
		text_label(list, "Пока нет рекордов. Выполни чистый повтор или удержание.", 18, "#aaaaaa")

func detail_card(title: String, description: String) -> void:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel",style("#191919","#303030",8))
	list.add_child(card)
	var v := VBoxContainer.new()
	card.add_child(v)
	text_label(v,title,18)
	var info := text_label(v,description,14,"#d4d4d4")
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

func render_details() -> void:
	var selected: int = filter.selected-1
	var count: int = 0
	for ex in range(EXERCISES.size()):
		if selected>=0 and ex!=selected:
			continue
		var max_kg: float = -1.0
		var best: float = 0.0
		for row in rows:
			if int(row["ex"])==ex:
				max_kg = maxf(max_kg,float(row["kg"]))
				best = maxf(best,float(row["value"]))
		var d: Dictionary = details.get(str(ex),{})
		if max_kg<0.0 and d.is_empty():
			continue
		count+=1
		var hold: bool = ex==9 or ex in Balance.STATICS
		var lines: PackedStringArray = []
		if max_kg>=0.0:
			lines.append("Лучший подход: %.1f с" % best if hold else "Лучший подход: %d повт." % roundi(best))
			if Balance.max_weight(ex)>0.0:
				lines.append("Макс. вес: %.1f кг" % max_kg)
		if d.has("fastest"):
			lines.append("Самый быстрый чистый подъём: %.2f с · %.1f кг" % [float(d["fastest"]),float(d.get("fastest_kg",0.0))])
		if d.has("quality"):
			lines.append("Лучшая техника подхода: %.1f%%" % (float(d["quality"])*100.0))
		if d.has("relative"):
			lines.append("Вес / масса тела: %.2f×" % float(d["relative"]))
		if d.has("reps"):
			lines.append("Всего чистых повторов: %d · тоннаж: %.1f кг" % [roundi(float(d["reps"])),float(d.get("volume",0.0))])
		if d.has("hold"):
			lines.append("Суммарное чистое удержание: %.1f с" % float(d["hold"]))
		if d.has("sets"):
			lines.append("Зачтённых подходов: %d" % roundi(float(d["sets"])))
		if d.has("attempts"):
			lines.append("Трюки подряд: %d · лучший ряд: %d · попыток: %d" % [roundi(float(d.get("streak",0.0))),roundi(float(d.get("best_streak",0.0))),roundi(float(d["attempts"]))])
		detail_card(EXERCISES[ex],"\n".join(lines))
	summary.text = "Детальная статистика · %d упражнений. Новые метрики считаются с обновления; тоннаж — внешний вес × повторы." % count
	if count==0:
		text_label(list,"Пока нет результатов.",18,"#aaaaaa")

func render_board() -> void:
	var ex: int = maxi(0,filter.selected-1)
	var by_weight: bool = metric.selected==1
	summary.text = "Рекорды двора · %d спортсменов · одинаковое упражнение и хват" % competitors.size()
	if load_filter.selected<0 or load_filter.selected>=load_options.size():
		text_label(list,"Пока никто не установил рекорд для этого упражнения.",18,"#aaaaaa")
		return
	if by_weight and Balance.max_weight(ex)<=0.0:
		text_label(list,"У этого упражнения нет отягощений. Выбери повторы / секунды.",18,"#aaaaaa")
		return
	var pair: Array = load_options[load_filter.selected]
	var ranked: Array = rank_records(competitors,ex,float(pair[0]),int(pair[1]),by_weight)
	var place: int = 0
	var last: float = -1.0
	var my_result: float = -1.0
	for i in range(ranked.size()):
		var row: Dictionary = ranked[i]
		var value: float = float(row["value"])
		if i==0 or not is_equal_approx(last,value):
			place=i+1
		last=value
		if row["name"]=="Ты":
			my_result=value
		var units: String = "%.1f кг" % value if by_weight else ("%.1f с" % value if ex==9 or ex in Balance.STATICS else "%d повт." % roundi(value))
		detail_card("%d. %s" % [place,str(row["name"])],units)
	if not ranked.is_empty() and my_result>=0.0 and my_result<float(ranked[0]["value"]):
		var difference: float = float(ranked[0]["value"])-my_result
		var suffix: String = " кг" if by_weight else (" с" if ex==9 or ex in Balance.STATICS else " повт.")
		detail_card("До лидера","%.1f%s до равенства" % [difference,suffix])
	if ranked.is_empty():
		text_label(list,"Нет сопоставимых результатов.",18,"#aaaaaa")
