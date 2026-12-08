extends SceneTree
const UI=preload("res://ui_motion.gd")
var failures:=0
func _initialize() -> void:
	call_deferred("_run")
func check(ok: bool,msg: String) -> void:
	if not ok:
		failures+=1
		push_error(msg)
func _run() -> void:
	var menu:=VBoxContainer.new()
	root.add_child(menu)
	var button:=Button.new()
	button.text="Test"
	button.add_theme_font_size_override("font_size",20)
	menu.add_child(button)
	menu.hide()
	UI.attach(menu,button)
	UI.scale_text(menu,1.10)
	check(button.get_theme_font_size("font_size")==22,"Large HUD text")
	UI.scale_text(menu,0.85)
	check(button.get_theme_font_size("font_size")==17,"Scale from original font size")
	UI.scale_text(menu,1.0)
	check(button.get_theme_font_size("font_size")==20,"Default text restored")
	var connections: int=button.button_down.get_connections().size()
	UI.wire_feedback(menu)
	check(connections==1 and button.button_down.get_connections().size()==connections,"Feedback never binds twice")
	var click: AudioStreamWAV=UI.make_click()
	check(click.mix_rate==22050 and click.data.size()==1764,"Bounded PCM for quiet menu click")
	check(click.data.decode_s16(0)==0 and click.data.decode_s16(click.data.size()-2)==0,"Click has clean endpoints")
	menu.show()
	check(is_zero_approx(menu.modulate.a),"Opening begins transparent")
	await create_timer(0.20).timeout
	check(is_equal_approx(menu.modulate.a,1.0),"Opening reaches full opacity")
	menu.hide()
	menu.show()
	menu.hide()
	check(is_equal_approx(menu.modulate.a,1.0) and not menu.visible,"Rapid close cancels animation")
	menu.queue_free()
	await process_frame
	# Force free between opening and the deferred focus callback, including
	# the case where the focus control is removed independently.
	var transient:=VBoxContainer.new()
	root.add_child(transient)
	var focus:=Button.new()
	transient.add_child(focus)
	transient.hide()
	UI.attach(transient,focus)
	transient.show()
	focus.free()
	transient.free()
	await process_frame
	print("UI motion failures=",failures)
	quit(0 if failures==0 else 1)
