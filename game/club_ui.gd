extends RefCounted
## The club's visual index: warm registration cards on a dark, blue-lined board.
## Pure presentation helpers. They never register shortcuts or own game state.
const PAPER := Color("#f4f5f6")
const INK := Color("#171a1e")
const BOARD := Color("#202429")
const PANEL := Color("#282d32")
const LINE := Color("#495059")
const MUTED := Color("#c2c7cb")
const TICKET := Color("#efb264")
const WATER := Color("#efb264")

# Some desktop builds provide D-pad focus but only bind Enter/Space to
# confirmation. Append pad UI actions without replacing keyboard mappings.
static func prepare_navigation() -> void:
	for pair in [[&"ui_accept",JOY_BUTTON_A],[&"ui_cancel",JOY_BUTTON_B]]:
		var event:=InputEventJoypadButton.new()
		event.device=-1
		event.button_index=pair[1]
		if not InputMap.action_has_event(pair[0],event):
			InputMap.action_add_event(pair[0],event)

static func plate(bg: Color=BOARD, edge: Color=LINE, pad: int=14, stripe: bool=false) -> StyleBoxFlat:
	var box:=StyleBoxFlat.new()
	box.bg_color=bg
	box.border_color=edge
	box.set_border_width_all(1)
	box.set_corner_radius_all(4)
	if stripe:
		box.border_width_top=3
	for side in [SIDE_LEFT,SIDE_RIGHT,SIDE_TOP,SIDE_BOTTOM]:
		box.set_content_margin(side,pad)
	return box

static func folio(parent: Control, code: String, title: String) -> HBoxContainer:
	var strip:=HBoxContainer.new()
	strip.add_theme_constant_override("separation",10)
	strip.mouse_filter=Control.MOUSE_FILTER_IGNORE
	parent.add_child(strip)
	var ticket:=PanelContainer.new()
	ticket.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var box:=plate(TICKET,TICKET,3)
	box.content_margin_left=8
	box.content_margin_right=8
	ticket.add_theme_stylebox_override("panel",box)
	strip.add_child(ticket)
	var index:=Label.new()
	index.text=code
	index.add_theme_font_size_override("font_size",15)
	index.add_theme_color_override("font_color",INK)
	ticket.add_child(index)
	var caption:=Label.new()
	caption.text=title
	caption.add_theme_color_override("font_color",MUTED)
	caption.add_theme_font_size_override("font_size",16)
	caption.autowrap_mode=TextServer.AUTOWRAP_OFF
	caption.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	strip.add_child(caption)
	return strip
