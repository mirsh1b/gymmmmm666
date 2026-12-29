extends RefCounted
## Stadium-style live field console. Pixel-budgeted typography and semantic
## cards across walking, station setup, and timed/rep efforts, not a reskin
## of a screenshot. All existing Controls, callbacks and measurements remain.
const E=preload("res://ui/editorial/editorial_ui.gd")
const S=preload("res://core/session_state.gd")
const GOLD=Color("#d9b677")
const SURFACE=Color("#181a20")
const SELECTED=Color("#353c24")
const WARN=Color("#ffc194")
const COOL=Color("#a8d1d1")
const STYLE_KEY=&"dvor_field_style_v2"
const SIZE_KEY=&"dvor_field_geometry_v2"

static func card(parent:Control, role:String)->VBoxContainer:
	var p:=PanelContainer.new()
	p.name="FieldCard_"+role
	p.set_meta(&"dvor_field_card",role)
	p.mouse_filter=Control.MOUSE_FILTER_IGNORE
	parent.add_child(p)
	p.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var v:=VBoxContainer.new()
	v.mouse_filter=Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation",2)
	p.add_child(v)
	return v

static func section(parent:Control, message:String)->Label:
	var l:=Label.new()
	l.text=message;l.name="FieldSection";l.set_meta(&"dvor_section",true)
	l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	l.mouse_filter=Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l

static func geometry(g:S,px:float)->void:
	var root:=g.hud_root
	if not is_instance_valid(root):return
	var viewport:=root.size*px
	if viewport.x<200.0:return
	var key:="%s/%s/%s/%s"%[roundi(viewport.x),roundi(viewport.y),roundi(px*1000),g.mounted]
	if root.get_meta(SIZE_KEY,"")==key:return
	root.set_meta(SIZE_KEY,key)
	var margin:=clampf(viewport.x*.012,7.0,15.0)
	var gutter:=clampf(viewport.x*.011,7.0,14.0)
	# Symmetric lanes reserve the same x-range for the actual score and
	# commands. The sidebars may be tall, but cannot cover those controls.
	var side:=clampf(viewport.x*(.208 if viewport.x<1100. else .225),158.0,358.0)
	var center:=minf(940.0,maxf(280.0,viewport.x-(side+margin+gutter)*2.0))
	if not g.mounted:center=minf(870.0,maxf(center,viewport.x*.60))
	var left:=g.left_panel
	left.offset_left=margin/px
	left.offset_right=(margin+side)/px
	left.offset_top=margin/px
	var right:=g.readiness_panel.get_parent() as Control
	right.offset_right=-margin/px
	right.offset_left=-(margin+side)/px
	right.offset_top=margin/px
	right.offset_bottom=root.size.y-margin/px
	for dock:Control in [g.hud_top,g.bottom_panel.get_parent()]:
		dock.offset_left=-center*.5/px
		dock.offset_right=center*.5/px
	g.hud_top.offset_top=margin/px
	var bottom:=g.bottom_panel.get_parent() as Control
	bottom.offset_bottom=-margin/px
	# Existing nearby NPC panel stays within its own walking lane.
	var contact:=g.contact_panel.get_parent() as Control
	contact.offset_left=margin/px
	contact.offset_right=(margin+side*.78)/px
	contact.offset_bottom=-margin/px

static func text(l:Label,pt:float,px:float,pref:float,font:Font,color:Color)->void:
	l.add_theme_font_override("font",font)
	l.add_theme_font_size_override("font_size",maxi(10,roundi(pt*pref/px)))
	l.add_theme_color_override("font_color",color)

static func box(fill:Color,line:Color,px:float,pad:float,accent:=false)->StyleBoxFlat:
	var style:=E.plate(fill,line,1./px,pad)
	style.set_corner_radius_all(roundi(5./px))
	if accent:style.border_width_top=maxi(2,roundi(2./px))
	return style

static func bound_scroll(scroll:ScrollContainer, id:String)->void:
	scroll.name=id
	# SHOW_NEVER keeps the logical child minimum from expanding the
	# dock. Wrapping below means horizontal scrolling is never necessary.
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_SHOW_NEVER
	scroll.vertical_scroll_mode=ScrollContainer.SCROLL_MODE_AUTO
	scroll.clip_contents=true
	scroll.follow_focus=true

static func fit_side(g:S,panel:Control,content:Control)->void:
	if not is_instance_valid(panel) or not is_instance_valid(content) or not panel.visible:return
	var shell:=panel.get_child(0) as VBoxContainer
	var scroll:=content.get_parent() as ScrollContainer
	var fixed:=panel.get_theme_stylebox("panel").get_minimum_size().y
	var shown:=0
	for c in shell.get_children():
		if c is Control and c.visible:
			shown+=1
			if c!=scroll:fixed+=c.get_combined_minimum_size().y
	fixed+=maxi(0,shown-1)*shell.get_theme_constant("separation")
	var dock:=panel.get_parent() as VBoxContainer
	var maximum:=g.hud_root.size.y-2.*panel.offset_top
	if dock!=null:
		maximum=g.hud_root.size.y-2.*dock.offset_top
		for other in dock.get_children():
			if other is Control and other.visible and other!=panel:
				maximum-=other.get_combined_minimum_size().y+dock.get_theme_constant("separation")
	var needed:=minf(maxf(fixed+24.,maximum),fixed+content.get_combined_minimum_size().y+2.)
	if dock!=null:
		if not is_equal_approx(panel.custom_minimum_size.y,needed):panel.custom_minimum_size.y=needed
	elif not is_equal_approx(panel.offset_bottom,panel.offset_top+needed):panel.offset_bottom=panel.offset_top+needed
	if scroll.scroll_horizontal!=0:scroll.scroll_horizontal=0

static func page_scroll(scroll:ScrollContainer,direction:int)->void:
	var bar:=scroll.get_v_scroll_bar()
	scroll.scroll_vertical=roundi(clampf(float(scroll.scroll_vertical)+direction*maxf(28.,bar.page*.68),0.,maxf(0.,bar.max_value-bar.page)))

static func scroll_actions(scroll:ScrollContainer,up:Button,down:Button,page:Label)->void:
	var bar:=scroll.get_v_scroll_bar()
	var span:=maxf(0.,bar.max_value-bar.page)
	up.disabled=bar.value<1.
	down.disabled=bar.value>=span-1.
	page.text="%d%%"%roundi(100.*bar.value/span) if span>1. else "СПИСОК"

static func settle_side(g:S)->void:
	for entry in [[g.left_panel,"FieldStationScroll"],[g.readiness_panel,"FieldReadinessScroll"]]:
		var panel:Control=entry[0]
		var scroll:=panel.find_child(entry[1],true,false) as ScrollContainer
		if not is_instance_valid(scroll):continue
		fit_side(g,panel,scroll.get_child(0) as Control)
	# Reset to initial top only on a real visibility/station transition.
	# In an open menu, wheel/buttons/keyboard remain authoritative.
	var key:="%s/%s/%s/%s"%[g.station_id,g.station,g.mounted,g.active]
	if g.left_panel.get_meta(&"dvor_station_scroll_key","")!=key:
		g.left_panel.set_meta(&"dvor_station_scroll_key",key)
		var left_scroll:=g.left_panel.find_child("FieldStationScroll",true,false) as ScrollContainer
		if is_instance_valid(left_scroll):left_scroll.set_deferred("scroll_vertical",0)
		var right_scroll:=g.readiness_panel.find_child("FieldReadinessScroll",true,false) as ScrollContainer
		if is_instance_valid(right_scroll):right_scroll.set_deferred("scroll_vertical",0)

static func button(b:Button,px:float,pref:float,compact:bool,side:bool)->void:
	# Pixel-based primary/secondary control targets; no signal or focus change.
	var primary:=b.theme_type_variation==&"DvorPrimary"
	var selected:=b.theme_type_variation==&"DvorSelection"
	var tone:=E.ACID if primary else E.PAPER
	var bg:=Color("#333b25") if primary else Color("#262932")
	var line:=Color("#879446") if primary else Color("#464b55")
	if selected:bg=SELECTED;line=E.ACID;tone=E.ACID
	b.add_theme_font_override("font",E.FONT_BOLD)
	b.add_theme_font_size_override("font_size",maxi(10,roundi((11.8 if side and compact else (12.5 if compact else 13.4))*pref/px)))
	for state:String in ["normal","hover","pressed","disabled"]:
		var fill:=bg if state=="normal" else (Color("#3a4144") if state=="hover" else Color("#515d33"))
		var edge:=line if state=="normal" else GOLD
		if state=="disabled":
			fill=SELECTED if selected else Color("#22252b");edge=E.ACID if selected else Color("#373b44")
		var st:=box(fill,edge,px,0.)
		st.content_margin_left=4.5/px;st.content_margin_right=4.5/px
		st.content_margin_top=3.0/px;st.content_margin_bottom=3.0/px
		b.add_theme_stylebox_override(state,st)
	var focus:=box(Color.TRANSPARENT,E.ACID,px,0.);focus.draw_center=false;focus.set_border_width_all(maxi(2,roundi(2./px)));b.add_theme_stylebox_override("focus",focus)
	for state:String in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
		b.add_theme_color_override(state,tone)
	b.add_theme_color_override("font_disabled_color",E.ACID if selected else E.MUTED.darkened(.22))
	b.custom_minimum_size.y=(27. if compact else 31.)*pref/px
	if side:
		b.clip_contents=true
		b.clip_text=compact
		if "autowrap_mode" in b:
			b.set("autowrap_mode",TextServer.AUTOWRAP_WORD_SMART if compact else TextServer.AUTOWRAP_OFF)
		if compact:
			b.text_overrun_behavior=TextServer.OVERRUN_NO_TRIMMING
		if b is OptionButton:b.fit_to_longest_item=false

static func recurse(node:Node,px:float,pref:float,compact:bool,side:bool)->void:
	if node is PanelContainer and node.has_meta(&"dvor_field_card"):
		var role:=str(node.get_meta(&"dvor_field_card"))
		var line:=E.ACID.darkened(.40) if role=="result" else Color("#414753")
		var fill:=Color("#232a20") if role=="result" else SURFACE
		node.add_theme_stylebox_override("panel",box(fill,line,px,4.0,role=="result"))
	elif node is Label:
		var l:=node as Label
		if l.has_meta(&"dvor_section"):
			text(l,11.,px,pref,E.FONT_BOLD,GOLD)
		else:
			var base:=float(l.get_meta(S.UI.FONT_BASE_META,l.get_theme_font_size("font_size")))
			var nominal:=clampf(base*px,11.5 if compact else 12.5,17.)
			text(l,nominal,px,pref,l.get_theme_font("font"),l.get_theme_color("font_color"))
	elif node is Button:
		button(node,px,pref,compact,side)
	elif node is ProgressBar:
		node.custom_minimum_size.y=6.0/px
		node.add_theme_stylebox_override("background",box(Color("#292d35"),Color("#3f454e"),px,0.))
		var tint:=WARN if node.theme_type_variation==&"DvorFatigue" else E.ACID
		node.add_theme_stylebox_override("fill",box(tint,Color.TRANSPARENT,px,0.))
	elif node is HFlowContainer:
		node.add_theme_constant_override("h_separation",roundi(4.0/px))
		node.add_theme_constant_override("v_separation",roundi(4.0/px))
	for child in node.get_children():recurse(child,px,pref,compact,side)

static func fit(g:S,px:float,pref:float)->void:
	var root:=g.hud_root
	if not is_instance_valid(root):return
	var viewport:=root.size*px
	var compact:=viewport.x<1100.
	var key:="%s/%s/%s/%s/%s/%s/%s/%s/%s/%s"%[roundi(viewport.x),roundi(viewport.y),roundi(px*1000),pref,g.exercise,g.mounted,g.active,g.effort_button.theme_type_variation,g.floor_button.theme_type_variation,g.readiness_meter.theme_type_variation]
	if root.get_meta(STYLE_KEY,"")==key:
		settle_side(g);return
	root.set_meta(STYLE_KEY,key)
	for p:Control in [g.left_panel,g.readiness_panel,g.bottom_panel,g.hud_tools,g.contact_panel]:
		p.add_theme_stylebox_override("panel",box(Color("#15181ef7"),Color("#555d67"),px,5.0,true))
		recurse(p,px,pref,compact,p in [g.left_panel,g.readiness_panel])
	# Stable semantically selected state and actual dynamic primary action.
	# Sizes are authored in real pixels; viewport stretch is accounted once.
	text(g.station_heading,16.,px,pref,E.FONT_DISPLAY,E.PAPER)
	text(g.readiness_title,15.,px,pref,E.FONT_DISPLAY,GOLD)
	text(g.readiness_summary,15.,px,pref,E.FONT_BOLD,E.ACID)
	text(g.readiness_timing,13.,px,pref,E.FONT_BOLD,E.PAPER)
	text(g.output_state,11.,px,pref,E.FONT_BOLD,g.output_state.get_theme_color("font_color"))
	text(g.movement_name,16.,px,pref,E.FONT_DISPLAY,E.PAPER)
	text(g.counter,23.,px,pref,E.FONT_DISPLAY,E.ACID)
	text(g.record_name,19.,px,pref,E.FONT_DISPLAY,E.PAPER)
	text(g.status,13.,px,pref,E.FONT_BOLD,E.PAPER)
	text(g.motion_label,13.2,px,pref,E.FONT_BOLD,g.motion_label.get_theme_color("font_color"))
	text(g.hint,12.3,px,pref,E.FONT_BODY,E.PAPER)
	text(g.fatigue_title,11.8,px,pref,E.FONT_BOLD,WARN)
	text(g.reserve_title,11.8,px,pref,E.FONT_BOLD,COOL)
	text(g.wallet_label,12.2,px,pref,E.FONT_BOLD,GOLD)
	text(g.contract_label,12.5,px,pref,E.FONT_BODY,E.MUTED)
	var strip:=g.hud_tools.get_meta("editorial_vitals",null) as Control
	if is_instance_valid(strip):
		for l:Label in strip.get_meta("readouts",[]):
			var panel:=l.get_parent() as PanelContainer
			panel.add_theme_stylebox_override("panel",box(SURFACE,Color("#4c545d"),px,4.0,l.name=="Energy"))
			text(l,15.4,px,pref,E.FONT_DISPLAY,E.ACID if l.name=="Energy" else E.PAPER)

	settle_side(g)
