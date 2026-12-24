extends RefCounted
## Only the inventory presentation. Contents, purchases and consumption remain with the simulation.
const S=preload("res://core/session_state.gd")
static func apply(g:S)->void:
	if not is_instance_valid(g.bag_summary) or not is_instance_valid(g.hud_root):return
	var px:=maxf(.25,g.get_viewport().get_stretch_transform().get_scale().y)
	var f:=maxf(1.0,.84/px)*float(S.PCSettings.HUD_TEXT[g.hud_text_index])
	var inventory:bool=g.bag_open and not g.mounted
	if g.bag_summary.get_theme_font_size("font_size")!=roundi(17*f):S.UI.scale_text(g.bag_summary,f)
	var nav:=g.bag_button.get_parent() as Control
	if nav!=null:
		if g.bag_button.get_theme_font_size("font_size")!=roundi(17*f):S.UI.scale_text(nav,f)
		for b in nav.get_children():
			if b is BaseButton and not is_equal_approx(b.custom_minimum_size.y,29/px):b.custom_minimum_size.y=29/px
	g.floor_button.get_parent().visible=not inventory
	if not g.mounted and g.message.begins_with("WASD / левый стик"):g.status.visible=not inventory
	if inventory:
		if g.message.begins_with("WASD / левый стик"):g.status.hide()
		if g.recovery_actions.get_child(0).get_theme_font_size("font_size")!=roundi(17*f):S.UI.scale_text(g.recovery_actions,f)
