extends Node
# Runs before the main menu. Only immutable, CI-tested GitHub releases are installed.
const Connection=preload("res://desktop_connection.gd")
const API="https://api.github.com/repos/mirsh1b/gymmmmm666/releases/latest"
const REQUEST_TIMEOUT=8.0
var request_node: HTTPRequest
var root_dir: String
var build_number: int=0
var pending_tag: String=""
var can_install: Callable
var quit_game: Callable

func setup(allowed: Callable, quit_callback: Callable) -> void:
	can_install=allowed
	quit_game=quit_callback
	root_dir=OS.get_executable_path().get_base_dir()
	var version_path:=root_dir.path_join("build_number.txt")
	if not OS.has_feature("windows") or OS.has_feature("editor") or DisplayServer.get_name()=="headless" or not FileAccess.file_exists(version_path) or not FileAccess.file_exists(root_dir.path_join("DvorUpdater.exe")):
		return
	var raw:=FileAccess.get_file_as_string(version_path).strip_edges()
	if not raw.is_valid_int() or int(raw)<=0:
		return
	build_number=int(raw)
	request_node=HTTPRequest.new()
	request_node.timeout=REQUEST_TIMEOUT
	request_node.body_size_limit=1048576
	add_child(request_node)

func check_before_launch() -> bool:
	# Called by startup.gd before creating the main menu. Network failure never
	# prevents the user from playing the already-installed version.
	if not is_instance_valid(request_node):
		return false
	pending_tag=""
	var error:=request_node.request(API,PackedStringArray(["Accept: application/vnd.github+json","User-Agent: DVOR-Windows-Updater/1"]))
	if error!=OK:
		push_warning("DVOR update check could not start: %s" % error)
		return false
	var response: Array = await request_node.request_completed
	checked(int(response[0]),int(response[1]),response[2],response[3])
	if pending_tag.is_empty():
		return false
	# No prompt: install the tested release automatically, then relaunch Dvor.exe.
	if not bool(can_install.call()):
		push_warning("DVOR update available, but game state is not safe to update.")
		return false
	return install_update()

func checked(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result!=HTTPRequest.RESULT_SUCCESS or code!=200:
		print("DVOR startup update check unavailable; continuing with installed build. HTTP ",code)
		return
	var data: Variant=JSON.parse_string(body.get_string_from_utf8())
	if not data is Dictionary or bool(data.get("draft",false)) or bool(data.get("prerelease",false)):
		return
	var tag:=str(data.get("tag_name",""))
	var parts:=tag.split("-")
	if parts.size()!=4 or parts[0]!="dvor" or parts[1]!="win" or not parts[2].is_valid_int() or not Connection.valid_revision(parts[3]):
		return
	if int(parts[2])<=build_number or parts[3]==Connection.revision():
		return
	var assets: Variant=data.get("assets",[])
	if not assets is Array:
		return
	var names: Array[String]=[]
	for asset in assets:
		if asset is Dictionary:
			names.append(str(asset.get("name","")))
	if "DVOR-Windows-x64.zip" in names and "update.json" in names:
		pending_tag=tag

func install_update() -> bool:
	var temp:=OS.get_temp_dir().path_join("dvor-updater-%d-%d"% [OS.get_process_id(),Time.get_ticks_usec()])
	if DirAccess.make_dir_recursive_absolute(temp)!=OK:
		push_error("DVOR updater could not create its temporary folder.")
		return false
	var helper:=temp.path_join("DvorUpdater.exe")
	if DirAccess.copy_absolute(root_dir.path_join("DvorUpdater.exe"),helper)!=OK:
		push_error("DVOR updater executable could not be staged.")
		return false
	var pid:=OS.create_process(helper,PackedStringArray(["--root",root_dir,"--pid",str(OS.get_process_id()),"--tag",pending_tag]),true)
	if pid<=0:
		push_error("DVOR updater process could not be started.")
		return false
	quit_game.call()
	return true
