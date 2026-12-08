extends Node
signal ready_to_connect(host_link: String, guest_link: String)
signal failed(message: String)
signal stopped
const Connection=preload("res://desktop_connection.gd")
const SaveSlots=preload("res://save_slots.gd")
const PORT=8765
var pid := -1
var control := ""
var state := "idle"
var elapsed := 0.0
var invitation := ""

static func valid_address(value: String) -> bool:
	if not value.is_valid_ip_address() or value.contains(":"):
		return false
	var fields:=value.split(".")
	if fields.size()!=4:
		return false
	var a:=int(fields[0])
	var b:=int(fields[1])
	return a in [10,26,127] or (a==172 and b>=16 and b<=31) or (a==192 and b==168) or (a==100 and b>=64 and b<=127) or (a==169 and b==254)

static func addresses() -> Array[String]:
	var result: Array[String]=[]
	for value in IP.get_local_addresses():
		if valid_address(value) and not value.begins_with("127.") and not result.has(value):
			result.append(value)
	result.sort()
	# Radmin VPN commonly uses 26.x.x.x. Offer it first, without hiding LAN choices.
	var vpn: Array[String]=[]
	for value in result:
		if value.begins_with("26."):
			vpn.append(value)
	for value in vpn:
		result.erase(value)
	vpn.append_array(result)
	vpn.append("127.0.0.1")
	return vpn

func helper_path() -> String:
	return OS.get_executable_path().get_base_dir().path_join("DvorServer.exe")

func source_python() -> String:
	# Explicit opt-in from the source launcher; exported builds always use
	# their bundled helper, never an arbitrary Python on PATH.
	if not OS.has_feature("editor"): return ""
	var path:=OS.get_environment("DVOR_SOURCE_PYTHON")
	return path if not path.is_empty() and FileAccess.file_exists(path) and FileAccess.file_exists("res://online/embedded_host.py") else ""

func available() -> bool:
	return OS.get_name()=="Windows" and not OS.has_feature("web") and (FileAccess.file_exists(helper_path()) or not source_python().is_empty())

func persistent_host_root() -> String:
	return SaveSlots.persistent_directory().get_base_dir().path_join("CoopServer")

func copy_directory(source: String,destination: String) -> Error:
	var absolute:=ProjectSettings.globalize_path(destination)
	var err:=DirAccess.make_dir_recursive_absolute(absolute)
	if err!=OK and not DirAccess.dir_exists_absolute(absolute):
		return err
	var dir:=DirAccess.open(source)
	if dir==null:
		return ERR_CANT_OPEN
	dir.list_dir_begin()
	var name:=dir.get_next()
	while not name.is_empty():
		if name not in [".",".."]:
			var from:=source.path_join(name)
			var to:=destination.path_join(name)
			if dir.current_is_dir():
				err=copy_directory(from,to)
			elif not FileAccess.file_exists(to):
				err=DirAccess.copy_absolute(ProjectSettings.globalize_path(from),ProjectSettings.globalize_path(to))
			if err!=OK:
				dir.list_dir_end()
				return err
		name=dir.get_next()
	dir.list_dir_end()
	return OK

func launch(address: String,port: int) -> String:
	if state!="idle":
		return "Сервер уже запущен или завершает работу."
	if not available():
		return "Рядом с Dvor.exe нужен DvorServer.exe из того же архива."
	if not valid_address(address) or not addresses().has(address) or port<1024 or port>65535:
		return "Выбери активный IP Radmin VPN или локальной сети."
	var build:=Connection.revision()
	if build.is_empty():
		return "Не найден номер версии ПК-сборки."
	var root:=persistent_host_root()
	var old_world:=ProjectSettings.globalize_path("user://local_host").path_join("world")
	var new_world:=root.path_join("world")
	var migration_marker:=root.path_join("old_world_migrated.json")
	if not FileAccess.file_exists(migration_marker):
		if DirAccess.dir_exists_absolute(old_world):
			# Merge missing files without overwriting newer destination data. This
			# is safe to retry after an interrupted first migration.
			var migration_error:=copy_directory(ProjectSettings.localize_path(old_world),ProjectSettings.localize_path(new_world))
			if migration_error!=OK:
				return "Не удалось перенести старые данные кооператива: "+error_string(migration_error)
		var marker:=FileAccess.open(migration_marker,FileAccess.WRITE)
		if marker==null:
			return "Не удалось завершить перенос старых данных кооператива."
		marker.store_string("{\"migrated\":true}")
		marker.flush()
		marker.close()
	control=root.path_join("run_"+Crypto.new().generate_random_bytes(16).hex_encode())
	if DirAccess.make_dir_recursive_absolute(control)!=OK:
		return "Не удалось создать папку сервера."
	var args:=PackedStringArray(["--bind",address,"--port",str(port),"--revision",build,"--data",root.path_join("world"),"--control",control,"--parent",str(OS.get_process_id())])
	var executable:=helper_path()
	if not FileAccess.file_exists(executable):
		executable=source_python()
		args.insert(0,ProjectSettings.globalize_path("res://online/embedded_host.py"))
	pid=OS.create_process(executable,args,false)
	if pid<=0:
		cleanup()
		return "Не удалось запустить DvorServer.exe."
	state="starting"
	elapsed=0.0
	invitation=""
	return ""

func request_stop() -> void:
	if state=="idle" or state=="stopping":
		return
	state="stopping"
	elapsed=0.0
	invitation=""
	if not control.is_empty():
		var marker:=FileAccess.open(control.path_join("stop"),FileAccess.WRITE)
		if marker!=null:
			marker.store_string("stop")
			marker.close()

func cleanup() -> void:
	if not control.is_empty():
		for name in ["status.json","status.json.tmp","stop"]:
			DirAccess.remove_absolute(control.path_join(name))
		DirAccess.remove_absolute(control)
	control=""
	pid=-1
	state="idle"
	elapsed=0.0
	invitation=""

func _process(dt: float) -> void:
	if state=="idle":
		return
	elapsed+=dt
	if state=="starting":
		var path:=control.path_join("status.json")
		if FileAccess.file_exists(path):
			var data: Variant=JSON.parse_string(FileAccess.get_file_as_string(path))
			if data is Dictionary:
				if str(data.get("state"))=="error":
					var message:=str(data.get("message","Ошибка запуска сервера."))
					request_stop()
					failed.emit(message)
					return
				var host_link:=str(data.get("host",""))
				var guest_link:=str(data.get("guest",""))
				if str(data.get("state"))=="ready" and not Connection.parse_link(host_link).is_empty() and not Connection.parse_link(guest_link).is_empty():
					invitation=guest_link
					DirAccess.remove_absolute(path)
					state="running"
					elapsed=0.0
					ready_to_connect.emit(host_link,guest_link)
					return
		if elapsed>35.0:
			request_stop()
			failed.emit("Сервер не запустился. Проверь выбранный IP, порт и защитник Windows.")
			return
	if state=="stopping" and elapsed>8.0 and pid>0 and OS.is_process_running(pid):
		OS.kill(pid)
	if pid>0 and not OS.is_process_running(pid):
		var expected:=state=="stopping"
		cleanup()
		if expected:
			stopped.emit()
		else:
			failed.emit("Локальный сервер завершил работу. Проверь IP и DvorServer.exe.")

func _exit_tree() -> void:
	# The helper also holds a parent-process handle: crashes cannot orphan a server.
	request_stop()
