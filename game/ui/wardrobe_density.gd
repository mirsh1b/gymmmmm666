extends RefCounted
## Physical-pixel wardrobe composition. This file only lays out existing controls.
const S=preload("res://core/session_state.gd")
const E=preload("res://ui/editorial/editorial_ui.gd")
const V=preload("res://ui/editorial/settings_visual.gd")
const P=preload("res://ui/entrance/premium_ui.gd")
const GOLD=Color("#d6b77a")
const DARK=Color("#141517")
static var arrows:Dictionary={}

static func section(g:S, parent:VBoxContainer, title:String)->void:
	g.label(parent,title,17).set_meta("wardrobe_accent",true)

static func field(g:S, parent:VBoxContainer, title:String, choice:OptionButton)->Label:
	var row:=BoxContainer.new()
	row.vertical=true
	row.set_meta("wardrobe_field",true)
	parent.add_child(row)
	var caption:=g.label(row,title,19)
	choice.set_meta("wardrobe_caption",title)
	choice.fit_to_longest_item=false
	choice.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	row.add_child(choice)
	for i in choice.item_count:choice.get_popup().set_item_tooltip(i,choice.get_item_text(i))
	selected_tooltip(choice)
	return caption

static func selected_tooltip(choice:OptionButton)->void:
	if not is_instance_valid(choice):return
	var chosen:=choice.get_item_text(choice.selected) if choice.selected>=0 and choice.selected<choice.item_count else ""
	choice.tooltip_text=str(choice.get_meta("wardrobe_caption",""))+": "+chosen
	choice.accessibility_name=choice.tooltip_text

static func arrow(unit:float)->Texture2D:
	var px:=maxi(12,roundi(12.*unit))
	if arrows.has(px):return arrows[px]
	var image:=Image.new()
	var svg:='<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 12 12"><path fill="none" stroke="#d6b77a" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" d="M2 4l4 4 4-4"/></svg>'%[px,px]
	if image.load_svg_from_string(svg)!=OK:return null
	var tex:=ImageTexture.create_from_image(image)
	arrows[px]=tex
	return tex

static func needed_choice(choice:OptionButton,unit:float)->float:
	var font:=choice.get_theme_font("font")
	var fs:=choice.get_theme_font_size("font_size")
	var width:=0.
	for i in choice.item_count:
		# Locked requirements live in the popup but cannot become the button text.
		if not choice.is_item_disabled(i):width=maxf(width,font.get_string_size(choice.get_item_text(i),HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x)
	width+=choice.get_theme_stylebox("normal").get_minimum_size().x+choice.get_theme_constant("arrow_margin")+6.*unit
	var tex:=choice.get_theme_icon("arrow")
	if tex!=null:width+=tex.get_width()
	return ceilf(width)

static func action(b:Button,primary:bool,unit:float,pref:float)->void:
	# Reuse the gold action language of the actual desktop menus, with the
	# same editorial type as the settings, rather than inventing UI controls.
	P.mark_button(b,primary,false,"",false)
	P.fit_button(b,unit,pref)
	b.add_theme_font_override("font",E.FONT_BOLD)
	b.custom_minimum_size.y=maxf(34.*unit,roundf(30.*unit*pref))
	b.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND

static func fit(g:S)->void:
	if not is_instance_valid(g.wardrobe_panel) or not g.is_inside_tree():return
	var frame:=g.wardrobe_panel as PanelContainer
	var body:=frame.get_node_or_null("WardrobeContent") as VBoxContainer
	if body==null:return
	var canvas:=g.get_viewport().get_visible_rect().size
	var px:=maxf(.25,g.get_viewport().get_stretch_transform().get_scale().y)
	var unit:=1./px
	var pref:=float(S.PCSettings.HUD_TEXT[g.hud_text_index])
	var physical_width:=canvas.x*px
	var width:=minf(physical_width*.44,350.+clampf((physical_width-800.)*.065,0.,78.)+50.*(pref-1.))*unit
	frame.offset_left=8.*unit
	frame.offset_top=8.*unit
	frame.offset_right=frame.offset_left+width
	frame.offset_bottom=-8.*unit
	frame.add_theme_stylebox_override("panel",E.plate(DARK,GOLD,unit,10.,true))
	body.add_theme_constant_override("separation",roundi(5.*unit))
	var fields:=body.find_child("WardrobeFields",true,false) as VBoxContainer
	fields.add_theme_constant_override("separation",roundi(4.*unit))
	var scroll:=fields.get_parent() as ScrollContainer
	scroll.follow_focus=true
	# Ten-pixel style margin, plus the actual vertical scrollbar and a small gap.
	var sb_width:=scroll.get_v_scroll_bar().get_combined_minimum_size().x
	var available:=maxf(1.,width-24.*unit-maxf(sb_width,10.*unit))
	for l:Label in body.find_children("*","Label",true,false):
		if l.has_meta("wardrobe_heading"):V.face(l,23.,unit,pref,E.PAPER,true)
		elif l.has_meta("wardrobe_accent"):V.face(l,13.5 if l!=g.wardrobe_wallet else 15.,unit,pref,GOLD,true)
		elif l.has_meta("wardrobe_hint"):V.face(l,12.5,unit,pref,E.MUTED)
		else:V.face(l,14.,unit,pref,E.PAPER)
	for row:BoxContainer in fields.find_children("*","BoxContainer",true,false):
		if not row.has_meta("wardrobe_field"):continue
		var caption:=row.get_child(0) as Label
		var choice:=row.get_child(1) as OptionButton
		V.option(choice,unit,pref)
		choice.add_theme_icon_override("arrow",arrow(unit))
		choice.add_theme_color_override("font_hover_pressed_color",E.PAPER)
		choice.custom_minimum_size.y=maxf(34.*unit,ceilf(29.*unit*pref))
		choice.get_popup().add_theme_color_override("font_disabled_color",Color("#a7a29a"))
		var needed:=needed_choice(choice,unit)
		var caption_width:=caption.get_theme_font("font").get_string_size(caption.text,HORIZONTAL_ALIGNMENT_LEFT,-1,caption.get_theme_font_size("font_size")).x
		row.vertical=caption_width+8.*unit+needed>available
		row.add_theme_constant_override("separation",roundi((3. if row.vertical else 8.)*unit))
		# A wrapping caption with a zero intrinsic width can allocate a full
		# tall row to a single word when its sibling claims the space. The
		# measured caption must reserve its actual width on horizontal rows.
		caption.autowrap_mode=TextServer.AUTOWRAP_OFF if not row.vertical else TextServer.AUTOWRAP_WORD_SMART
		caption.custom_minimum_size.x=0. if row.vertical else ceilf(caption_width)+2.
		caption.size_flags_horizontal=Control.SIZE_EXPAND_FILL if row.vertical else Control.SIZE_SHRINK_BEGIN
		caption.size_flags_vertical=Control.SIZE_SHRINK_CENTER
		choice.size_flags_vertical=Control.SIZE_SHRINK_CENTER
		choice.custom_minimum_size.x=minf(ceilf(needed),available)
		selected_tooltip(choice)
	var camera_button:=body.get_node("WardrobeCamera") as Button
	var actions:=body.get_node("WardrobeActions") as HFlowContainer
	var cancel:=actions.get_node("WardrobeCancel") as Button
	for b:Button in [camera_button,g.wardrobe_save,cancel]:action(b,b==g.wardrobe_save,unit,pref)
	actions.add_theme_constant_override("h_separation",roundi(6.*unit))
	actions.add_theme_constant_override("v_separation",roundi(4.*unit))
	if g.wardrobe_open and is_instance_valid(g.yard):
		# Center the model in the remaining unobstructed space. Its actual
		# orbit remains the same; the local horizontal offset follows zoom.
		g.yard.locker_screen_shift=(frame.offset_right+8.*unit)/(2.*maxf(1.,canvas.x))
	focus_order(g)

static func focus_order(g:S)->void:
	if not is_instance_valid(g.wardrobe_panel) or not is_instance_valid(g.wardrobe_save):return
	var camera_button:=g.wardrobe_panel.find_child("WardrobeCamera",true,false) as Button
	var cancel:=g.wardrobe_panel.find_child("WardrobeCancel",true,false) as Button
	if not is_instance_valid(camera_button) or not is_instance_valid(cancel):return
	var normal:Array[BaseButton]=[g.hair_select,g.face_select,g.beard_select,g.tone_select]
	normal.append_array(g.outfit_selects)
	normal.append(camera_button)
	if g.wardrobe_save.disabled:
		if g.wardrobe_save.has_focus():cancel.grab_focus()
		g.wardrobe_save.focus_mode=Control.FOCUS_NONE
	else:
		g.wardrobe_save.focus_mode=Control.FOCUS_ALL
		normal.append(g.wardrobe_save)
	normal.append(cancel)
	for i in normal.size():
		var b:=normal[i]
		var previous:=normal[posmod(i-1,normal.size())]
		var next:=normal[(i+1)%normal.size()]
		b.focus_previous=b.get_path_to(previous)
		b.focus_next=b.get_path_to(next)
		b.focus_neighbor_top=b.get_path_to(previous)
		b.focus_neighbor_bottom=b.get_path_to(next)
	g.wardrobe_save.accessibility_name=g.wardrobe_save.text+". "+g.wardrobe_save.tooltip_text
	g.wardrobe_wallet.accessibility_name=g.wardrobe_wallet.text
