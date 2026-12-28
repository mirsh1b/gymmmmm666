extends RefCounted
## Compact projection of existing HUD values. Never modifies scoring, input or workout state.
const S=preload("res://core/session_state.gd")
# At 800px with large letters the pull-up name, unit and result title used to
# split into two lines each and cover the exercise instructions. Use the empty
# strip beside the scores; never shrink text, hide coaching, or move actions.
static func fit_bar_score_width(g:S)->void:
	if not is_instance_valid(g.hud_top) or not is_instance_valid(g.hud_root):return
	var dock:=g.hud_top
	if not dock.has_meta(&"bar_score_base_half"):dock.set_meta(&"bar_score_base_half",dock.offset_right)
	var normal:=float(dock.get_meta(&"bar_score_base_half"))
	var half:=normal
	# The shared dock also contains record and duel notices. HUD visibility is
	# synchronized later in refresh_hud; honor the pending notice immediately
	# as well as an already visible one. Nothing else in the stack should move.
	var bar_only:=g.mounted and g.station==0
	if bar_only:
		bar_only=g.record_popup_time<=0.0 and is_instance_valid(g.npc_crowd) and g.npc_crowd.duel.is_empty() and not g.duel_panel.visible and not g.record_popup.visible
	if bar_only:
		var px:=maxf(.25,g.get_viewport().get_stretch_transform().get_scale().y)
		var pref:=float(S.PCSettings.HUD_TEXT[g.hud_text_index])
		if px*normal*2.0<330.0 and pref>=1.25:
			# Central and side areas share a canvas: leave at least 12 units
			# between this strip and either sidebar, including after resize.
			var center:=g.hud_root.get_global_rect().get_center().x
			var free_half:=minf(center-g.left_panel.get_global_rect().end.x,g.readiness_panel.get_global_rect().position.x-center)-12.0
			half=clampf(free_half,normal,normal*1.25)
	if not is_equal_approx(dock.offset_left,-half) or not is_equal_approx(dock.offset_right,half):
		dock.offset_left=-half
		dock.offset_right=half

static func apply(g:S)->void:
	fit_bar_score_width(g)
	var training:=g.mounted and g.active
	var px:=maxf(.25,g.get_viewport().get_stretch_transform().get_scale().y)
	fit_walking_text(g,px)
	preload("res://ui/editorial/field_hud.gd").fit(g,px,float(S.PCSettings.HUD_TEXT[g.hud_text_index]))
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


# Only the already existing walking cues, wallet and unfolded tool buttons.
# Do not change mounted HUD sizing, bag, controls, timers, exercise state or navigation.
static func fit_walking_text(g:S,px:float)->void:
	var pref:=float(S.PCSettings.HUD_TEXT[g.hud_text_index])
	var items:Array=[g.floor_button,g.rest_button,g.station_button,g.counter_button,g.wardrobe_open_button,g.wallet_label,g.contract_label,g.tools_disclosure]
	if is_instance_valid(g.hud_visual_row):
		items.append_array(g.hud_visual_row.get_children())
	for item in items:
		if not is_instance_valid(item) or not item is Control:continue
		var c:=item as Control
		if not (c is Label or c is BaseButton):continue
		var base:=float(c.get_meta(S.UI.FONT_BASE_META,c.get_theme_font_size("font_size")))
		var factor:=pref
		if not g.mounted:factor*=maxf(1.0,12.5/maxf(1.0,base*px))
		if c.get_theme_font_size("font_size")!=maxi(10,roundi(base*factor)):
			S.UI.scale_text(c,factor)
	# At narrow 800px the wallet and tools already need most of the row.
	# Wrap the existing contract caption to its own line instead of forcing
	# 13 one-word/glyph lines between the two controls. This also keeps
	# the now-persistent vital strip separate from preparation cues.
	# Restore original parents exactly during active training or when
	# the caption fits horizontally.
	if not is_instance_valid(g.workout_wallet_row) or not is_instance_valid(g.contract_label):return
	var row:=g.workout_wallet_row
	var outer:=row.get_parent() as VBoxContainer
	if outer==null:return
	var caption:=g.contract_label
	# Multiline guidance owns a full-width row even on the first frame,
	# before the containing panel has had a chance to lay out.
	if not g.mounted and caption.text.contains("\n"):
		if caption.get_parent()==row:
			caption.reparent(outer,false)
			outer.move_child(caption,row.get_index()+1)
		return
	if outer.size.x<=0:return
	var need:=g.wallet_label.get_combined_minimum_size().x+g.tools_disclosure.get_combined_minimum_size().x
	var widest_line:=0.0
	for line in caption.text.split("\n"):
		widest_line=maxf(widest_line,caption.get_theme_font("font").get_string_size(line,HORIZONTAL_ALIGNMENT_LEFT,-1,caption.get_theme_font_size("font_size")).x)
	need+=widest_line+2.0*row.get_theme_constant("separation")
	var separate:=not (g.mounted and g.active) and need>outer.size.x
	if separate and caption.get_parent()==row:
		caption.reparent(outer,false)
		outer.move_child(caption,row.get_index()+1)
	elif not separate and caption.get_parent()==outer:
		caption.reparent(row,false)
		row.move_child(caption,1)
