extends Control
const Balance = preload("res://training_balance.gd")
# A read-only view over the existing record dictionary. No separate save.
const EXERCISES = ["Подтягивания", "Отжимания", "Выход на две силой", "Уголок в висе", "Передний вис", "Брусья", "Жим лёжа", "180°", "360°", "Вис", "Вис в группировке", "Продв. группировка", "Вис: одна нога", "Вис: ноги врозь", "Горизонт в группировке", "Горизонт", "Стойка на руках", "Выход через одну", "Выход с раскачкой", "Выход на одной руке", "Флажок", "Подтягивания в переднем висе"]
const GRIPS = ["Обычный хват", "Широкий хват", "Обратный хват"]
var rows: Array = []
var filter: OptionButton
var list: VBoxContainer
var summary: Label

static func record_rows(records: Dictionary) -> Array:
	var unique := {}
	for key in records:
		var pieces := str(key).split(":")
		if pieces.size() < 2 or not pieces[0].is_valid_int() or not pieces[1].is_valid_int():
			continue
		var ex := int(pieces[0])
		var half_kg := int(pieces[1])
		if ex < 0 or ex >= EXERCISES.size() or half_kg < 0:
			continue
		if float(half_kg) / 2.0 > Balance.max_weight(ex) or (ex == 6 and half_kg < 40):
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
	filter = OptionButton.new()
	filter.custom_minimum_size.y = 42
	filter.add_item("Все упражнения")
	for title in EXERCISES:
		filter.add_item(title)
	filter.add_theme_stylebox_override("normal", style("#191919", "#444444", 8))
	filter.add_theme_stylebox_override("hover", style("#303030", "#aaaaaa", 8))
	filter.item_selected.connect(func(_index: int): render_rows())
	content.add_child(filter)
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

func open_book(records: Dictionary) -> void:
	rows = record_rows(records)
	filter.select(0)
	render_rows()
	show()

func render_rows() -> void:
	for child in list.get_children():
		list.remove_child(child)
		child.queue_free()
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
