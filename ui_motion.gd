extends RefCounted
# Small presentation-only transitions. Never delay closing a modal: gameplay
# input and camera ownership return immediately, even during an opening tween.
const OPEN_SECONDS=0.15
const FONT_BASE_META="hud_base_font_size"
const TWEEN_META="ui_open_tween"

static func attach(menu: Control,first_focus: Control=null) -> void:
	menu.visibility_changed.connect(func(): update_visibility(menu,first_focus))

static func update_visibility(menu: Control,first_focus: Control) -> void:
	if menu.has_meta(TWEEN_META):
		var previous: Variant=menu.get_meta(TWEEN_META)
		if previous is Tween and previous.is_valid():
			previous.kill()
		menu.remove_meta(TWEEN_META)
	if not menu.is_visible_in_tree():
		menu.modulate.a=1.0
		return
	menu.modulate.a=0.0
	var tween:=menu.create_tween()
	menu.set_meta(TWEEN_META,tween)
	tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(menu,"modulate:a",1.0,OPEN_SECONDS)
	if is_instance_valid(first_focus):
		focus_if_open.call_deferred(menu,first_focus)

static func focus_if_open(menu: Control,first_focus: Control) -> void:
	if not is_instance_valid(menu) or not is_instance_valid(first_focus) or not menu.is_visible_in_tree() or not first_focus.is_visible_in_tree():
		return
	var focused: Control=menu.get_viewport().gui_get_focus_owner()
	if focused==null or not menu.is_ancestor_of(focused):
		first_focus.grab_focus()

static func enable_menu_focus(node: Node) -> void:
	if node is BaseButton:
		node.focus_mode=Control.FOCUS_ALL
	for child in node.get_children():
		enable_menu_focus(child)

static func scale_text(node: Node,factor: float) -> void:
	if node is Label or node is BaseButton:
		var control:=node as Control
		if not control.has_meta(FONT_BASE_META):
			control.set_meta(FONT_BASE_META,control.get_theme_font_size("font_size"))
		var base: int=int(control.get_meta(FONT_BASE_META))
		control.add_theme_font_size_override("font_size",maxi(10,roundi(float(base)*factor)))
	for child in node.get_children():
		scale_text(child,factor)
