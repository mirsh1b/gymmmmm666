extends RefCounted
## Construction, styling and signal wiring of the field HUD.

const State = preload("res://core/session_state.gd")
const Editorial=preload("res://ui/editorial/editorial_ui.gd")
const FieldArt=preload("res://ui/editorial/field_hud.gd")
const TrainingField=preload("res://ui/editorial/training_field.gd")

static func label(_g: State, parent: Node, value: String, size: int = 16) -> Label:
	var l := Label.new()
	l.text = value
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", Editorial.PAPER)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(l)
	return l

static func button(_g: State, parent: Node, value: String, callback: Callable) -> Button:
	var b := Button.new()
	b.text = value
	b.custom_minimum_size = Vector2(0, 29)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 14)
	b.pressed.connect(callback)
	parent.add_child(b)
	return b

static func panel(_g: State, root: Control, anchor: Vector4, offsets: Vector4) -> VBoxContainer:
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
	p.add_theme_stylebox_override("panel",State.ClubUI.plate(Color("#18191cf7"),State.ClubUI.LINE,11,true))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	p.add_child(v)
	return v

# Shared dark surfaces; the high-contrast accent identifies the main action.
static func hud_style(_g: State, bg: Color, edge: Color, radius: int = 5, padding: float = 6.0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = edge
	s.set_border_width_all(1)
	s.set_corner_radius_all(radius)
	s.content_margin_left = padding
	s.content_margin_right = padding
	s.content_margin_top = padding
	s.content_margin_bottom = padding
	return s

static func make_hud_theme(_g: State) -> Theme:
	return preload("res://ui_theme.tres")

# A dock sizes its panel to visible content rather than leaving an empty rectangle.
static func hud_dock(_g: State, root: Control, anchor: Vector4, offsets: Vector4, at_bottom: bool) -> VBoxContainer:
	var dock := VBoxContainer.new()
	root.add_child(dock)
	dock.anchor_left = anchor.x
	dock.anchor_top = anchor.y
	dock.anchor_right = anchor.z
	dock.anchor_bottom = anchor.w
	dock.offset_left = offsets.x
	dock.offset_top = offsets.y
	dock.offset_right = offsets.z
	dock.offset_bottom = offsets.w
	if at_bottom:
		dock.grow_vertical = Control.GROW_DIRECTION_BEGIN
	dock.alignment = BoxContainer.ALIGNMENT_END if at_bottom else BoxContainer.ALIGNMENT_BEGIN
	dock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return dock

static func toggle_readiness_details(g: State) -> void:
	g.readiness_expanded = not g.readiness_expanded
	g.readiness_details.visible = g.readiness_expanded and not (g.mounted and g.active)
	g.readiness_toggle.text = "Свернуть" if g.readiness_expanded else "Что прокачать"

# A bounded content region: dynamic controls can grow without moving the shell.
static func hud_scroll(_g: State, parent: VBoxContainer) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.follow_focus=true
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(scroll)
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation",6)
	scroll.add_child(content)
	return content

# The exercise list changes between stations and text sizes. Keep it as short
# as its contents allow, but scroll rather than pushing actions below the screen.
static func fit_exercise_list(g: State, content: VBoxContainer) -> void:
	if not is_instance_valid(g.left_panel) or not is_instance_valid(content) or not g.left_panel.visible:
		return
	TrainingField.fit_side(g,g.left_panel,content)

# This runs as a method of the session node, not a deferred lambda capturing
# controls. Godot can discard the queued call when that node is freed.
static func fit_readiness_panel(g: State) -> void:
	if not g.is_inside_tree() or g.is_queued_for_deletion() or not is_instance_valid(g.hud_root) or not is_instance_valid(g.readiness_panel):
		return
	var panel := g.readiness_panel
	if not panel.is_inside_tree() or panel.get_child_count() == 0:
		return
	var shell := panel.get_child(0) as VBoxContainer
	if shell == null:
		return
	var scroll := shell.get_node_or_null("FieldReadinessScroll") as ScrollContainer
	if scroll == null or scroll.get_child_count() == 0:
		return
	var content := scroll.get_child(0) as VBoxContainer
	if content != null:
		TrainingField.fit_side(g, panel, content)

# Group related actions while allowing the largest desktop text preset to wrap.
static func hud_action_row(_g: State, parent: Control) -> HFlowContainer:
	var actions := HFlowContainer.new()
	actions.add_theme_constant_override("h_separation", 8)
	actions.add_theme_constant_override("v_separation", 6)
	parent.add_child(actions)
	return actions

static func hud_action(g: State, parent: Control, title: String, callback: Callable, primary: bool = false) -> Button:
	var item := g.button(parent, title, callback)
	item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	item.custom_minimum_size.y = 42 if primary else 37
	item.add_theme_font_size_override("font_size", 19 if primary else 17)
	if primary:
		item.theme_type_variation = &"DvorPrimary"
	return item

static func toggle_field_tools(g: State) -> void:
	g.tools_expanded=not g.tools_expanded
	g.tools_disclosure.text="Инструменты  −" if g.tools_expanded else "Инструменты  +"
	g.hud_visual_row.visible=g.tools_expanded

static func score_column(_g: State, row: HBoxContainer,ratio: float) -> VBoxContainer:
	var group:=VBoxContainer.new()
	group.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	group.size_flags_stretch_ratio=ratio
	group.add_theme_constant_override("separation",1)
	row.add_child(group)
	return group

static func score_title(g: State, group: VBoxContainer,caption: String) -> Label:
	var title:=g.label(group,caption,15)
	title.add_theme_color_override("font_color",Editorial.MUTED)
	title.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	return title

static func status_meter(_g: State, parent: VBoxContainer, fatigue: bool) -> ProgressBar:
	var meter:=ProgressBar.new()
	meter.max_value=100.0
	meter.show_percentage=false
	meter.custom_minimum_size.y=9
	if fatigue:
		meter.theme_type_variation=&"DvorFatigue"
	parent.add_child(meter)
	return meter

static func build_hud(g: State) -> void:
	State.ClubUI.prepare_navigation()
	var canvas := CanvasLayer.new()
	g.add_child(canvas)
	var root := Control.new()
	canvas.add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = g.make_hud_theme()
	g.hud_root = root
	g.set_meta(State.UI.MUTED_META,g.courtyard_audio.muted)
	var left_shell := g.panel(root, Vector4.ZERO, Vector4(16, 16, 445, 860))
	g.left_panel = left_shell.get_parent() as Control
	# A fixed station header remains visible when the real options scroll.
	left_shell.name="FieldStationShell";g.left_panel.clip_contents=true
	TrainingField.section(left_shell,"01  /  РАБОЧАЯ СТАНЦИЯ")
	g.station_heading=g.label(left_shell,"УПРАЖНЕНИЯ",20)
	FieldArt.heading(g.station_heading,Editorial.ACID)
	left_shell.add_child(HSeparator.new())
	var left := g.hud_scroll(left_shell)
	var station_scroll:=left.get_parent() as ScrollContainer
	TrainingField.bound_scroll(station_scroll,"FieldStationScroll")
	var scroll_actions:=HBoxContainer.new();scroll_actions.name="FieldStationScrollActions";left_shell.add_child(scroll_actions)
	var earlier:=g.hud_action(scroll_actions,"↑",func():TrainingField.page_scroll(station_scroll,-1))
	earlier.name="FieldScrollUp";earlier.accessibility_name="Прокрутить список снаряда вверх";earlier.tooltip_text=earlier.accessibility_name;earlier.focus_mode=Control.FOCUS_ALL
	var page:=g.label(scroll_actions,"СПИСОК",13);page.autowrap_mode=TextServer.AUTOWRAP_OFF;page.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;page.vertical_alignment=VERTICAL_ALIGNMENT_CENTER;page.size_flags_horizontal=Control.SIZE_FILL
	var later:=g.hud_action(scroll_actions,"↓",func():TrainingField.page_scroll(station_scroll,1))
	later.name="FieldScrollDown";later.accessibility_name="Прокрутить список снаряда вниз";later.tooltip_text=later.accessibility_name;later.focus_mode=Control.FOCUS_ALL
	var bar:=station_scroll.get_v_scroll_bar()
	bar.value_changed.connect(func(_value:float):TrainingField.scroll_actions(station_scroll,earlier,later,page))
	bar.changed.connect(func():TrainingField.scroll_actions(station_scroll,earlier,later,page))
	var fit_list := g.fit_exercise_list.bind(left)
	left.minimum_size_changed.connect(fit_list, CONNECT_DEFERRED)
	left_shell.minimum_size_changed.connect(fit_list, CONNECT_DEFERRED)
	g.left_panel.visibility_changed.connect(fit_list, CONNECT_DEFERRED)
	root.resized.connect(fit_list, CONNECT_DEFERRED)
	left.add_theme_constant_override("separation", 8)
	# The station already supplies the context. Short action names stay
	# legible in the narrow side dock; the full catalogue remains in
	# the accessible name, scoreboard, records and tooltip.
	var short_names:={21:"Тяга в переднем висе",23:"Сгибание рук с EZ-грифом",24:"Жим лёжа",25:"Тяга в наклоне",26:"Разведение в стороны",27:"Разгибание над головой",28:"Подтягивания",29:"Подтягивания с весом",30:"Строгий выход",31:"Выход с раскачкой",32:"Отжимания",33:"Упор"}
	for i in range(State.Balance.EXERCISE_COUNT):
		var exercise_button := g.hud_action(left,str(short_names.get(i,State.NAMES[i])),g.choose.bind(i))
		exercise_button.accessibility_name=State.NAMES[i]
		exercise_button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		exercise_button.tooltip_text = State.NAMES[i]+"\n"+State.Physique.training_focus(i)
		g.exercise_buttons.append(exercise_button)
	g.front_select = OptionButton.new()
	g.front_select.fit_to_longest_item = false
	g.front_select.add_item("Варианты виса", -1)
	for id in State.Balance.FRONT_VARIANTS:
		g.front_select.add_item(State.NAMES[id], id)
	g.front_select.item_selected.connect(func(index: int):
		if index > 0:
			g.choose(g.front_select.get_item_id(index)))
	left.add_child(g.front_select)
	g.muscle_up_select = OptionButton.new()
	g.muscle_up_select.fit_to_longest_item = false
	g.muscle_up_select.add_item("Варианты выхода",-1)
	for id in State.Balance.MUSCLE_UPS:
		g.muscle_up_select.add_item(State.NAMES[id],id)
	g.muscle_up_select.item_selected.connect(func(index: int):
		if index > 0:
			g.choose(g.muscle_up_select.get_item_id(index)))
	left.add_child(g.muscle_up_select)
	for selector in [g.front_select, g.muscle_up_select]:
		selector.custom_minimum_size.y = 42
		selector.add_theme_font_size_override("font_size", 17)
	left.add_child(HSeparator.new())
	TrainingField.section(left,"02  /  НАГРУЗКА И ТЕХНИКА")
	FieldArt.focus(g,left)
	g.grip_button = g.hud_action(left, "Хват: обычный", g.change_grip)
	g.goal = g.label(left, "", 16)
	g.load_unit=g.label(left,"",16);g.load_unit.add_theme_color_override("font_color",State.ClubUI.WATER)
	var row := HBoxContainer.new()
	left.add_child(row)
	g.weight_row = row
	row.add_theme_constant_override("separation", 10)
	g.minus = g.button(row, "−", g.change_weight.bind(-1))
	g.weight_text = g.label(row, "0 кг", 17)
	g.weight_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	g.weight_text.autowrap_mode=TextServer.AUTOWRAP_OFF
	g.weight_text.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	g.plus = g.button(row, "+", g.change_weight.bind(1))
	for adjust in [g.minus, g.plus]:
		adjust.custom_minimum_size = Vector2(62, 42)
		adjust.add_theme_font_size_override("font_size", 19)
	g.bench_plate_panel=VBoxContainer.new()
	left.add_child(g.bench_plate_panel)
	g.bench_plate_summary=g.label(g.bench_plate_panel,"",17)
	g.bench_plate_select=OptionButton.new()
	g.bench_plate_select.add_theme_font_size_override("font_size",18)
	g.bench_plate_select.custom_minimum_size.y=42
	for value in State.PlateLoad.VALUES:
		g.bench_plate_select.add_item("2 × "+str(value)+" кг")
	g.bench_plate_select.select(2)
	g.bench_plate_panel.add_child(g.bench_plate_select)
	g.bench_plate_select.item_selected.connect(func(_index: int): g.refresh_hud())
	g.bench_add=g.hud_action(g.bench_plate_panel,"Надеть пару (+2 блина)",g.edit_bench_plates.bind(1))
	g.bench_remove=g.hud_action(g.bench_plate_panel,"Снять крайнюю пару",g.edit_bench_plates.bind(-1))
	g.bench_clear=g.hud_action(g.bench_plate_panel,"Снять все · гриф 20 кг",g.edit_bench_plates.bind(0))
	g.bench_plate_panel.hide()
	left.add_child(HSeparator.new())
	TrainingField.section(left,"03  /  ПЛАН ПОДХОДА")
	g.set_plan_panel=State.SetPlanPanel.new()
	left.add_child(g.set_plan_panel)
	g.interact_button = g.hud_action(left, "Взаимодействие [E]", g.toggle_mount)
	g.preparation_finish = g.hud_action(left, "Завершить подход", g.finish_set)
	g.preparation_finish.tooltip_text = "Сначала начни подход. В соревновании можно завершить попытку без результата."
	g.hud_action(left, "Слезть и отдохнуть", g.rest)
	g.hud_action(left, "Меню [Esc]", g.open_pause_menu)
	var readiness_dock := g.hud_dock(root, Vector4(1,0,1,0), Vector4(-408,16,-16,540), false)
	var readiness_shell := g.panel(readiness_dock, Vector4.ZERO, Vector4.ZERO)
	g.readiness_panel = readiness_shell.get_parent() as Control
	g.readiness_panel.clip_contents=true;g.readiness_panel.grow_horizontal=Control.GROW_DIRECTION_BEGIN
	g.readiness_title = g.label(readiness_shell,"ГОТОВНОСТЬ",20)
	FieldArt.heading(g.readiness_title,Editorial.ACID)
	var readiness:=g.hud_scroll(readiness_shell)
	var readiness_scroll:=readiness.get_parent() as ScrollContainer
	TrainingField.bound_scroll(readiness_scroll,"FieldReadinessScroll")
	var fit_readiness := g.fit_readiness_panel
	readiness.minimum_size_changed.connect(fit_readiness,CONNECT_DEFERRED)
	readiness_shell.minimum_size_changed.connect(fit_readiness,CONNECT_DEFERRED)
	g.readiness_panel.visibility_changed.connect(fit_readiness,CONNECT_DEFERRED)
	root.resized.connect(fit_readiness,CONNECT_DEFERRED)
	var ready_card:=TrainingField.card(readiness,"readiness")
	g.readiness_summary = g.label(ready_card,"",17)
	g.readiness_meter = ProgressBar.new()
	g.readiness_meter.max_value = 100.0
	g.readiness_meter.show_percentage = false
	g.readiness_meter.custom_minimum_size.y = 8.0
	ready_card.add_child(g.readiness_meter)
	g.readiness_tip = g.label(readiness,"",16)
	g.readiness_toggle = g.hud_action(readiness, "Что прокачать", g.toggle_readiness_details)
	g.readiness_toggle.tooltip_text="Раскрыть подробные показатели и рекомендации"
	g.readiness_details = VBoxContainer.new()
	readiness.add_child(g.readiness_details)
	g.label(g.readiness_details,"Сейчас / ориентир · + сколько качать",15)
	for i in range(8):
		g.readiness_lines.append(g.label(g.readiness_details,"",15))
	g.label(g.readiness_details,"Ориентиры даны с запасом. Строки с пометкой «порог» обязательны.",14)
	g.readiness_details.hide()
	g.readiness_timing = g.label(readiness,"",17)
	g.readiness_timing_bar = ProgressBar.new()
	g.readiness_timing_bar.max_value = 100.0
	g.readiness_timing_bar.show_percentage = false
	g.readiness_timing_bar.custom_minimum_size.y = 8.0
	readiness.add_child(g.readiness_timing_bar)
	g.readiness_panel.hide()
	var bottom_dock := g.hud_dock(root, Vector4(0.5,1,0.5,1), Vector4(-468,-415,468,-20), true)
	var bottom := g.panel(bottom_dock, Vector4.ZERO, Vector4.ZERO)
	g.bottom_panel = bottom.get_parent() as Control
	bottom.add_theme_constant_override("separation",3)
	g.bottom_panel.add_theme_stylebox_override("panel",State.ClubUI.plate(Color("#18191cf7"),State.ClubUI.LINE,7,true))
	g.respawn_text = g.label(bottom, "", 23)
	g.status = g.label(bottom, "", 18)
	g.status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	g.recovery_label = g.label(bottom, "", 16)
	g.recovery_label.add_theme_color_override("font_color", State.ClubUI.WATER)
	g.recovery_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	g.motion_label = g.label(bottom, "", 16)
	g.motion_label.add_theme_color_override("font_color", Editorial.MUTED)
	g.motion_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	g.motion_label.text_overrun_behavior=TextServer.OVERRUN_NO_TRIMMING
	g.motion_label.clip_text=false
	g.fatigue_strip=HBoxContainer.new()
	g.fatigue_strip.add_theme_constant_override("separation",19)
	bottom.add_child(g.fatigue_strip)
	var spent:=TrainingField.card(g.fatigue_strip,"fatigue")
	g.fatigue_title=g.label(spent,"",16)
	g.fatigue_title.add_theme_color_override("font_color",Color("#ffb371"))
	g.fatigue_meter=g.status_meter(spent,true)
	var power:=TrainingField.card(g.fatigue_strip,"power")
	g.reserve_title=g.label(power,"",16)
	g.reserve_title.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	g.reserve_title.add_theme_color_override("font_color",State.ClubUI.WATER)
	g.reserve_meter=g.status_meter(power,false)

	g.hint = g.label(bottom, "", 16)
	g.hint.add_theme_color_override("font_color", Editorial.MUTED)
	g.hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# The extra hold/extend actions wrap at narrow resolutions and high HUD text scales.
	var controls := g.hud_action_row(bottom)
	g.effort_controls = controls
	g.effort_button = g.hud_action(controls, "Усилие [Пробел]", func(): pass, true)
	var c := g.hud_action(controls, "Контроль [Shift]", func(): pass)
	g.set_plan_panel.setup(g,controls)
	g.effort_button.button_down.connect(func(): g.effort_touch = true)
	g.effort_button.button_up.connect(func(): g.effort_touch = false)
	c.button_down.connect(func(): g.control_touch = true)
	c.button_up.connect(func(): g.control_touch = false)
	g.active_set_actions=HBoxContainer.new()
	bottom.add_child(g.active_set_actions)
	g.finish_attempt = g.hud_action(g.active_set_actions, "Завершить подход", func(): g.finish_set(); g.refresh_hud())
	g.hud_action(g.active_set_actions, "Слезть [E]", func(): g.toggle_mount(); g.refresh_hud())
	var help_button:=g.hud_action(g.active_set_actions,"Подсказки",func(): pass)
	help_button.name="FieldHelp"
	help_button.toggle_mode=true
	help_button.focus_mode=Control.FOCUS_ALL
	help_button.tooltip_text="Показать или скрыть полную инструкцию к упражнению"
	help_button.accessibility_name=help_button.tooltip_text
	help_button.toggled.connect(func(enabled:bool):
		help_button.text="Скрыть" if enabled else "Подсказки"
		g.refresh_hud())
	g.active_set_actions.hide()
	# Social controls sit beneath the nearby athlete, away from training
	# and paid recovery. Watching still needs a way back when free_controls hides.
	var contacts:=g.hud_dock(root,Vector4(0,1,0,1),Vector4(16,-285,408,-20),true)
	var nearby_actions:=g.panel(contacts,Vector4.ZERO,Vector4.ZERO)
	g.contact_panel=nearby_actions.get_parent() as Control
	g.contact_title=g.label(nearby_actions,"",17)
	g.contact_title.add_theme_color_override("font_color",State.ClubUI.TICKET)
	g.talk_button = g.hud_action(nearby_actions, "Вызов 1×1 [G]", g.toggle_npc_dialogue)
	g.talk_button.hide()
	g.watch_button = g.hud_action(nearby_actions, "Смотреть тренировку [V]", g.toggle_npc_watch)
	g.watch_button.hide()
	var free_stack := VBoxContainer.new()
	free_stack.add_theme_constant_override("separation", 8)
	bottom.add_child(free_stack)
	g.free_controls = free_stack
	var training := g.hud_action_row(free_stack)
	g.station_button = g.hud_action(training, "К снаряду [E]", g.toggle_mount, true)
	g.station_button.hide()
	g.floor_button = g.hud_action(training, "Упражнения на полу [F]", g.start_floor, true)
	g.floor_button.tooltip_text = "Нужна ровная свободная площадка перед и позади спортсмена."
	g.rest_button = g.hud_action(training, "Отдых · бесплатно", g.rest)
	g.rest_button.tooltip_text = "Бесплатное восстановление. Повторное нажатие прерывает отдых."
	g.counter_button=g.hud_action(training,"Магазин [E]",g.toggle_mount,true)
	g.counter_button.hide()
	g.pose_controls=HBoxContainer.new()
	training.add_child(g.pose_controls)
	g.hud_action(g.pose_controls,"← Поза",func():g.posing.cycle(g,-1),true)
	g.hud_action(g.pose_controls,"Поза →",func():g.posing.cycle(g,1),true)
	g.pose_controls.hide()
	g.wardrobe_open_button = g.hud_action(training, "Шкафчик [E]", g.open_wardrobe, true)
	g.bag_summary=g.label(free_stack,"",17);g.bag_summary.add_theme_color_override("font_color",State.ClubUI.WATER)
	g.bag_summary.hide()
	g.recovery_actions=g.hud_action_row(free_stack)
	for id:String in State.Economy.STOCK_IDS:
		var b:=g.hud_action(g.recovery_actions,"",g.buy_recovery.bind(id))
		b.focus_mode=Control.FOCUS_ALL
		b.tooltip_text=State.CampusShop.item_description(id);g.bag_items[id]=b
	g.recovery_water_button=g.bag_items.drink;g.recovery_food_button=g.bag_items.meal
	g.recovery_shop_button=g.bag_items.massage;g.spark_button=g.bag_items.spark
	g.recovery_actions.hide()
	free_stack.add_child(HSeparator.new())
	var navigation := g.hud_action_row(free_stack)
	g.bag_button=g.hud_action(navigation,"Рюкзак",g.toggle_bag)
	g.bag_button.focus_mode=Control.FOCUS_ALL
	g.hud_action(navigation, "Дневник [J]", g.toggle_record_book)
	var profile_action:=g.hud_action(navigation, "Персонаж", g.open_character_menu)
	profile_action.tooltip_text="Профиль персонажа. Быстрая карта показателей: Tab."
	g.hud_action(navigation, "Меню [Esc]", g.open_pause_menu)
	g.build_wardrobe(root)
	if is_instance_valid(g.online_connection):
		g.online_label = g.label(bottom, "ОНЛАЙН • Подключение", 13)
	g.hud_top = g.hud_dock(root, Vector4(0.5,0,0.5,0), Vector4(-448,20,448,350), false)
	g.hud_top.add_theme_constant_override("separation",6)
	var tool_content := g.panel(g.hud_top, Vector4.ZERO, Vector4.ZERO)
	g.hud_tools = tool_content.get_parent() as Control
	FieldArt.vitals(g,tool_content)
	var wallet_row := HBoxContainer.new()
	g.workout_wallet_row=wallet_row
	tool_content.add_child(wallet_row)
	g.wallet_label=g.label(wallet_row,"",18)
	g.wallet_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	g.wallet_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	g.wallet_label.add_theme_color_override("font_color", State.ClubUI.TICKET)
	g.wallet_label.tooltip_text="Деньги: призы турниров и выступления на сцене позинга."
	g.contract_label=g.label(wallet_row,"",16)
	g.contract_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	g.contract_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	g.contract_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	g.contract_label.add_theme_color_override("font_color", Editorial.MUTED)
	g.wallet_history_label=g.label(tool_content,"",15)
	g.wallet_history_label.add_theme_color_override("font_color", Editorial.MUTED)
	g.tools_disclosure=g.hud_action(wallet_row,"Инструменты  +",g.toggle_field_tools)
	g.tools_disclosure.tooltip_text="Камера, звук, настройки и зеркало. Горячие клавиши работают и при свёрнутой панели."
	g.hud_visual_row = g.hud_action_row(tool_content)
	var dashboard_action:=g.hud_action(g.hud_visual_row,"Показатели [Tab]",func(): g.get("status_board").reveal())
	dashboard_action.name="DashboardShortcut"
	dashboard_action.tooltip_text="Карта мышц, силы и нагрузки. Доступна по Tab и во время подхода."
	g.camera_button = g.hud_action(g.hud_visual_row, "Камера [C]: Авто", g.cycle_camera)
	g.audio_button = g.hud_action(g.hud_visual_row, "Звук [M]: вкл.", g.toggle_audio)
	g.hud_action(g.hud_visual_row, "Сброс [R]", func(): g.yard.reset_camera())
	g.hud_action(g.hud_visual_row, "Настройки [F3]", g.toggle_visual_settings)
	g.hud_action(g.hud_visual_row, "Зеркало [F4]", g.toggle_physique_studio)
	g.training_header=HBoxContainer.new()
	g.training_header.add_theme_constant_override("separation",14)
	tool_content.add_child(g.training_header)
	var movement:=TrainingField.card(g.training_header,"movement")
	movement.get_parent().size_flags_stretch_ratio=1.65
	g.output_state=g.score_title(movement,"ПОДГОТОВКА")
	g.movement_name=g.label(movement,"",22)
	g.movement_name.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT
	FieldArt.heading(g.movement_name)
	g.output_state.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT
	g.output_state.add_theme_color_override("font_color",State.ClubUI.WATER)
	var result:=TrainingField.card(g.training_header,"result")
	result.get_parent().size_flags_stretch_ratio=1.05
	g.score_title(result,"РЕЗУЛЬТАТ")
	g.counter=g.label(result,"",27)
	FieldArt.heading(g.counter,Editorial.ACID)
	g.counter.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	var best:=TrainingField.card(g.training_header,"best")
	best.get_parent().size_flags_stretch_ratio=1.0
	g.score_title(best,"РЕКОРД")
	g.record_name=g.label(best,"",23)
	g.record_name.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	FieldArt.heading(g.record_name)
	var notice := g.panel(g.hud_top,Vector4.ZERO,Vector4.ZERO)
	g.record_popup=notice.get_parent() as Control
	g.record_popup.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var title := g.label(notice,"ЛИЧНЫЙ РЕКОРД",18)
	FieldArt.heading(title,Editorial.ACID)
	title.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	g.record_popup_text=g.label(notice,"",18)
	g.record_popup_text.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	g.record_popup.hide()
	g.record_sound=AudioStreamPlayer.new()
	g.record_sound.stream=g.make_record_chime()
	g.record_sound.volume_db=-15.0
	g.add_child(g.record_sound)
	g.record_book = State.RecordBook.new()
	root.add_child(g.record_book)
	if is_instance_valid(g.online_connection):
		g.online_connection.record_board_changed.connect(g.refresh_yard_board)
	# A separate higher canvas also works while combat hides the world HUD.
	var menu_layer:=CanvasLayer.new()
	menu_layer.layer=20
	g.add_child(menu_layer)
	var menu_root:=Control.new()
	menu_layer.add_child(menu_root)
	menu_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	menu_root.mouse_filter=Control.MOUSE_FILTER_IGNORE
	menu_root.theme=root.theme
	g.build_pause_menu(menu_root)
	g.build_visual_settings(menu_root)
	g.build_character_menu(menu_root)
	g.campus_shop=State.CampusShop.new()
	g.campus_shop.setup(g,menu_root)
	g.sport_meet.setup(g)
	g.competition_panel=State.MeetPanel.new();g.competition_panel.setup(g,menu_root)
	g.npc_info=State.NPCInfo.new()
	root.add_child(g.npc_info)
	var duel_box := g.panel(g.hud_top,Vector4.ZERO,Vector4.ZERO)
	g.duel_panel=duel_box.get_parent() as Control
	g.hud_top.move_child(g.duel_panel,1)
	g.duel_label=g.label(duel_box,"",18)
	g.duel_cancel=g.hud_action(duel_box,"Отменить соревнование",g.cancel_npc_duel)
	g.duel_panel.hide()
	var invitation_dock:=g.hud_dock(root,Vector4(1,0,1,0),Vector4(-410,134,-16,490),false)
	var invitation_box := g.panel(invitation_dock,Vector4.ZERO,Vector4.ZERO)
	g.invitation_panel=invitation_box.get_parent() as Control
	g.label(invitation_box,"ВЫЗОВ · 1×1",17).add_theme_color_override("font_color",State.ClubUI.TICKET)
	g.invitation_text=g.label(invitation_box,"",18)
	g.invitation_timer=g.label(invitation_box,"",16)
	var answers := HBoxContainer.new()
	invitation_box.add_child(answers)
	var yes := g.hud_action(answers,"Принять",g.answer_player_invitation.bind(true))
	var no := g.hud_action(answers,"Не сейчас",g.answer_player_invitation.bind(false))
	yes.tooltip_text="Принять приглашение спортсмена"
	no.tooltip_text="Отказаться от приглашения"
	g.invitation_panel.hide()
	g.npc_dialogue=State.NPCDialogue.new()
	root.add_child(g.npc_dialogue)
	g.npc_dialogue.duel_requested.connect(g.request_npc_duel)
	g.npc_dialogue.shared_requested.connect(g.request_npc_duel.bind(true))
	g.npc_dialogue.dialogue_closed.connect(g.end_player_conversation)
	for modal in [g.npc_dialogue,g.record_book,g.visual_settings,g.wardrobe_panel,g.pause_panel]:
		modal.visibility_changed.connect(g.sync_hud_visibility)
	for child in [g.record_book,g.character_panel]:
		child.visibility_changed.connect(g.restore_pause_parent.bind(child))
	g.get_viewport().size_changed.connect(g.apply_hud_text_scale,CONNECT_DEFERRED)
	g.apply_hud_text_scale()
