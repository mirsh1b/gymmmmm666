extends RefCounted
# Small presentation-only transitions. Never delay closing a modal: gameplay
# input and camera ownership return immediately, even during an opening tween.
const OPEN_SECONDS=0.15
const FONT_BASE_META="hud_base_font_size"
const TWEEN_META="ui_open_tween"
const SOUND_META="ui_click_player"
const WIRED_META="ui_click_wired"
const MUTED_META="ui_sound_muted"

static func attach(menu: Control,first_focus: Control=null) -> void:
	prepare_feedback(menu)
	# Signals can fire while children are being freed; capture stable IDs
	# instead of Object references that become invalid during destruction.
	var focus_id: int=first_focus.get_instance_id() if is_instance_valid(first_focus) else 0
	var callback: Callable=update_visibility_by_id.bind(menu.get_instance_id(),focus_id)
	if not menu.visibility_changed.is_connected(callback):
		menu.visibility_changed.connect(callback)

static func control_by_id(id: int) -> Control:
	if id==0 or not is_instance_id_valid(id):
		return null
	var control:=instance_from_id(id) as Control
	if not is_instance_valid(control) or control.is_queued_for_deletion() or not control.is_inside_tree():
		return null
	return control

static func update_visibility_by_id(menu_id: int,focus_id: int) -> void:
	var menu:=control_by_id(menu_id)
	if menu!=null:
		update_visibility(menu,control_by_id(focus_id))

static func update_visibility(menu: Control,first_focus: Control) -> void:
	if menu.has_meta(TWEEN_META):
		var previous: Variant=menu.get_meta(TWEEN_META)
		if previous is Tween and previous.is_valid():
			previous.kill()
		menu.remove_meta(TWEEN_META)
	if not menu.is_visible_in_tree():
		menu.modulate.a=1.0
		return
	wire_feedback(menu)
	var access=preload("res://ui/accessibility.gd")
	access.apply_contrast(menu)
	if access.reduced():
		menu.modulate.a=1.0
		if is_instance_valid(first_focus):focus_by_id.call_deferred(menu.get_instance_id(),first_focus.get_instance_id())
		return
	menu.modulate.a=0.0
	var tween:=menu.create_tween()
	menu.set_meta(TWEEN_META,tween)
	tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(menu,"modulate:a",1.0,OPEN_SECONDS)
	if is_instance_valid(first_focus):
		focus_by_id.call_deferred(menu.get_instance_id(),first_focus.get_instance_id())

static func focus_by_id(menu_id: int,focus_id: int) -> void:
	focus_if_open(control_by_id(menu_id),control_by_id(focus_id))

static func focus_if_open(menu: Control,first_focus: Control) -> void:
	if not is_instance_valid(menu) or not is_instance_valid(first_focus) or not menu.is_visible_in_tree() or not first_focus.is_visible_in_tree():
		return
	var focused: Control=menu.get_viewport().gui_get_focus_owner()
	if focused==null or not menu.is_ancestor_of(focused):
		first_focus.grab_focus()

# Escape dismisses a dropdown before closing its parent modal.
static func dismiss_dropdown(menu: Control) -> bool:
	if not is_instance_valid(menu) or not menu.is_visible_in_tree():
		return false
	for node in menu.find_children("*","OptionButton",true,false):
		var option:=node as OptionButton
		var popup:=option.get_popup()
		if is_instance_valid(popup) and popup.visible:
			popup.hide()
			return true
	return false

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

# Tiny, non-musical click. One player per menu, no audio nodes per button.
static func prepare_feedback(menu: Control) -> void:
	if not menu.has_meta(SOUND_META):
		var player:=AudioStreamPlayer.new()
		player.name="MenuClick"
		player.stream=make_click()
		player.volume_db=-28.0
		menu.add_child(player)
		menu.set_meta(SOUND_META,player)
	wire_feedback(menu)

static func wire_feedback(menu: Control) -> void:
	if not menu.has_meta(SOUND_META):
		return
	for node in menu.find_children("*","BaseButton",true,false):
		var button:=node as BaseButton
		if button.has_meta(WIRED_META):
			continue
		button.set_meta(WIRED_META,true)
		button.button_down.connect(play_click_by_id.bind(menu.get_instance_id()))

static func play_click_by_id(menu_id: int) -> void:
	play_click(control_by_id(menu_id))

static func play_click(menu: Control) -> void:
	if not is_instance_valid(menu) or not menu.is_visible_in_tree() or DisplayServer.get_name()=="headless" or AudioServer.is_bus_mute(0):
		return
	var current: Node=menu
	while current!=null:
		if current.has_meta(MUTED_META) and bool(current.get_meta(MUTED_META)):
			return
		current=current.get_parent()
	if not menu.has_meta(SOUND_META):
		return
	var player:=menu.get_meta(SOUND_META) as AudioStreamPlayer
	if is_instance_valid(player):
		player.play()

static func make_click() -> AudioStreamWAV:
	const RATE=22050
	const COUNT=882
	var pcm:=PackedByteArray()
	pcm.resize(COUNT*2)
	for i in range(COUNT):
		var t: float=float(i)/float(RATE)
		var envelope: float=minf(1.0,t/0.003)*pow(maxf(0.0,1.0-t/0.04),3.0)
		var value: float=(0.7*sin(TAU*680.0*t)+0.3*sin(TAU*1020.0*t))*envelope
		pcm.encode_s16(i*2,roundi(value*10000.0))
	var stream:=AudioStreamWAV.new()
	stream.format=AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate=RATE
	stream.data=pcm
	return stream
