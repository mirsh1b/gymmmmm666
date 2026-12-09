extends SceneTree
const Slots=preload("res://save_slots.gd")
class TestApp extends "res://startup.gd":
	var quit_calls:=0
	func quit_tree() -> void:
		quit_calls+=1

var failures:=0
func _initialize() -> void:
	call_deferred("_run")
func check(ok: bool,reason: String) -> void:
	if not ok:
		failures+=1
		push_error(reason)
func _run() -> void:
	var directory: String="user://quit_test_%d_%d"%[OS.get_process_id(),Time.get_ticks_usec()]
	var store:=Slots.new(directory,directory.path_join("legacy.json"))
	var app:=TestApp.new()
	app.store=store
	root.add_child(app)
	await process_frame
	app.start_slot(0,"Тест выхода")
	check(app.starting,"Loading began before exit")
	app.request_quit()
	check(app.quit_after_start,"Close during loading is queued")
	var deadline:=Time.get_ticks_msec()+20000
	while app.quit_calls==0 and Time.get_ticks_msec()<deadline:
		await process_frame
	check(app.quit_calls==1,"Queued close completes exactly once")
	check(not is_instance_valid(app.game),"Game is unloaded before quitting")
	check(not store.read_slot(0).is_empty(),"Close during loading preserves created athlete")
	app.queue_free()
	await process_frame
	store.delete_slot(0)
	store.remove_file(directory.path_join("legacy_migrated.json"))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(directory))
	print("Desktop quit regression failures=",failures)
	quit(0 if failures==0 else 1)
