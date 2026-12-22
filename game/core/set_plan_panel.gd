extends VBoxContainer
## Prep options use the existing set physics; latching holds effort, NOT repetitions.
const Plan=preload("res://core/set_plan.gd")
var session:Node
var model:Plan
var disclosure:Button
var options:VBoxContainer
var pace:OptionButton
var clock_row:HBoxContainer
var duration:SpinBox
var automatic:CheckButton
var latch:Button
var extend_hold:Button

func setup(g:Node, controls:Control) -> void:
	session=g
	model=g.set_plan
	disclosure=g.hud_action(self,"План подхода",toggle_settings)
	options=VBoxContainer.new()
	add_child(options)
	pace=OptionButton.new()
	pace.accessibility_name="Темп повторения"
	pace.tooltip_text="Предел скорости полных фаз, а не бонус к силе. По умолчанию движение свободное."
	for caption in Plan.TEMPO_NAMES:pace.add_item(caption)
	options.add_child(pace)
	pace.item_selected.connect(select_pace)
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

func editing_options()->bool:
	return is_visible_in_tree() and options.visible and (duration.get_line_edit().has_focus() or pace.get_popup().visible)

func toggle_settings() -> void:
	options.visible=not options.visible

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
	disclosure.text="План подхода · "+(("%d с" % model.hold_goal) if is_hold and model.hold_goal>0 else ("без таймера" if is_hold else (Plan.TEMPO_NAMES[model.tempo] if allowed else "свободный")))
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
