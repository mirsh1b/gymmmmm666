extends SceneTree
const Slots = preload("res://online_slots.gd")
const Client = preload("res://online_client.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(value: bool,message: String) -> void:
	if not value:
		failures+=1
		push_error(message)

func remove_tree(path: String) -> void:
	var absolute:=ProjectSettings.globalize_path(path)
	if not DirAccess.dir_exists_absolute(absolute):
		return
	var dir:=DirAccess.open(path)
	if dir==null:
		return
	dir.list_dir_begin()
	var name:=dir.get_next()
	while not name.is_empty():
		if name!="." and name!="..":
			var child:=path.path_join(name)
			if dir.current_is_dir():
				remove_tree(child)
			else:
				DirAccess.remove_absolute(ProjectSettings.globalize_path(child))
		name=dir.get_next()
	dir.list_dir_end()
	DirAccess.remove_absolute(absolute)

func _run() -> void:
	var root_path: String="user://online_slots_test_%d_%d" % [OS.get_process_id(),Time.get_ticks_usec()]
	var net:=Client.new()
	root.add_child(net)
	net.set_process(false)
	net.key="f".repeat(48)
	net.role="guest"
	net.ready_online=false
	var store:=Slots.new()
	check(store.configure(net,root_path)==OK,"Co-op local mirror creates a private AppData-style directory")
	check(not store.local_directory().contains(net.key),"Local mirror path never contains the invite secret")
	check(store.local_directory().contains("CoopProfiles") or store.local_directory().contains("online_slots_test"),"Co-op profile journal uses the dedicated persistent data root")
	var profile: Dictionary={"strength":[41,41,41,41,41,41],"endurance":[32,32,32,32,32,32],"records":{"0:0:0":41}}
	check(store.write_slot(3,profile)==OK,"Fourth co-op profile writes locally while disconnected")
	check(store.read_slot(3).get("strength",[0])[0]==41,"Offline outbox immediately exposes local progress")
	check(store.has_pending_local_backups(),"Unsent profile is marked durable in the local outbox")
	var revision: int=int(store.read_meta(3).get("revision",0))
	check(revision==1 and store.read_meta(3).pending,"Local profile has a durable revision marker")
	profile["strength"]=[52,52,52,52,52,52]
	check(store.write_slot(3,profile)==OK,"Second local write succeeds")
	var primary: String=store.local_directory().path_join("slot_4.json")
	var damaged:=FileAccess.open(primary,FileAccess.WRITE)
	if damaged!=null:
		damaged.store_string("{broken")
		damaged.close()
	check(store.read_slot(3).get("strength",[0])[0]==41,"Damaged local primary recovers the previous verified backup")
	# Restore a valid newer copy through the public durable write path.
	check(store.write_slot(3,profile)==OK,"Local mirror can recover from a damaged primary using its backup")
	var restarted:=Slots.new()
	check(restarted.configure(net,root_path)==OK,"A new store instance reopens the same machine-local profile")
	check(restarted.read_slot(3).get("strength",[0])[0]==52,"Local progress survives app restart")
	check(restarted.read_meta(3).revision>=2,"Local sync revision survives restart")
	check(restarted.delete_slot(3)==OK,"Deletion writes a durable local tombstone")
	check(not restarted.occupied(3) and restarted.read_meta(3).deleted,"Deleted profile cannot resurrect from its backup")
	var tombstone_path: String=store.local_directory().path_join("slot_4.sync.json")
	var damaged_meta:=FileAccess.open(tombstone_path,FileAccess.WRITE)
	if damaged_meta!=null:
		damaged_meta.store_string("{broken")
		damaged_meta.close()
	var after_delete:=Slots.new()
	check(after_delete.configure(net,root_path)==OK and not after_delete.occupied(3) and after_delete.read_meta(3).deleted,"Deletion tombstone survives damaged primary metadata and store recreation")
	check(after_delete.has_pending_local_backups(),"Unsent deletion remains in the durable outbox")
	# Simulate a crash after the new tombstone is durable in .bak but before
	# replacing the previous valid primary metadata file.
	var crash_meta: String=after_delete.metadata_path(2)
	check(after_delete.write_meta(2,{"revision":4,"deleted":false,"pending":false})==OK,"Seed an older valid manifest")
	check(after_delete.write_meta(2,{"revision":5,"deleted":true,"pending":true})==OK,"Write a newer tombstone")
	var primary_meta:=FileAccess.open(crash_meta,FileAccess.WRITE)
	if primary_meta!=null:
		primary_meta.store_string("{\"revision\":4,\"deleted\":false,\"pending\":false}")
		primary_meta.close()
	check(after_delete.read_meta(2).revision==5 and after_delete.read_meta(2).deleted,"Newest backup tombstone beats an older valid primary after a crash")
	remove_tree(root_path)
	net.queue_free()
	await process_frame
	if failures==0:
		print("Online local mirror and durable outbox tests OK")
	quit(0 if failures==0 else 1)
