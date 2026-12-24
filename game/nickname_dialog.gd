extends Control
const ClubUI=preload("res://club_ui.gd")
# In-tree modal: no native Window minimum-size negotiation or DPI mismatch.
# The action row belongs to the same container as the text field.
signal confirmed
signal canceled
const Slots=preload("res://save_slots.gd")
var input: LineEdit
var ok: Button
var cancel: Button
var panel: PanelContainer
var title_label: Label
var error_label: Label
var body: VBoxContainer
var actions: HBoxContainer
var text_preference:=1.0
const PC=preload("res://pc_desktop.gd")
const Motion=preload("res://ui_motion.gd")
var submitting:=false

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter=Control.MOUSE_FILTER_STOP
	z_index=100
	var shade:=ColorRect.new()
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color=Color(0,0,0,0.82)
	shade.mouse_filter=Control.MOUSE_FILTER_STOP
	var center:=CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter=Control.MOUSE_FILTER_IGNORE
	panel=PanelContainer.new()
	center.add_child(panel)
	panel.add_theme_stylebox_override("panel",ClubUI.plate(ClubUI.PANEL,ClubUI.WATER,24,true))
	body=VBoxContainer.new()
	body.add_theme_constant_override("separation",14)
	panel.add_child(body)
	
	title_label=Label.new()
	title_label.add_theme_font_size_override("font_size",24)
	title_label.add_theme_color_override("font_color",ClubUI.PAPER)
	title_label.text="НОВЫЙ СПОРТСМЕН"
	body.add_child(title_label)
	var description:=Label.new()
	description.text="Ник для карточки спортсмена и кооператива."
	description.add_theme_font_size_override("font_size",16)
	description.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	body.add_child(description)
	input=LineEdit.new()
	input.placeholder_text="Например, Диман"
	input.max_length=18
	input.accessibility_name="Ник спортсмена"
	input.custom_minimum_size.y=56
	input.add_theme_font_size_override("font_size",20)
	body.add_child(input)
	error_label=Label.new()
	error_label.text="От 2 до 18 символов."
	error_label.add_theme_font_size_override("font_size",15)
	error_label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	body.add_child(error_label)
	actions=HBoxContainer.new()
	actions.add_theme_constant_override("separation",14)
	body.add_child(actions)
	cancel=Button.new()
	cancel.text="Отмена"
	cancel.custom_minimum_size.y=50
	cancel.add_theme_font_size_override("font_size",19)
	cancel.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	actions.add_child(cancel)
	ok=Button.new()
	ok.text="Создать персонажа"
	ok.custom_minimum_size.y=50
	ok.add_theme_font_size_override("font_size",20)
	ok.theme_type_variation=&"DvorPrimary"
	ok.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	actions.add_child(ok)
	input.text_changed.connect(validate)
	input.text_submitted.connect(func(_value: String): submit())
	ok.pressed.connect(submit)
	cancel.pressed.connect(dismiss)
	input.focus_next=cancel.get_path()
	input.focus_previous=ok.get_path()
	cancel.focus_next=ok.get_path()
	cancel.focus_previous=input.get_path()
	ok.focus_next=input.get_path()
	ok.focus_previous=cancel.get_path()
	resized.connect(sync_size)
	get_viewport().size_changed.connect(sync_size,CONNECT_DEFERRED)
	hide()
	sync_size()

func sync_size() -> void:
	if not is_instance_valid(panel):
		return
	# Fit the actual display, not the 1920-wide virtual canvas. Keep actions and type legible.
	var px:=maxf(.25,get_viewport().get_stretch_transform().get_scale().y)
	var unit:=1.0/px
	var f:=unit*text_preference
	panel.custom_minimum_size.x=minf((458.0+110.0*(text_preference-1.0))*unit,maxf(1.0,size.x-20.0*unit))
	panel.add_theme_stylebox_override("panel",ClubUI.plate(ClubUI.PANEL,ClubUI.WATER,roundi(12*unit),true))
	body.add_theme_constant_override("separation",roundi(6*unit))
	actions.add_theme_constant_override("separation",roundi(8*unit))
	Motion.scale_text(panel,f)
	input.add_theme_font_size_override("font_size",roundi(20*f))
	input.custom_minimum_size.y=42*unit
	cancel.custom_minimum_size.y=38*unit
	ok.custom_minimum_size.y=38*unit
	panel.reset_size()

func open(slot: int) -> void:
	submitting=false
	text_preference=PC.HUD_TEXT[int(PC.load_values().hud_text)]
	title_label.text="Новый спортсмен · %02d" % (slot+1)
	input.clear()
	validate("")
	show()
	sync_size()
	input.grab_focus.call_deferred()

func get_ok_button() -> Button:
	return ok

func validate(value: String) -> void:
	var valid: bool=Slots.valid_nickname(value.strip_edges())
	ok.disabled=not valid or submitting
	error_label.text=("%d / 18 символов" % value.strip_edges().length()) if valid else ("От 2 до 18 символов." if value.is_empty() else "От 2 до 18 символов, без / и обратной косой черты.")
	error_label.modulate=Color("#bfd2dc") if valid or value.is_empty() else Color("#ffaaa1")

func submit() -> void:
	if not visible or submitting or not Slots.valid_nickname(input.text.strip_edges()):
		validate(input.text)
		return
	submitting=true
	ok.disabled=true
	confirmed.emit()

func dismiss() -> void:
	if not visible or submitting:
		return
	hide()
	canceled.emit()

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not event.is_pressed() or event.is_echo():
		return
	if event.is_action_pressed("ui_cancel") or (event is InputEventKey and event.physical_keycode==KEY_ESCAPE):
		get_viewport().set_input_as_handled()
		dismiss()
