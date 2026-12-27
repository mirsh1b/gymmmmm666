extends VBoxContainer
## Prep options use the existing set physics; latching holds effort, NOT repetitions.
const Plan=preload("res://core/set_plan.gd")
var session:Node
var model:Plan
var disclosure:Button
var options:VBoxContainer
var pace:OptionButton
var explosive_label:Label
var explosive_slider:HSlider
var explosive_note:Label
var clock_row:HBoxContainer
var duration:SpinBox
var automatic:CheckButton
var latch:Button
var extend_hold:Button

func setup(g:Node, controls:Control) -> void:
	session=g
	model=g.set_plan
	disclosure=g.hud_action(self,"План подхода",toggle_settings)
	disclosure.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	options=VBoxContainer.new()
	add_child(options)
	pace=OptionButton.new()
	pace.accessibility_name="Темп повторения"
	pace.tooltip_text="Предел скорости полных фаз, а не бонус к силе. По умолчанию движение свободное."
	for caption in Plan.TEMPO_NAMES:pace.add_item(caption)
	options.add_child(pace)
	pace.item_selected.connect(select_pace)
	explosive_label=g.label(options,"Взрывное усилие · 50%",16)
	explosive_slider=HSlider.new()
	explosive_slider.min_value=0.;explosive_slider.max_value=100.;explosive_slider.step=1.;explosive_slider.value=50.
	explosive_slider.custom_minimum_size.y=42.;explosive_slider.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	explosive_slider.focus_mode=Control.FOCUS_ALL
	explosive_slider.accessibility_name="Взрывное усилие на следующем подходе, проценты"
	explosive_slider.tooltip_text="0 — контролируемое; 50 — обычное; 100 — максимальное намерение. Сила и хват всё равно ограничивают движение. Стрелки меняют значение; Enter или Esc — выйти из выбора."
	options.add_child(explosive_slider)
	explosive_slider.value_changed.connect(change_explosive)
	explosive_slider.focus_exited.connect(func():
		if not session.active:model.release_input(Input.is_physical_key_pressed(KEY_SPACE)))
	explosive_note=g.label(options,"0 — спокойнее  ·  50 — обычно  ·  100 — максимум",14)
	clock_row=HBoxContainer.new()
	options.add_child(clock_row)
	g.label(clock_row,"Цель удержания",16)
	duration=SpinBox.new();duration.min_value=0;duration.max_value=Plan.HOLD_LIMIT;duration.step=1;duration.suffix="с"
	duration.accessibility_name="Целевое удержание в секундах; ноль без цели"
	clock_row.add_child(duration);duration.value_changed.connect(change_goal)
	duration.tooltip_text="Цель по засчитанному удержанию. Enter заканчивает ввод; ноль убирает цель."
	duration.get_line_edit().text_submitted.connect(func(_value:String):duration.get_line_edit().release_focus())
	automatic=CheckButton.new();automatic.text="Завершить по цели"
	automatic.tooltip_text="Без галочки можно держать дальше. В соревновании завершение всегда вручную."
	options.add_child(automatic);automatic.toggled.connect(change_auto)
	var help:Label=g.label(options,"Вес задаётся выше на снаряде до старта: кнопки +/−, диски или клавиши Num+/Num−.",15)
	help.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	options.hide()
	latch=g.hud_action(controls,"Включить усилие",toggle_effort)
	latch.toggle_mode=true
	latch.tooltip_text="Щелчок заменяет удержание пробела; второй щелчок отпускает усилие. Повторов автоматически нет."
	extend_hold=g.hud_action(controls,"+5 с к цели",extend_goal)
	refresh()

func explosive_editing()->bool:
	return is_visible_in_tree() and options.visible and is_instance_valid(explosive_slider) and explosive_slider.has_focus()

func editing_options()->bool:
	return is_visible_in_tree() and options.visible and (duration.get_line_edit().has_focus() or pace.get_popup().visible or explosive_editing())

func finish_explosive_edit()->void:
	if is_instance_valid(explosive_slider) and explosive_slider.has_focus():explosive_slider.release_focus()
	model.release_input(Input.is_physical_key_pressed(KEY_SPACE))

func toggle_settings() -> void:
	if options.visible and explosive_editing():finish_explosive_edit()
	options.visible=not options.visible

func can_select_explosive()->bool:
	return session.session_ready and session.mounted and not session.returning_to_menu and not session.active and not session.failed and not session.dismounting and session.mount_blend>=1.0 and not session.modal_ui_open() and not Plan.scored_attempt(session) and Plan.supports_explosive(int(session.exercise))

func change_explosive(value:float)->void:
	if can_select_explosive():model.set_explosive(roundi(value))
	refresh()

func select_pace(index:int) -> void:
	model.tempo=clampi(index,0,Plan.TEMPOS.size()-1)

func change_goal(value:float) -> void:
	model.hold_goal=clampi(roundi(value),0,Plan.HOLD_LIMIT)
	refresh()

func change_auto(value:bool) -> void:model.auto_finish=value

func toggle_effort() -> void:
	if not session.session_ready or session.returning_to_menu or not session.mounted or session.dismounting or session.mount_blend<1.0 or session.failed or session.modal_ui_open():return
	model.latched=not model.latched
	# This is a new, explicit button action even if the previous set was ended by a hold target.
	if model.latched:model.wait_release=false
	refresh()

func extend_goal() -> void:
	if not session.active or session.failed or not Plan.timed(session):return
	model.extend_goal();duration.set_value_no_signal(model.hold_goal);refresh()

func refresh() -> void:
	if not is_instance_valid(latch):return
	var is_hold:=Plan.timed(session)
	var allowed:=Plan.supports_pace(int(session.exercise)) and not is_hold
	pace.disabled=not allowed
	clock_row.visible=is_hold
	automatic.visible=is_hold
	automatic.disabled=model.hold_goal==0 or Plan.scored_attempt(session)
	var explosive_available:=Plan.supports_explosive(int(session.exercise))
	var scored:=Plan.scored_attempt(session)
	var actual:=model.active_explosive_percent if model.active_explosive_percent>=0 else (50 if scored else model.explosive_percent)
	var entry_only:=int(session.exercise) in Plan.Balance.STATICS
	explosive_label.text=("Взрывной вход · %d%%"%actual if entry_only else "Взрывное усилие · %d%%"%actual) if explosive_available else "Вис · взрывное усилие не применяется"
	explosive_note.text="Соревнования: обычное усилие 50%." if scored else ("Только вход в стойку; время удержания не меняется." if entry_only else "0 — спокойно · 50 — обычно · 100 — максимум")
	explosive_slider.visible=explosive_available
	explosive_note.visible=explosive_available
	explosive_slider.set_value_no_signal(actual)
	var can_edit:=can_select_explosive()
	explosive_slider.editable=can_edit
	explosive_slider.focus_mode=FOCUS_ALL if can_edit else FOCUS_NONE
	var pace_caption:=["свободно","2/2 с","подъём / 3 с"]
	var summary:=("%d с"%model.hold_goal if model.hold_goal>0 else "без таймера") if is_hold else (str(pace_caption[model.tempo]) if allowed else "свободно")
	disclosure.text="План · %s%d%% · %s"%["вход " if entry_only else "",actual,summary] if explosive_available else "План подхода · "+summary
	# The standard left preparation dock is a ScrollContainer. Keep the
	# newly added control and its number physically readable at small window
	# sizes without shrinking the user's selected HUD scale.
	if is_inside_tree():
		var px:=maxf(.25,get_viewport().get_stretch_transform().get_scale().y)
		var factor:float=session.PCSettings.HUD_TEXT[session.hud_text_index]
		explosive_label.add_theme_font_size_override("font_size",maxi(roundi(16.*factor),ceili(14./px)))
		explosive_note.add_theme_font_size_override("font_size",maxi(roundi(14.*factor),ceili(13./px)))
		explosive_slider.custom_minimum_size.y=maxf(42.,24./px)
		disclosure.add_theme_font_size_override("font_size",maxi(roundi(17.*factor),ceili(13./px)))
	disclosure.tooltip_text=disclosure.text
	latch.set_pressed_no_signal(model.latched)
	latch.text="Отпустить усилие" if model.latched else ("Продолжать с усилием" if session.active else "Начать с усилием")
	latch.disabled=session.dismounting or session.mount_blend<1.0 or session.failed or session.hang_wait_release
	extend_hold.visible=is_hold and session.active and not session.failed and model.hold_goal>0 and model.hold_goal<Plan.HOLD_LIMIT

static func adjust_load(g:Node, dir:int) -> bool:
	if dir not in [-1,1] or not g.mounted or g.active or g.dismounting or g.modal_ui_open():return false
	var item:Button=g.plus if dir==1 else g.minus
	if not is_instance_valid(item) or not item.is_visible_in_tree() or item.disabled:return false
	g.change_weight(dir)
	return true
