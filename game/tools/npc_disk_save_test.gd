extends SceneTree
const DiskSave=preload("res://npc_disk_save.gd")
var failures:=0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool,message: String) -> void:
	if not ok:
		failures+=1
		push_error(message)

func snapshot(revision: int) -> Dictionary:
	return JSON.parse_string(JSON.stringify({"profiles":[{"revision":revision}],"checkpoint":[{"tick":revision}]}))

func write_text(path: String,value: String) -> void:
	var file:=FileAccess.open(path,FileAccess.WRITE)
	if file==null:
		push_error("Cannot create test fixture: "+path)
		failures+=1
		return
	file.store_string(value)
	file.flush()
	file.close()

func _run() -> void:
	var directory: String="user://npc_disk_save_test_%d_%d" % [OS.get_process_id(),Time.get_ticks_usec()]
	var absolute_directory: String=ProjectSettings.globalize_path(directory)
	check(DirAccess.make_dir_recursive_absolute(absolute_directory)==OK,"NPC test directory is created")
	var target: String=absolute_directory.path_join("park_npcs.json")
	var first:=snapshot(1)
	var second:=snapshot(2)
	var third:=snapshot(3)
	var fourth:=snapshot(4)
	var fifth:=snapshot(5)

	check(DiskSave.write(target,first)==OK and DiskSave.read(target)==first,"First NPC checkpoint is written and verified")
	check(DiskSave.write(target,second)==OK and DiskSave.read(target)==second,"Second checkpoint replaces the existing primary")
	check(DiskSave.read(target+".bak")==first,"Second checkpoint preserves the first as backup")
	check(DiskSave.write(target,third)==OK and DiskSave.read(target)==third,"Repeated checkpoint replacement succeeds")
	check(DiskSave.read(target+".bak")==second,"Backup rotates to the previous verified primary")

	write_text(target,"truncated")
	check(DiskSave.read(target)==null,"Corrupt primary is rejected")
	check(DiskSave.read(target+".bak")==second,"Corrupt primary leaves a readable backup")
	check(DiskSave.write(target,fourth)==OK and DiskSave.read(target)==fourth,"New checkpoint recovers from a corrupt primary")
	check(DiskSave.read(target+".bak")==second,"Recovery never overwrites the only good backup with corrupt data")

	write_text(target+".tmp","stale temporary")
	write_text(target+".bak.tmp","stale backup temporary")
	check(DiskSave.write(target,fifth)==OK and DiskSave.read(target)==fifth,"Stale temporary files do not block a new checkpoint")
	check(DiskSave.read(target+".bak")==fourth,"Backup rotates from the last good primary")
	check(not FileAccess.file_exists(target+".tmp") and not FileAccess.file_exists(target+".bak.tmp"),"Successful replacement leaves no temporary files")

	for suffix in ["",".bak",".tmp",".bak.tmp",".restore.tmp"]:
		if FileAccess.file_exists(target+suffix):
			DirAccess.remove_absolute(target+suffix)
	DirAccess.remove_absolute(absolute_directory)
	print("NPC disk checkpoint tests failures=",failures)
	quit(0 if failures==0 else 1)
