extends Node
const Connection=preload("res://desktop_connection.gd")
const API="https://api.github.com/repos/mirsh1b/gymmmmm666/releases/latest"
const MANIFEST="update.json"
const ARCHIVE="DVOR-Windows-x64.zip"
const REQUIRED: Array[String]=["Dvor.exe","Dvor.pck","DvorServer.exe","DvorUpdater.exe","DvorLauncher.exe","version.txt","build_number.txt"]
const OPTIONAL: Array[String]=["START_GAME.cmd","SAFE_GAME.cmd","Host.bat","README.txt","README.md","Запустить игру.bat","online/host.py","online/requirements.txt"]
const ALLOWED: Array[String]=["Dvor.exe","Dvor.pck","DvorServer.exe","DvorUpdater.exe","DvorLauncher.exe","version.txt","build_number.txt","START_GAME.cmd","SAFE_GAME.cmd","Host.bat","README.txt","README.md","Запустить игру.bat","online/host.py","online/requirements.txt"]
const MAX_FILE_SIZE:=250*1024*1024
const MAX_TOTAL_SIZE:=512*1024*1024
var request_node: HTTPRequest
var bootstrap_node: HTTPRequest
var bootstrap_temp: String=""
var bootstrap_item: Dictionary={}
var pending_manifest: Dictionary={}
var install_started:=false
var prepared_helper_path: String=""
var root_dir: String
var build_number: int=0
var release_tag: String=""
var release_build: int=0
var release_sha: String=""
var release_assets: Dictionary={}
var request_state: String="idle"
var pending_tag: String=""
var update_ready:=false
var launch_started:=false
var can_install: Callable
var quit_game: Callable

func setup(allowed: Callable,quit_callback: Callable) -> void:
	can_install=allowed
	quit_game=quit_callback
	root_dir=OS.get_executable_path().get_base_dir()
	if not OS.has_feature("windows") or OS.has_feature("editor") or DisplayServer.get_name()=="headless":
		set_process(false)
		return
	var raw:=FileAccess.get_file_as_string(root_dir.path_join("build_number.txt")).strip_edges()
	build_number=int(raw) if raw.is_valid_int() and int(raw)>=0 else 0
	request_node=HTTPRequest.new()
	request_node.timeout=25.0
	request_node.body_size_limit=2*1024*1024
	add_child(request_node)
	request_node.request_completed.connect(checked)
	bootstrap_node=HTTPRequest.new()
	bootstrap_node.timeout=90.0
	bootstrap_node.body_size_limit=64*1024*1024
	add_child(bootstrap_node)
	bootstrap_node.request_completed.connect(bootstrap_completed)
	set_process(true)
	check_release()

func check_before_launch() -> bool:
	if not OS.has_feature("windows") or OS.has_feature("editor") or DisplayServer.get_name()=="headless":
		return false
	var check_deadline:=Time.get_ticks_msec()+30000
	while request_state!="idle" and Time.get_ticks_msec()<check_deadline:
		await get_tree().process_frame
	if request_state!="idle":
		push_warning("DVOR startup update check timed out; starting the installed build.")
		return false
	if not update_ready:
		return false
	if can_install.is_valid() and bool(can_install.call()):
		install_update()
	var install_deadline:=Time.get_ticks_msec()+90000
	while not launch_started and update_ready and Time.get_ticks_msec()<install_deadline:
		await get_tree().process_frame
	return launch_started

func _process(_dt: float) -> void:
	if update_ready and not launch_started and can_install.is_valid() and bool(can_install.call()):
		if not prepared_helper_path.is_empty():
			start_helper(prepared_helper_path)
		elif not install_started:
			install_update()

func check_release() -> void:
	if not is_instance_valid(request_node) or request_state!="idle":
		return
	request_state="release"
	var error:=request_node.request(API,PackedStringArray(["Accept: application/vnd.github+json","User-Agent: DVOR-Windows-Updater/2"]))
	if error!=OK:
		request_state="idle"
		push_warning("DVOR update check could not start: "+str(error))

func checked(result: int,code: int,_headers: PackedStringArray,body: PackedByteArray) -> void:
	if request_state=="release":
		checked_release(result,code,body)
	elif request_state=="manifest":
		checked_manifest(result,code,body)

func checked_release(result: int,code: int,body: PackedByteArray) -> void:
	request_state="idle"
	release_tag=""
	release_sha=""
	release_build=0
	release_assets.clear()
	if result!=HTTPRequest.RESULT_SUCCESS or code!=200:
		print("DVOR update check unavailable; continuing with installed build: ",code)
		return
	var data: Variant=JSON.parse_string(body.get_string_from_utf8())
	if not data is Dictionary or bool(data.get("draft",false)) or bool(data.get("prerelease",false)):
		return
	var tag:=str(data.get("tag_name",""))
	var parts:=tag.split("-")
	if parts.size()!=4 or parts[0]!="dvor" or parts[1]!="win" or not parts[2].is_valid_int() or not Connection.valid_revision(parts[3]):
		return
	release_build=int(parts[2])
	if release_build<build_number:
		return
	release_assets.clear()
	var assets: Variant=data.get("assets",[])
	if not assets is Array:
		return
	for asset in assets:
		if asset is Dictionary:
			var name:=str(asset.get("name",""))
			var size:=int(asset.get("size",-1))
			if not name.is_empty() and size>=0:
				release_assets[name]=size
	if not release_assets.has(MANIFEST) or not release_assets.has(ARCHIVE):
		return
	release_tag=tag
	release_sha=parts[3]
	request_state="manifest"
	var url: String="https://github.com/mirsh1b/gymmmmm666/releases/download/"+release_tag+"/"+MANIFEST
	if not is_instance_valid(request_node):
		return
	var error:=request_node.request(url,PackedStringArray(["User-Agent: DVOR-Windows-Updater/2"]))
	if error!=OK:
		request_state="idle"
		push_warning("DVOR update manifest request failed: "+str(error))

func checked_manifest(result: int,code: int,body: PackedByteArray) -> void:
	request_state="idle"
	if result!=HTTPRequest.RESULT_SUCCESS or code!=200:
		print("DVOR update manifest unavailable; continuing with installed build: ",code)
		return
	if body.size()!=int(release_assets.get(MANIFEST,-1)):
		push_warning("DVOR update manifest size does not match release metadata.")
		return
	var data: Variant=JSON.parse_string(body.get_string_from_utf8())
	if not data is Dictionary:
		push_warning("DVOR update manifest is invalid; continuing with installed build.")
		return
	if not validate_manifest(data):
		push_warning("DVOR update manifest is invalid; continuing with installed build.")
		return
	if evaluate_manifest(data):
		print("DVOR update found: ",pending_tag)
	else:
		print("DVOR startup check: all managed files match the installed release.")

func asset_name_for(path: String) -> String:
	# Use an ASCII release asset name for the Russian launcher script.
	if path=="Запустить игру.bat":
		return "start_game_ru.bat"
	return path.replace("/","__")

func valid_sha256(value: String) -> bool:
	if value.length()!=64:
		return false
	for character in value:
		if not "0123456789abcdef".contains(character):
			return false
	return true

func validate_manifest(data: Dictionary) -> bool:
	if str(data.get("tag",""))!=release_tag or str(data.get("sha",""))!=release_sha:
		return false
	if int(data.get("build",-1))!=release_build or str(data.get("archive",""))!=ARCHIVE:
		return false
	var archive_size:=int(data.get("size",0))
	if archive_size<=0 or archive_size>250*1024*1024 or not valid_sha256(str(data.get("sha256",""))):
		return false
	if int(release_assets.get(ARCHIVE,-1))!=archive_size:
		return false
	var files: Variant=data.get("files",[])
	if not files is Array or files.is_empty():
		return false
	var seen: Dictionary={}
	var total:=0
	for item in files:
		if not item is Dictionary:
			return false
		var name:=str(item.get("name",""))
		var size:=int(item.get("size",0))
		var digest:=str(item.get("sha256",""))
		if not ALLOWED.has(name) or seen.has(name) or size<=0 or size>MAX_FILE_SIZE or not valid_sha256(digest):
			return false
		if str(item.get("asset",""))!=asset_name_for(name) or int(release_assets.get(asset_name_for(name),-1))!=size:
			return false
		seen[name]=true
		total+=size
	if total>MAX_TOTAL_SIZE:
		return false
	for name in REQUIRED:
		if not seen.has(name):
			return false
	return true

func file_matches(name: String,item: Dictionary) -> bool:
	var path:=root_dir.path_join(name)
	if not FileAccess.file_exists(path):
		return false
	var file:=FileAccess.open(path,FileAccess.READ)
	if file==null:
		return false
	var size:=file.get_length()
	file.close()
	return size==int(item.size) and FileAccess.get_sha256(path)==str(item.sha256)

func needs_update(data: Dictionary) -> bool:
	if release_build<build_number:
		return false
	var damaged:=false
	for item in data.files:
		if not file_matches(str(item.name),item):
			damaged=true
	return release_build>build_number or damaged

func evaluate_manifest(data: Dictionary) -> bool:
	if not validate_manifest(data) or not needs_update(data):
		return false
	pending_tag=release_tag
	pending_manifest=data.duplicate(true)
	update_ready=true
	return true

func install_update() -> void:
	if launch_started or install_started or not update_ready or not can_install.is_valid() or not bool(can_install.call()):
		return
	install_started=true
	var temp:=OS.get_temp_dir().path_join("dvor-updater-%d-%d"%[OS.get_process_id(),Time.get_ticks_usec()])
	if DirAccess.make_dir_recursive_absolute(temp)!=OK:
		install_started=false
		update_ready=false
		OS.alert("Не удалось создать временную папку обновления.","ДВОР · Обновление")
		return
	var helper:=temp.path_join("DvorUpdater.exe")
	var helper_item: Dictionary={}
	for item in pending_manifest.get("files",[]):
		if item is Dictionary and str(item.get("name",""))=="DvorUpdater.exe":
			helper_item=item
			break
	if helper_item.is_empty():
		install_started=false
		update_ready=false
		OS.alert("В манифесте отсутствует обновлятор.","ДВОР · Обновление")
		return
	if file_matches("DvorUpdater.exe",helper_item):
		if DirAccess.copy_absolute(root_dir.path_join("DvorUpdater.exe"),helper)!=OK:
			install_started=false
			update_ready=false
			OS.alert("Не удалось подготовить обновлятор.","ДВОР · Обновление")
			return
		prepared_helper_path=helper
		install_started=false
		start_helper(helper)
		return
	bootstrap_temp=temp
	bootstrap_item=helper_item.duplicate(true)
	var url: String="https://github.com/mirsh1b/gymmmmm666/releases/download/"+pending_tag+"/DvorUpdater.exe"
	var error:=bootstrap_node.request(url,PackedStringArray(["User-Agent: DVOR-Windows-Updater/2"]))
	if error!=OK:
		install_started=false
		update_ready=false
		push_warning("Could not bootstrap updater helper: "+str(error))

func bootstrap_completed(result: int,code: int,_headers: PackedStringArray,body: PackedByteArray) -> void:
	if result!=HTTPRequest.RESULT_SUCCESS or code!=200 or body.size()!=int(bootstrap_item.get("size",0)):
		install_started=false
		update_ready=false
		push_warning("DVOR updater helper download failed; the installed game will remain available.")
		return
	var hash:=HashingContext.new()
	if hash.start(HashingContext.HASH_SHA256)!=OK:
		install_started=false
		update_ready=false
		return
	hash.update(body)
	if hash.finish().hex_encode()!=str(bootstrap_item.get("sha256","")):
		install_started=false
		update_ready=false
		push_warning("DVOR updater helper failed SHA-256 verification.")
		return
	var helper:=bootstrap_temp.path_join("DvorUpdater.exe")
	var file:=FileAccess.open(helper,FileAccess.WRITE)
	if file==null:
		install_started=false
		update_ready=false
		push_warning("Cannot write temporary updater helper.")
		return
	file.store_buffer(body)
	file.close()
	prepared_helper_path=helper
	install_started=false

func start_helper(helper: String) -> void:
	if launch_started or not can_install.is_valid() or not bool(can_install.call()):
		return
	var pid:=OS.create_process(helper,PackedStringArray(["--root",root_dir,"--pid",str(OS.get_process_id()),"--tag",pending_tag]),true)
	if pid<=0:
		update_ready=false
		OS.alert("Не удалось запустить обновлятор. Игра продолжит работу.","ДВОР · Обновление")
		return
	launch_started=true
	print("DVOR: installing verified update and restarting.")
	quit_game.call()
