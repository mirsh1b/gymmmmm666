extends SceneTree
# Drive desktop actions through real controls with disposable profiles.
const Game=preload("res://game.gd")
const Slots=preload("res://save_slots.gd")
const Menu=preload("res://save_menu.gd")
const Desk=preload("res://ui/front_desk.gd")
const Field=preload("res://ui/field_interface.gd")
const Pref=preload("res://ui/accessibility.gd")
const PC=preload("res://pc_desktop.gd")
const Motion=preload("res://ui_motion.gd")
var failures:=0
var checks:=0
func check(ok:bool,msg:String)->void:
	checks+=1
	if not ok:
		failures+=1
		if failures<=15:push_error(msg)
func key(code:Key)->InputEventKey:
	var e:=InputEventKey.new();e.physical_keycode=code;e.keycode=code;e.pressed=true;return e
func _initialize()->void:call_deferred("_run")
func _run()->void:
	var path:="user://sports_ui_"+str(Time.get_ticks_usec())
	var store:=Slots.new(path,path.path_join("legacy.json"));store.ensure_directory()
	var sample={"strength":[32,31,30,30,30,30],"endurance":[32,32,32,32,32,32],"nickname":"Тест","records":{"0:0:0":5.0}}
	var menu:=Menu.new();menu.store=store;root.add_child(menu);await process_frame
	var resume:=menu.find_child("ResumeCareer",true,false) as Button
	var create:=menu.find_child("NewCareer",true,false) as Button
	check(resume!=null and resume.disabled and not create.disabled,"Empty slot has new game, not a fictional Continue")
	create.pressed.emit();check(menu.pending_create_slot==0,"New starts the name dialog, not a silent write");menu.cancel_create()
	store.write_slot(2,sample);menu.refresh()
	check(not resume.disabled and Desk.slots(store).latest==2,"Real saved athlete can resume without guessing slot zero")
	menu.queue_free();await process_frame
	var game:=Game.new();game.save_store=store;game.slot_index=2;root.add_child(game)
	await process_frame
	check(game.session_ready and Field.hub(game)!=null,"Field career index installed")
	var h=Field.hub(game);h.present()
	check(h.visible and game.modal_ui_open(),"Career is a real modal")
	for id in h.PAGES:
		h.show_section(id)
		check(h.contents.get_child_count()>0,"Live destination: "+id)
	check(h.nav.focus_mode!=Control.FOCUS_NONE,"Keyboard navigation")
	h.show_section("Рекорды")
	for n in h.contents.get_children():
		if n is Button:n.pressed.emit();break
	check(not h.visible and game.record_book.visible and game.record_book.page==game.record_book.RECORDS,"Records navigation opens real data")
	game.record_book.hide()
	var before:=game.records.duplicate(true)
	Field.input(game,key(KEY_F8));check(not game.hud_tools.visible and not game.bottom_panel.visible,"Clean viewport hides field overlays")
	Field.input(game,key(KEY_F8));check(game.hud_tools.visible and game.bottom_panel.visible,"F8 restores HUD without entering settings")
	check(game.records==before,"UI navigation never changes records")
	game.exercise=1;game.mounted=true;game.refresh_hud()
	var diagnostics:Label=game.get_meta("dvor_exercise_diagnostics")
	check(diagnostics.text.contains("Основные") and diagnostics.text.contains(game.MUSCLES[1]),"Inspector uses real workload")
	check((game.get_meta(Field.STATUS) as Label).text.contains("Подход"),"Training status shows actual set context")
	game.mounted=false
	var data:=PC.DEFAULTS.duplicate();data.ui_reduced_motion=1;data.ui_contrast=1;Pref.use_settings(data)
	h.present();Motion.update_visibility(h,h.nav)
	check(h.modulate.a==1.0 and not h.has_meta(Motion.TWEEN_META),"Reduced motion has no invisible startup frame or tween")
	check(h.title.get_theme_color("font_color")==Color.WHITE,"High-contrast label")
	h.dismiss();game.queue_free();await process_frame
	print("Sports UI: ",checks," checks, failures=",failures)
	quit(0 if failures==0 else 1)
