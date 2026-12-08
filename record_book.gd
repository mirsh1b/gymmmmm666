extends Control
const Balance = preload("res://training_balance.gd")
# A read-only view over the existing record dictionary. No separate save.
const EXERCISES = ["Подтягивания", "Отжимания", "Выход на две силой", "Уголок в висе", "Передний вис", "Брусья", "Жим лёжа", "180°", "360°", "Вис", "Вис в группировке", "Продв. группировка", "Вис: одна нога", "Вис: ноги врозь", "Горизонт в группировке", "Горизонт", "Стойка на руках", "Выход через одну", "Выход с раскачкой", "Выход на одной руке", "Флажок", "Подтягивания в переднем висе"]
const GRIPS = ["Обычный хват", "Широкий хват", "Обратный хват"]
var rows: Array = []
var history: Array = []
var history_records: Array = []
var history_metric: OptionButton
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
	item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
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
	panel.offset_left = 32
	panel.offset_right = -32
	panel.offset_top = 24
	panel.offset_bottom = -24
	panel.add_theme_stylebox_override("panel", style("#101010", "#343434"))
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 8)
	panel.add_child(content)
	var top := HBoxContainer.new()
	content.add_child(top)
	var heading := text_label(top, "ДНЕВНИК / ЛИЧНЫЕ РЕКОРДЫ", 26)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var filters := HFlowContainer.new()
	filters.add_theme_constant_override("h_separation",8)
	filters.add_theme_constant_override("v_separation",6)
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
	for title in ["Рекорды по весам","Детальные рекорды","Соревнования двора","История прогресса"]:
		mode.add_item(title)
	mode.item_selected.connect(func(_index: int): rebuild_loads())
	content.add_child(filters)
	filters.add_child(mode)
	filter = OptionButton.new()
	filter.custom_minimum_size.y = 42
	filter.add_item("Все упражнения")
	for title in EXERCISES:
		filter.add_item(title)
	filter.add_theme_stylebox_override("normal", style("#191919", "#444444", 8))
	filter.add_theme_stylebox_override("hover", style("#303030", "#aaaaaa", 8))
	filter.item_selected.connect(func(_index: int): rebuild_loads())
	filters.add_child(filter)
	metric = OptionButton.new()
	metric.add_item("Повторы / секунды на одинаковом весе")
	metric.add_item("Максимальный вес")
	metric.item_selected.connect(func(_index: int): rebuild_loads())
	filters.add_child(metric)
	load_filter = OptionButton.new()
	load_filter.item_selected.connect(func(_index: int): render_rows())
	filters.add_child(load_filter)
	history_metric=OptionButton.new()
	for title in ["Масса тела","Сила мышц","Выносливость мышц","Сила хвата","Взрывная сила","Мастерство","История личных рекордов"]:
		history_metric.add_item(title)
	history_metric.item_selected.connect(func(_index: int): rebuild_loads())
	filters.add_child(history_metric)
	history_metric.hide()
	metric.hide()
	load_filter.hide()
	for choice in [mode,filter,metric,load_filter,history_metric]:
		choice.fit_to_longest_item = false
		choice.custom_minimum_size = Vector2(220,36)
		choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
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

func open_book(records: Dictionary, advanced: Dictionary = {}, people: Array = [], samples: Array = [], events: Array = []) -> void:
	history=clean_history(samples,false)
	history_records=clean_history(events,true)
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
	history_metric.visible=mode.selected==3
	filter.visible=mode.selected!=3 or history_metric.selected in [5,6]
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
	if mode.selected == 3:
		render_history()
		return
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
		var result_label := text_label(line, "%.1f с" % value if (ex in Balance.STATICS or ex == 9) else "%d повт." % roundi(value), 24)
		result_label.autowrap_mode = TextServer.AUTOWRAP_OFF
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

# Compact numeric rows prevent unbounded save growth and reject malformed history.
static func clean_history(raw: Variant, events: bool) -> Array:
	var result: Array = []
	if not raw is Array:
		return result
	var limit: int = 300 if events else 180
	var width: int = 5 if events else 16+Balance.EXERCISE_COUNT
	for item in raw.slice(maxi(0,raw.size()-limit)):
		if not item is Array or item.size()!=width:
			continue
		var valid: bool = true
		for value in item:
			if not (value is int or value is float) or not is_finite(float(value)) or float(value)<0.0 or float(value)>1e9:
				valid=false
				break
		if not valid:
			continue
		if events and (int(item[1])<0 or int(item[1])>=Balance.EXERCISE_COUNT or float(item[2])>Balance.max_weight(int(item[1])) or int(item[3])>2):
			continue
		result.append(item.duplicate())
	result.sort_custom(func(a,b): return float(a[0])<float(b[0]))
	return result

class HistoryPlot extends Control:
	var series: Array = []
	var names: Array = []
	var colors: Array[Color] = [Color("#e7e7e7"),Color("#e3bd6d"),Color("#8ec9a3"),Color("#83b8e4"),Color("#d49fc9"),Color("#a9a9a9")]
	func _ready() -> void:
		custom_minimum_size.y=230.0
		size_flags_horizontal=Control.SIZE_EXPAND_FILL
	func _draw() -> void:
		if series.is_empty():
			return
		var min_x: float = INF
		var max_x: float = -INF
		var min_y: float = INF
		var max_y: float = -INF
		for line in series:
			for pt in line:
				min_x=minf(min_x,pt.x)
				max_x=maxf(max_x,pt.x)
				min_y=minf(min_y,pt.y)
				max_y=maxf(max_y,pt.y)
		if not is_finite(min_x):
			return
		if max_y-min_y<0.01:
			max_y=min_y+1.0
		max_x=maxf(max_x,min_x+1.0)
		var area := Rect2(Vector2(62,12),Vector2(maxf(size.x-86,30),maxf(size.y-45,30)))
		var font: Font = ThemeDB.fallback_font
		for i in range(5):
			var y: float = area.position.y+area.size.y*float(i)/4.0
			draw_line(Vector2(area.position.x,y),Vector2(area.end.x,y),Color("#353535"),1.0)
			draw_string(font,Vector2(4,y+4),"%.1f" % lerpf(max_y,min_y,float(i)/4.0),HORIZONTAL_ALIGNMENT_LEFT,-1,12,Color("#bdbdbd"))
		draw_string(font,Vector2(area.position.x,area.end.y+21),"%.1f мин" % (min_x/60.0),HORIZONTAL_ALIGNMENT_LEFT,-1,12)
		draw_string(font,Vector2(maxf(area.end.x-90,area.position.x),area.end.y+21),"%.1f мин" % (max_x/60.0),HORIZONTAL_ALIGNMENT_LEFT,-1,12)
		for j in range(series.size()):
			var coords := PackedVector2Array()
			for pt in series[j]:
				coords.append(Vector2(area.position.x+(pt.x-min_x)/(max_x-min_x)*area.size.x,area.end.y-(pt.y-min_y)/(max_y-min_y)*area.size.y))
			if coords.size()>1:
				draw_polyline(coords,colors[j%colors.size()],2.0,true)
			if not coords.is_empty():
				draw_circle(coords[-1],3.5,colors[j%colors.size()])

func render_history() -> void:
	var metric_id: int = history_metric.selected
	var ex: int = filter.selected-1
	summary.text="История с момента обновления · горизонтальная ось: минуты чистого игрового времени"
	if metric_id==6:
		var recent: Array = history_records.duplicate()
		recent.reverse()
		var count: int = 0
		for row in recent:
			var id: int = int(row[1])
			if ex>=0 and ex!=id:
				continue
			var unit: String = "%.1f с" % float(row[4]) if id==9 or id in Balance.STATICS else "%d повт." % roundi(float(row[4]))
			var variant: String = " · %.1f кг" % float(row[2]) if float(row[2])>0.0 else " · свой вес"
			if id==0:
				variant+=" · "+GRIPS[int(row[3])]
			detail_card(EXERCISES[id]+variant,"%.1f мин тренировки · %s" % [float(row[0])/60.0,unit])
			count+=1
		if count==0:
			text_label(list,"Новых рекордов пока нет.",18,"#aaaaaa")
		return
	if history.is_empty():
		text_label(list,"История начнёт собираться после тренировки.",18,"#aaaaaa")
		return
	var columns: Array = []
	var labels: Array = []
	match metric_id:
		0: columns=[1]; labels=["Масса тела, кг"]
		1: columns=[4,5,6,7,8,9]; labels=["Спина","Грудь","Плечи","Сгибатели","Трицепсы","Кор"]
		2: columns=[10,11,12,13,14,15]; labels=["Спина","Грудь","Плечи","Сгибатели","Трицепсы","Кор"]
		3: columns=[2]; labels=["Хват"]
		4: columns=[3]; labels=["Взрывная сила"]
		5:
			if ex<0:
				text_label(list,"Выбери упражнение, чтобы увидеть его мастерство.",18,"#aaaaaa")
				return
			columns=[16+ex]
			labels=[EXERCISES[ex]+" · мастерство %"]
	var plot := HistoryPlot.new()
	for column in columns:
		var line: Array = []
		for row in history:
			line.append(Vector2(float(row[0]),float(row[column])))
		plot.series.append(line)
	list.add_child(plot)
	for i in range(columns.size()):
		var first: float = float(history[0][columns[i]])
		var latest: float = float(history[-1][columns[i]])
		var label_item := text_label(list,"%s: %.2f → %.2f (%+.2f)" % [str(labels[i]),first,latest,latest-first],14)
		label_item.modulate=plot.colors[i%plot.colors.size()]
	if history.size()==1:
		text_label(list,"Пока одна точка. Продолжай тренировку, чтобы увидеть изменения.",14,"#aaaaaa")
