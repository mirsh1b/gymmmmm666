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
	var canvas:=g.get_viewport().get_visible_rect().size
	var bounds:=Vector2(minf(canvas.x,g.visual_settings.size.x),minf(canvas.y,g.visual_settings.size.y))
	var w:=maxf(1.,minf(870*unit,bounds.x-16*unit))
	var h:=maxf(1.,minf(570*unit,bounds.y-16*unit))
	fit_settings_frame(g,frame)
	frame.add_theme_stylebox_override("panel",S.ClubUI.plate(S.ClubUI.BOARD,S.ClubUI.LINE,roundi(8*unit),true))
	S.UI.scale_text(body,f)
	var tabs:=body.get_node("SettingsPages") as TabContainer
	tabs.get_tab_bar().add_theme_font_size_override("font_size",roundi(17*f))
	for child:Control in tabs.get_children():
		if child is ScrollContainer:
			child.follow_focus=true
			var list:=child.get_child(0) as VBoxContainer
			if list:list.add_theme_constant_override("separation",roundi(4*unit))

	# Graphics rows: reserve the actual longest localized choice, not a fixed
	# logical width which shrinks to 118 px on the 800px preset.
	preload("res://ui/editorial/settings_visual.gd").decorate(g,body,unit,float(S.PCSettings.HUD_TEXT[g.hud_text_index]),w)
	fit_graphic_rows(body,w-64.0*unit,unit)
	# After asynchronous Windows resize the root and its anchors can settle
	# on different frames. Bound actual frame geometry to the current
	# visible canvas, not a stale parent width captured earlier.
	if not frame.has_meta("settings_bound_wired"):
		frame.set_meta("settings_bound_wired",true)
		g.visual_settings.resized.connect(fit_settings_frame.bind(g,frame),CONNECT_DEFERRED)
		frame.resized.connect(fit_settings_frame.bind(g,frame),CONNECT_DEFERRED)
	fit_settings_frame.call_deferred(g,frame)

static func fit_settings_frame(g:S,frame:PanelContainer)->void:
	if not is_instance_valid(g) or not is_instance_valid(frame) or not is_instance_valid(g.visual_settings) or not g.visual_settings.visible:return
	var unit:=1./maxf(.25,g.get_viewport().get_stretch_transform().get_scale().y)
	var canvas:=g.get_viewport().get_visible_rect().size
	var bound:=Vector2(minf(canvas.x,g.visual_settings.size.x),minf(canvas.y,g.visual_settings.size.y))
	var desired:=Vector2(maxf(1.,minf(870.*unit,bound.x-16.*unit)),maxf(1.,minf(570.*unit,bound.y-16.*unit)))
	var minimum:=frame.get_combined_minimum_size()
	# Do not hide overflowing controls by clipping; actual minimums remain
	# authoritative and acceptance will reject an impossible layout.
	if minimum.x>desired.x+1. or minimum.y>desired.y+1.:return
	var pos:=(bound-desired)*.5
	if frame.anchor_left!=0. or frame.anchor_top!=0. or frame.anchor_right!=0. or frame.anchor_bottom!=0.:
		frame.set_anchors_preset(Control.PRESET_TOP_LEFT)
	if frame.position.distance_to(pos)>.5:frame.position=pos
	if frame.size.distance_to(desired)>.5:frame.size=desired

static func fit_graphic_rows(body:Control,available:float,unit:float)->void:
	for item in body.find_children("*","BoxContainer",true,false):
		if not item.has_meta("graphic_choice_row"):continue
		var row:=item as BoxContainer
		var caption:=row.get_child(0) as Label
		var choice:=row.get_child(1) as OptionButton
		var font:=choice.get_theme_font("font")
		var fs:=choice.get_theme_font_size("font_size")
		var needed:=0.0
		for i in choice.item_count:
			needed=maxf(needed,font.get_string_size(choice.get_item_text(i),HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x)
		needed+=choice.get_theme_stylebox("normal").get_minimum_size().x+choice.get_theme_constant("arrow_margin")+8.0*unit
		var arrow:=choice.get_theme_icon("arrow")
		if arrow!=null:needed+=arrow.get_width()
		var label_w:=caption.get_theme_font("font").get_string_size(caption.text,HORIZONTAL_ALIGNMENT_LEFT,-1,caption.get_theme_font_size("font_size")).x
		row.vertical=needed+label_w+12.0*unit>available
		row.add_theme_constant_override("separation",roundi((3.0 if row.vertical else 10.0)*unit))
		choice.custom_minimum_size.x=minf(ceilf(needed),available)
		choice.size_flags_horizontal=Control.SIZE_EXPAND_FILL
