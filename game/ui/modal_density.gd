extends RefCounted
## Physical-pixel layouts for two independent modal panels. No gameplay or settings values are changed.
const S=preload("res://core/session_state.gd")
static func pause(g:S)->void:
	var body:=g.pause_panel.find_child("PauseContent",true,false) as VBoxContainer
	if body==null:return
	var frame:=body.get_parent() as PanelContainer
	var px:=maxf(.25,g.get_viewport().get_stretch_transform().get_scale().y)
	var unit:=1.0/px
	var f:=unit*float(S.PCSettings.HUD_TEXT[g.hud_text_index])
	var width:=minf(g.pause_panel.size.x-16*unit,(420.0+42.0*float(S.PCSettings.HUD_TEXT[g.hud_text_index]))*unit)
	frame.custom_minimum_size.x=width
	frame.add_theme_stylebox_override("panel",S.ClubUI.plate(S.ClubUI.BOARD,S.ClubUI.LINE,roundi(9*unit),true))
	g.pause_exit_text.custom_minimum_size.x=width-24*unit;g.pause_notice.custom_minimum_size.x=width-24*unit
	body.add_theme_constant_override("separation",roundi(4*unit));g.pause_actions.add_theme_constant_override("separation",roundi(3*unit))
	S.UI.scale_text(body,.85*f)
	for b:BaseButton in body.find_children("*","BaseButton",true,false):
		b.custom_minimum_size.y=(35 if b==g.pause_resume else 30)*unit
	frame.reset_size()
static func settings(g:S)->void:
	var body:=g.visual_settings.find_child("SettingsContent",true,false) as VBoxContainer
	if body==null:return
	var frame:=body.get_parent() as PanelContainer
	var px:=maxf(.25,g.get_viewport().get_stretch_transform().get_scale().y)
	var unit:=1.0/px
	var f:=.86*unit*float(S.PCSettings.HUD_TEXT[g.hud_text_index])
	var w:=minf(870*unit,g.visual_settings.size.x-16*unit);var h:=minf(570*unit,g.visual_settings.size.y-16*unit)
	frame.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	frame.offset_left=-w*.5;frame.offset_right=w*.5;frame.offset_top=-h*.5;frame.offset_bottom=h*.5
	frame.add_theme_stylebox_override("panel",S.ClubUI.plate(S.ClubUI.BOARD,S.ClubUI.LINE,roundi(8*unit),true))
	S.UI.scale_text(body,f)
	var tabs:=body.get_node("SettingsPages") as TabContainer
	tabs.get_tab_bar().add_theme_font_size_override("font_size",roundi(17*f))
	for child:Control in tabs.get_children():
		if child is ScrollContainer:
			child.follow_focus=true
			var list:=child.get_child(0) as VBoxContainer
			if list:list.add_theme_constant_override("separation",roundi(4*unit))
