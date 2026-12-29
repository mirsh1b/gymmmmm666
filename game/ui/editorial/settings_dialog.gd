extends Control
## In-tree desktop settings sheet. Avoid the embedded Window scaling
## mismatch while keeping the same shared PC panel used by F3.
const PC=preload("res://pc_desktop.gd")
const PCPanel=preload("res://desktop_settings_panel.gd")
const E=preload("res://ui/editorial/editorial_ui.gd")
const S=preload("res://ui/editorial/settings_visual.gd")
const UI=preload("res://ui_motion.gd")
signal closed
var frame:PanelContainer
var body:VBoxContainer
var title_label:Label
var tip:Label
var scroll:ScrollContainer
var options:PCPanel
var done:Button
var was_open:=false
func _ready():
	name="DesktopSettingsDialog"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);mouse_filter=Control.MOUSE_FILTER_STOP;z_index=100
	var scrim:=ColorRect.new();scrim.color=Color(0,0,0,.79);add_child(scrim)
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);scrim.mouse_filter=Control.MOUSE_FILTER_STOP
	frame=PanelContainer.new();frame.name="PCSettingsFrame";add_child(frame);frame.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	body=VBoxContainer.new();frame.add_child(body)
	title_label=Label.new();title_label.text="НАСТРОЙКИ ПК";body.add_child(title_label)
	scroll=ScrollContainer.new();scroll.name="PCSettingsScroll";scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus=true;scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL;body.add_child(scroll)
	options=PCPanel.new();scroll.add_child(options);options.changed.connect(func(_value:Dictionary):fit())
	tip=Label.new();tip.text="Локальные параметры · изменения применяются сразу.";tip.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;body.add_child(tip)
	done=Button.new();done.text="Готово [Esc]";done.pressed.connect(hide);body.add_child(done)
	UI.enable_menu_focus(self);UI.attach(self,done)
	resized.connect(fit);get_viewport().size_changed.connect(fit,CONNECT_DEFERRED);visibility_changed.connect(sync_closed)
	hide()
func open():
	if visible:return
	options.refresh();show();was_open=true;fit();scroll.scroll_vertical=0;done.grab_focus.call_deferred()
func get_ok_button()->Button:return done
func sync_closed():
	if was_open and not visible:
		was_open=false;closed.emit()
func fit():
	if not is_inside_tree() or not is_instance_valid(done) or not visible:return
	var u:=1./maxf(.25,get_viewport().get_stretch_transform().get_scale().y)
	var pref:=float(PC.HUD_TEXT[int(options.values.hud_text)])
	var w:=maxf(1.,minf(780.*u,size.x-18.*u))
	var h:=maxf(1.,minf(620.*u,size.y-18.*u))
	frame.offset_left=-w*.5;frame.offset_right=w*.5;frame.offset_top=-h*.5;frame.offset_bottom=h*.5
	frame.add_theme_stylebox_override("panel",E.plate(S.DARK,S.BRONZE,u,8.,true))
	body.add_theme_constant_override("separation",roundi(5.*u));S.face(title_label,22.,u,pref,E.PAPER,true)
	S.face(tip,13.,u,pref,E.MUTED)
	E.mark_button(done,"primary","back");E.fit_button(done,u,pref)
	options.fit.call_deferred()
	# The sheet owns all focus while underlying career controls are disabled.
	var controls:Array[Control]=[]
	for child in body.find_children("*","Control",true,false):
		if child.focus_mode==Control.FOCUS_ALL and (not child is BaseButton or not child.disabled):controls.append(child)
	if controls.size()>0:
		for i in controls.size():
			controls[i].focus_next=controls[(i+1)%controls.size()].get_path()
			controls[i].focus_previous=controls[posmod(i-1,controls.size())].get_path()
func _input(event:InputEvent):
	if not is_visible_in_tree() or not event.is_pressed() or event.is_echo():return
	if event.is_action_pressed("ui_cancel") or (event is InputEventKey and event.physical_keycode==KEY_ESCAPE):
		get_viewport().set_input_as_handled()
		if not UI.dismiss_dropdown(self):hide()
