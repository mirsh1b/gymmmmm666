extends Node
# Only published, tested releases are considered updates. No source ZIP execution.
const Connection=preload("res://desktop_connection.gd")
const API="https://api.github.com/repos/mirsh1b/gymmmmm666/releases/latest"
const INTERVAL=900.0
var request_node: HTTPRequest
var dialog: ConfirmationDialog
var root_dir: String
var build_number: int=0
var offered_tag: String=""
var pending_tag: String=""
var remaining: float=0.0
var can_install: Callable
var quit_game: Callable

func setup(allowed: Callable, quit_callback: Callable) -> void:
	can_install=allowed
	quit_game=quit_callback
	root_dir=OS.get_executable_path().get_base_dir()
	var version_path:=root_dir.path_join("build_number.txt")
	if not OS.has_feature("windows") or OS.has_feature("editor") or DisplayServer.get_name()=="headless" or not FileAccess.file_exists(version_path) or not FileAccess.file_exists(root_dir.path_join("DvorUpdater.exe")):
		set_process(false)
		return
	var raw:=FileAccess.get_file_as_string(version_path).strip_edges()
	if not raw.is_valid_int() or int(raw)<=0:
		set_process(false)
		return
	build_number=int(raw)
	request_node=HTTPRequest.new()
	request_node.timeout=15.0
	request_node.body_size_limit=1048576
	add_child(request_node)
	request_node.request_completed.connect(checked)
	dialog=ConfirmationDialog.new()
	dialog.title="ДВОР · Доступно обновление"
	dialog.ok_button_text="Обновить и перезапустить"
	dialog.cancel_button_text="Позже"
	dialog.confirmed.connect(install_update)
	add_child(dialog)
	set_process(true)

func _process(dt: float) -> void:
	if not is_instance_valid(request_node) or not bool(can_install.call()):
		return
	if not pending_tag.is_empty() and pending_tag!=offered_tag and not dialog.visible:
		offered_tag=pending_tag
		dialog.dialog_text="Новая проверенная сборка доступна.\nИгра закроется и запустится после обновления.\nСохранения останутся на месте."
		dialog.popup_centered(Vector2i(580,240))
	remaining-=dt
	if remaining>0.0:
		return
	remaining=INTERVAL
	request_node.request(API,PackedStringArray(["Accept: application/vnd.github+json","User-Agent: DVOR-Windows-Updater/1"]))

func checked(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result!=HTTPRequest.RESULT_SUCCESS or code!=200:
		print("Update check unavailable: ",code)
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

func install_update() -> void:
	if not bool(can_install.call()) or offered_tag.is_empty():
		return
	var temp:=OS.get_temp_dir().path_join("dvor-updater-%d-%d"% [OS.get_process_id(),Time.get_ticks_usec()])
	if DirAccess.make_dir_recursive_absolute(temp)!=OK:
		OS.alert("Не удалось создать временную папку.","ДВОР · Обновление")
		return
	var helper:=temp.path_join("DvorUpdater.exe")
	if DirAccess.copy_absolute(root_dir.path_join("DvorUpdater.exe"),helper)!=OK:
		OS.alert("Не удалось запустить обновлятор.","ДВОР · Обновление")
		return
	var pid:=OS.create_process(helper,PackedStringArray(["--root",root_dir,"--pid",str(OS.get_process_id()),"--tag",offered_tag]),true)
	if pid<=0:
		OS.alert("Не удалось запустить обновлятор. Игра продолжит работу.","ДВОР · Обновление")
		return
	quit_game.call()
