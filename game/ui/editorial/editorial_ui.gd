extends RefCounted
## DVOR editorial identity, independent of gameplay and save state. All words,
## interaction states and data are real Controls. Artwork is never a UI capture.
const INK=Color("#101113")
const PANEL=Color("#1a1b1d")
const CARD=Color("#202124")
const LINE=Color("#535456")
const PAPER=Color("#f4eddd")
const MUTED=Color("#c1beb5")
const ACID=Color("#dcf44e")
const ACID_HOVER=Color("#eaf989")
const RED=Color("#ffb0a7")
const FONT_BODY=preload("res://ui/editorial/fonts/Inter-Regular.ttf")
const FONT_BOLD=preload("res://ui/editorial/fonts/Inter-Bold.ttf")
const FONT_DISPLAY=preload("res://ui/editorial/fonts/Oswald-Bold.ttf")
const HERO=preload("res://assets/editorial/courtyard_hero.webp")
const IconSource=preload("res://ui/entrance/premium_ui.gd")

class Hero extends Control:
	func _ready()->void:
		mouse_filter=Control.MOUSE_FILTER_IGNORE
		var art:=TextureRect.new()
		art.texture=HERO;art.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED
		art.mouse_filter=Control.MOUSE_FILTER_IGNORE
		add_child(art);art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var scrim:=Scrim.new();add_child(scrim)
		scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	class Scrim extends Control:
		func _ready()->void:
			mouse_filter=Control.MOUSE_FILTER_IGNORE
			resized.connect(queue_redraw)
		func _draw()->void:
			var w:=size.x;var h:=size.y
			draw_rect(Rect2(Vector2.ZERO,size),Color(.035,.035,.045,.10))
			draw_polygon(PackedVector2Array([Vector2.ZERO,Vector2(w*.76,0),Vector2(w*.76,h),Vector2(0,h)]),
				PackedColorArray([Color(.025,.025,.03,.91),Color(.025,.025,.03,0.),Color(.025,.025,.03,0.),Color(.025,.025,.03,.92)]))
			draw_polygon(PackedVector2Array([Vector2(0,h*.57),Vector2(w,h*.57),size,Vector2(0,h)]),
				PackedColorArray([Color(.025,.025,.03,0.),Color(.025,.025,.03,0.),Color(.025,.025,.03,.90),Color(.025,.025,.03,.90)]))

static func plate(bg:Color,edge:Color,unit:float,pad:=10.,left_accent:=false)->StyleBoxFlat:
	var box:=StyleBoxFlat.new();box.bg_color=bg;box.border_color=edge
	box.set_border_width_all(maxi(0,roundi(unit)) if edge.a>0. else 0)
	box.set_corner_radius_all(roundi(3.*unit))
	for side in [SIDE_LEFT,SIDE_RIGHT,SIDE_TOP,SIDE_BOTTOM]:box.set_content_margin(side,pad*unit)
	if left_accent:box.border_width_left=maxi(2,roundi(4.*unit))
	return box

static func label(l:Label,points:float,unit:float,density:float)->void:
	l.add_theme_font_override("font",FONT_DISPLAY if bool(l.get_meta("editorial_display",false)) else FONT_BODY)
	l.add_theme_font_size_override("font_size",maxi(1,roundi(points*unit*density)))

static func mark_button(b:Button,role:String,key:String="",large:=false)->void:
	b.set_meta("editorial_role",role)
	b.set_meta("editorial_icon",key if not key.is_empty() else IconSource.symbol(b.text))
	b.set_meta("editorial_large",large)

static func fit_button(b:Button,unit:float,density:float)->void:
	if not b.has_meta("editorial_role"):return
	var role:=str(b.get_meta("editorial_role"));var large:=bool(b.get_meta("editorial_large",false))
	var primary:=role=="primary";var danger:=role=="danger";var navigation:=role=="nav"
	var normal:=ACID if primary else (Color(.08,.08,.09,.65) if navigation else (Color("#382124") if danger else Color("#303135")))
	var hover:=ACID_HOVER if primary else (Color(.15,.16,.17,.94) if navigation else (Color("#573438") if danger else Color("#414348")))
	var foreground:=INK if primary else (RED if danger else PAPER)
	var edge:=ACID if primary else (Color(0,0,0,0) if navigation else (Color("#75464a") if danger else LINE))
	for state in ["normal","hover","pressed","disabled"]:
		var color:=normal if state=="normal" else hover
		var outline:=edge if state=="normal" else (ACID_HOVER if primary else ACID)
		if state=="pressed":color=Color("#aabd32") if primary else Color("#4b4d43")
		if state=="disabled":color=Color("#303135");outline=LINE
		var box:=plate(color,outline,unit,0.)
		box.content_margin_left=(18. if large else 10.)*unit;box.content_margin_right=(18. if large else 10.)*unit
		box.content_margin_top=6.*unit;box.content_margin_bottom=6.*unit;b.add_theme_stylebox_override(state,box)
	var focus:=plate(Color(0,0,0,0),PAPER if primary else ACID,unit,0.)
	focus.draw_center=false;focus.set_border_width_all(maxi(2,roundi(2.*unit)));b.add_theme_stylebox_override("focus",focus)
	for state in ["font_color","font_hover_color","font_pressed_color","font_focus_color","icon_normal_color","icon_hover_color","icon_pressed_color","icon_focus_color"]:b.add_theme_color_override(state,foreground)
	b.add_theme_color_override("font_disabled_color",Color("#929396"));b.add_theme_color_override("icon_disabled_color",Color("#929396"))
	b.add_theme_font_override("font",FONT_DISPLAY if large or navigation else FONT_BOLD)
	b.add_theme_font_size_override("font_size",roundi((28. if large else (17. if navigation else 14.))*unit*density))
	b.add_theme_constant_override("h_separation",roundi(8.*unit));b.add_theme_constant_override("icon_max_width",roundi((24. if large else 18.)*unit*density))
	b.custom_minimum_size.y=roundi((52. if large else 36.)*unit*density)
	b.icon=IconSource.icon(str(b.get_meta("editorial_icon","")))
	b.expand_icon=false
	b.alignment=HORIZONTAL_ALIGNMENT_LEFT if navigation or large else HORIZONTAL_ALIGNMENT_CENTER
