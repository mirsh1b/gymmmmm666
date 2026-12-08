extends SceneTree
const Update=preload("res://desktop_update.gd")
var failures:=0
func _initialize() -> void:
	call_deferred("_run")
func check(ok: bool,reason: String) -> void:
	if not ok:
		failures+=1
		push_error(reason)
func feed(updater: Node,data: Dictionary) -> void:
	updater.request_state="release"
	updater.checked(HTTPRequest.RESULT_SUCCESS,200,PackedStringArray(),JSON.stringify(data).to_utf8_buffer())
func _run() -> void:
	var updater:=Update.new()
	root.add_child(updater)
	updater.set_process(false)
	updater.build_number=10
	var sha: String="a".repeat(40)
	feed(updater,{"tag_name":"dvor-win-9-"+sha,"assets":[{"name":"DVOR-Windows-x64.zip","size":100},{"name":"update.json","size":200}]})
	check(updater.release_tag.is_empty(),"Never offer older build")
	feed(updater,{"tag_name":"dvor-win-11-"+sha,"assets":[{"name":"DVOR-Windows-x64.zip","size":100}]})
	check(updater.release_tag.is_empty(),"Manifest asset is required")
	feed(updater,{"tag_name":"dvor-win-11-"+sha,"assets":[{"name":"DVOR-Windows-x64.zip","size":100},{"name":"update.json","size":200}],"draft":true})
	check(updater.release_tag.is_empty(),"Draft cannot be installed")
	feed(updater,{"tag_name":"dvor-win-11-"+sha,"assets":[{"name":"DVOR-Windows-x64.zip","size":100},{"name":"update.json","size":200}]})
	check(updater.release_tag=="dvor-win-11-"+sha and updater.request_state=="manifest","Startup checks the release manifest")
	var folder: String="user://dvor_update_integrity_test"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	updater.root_dir=ProjectSettings.globalize_path(folder)
	updater.release_build=11
	updater.release_sha=sha
	updater.build_number=11
	updater.release_assets={"DVOR-Windows-x64.zip":100}
	var files: Array=[]
	var test_names: Array[String]=[]
	test_names.append_array(Update.REQUIRED)
	test_names.append_array(["online/host.py","online/requirements.txt","Запустить игру.bat"])
	for name in test_names:
		var path:=updater.root_dir.path_join(name)
		DirAccess.make_dir_recursive_absolute(path.get_base_dir())
		var file:=FileAccess.open(path,FileAccess.WRITE)
		var content: PackedByteArray=(sha if name=="version.txt" else "11" if name=="build_number.txt" else "verified "+name).to_utf8_buffer()
		file.store_buffer(content)
		file.close()
		var read:=FileAccess.open(path,FileAccess.READ)
		var size:=read.get_length()
		read.close()
		var asset_name: String=updater.asset_name_for(name)
		files.append({"name":name,"asset":asset_name,"size":size,"sha256":FileAccess.get_sha256(path)})
		updater.release_assets[asset_name]=size
	var manifest: Dictionary={"tag":"dvor-win-11-"+sha,"sha":sha,"build":11,"archive":"DVOR-Windows-x64.zip","size":100,"sha256":"b".repeat(64),"files":files}
	check(updater.validate_manifest(manifest),"Valid full file manifest")
	check(not updater.needs_update(manifest),"Every local managed file is checked")
	var damaged:=FileAccess.open(updater.root_dir.path_join("Dvor.pck"),FileAccess.WRITE)
	damaged.store_string("damaged")
	damaged.close()
	check(updater.needs_update(manifest),"Corrupted PCK triggers repair at same build")
	var manifest_body: PackedByteArray=JSON.stringify(manifest).to_utf8_buffer()
	updater.release_assets["update.json"]=manifest_body.size()
	updater.request_state="manifest"
	updater.checked(HTTPRequest.RESULT_SUCCESS,200,PackedStringArray(),manifest_body)
	check(updater.update_ready and updater.pending_tag=="dvor-win-11-"+sha,"Same build can repair damaged files")
	var cleanup_dir: String=updater.root_dir
	updater.queue_free()
	await process_frame
	for name in test_names:
		DirAccess.remove_absolute(cleanup_dir.path_join(name))
	DirAccess.remove_absolute(cleanup_dir.path_join("online"))
	DirAccess.remove_absolute(cleanup_dir)
	print("Desktop updater integrity checks: ",failures," failures")
	quit(0 if failures==0 else 1)
