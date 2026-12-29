extends RefCounted
## Pure presentation for the real local settings and all in-game F3 tabs.
const E=preload("res://ui/editorial/editorial_ui.gd")
const BRONZE=Color("#d6b77a")
const DARK=Color("#121316")
const PANEL=Color("#1c1e21")
const LINE=Color("#4d4a44")

static func face(label:Label,points:float,u:float,pref:float,color:Color=E.PAPER,bold:=false)->void:
	label.add_theme_font_override("font",E.FONT_BOLD if bold else E.FONT_BODY)
	label.add_theme_font_size_override("font_size",roundi(points*u*pref))
	label.add_theme_color_override("font_color",color)

static func option(choice:OptionButton,u:float,pref:float)->void:
	var size:=roundi(15.*u*pref)
	choice.add_theme_font_override("font",E.FONT_BODY)
	choice.add_theme_font_size_override("font_size",size)
	choice.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	choice.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	for state:String in ["normal","hover","pressed","disabled"]:
		var bg:=DARK if state in ["normal","disabled"] else Color("#303135")
		var edge:=LINE if state in ["normal","disabled"] else BRONZE
		var b:=E.plate(bg,edge,u,0.)
		b.content_margin_left=8.*u;b.content_margin_right=8.*u
		b.content_margin_top=4.*u;b.content_margin_bottom=4.*u
		choice.add_theme_stylebox_override(state,b)
	var f:=E.plate(Color(0,0,0,0),BRONZE,u,0.)
	f.draw_center=false;f.set_border_width_all(maxi(2,roundi(2.*u)));choice.add_theme_stylebox_override("focus",f)
	for state:String in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
		choice.add_theme_color_override(state,E.PAPER)
	choice.add_theme_color_override("font_disabled_color",Color("#a3a29d"))
	choice.add_theme_constant_override("arrow_margin",roundi(8.*u))
	choice.custom_minimum_size.y=maxf(31.*u,ceilf(27.*u*pref))
	var popup:=choice.get_popup()
	popup.add_theme_font_override("font",E.FONT_BODY)
	popup.add_theme_font_size_override("font_size",size)
	popup.add_theme_stylebox_override("panel",E.plate(DARK,LINE,u,5.))
	popup.add_theme_stylebox_override("hover",E.plate(Color("#303135"),BRONZE,u,3.))
	popup.add_theme_color_override("font_color",E.PAPER)
	popup.add_theme_color_override("font_hover_color",E.PAPER)
	popup.add_theme_constant_override("v_separation",roundi(6.*u))

static func tabs(t:TabContainer,u:float,pref:float)->void:
	t.add_theme_stylebox_override("panel",E.plate(DARK,LINE,u,8.))
	var tab:=t.get_tab_bar()
	# Godot TabContainer propagates its own styles to its private TabBar on
	# theme changes. Set BOTH sources, so actual Windows raster stays readable.
	for c:Control in [t,tab]:
		c.add_theme_font_override("font",E.FONT_BOLD)
		c.add_theme_font_size_override("font_size",roundi(14.*u*pref))
	for state:String in ["tab_selected","tab_unselected","tab_hovered","tab_disabled"]:
		var selected:=state=="tab_selected"
		var b:=E.plate(BRONZE if selected else PANEL,BRONZE if selected else LINE,u,0.)
		b.content_margin_left=7.*u;b.content_margin_right=7.*u
		b.content_margin_top=8.*u;b.content_margin_bottom=8.*u
		t.add_theme_stylebox_override(state,b);tab.add_theme_stylebox_override(state,b)
	for c:Control in [t,tab]:
		c.add_theme_color_override("font_selected_color",DARK)
		c.add_theme_color_override("font_unselected_color",E.PAPER)
		c.add_theme_color_override("font_hovered_color",BRONZE)
		c.add_theme_color_override("font_disabled_color",E.MUTED)

static func decorate(g:Node,body:VBoxContainer,u:float,pref:float,viewport_width:float)->void:
	var frame:=body.get_parent() as PanelContainer
	frame.add_theme_stylebox_override("panel",E.plate(DARK,BRONZE,u,9.,true))
	var pages:=body.get_node("SettingsPages") as TabContainer
	tabs(pages,u,pref)
	var title:=body.get_child(0) as Label
	face(title,24.,u,pref,E.PAPER,true)
	var close:=body.get_child(-1) as Button
	E.mark_button(close,"primary","back");E.fit_button(close,u,pref)
	for child in pages.get_children():
		if not child is ScrollContainer:continue
		var v:=child.get_child(0) as VBoxContainer
		if v==null:continue
		var heading:=v.get_child(0) as Label
		face(heading,16.,u,pref,BRONZE,true)
		# The shared PC panel has its own real heading, so keep its compact viewport useful.
		heading.visible=not (is_instance_valid(g.pc_panel) and v.is_ancestor_of(g.pc_panel))
		for c in v.find_children("*","OptionButton",true,false):
			if is_instance_valid(g.pc_panel) and g.pc_panel.is_ancestor_of(c):continue
			option(c,u,pref)
		for l in v.find_children("*","Label",true,false):
			if l==heading or (is_instance_valid(g.pc_panel) and g.pc_panel.is_ancestor_of(l)):continue
			l.add_theme_font_override("font",E.FONT_BODY)
			l.add_theme_color_override("font_color",E.PAPER)
	if is_instance_valid(g.pc_panel):g.pc_panel.set_layout_width_limit(maxf(1.,viewport_width-64.*u))
