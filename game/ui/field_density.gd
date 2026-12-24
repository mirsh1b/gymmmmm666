extends RefCounted
## Compact projection of existing HUD values. Never modifies scoring, input or workout state.
const S=preload("res://core/session_state.gd")
static func apply(g:S)->void:
	var training:=g.mounted and g.active
	var px:=maxf(.25,g.get_viewport().get_stretch_transform().get_scale().y)
	var physical:=maxf(1.0,.84/px)*float(S.PCSettings.HUD_TEXT[g.hud_text_index])
	for cue in [g.motion_label,g.hint,g.reserve_title,g.fatigue_title]:
		if is_instance_valid(cue) and not is_equal_approx(cue.get_theme_font_size("font_size"),roundf(16.0*physical)):
			S.UI.scale_text(cue,physical)
	var walking_hint:=g.message.begins_with("WASD / левый стик")
	g.status.visible=not ((g.mounted or g.bag_open) and walking_hint) and not g.message.is_empty()
	if walking_hint and not g.mounted:
		g.status.text="WASD / стик: ходьба · Shift: бег · F2: осмотр"
		g.status.tooltip_text=g.message
	else:g.status.tooltip_text=""
	if g.mounted and not training and not g.failed and not g.dismounting and g.mount_blend>=1.0:
		# The actual entry animation has already completed. Do not retain its transient banner.
		if g.message=="Занимаешь исходное положение.":g.status.hide()
		if g.control_cooldown<=0:g.recovery_label.hide()
		if g.exercise!=9:g.effort_button.text="Начать [Пробел]"
	if not training:return
	if g.message=="Подход начат":g.status.hide()

	var help_button:=g.active_set_actions.get_node_or_null("FieldHelp") as Button
	if help_button==null:return
	var essential:=g.exercise==9 or S.Balance.has_transfer(g.exercise) or (S.SetPlan.timed(g) and g.set_plan.hold_goal>0)
	# Keep all live prompts, transfer cues, warnings and timer goals. Static instructions are one press away.
	var need_hint:=essential or help_button.button_pressed or (g.reps==0 and g.credited_hold<=0)
	g.hint.visible=g.hint.visible and need_hint
	if not g.hint.text.is_empty():help_button.tooltip_text=g.hint.text
	if g.recovery_label.visible and g.control_cooldown<=0:
		g.recovery_label.visible=help_button.button_pressed
	var toggle:Button=g.set_plan_panel.latch
	toggle.text="Отпустить" if g.set_plan.latched else "Фиксировать"
	toggle.accessibility_name="Отпустить усилие" if g.set_plan.latched else "Удерживать усилие без нажатого пробела"
	if g.record_name.text=="Нет записи":
		g.record_name.text="—"
		g.record_name.tooltip_text="Личный рекорд ещё не установлен."
	else:g.record_name.tooltip_text="Личный рекорд до этого подхода."
