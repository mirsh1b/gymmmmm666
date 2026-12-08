extends Node
signal connected
signal connection_failed(reason: String)
signal save_failed(reason: String)
signal saves_confirmed
signal roster_changed
signal record_board_changed
const PROTOCOL = 1
var peer := WebSocketPeer.new()
var ready_online := false
var role := ""
var players: Dictionary = {}
var outfits: Dictionary = {}
var player_plates: Dictionary = {}
var record_board: Array = []
var npc_owner := ""
var npc_profiles: Array = []
var npc_states: Array = []
var npc_revision := 0
var npc_epoch := -1
var npc_sequence := -1
var npc_checkpoint: Array = []
var npc_stations: Array = []
var player_stations: Dictionary = {}
var player_motion: Dictionary = {}
var denied_station := -1
var weather_mode := 0
var rack_stacks: Array = [[15],[15]]
var weather_revision := 0
var saves: Array = [null, null, null]
var count := 0
var status := "Подключение к двору…"
var key := ""
var build := ""
var hello_sent := false
var connecting := false
var elapsed := 0.0
var operation := 0
var pending_operations: Dictionary = {}
var district_clock_offset := 0.0
var district_clock_ready := false
var district_ping_at := -1.0
var district_ping_interval := 0.0

func district_time() -> float:
	return float(Time.get_ticks_msec())/1000.0+district_clock_offset if ready_online and district_clock_ready else -1.0

func request_district_clock() -> void:
	district_ping_at=float(Time.get_ticks_msec())/1000.0
	send({"type":"district_clock"})

func connect_browser() -> void:
	if not OS.has_feature("web"):
		return
	var origin := str(JavaScriptBridge.eval("location.origin", true))
	key = str(JavaScriptBridge.eval("new URLSearchParams(location.hash.slice(1)).get('key') || ''", true))
	build = str(JavaScriptBridge.eval("location.pathname.split('/')[2] || ''", true))
	if key.is_empty():
		connection_failed.emit("Открой приватную ссылку, которую дал хозяин сервера.")
		return
	var url := origin.replace("https://", "wss://").replace("http://", "ws://") + "/ws"
	connect_to_world(url, key, build)

func connect_to_world(url: String, token: String, version: String) -> void:
	key = token
	build = version
	peer = WebSocketPeer.new()
	peer.inbound_buffer_size = 524288
	peer.outbound_buffer_size = 524288
	hello_sent = false
	var err := peer.connect_to_url(url)
	if err != OK:
		connection_failed.emit("Не удалось подключиться: " + error_string(err))
		return
	connecting = true
	elapsed = 0.0

func send(data: Dictionary) -> Error:
	if peer.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return ERR_CONNECTION_ERROR
	return peer.send_text(JSON.stringify(data))

func fail_connection(reason: String) -> void:
	ready_online = false
	district_clock_ready = false
	district_ping_at = -1.0
	connecting = false
	status = reason + (" Есть неподтверждённые сохранения." if not pending_operations.is_empty() else "")
	players.clear()
	outfits.clear()
	player_plates.clear()
	player_stations.clear()
	player_motion.clear()
	record_board.clear()
	record_board_changed.emit()
	npc_owner = ""
	npc_profiles.clear()
	npc_states.clear()
	npc_checkpoint.clear()
	npc_stations.clear()
	npc_epoch = -1
	npc_sequence = -1
	npc_revision += 1
	count = 0
	peer.close()
	roster_changed.emit()
	connection_failed.emit(status)

func _process(dt: float) -> void:
	if not connecting and not ready_online:
		return
	peer.poll()
	var state := peer.get_ready_state()
	if state == WebSocketPeer.STATE_OPEN:
		if not hello_sent:
			hello_sent = true
			send({"type": "hello", "protocol": PROTOCOL, "key": key, "build": build})
		while peer.get_available_packet_count() > 0:
			var data = JSON.parse_string(peer.get_packet().get_string_from_utf8())
			if data is Dictionary:
				handle_packet(data)
				if not connecting and not ready_online:
					return
	elif state == WebSocketPeer.STATE_CLOSED:
		fail_connection("Связь с сервером потеряна. Перезайди по исходной ссылке.")
		return
	if ready_online:
		district_ping_interval += dt
		if district_ping_interval >= 12.0:
			district_ping_interval=0.0
			request_district_clock()
	if connecting:
		elapsed += dt
		if elapsed > 15.0:
			fail_connection("Сервер не отвечает. Проверь, запущен ли он у хозяина.")

func handle_packet(data: Dictionary) -> void:
	match str(data.get("type", "")):
		"welcome":
			if int(data.get("world_sync",0)) < 3:
				fail_connection("Обнови online/host.py на компьютере хозяина и перезапусти сервер. Эта версия требует синхронизацию мира 3.")
				return
			rack_stacks = data.get("racks",[[15],[15]])
			weather_mode = clampi(int(data.get("weather",0)),0,2)
			weather_revision += 1
			player_stations = data.get("player_stations",{})
			player_motion = data.get("player_motion",{})
			role = str(data.get("role", ""))
			saves = data.get("saves", [null, null, null])
			players = data.get("players", {})
			outfits = data.get("outfits", {})
			player_plates=data.get("player_plates",{})
			count = int(data.get("count", 1))
			ready_online = true
			district_clock_ready=false
			district_ping_interval=0.0
			request_district_clock()
			connecting = false
			status = "В сети"
			connected.emit()
			roster_changed.emit()
		"district_clock":
			if district_ping_at>=0.0 and data.get("seconds") is float:
				var received := float(Time.get_ticks_msec())/1000.0
				var rtt := received-district_ping_at
				if rtt>=0.0 and rtt<3.0:
					district_clock_offset=float(data.seconds)-(district_ping_at+received)*0.5
					district_clock_ready=true
				district_ping_at=-1.0
		"record_board":
			var entries: Variant = data.get("entries",[])
			if entries is Array:
				record_board = entries
				record_board_changed.emit()
		"npc_roster":
			var epoch := int(data.get("epoch",-1))
			var sequence := int(data.get("sequence",-1))
			if epoch < npc_epoch or (epoch == npc_epoch and sequence < npc_sequence):
				return
			npc_epoch = epoch
			npc_sequence = sequence
			npc_owner = str(data.get("owner",""))
			npc_profiles = data.get("profiles",[])
			npc_states = data.get("states",[])
			npc_checkpoint = data.get("checkpoint",[])
			npc_stations = data.get("stations",[])
			rack_stacks = data.get("racks",rack_stacks)
			npc_revision += 1
		"weather":
			weather_mode = clampi(int(data.get("mode",0)),0,2)
			weather_revision += 1
		"station_denied":
			denied_station = int(data.get("station",-1))
		"state":
			rack_stacks = data.get("racks",rack_stacks)
			var id := str(data.get("role", ""))
			var snapshot = data.get("state")
			if id != role and snapshot is Array and snapshot.size() == 19:
				players[id] = snapshot
				outfits[id] = data.get("outfit",[])
				player_plates[id]=data.get("plates",null)
				player_stations[id]=int(data.get("station",-1))
				player_motion[id]=data.get("motion",{})
		"left":
			players.erase(str(data.get("role", "")))
			outfits.erase(str(data.get("role", "")))
			player_plates.erase(str(data.get("role","")))
			player_stations.erase(str(data.get("role","")))
			player_motion.erase(str(data.get("role","")))
		"count":
			count = int(data.get("count", 0))
			roster_changed.emit()
		"saved":
			pending_operations.erase(int(data.get("op", -1)))
			if pending_operations.is_empty():
				saves_confirmed.emit()
		"save_error":
			save_failed.emit(str(data.get("message", "Ошибка сохранения на сервере.")))
		"error":
			fail_connection(str(data.get("message", "Сервер отклонил подключение.")))

func write_slot(slot: int, data: Dictionary) -> Error:
	if not ready_online:
		return ERR_CONNECTION_ERROR
	operation += 1
	var snapshot := data.duplicate(true)
	snapshot["saved_at"] = Time.get_datetime_string_from_system(false, true)
	var err := send({"type": "save", "slot": slot, "op": operation, "data": snapshot})
	if err == OK:
		saves[slot] = snapshot
		pending_operations[operation] = slot
	return err

func delete_slot(slot: int) -> Error:
	if not ready_online:
		return ERR_CONNECTION_ERROR
	operation += 1
	var err := send({"type": "delete", "slot": slot, "op": operation})
	if err == OK:
		saves[slot] = null
		pending_operations[operation] = slot
	return err

func leave_world() -> void:
	if ready_online:
		send({"type": "leave_world"})
		npc_owner = ""
		denied_station = -1
		npc_revision += 1
