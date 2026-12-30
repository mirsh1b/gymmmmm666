extends "res://tools/practice_circuit_scene_test.gd"
## Explicit QA only. The caller copies a synthetic slot created by the #778
## scene driver to this fixed filename in a dedicated XDG_DATA_HOME. Production
## saves are never enumerated, migrated, opened or overwritten by this driver.
func run()->void:
	var trained:=OS.get_cmdline_user_args().has("--trained");var tag:="trained" if trained else "fresh"
	var source:="user://club_qa_source_"+tag+".json"
	if not OS.get_cmdline_user_args().has("--club-legacy-qa") or not FileAccess.file_exists(source):
		printerr("Needs an explicit isolated #778 club QA fixture");quit(2);return
	var original:=FileAccess.get_file_as_bytes(source);var original_sha:=FileAccess.get_sha256(source)
	var d:Variant=JSON.parse_string(original.get_string_from_utf8())
	if not d is Dictionary or not d.get("records") is Dictionary:
		printerr("Invalid synthetic source");quit(2);return
	if d.get("nickname")!="Норматив" or d.records.size()!=(4 if trained else 3):
		printerr("Only the synthetic scene witness slot is accepted");quit(2);return
	var folder:="user://club_qa_copy_"+str(Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	var store:=Slots.new(folder,folder.path_join("unused.json"))
	var file:=FileAccess.open(store.path_for(0),FileAccess.WRITE)
	if file==null:quit(2);return
	file.store_buffer(original);file.close()
	ck(FileAccess.get_sha256(store.path_for(0))==original_sha and not d.has("club"),"source bytes copied before first candidate load")
	var app=load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.store=store;root.add_child(app);await settle();await app.start_slot(0)
	var g=app.game
	if not is_instance_valid(g) or not g.session_ready:ck(false,"legacy slot did not open");quit(1);return
	g.set_process(false);g.set_physics_process(false);g.npc_crowd.set_process(false)
	tap(g,KEY_J);await settle(8)
	var actual:Dictionary=g.record_book.club
	ck(g.record_book.is_visible_in_tree() and actual.rank==(4 if trained else 2),"legacy profile immediately derives correct title")
	ck(g.records==d.records and int(g.economy.balance)==int(d.economy.balance) and g.economy.claimed==d.economy.claimed,"no fabricated PB, extra ordinary claims, or currency")
	ck(g.record_popup_time<=0. and g.npc_crowd.profiles.size()==30,"no new PB alert on opening the historical slot")
	ck(FileAccess.get_sha256(source)==original_sha,"source fixture hash unchanged")
	print("CLUB_LEGACY fixture=%s source_sha256=%s bytes=%d rank=%d cash=%d records=%s checks=%d failures=%d"%[tag,original_sha,original.size(),actual.rank,g.economy.balance,JSON.stringify(g.records),checks,failures])
	app.queue_free();await settle();quit(1 if failures else 0)
