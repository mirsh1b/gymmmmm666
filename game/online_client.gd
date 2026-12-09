extends Node
signal connected
signal connection_failed(reason: String)
signal save_failed(reason: String)
signal save_acknowledged(slot: int, revision: int, deleted: bool)
signal saves_confirmed
signal roster_changed
signal record_board_changed
signal gang_treasury_changed
const PROTOCOL = 1
const WORLD_SYNC = 14
const SaveSlots = preload("res://save_slots.gd")
var arena_slots: Array=[{},{}]
var party_supported:=false
var party_state:Dictionary={}
var party_revision: int=-1
var party_inputs:Array=[]
var party_error: String=""
var gang_treasury: Dictionary={"revision":-1,"team":-1,"balance":0,"balances":[0,0],"influence_bonus":[0.0,0.0,0.0],"pending_support":[false,false],"team_support":false,"ledger":[]}
var gang_treasury_replies: Array=[]
var arena_replies: Array=[]
var arena_revision := -1
var player_revisions: Dictionary = {}
var rack_revision := -1
var server_weather_revision := -1
const SNAPSHOT_BACKLOG = 262144
const MAX_WORLD_BYTES = 2097152
var compressed_world:=false
var npc_ack_supported:=false
var npc_ack_ms: int=-1
var peer: WebSocketPeer = WebSocketPeer.new()
var ready_online := false
var role := ""
var players: Dictionary = {}
var player_sample_ms: Dictionary={}
var player_pose_frames: Dictionary={}
var npc_pose_frames: Array=[]
const PLAYER_POSE_LIMIT=24
const NPC_POSE_LIMIT=8
var npc_sample_ms: int=-1
var outfits: Dictionary = {}
var player_plates: Dictionary = {}
var record_board: Array = []
var record_board_revision: int = -1
var npc_owner := ""
var npc_profiles: Array = []
var npc_states: Array = []
var npc_revision := 0
var npc_epoch := -1
var npc_sequence := -1
var npc_checkpoint: Array = []
var npc_social_events: Array = []
var npc_duel_actions: Array = []
var npc_duel_replies: Array = []
var npc_talk_actions: Array = []
var npc_talk_replies: Array = []
var npc_stations: Array = []
var player_stations: Dictionary = {}
var player_motion: Dictionary = {}
var denied_station := -1
var weather_mode := 0
var weather_time_mode := 0
var shared_time_supported := false
var weather_hour_anchor := 12.0
var weather_received_ms := 0
var server_weather_sample := -1.0
var weather_ping_ms := -1
var rack_stacks: Array = [[15],[15],[15]]
var weather_revision := 0
var saves: Array = [null, null, null, null]
var save_states: Array = [{"revision":0,"deleted":false},{"revision":0,"deleted":false},{"revision":0,"deleted":false},{"revision":0,"deleted":false}]
var count := 0
var status := "Подключение к двору…"
var key := ""
var build := ""
var hello_sent := false
var connecting := false
var elapsed := 0.0
var operation := 0
var save_session := ""
var pending_operations: Dictionary = {}
var confirmed_saves: Array = [null,null,null,null]
var save_error_revision := 0
var world_warning := ""
var last_world_frame_ms := 0
var world_url := ""
var resume_role := ""
var reconnecting := false
var retries := 0
var retry_delay := 0.0
const MAX_RETRIES = 4
const PACKETS_PER_FRAME = 64
const PING_INTERVAL: float = 3.0
const PONG_TIMEOUT_MS: int = 60000
const SAVE_ACK_TIMEOUT_MS: int = 15000
const SAVE_RETRIES = 3
var ping_clock: float = 0.0
var heartbeat_supported: bool = false
var last_pong_ms: int = 0
var last_packet_ms: int = 0

func connect_browser() -> void:
	if not OS.has_feature("web"):
		return
	# Native builds must compile without the optional browser singleton.
	if not Engine.has_singleton("JavaScriptBridge"):
		connection_failed.emit("Браузерный модуль недоступен.")
		return
	var bridge: Object = Engine.get_singleton("JavaScriptBridge")
	var origin: String = str(bridge.call("eval", "location.origin", true))
	key = str(bridge.call("eval", "new URLSearchParams(location.hash.slice(1)).get('key') || ''", true))
	build = str(bridge.call("eval", "location.pathname.split('/')[2] || ''", true))
	if key.is_empty():
		connection_failed.emit("Открой приватную ссылку, которую дал хозяин сервера.")
		return
	var url := origin.replace("https://", "wss://").replace("http://", "ws://") + "/ws"
	connect_to_world(url, key, build)

func connect_to_world(url: String, token: String, version: String) -> void:
	# Explicit new connection creates a new save stream. Automatic retries
	# call open_socket() instead and keep this identifier and pending writes.
	if not pending_operations.is_empty() and (url!=world_url or token!=key or version!=build):
		connection_failed.emit("Есть неподтверждённые сохранения другого профиля.")
		return
	var replay: bool=not pending_operations.is_empty() and not resume_role.is_empty()
	if not replay:
		save_session=Crypto.new().generate_random_bytes(16).hex_encode()
		operation=0
		resume_role=""
	key = token
	build = version
	world_url = url
	reconnecting = replay
	retries = 0
	open_socket()

func open_socket() -> void:
	peer = WebSocketPeer.new()
	peer.inbound_buffer_size = 8388608
	peer.max_queued_packets = 2048
	peer.outbound_buffer_size = 4194304
	hello_sent = false
	var err := peer.connect_to_url(world_url)
	if err != OK:
		if reconnecting:
			schedule_retry("Не удалось подключиться: " + error_string(err))
		else:
			fail_connection("Не удалось подключиться: " + error_string(err))
		return
	connecting = true
	elapsed = 0.0

func can_send_snapshot() -> bool:
	return ready_online and peer.get_ready_state()==WebSocketPeer.STATE_OPEN and peer.get_current_outbound_buffered_amount()<=SNAPSHOT_BACKLOG

const WORLD_COMMANDS = ["npc_talk_action","npc_talk_reply","npc_duel_action","npc_duel_reply","npc_social_event","gang_treasury_action"]

func stamp_world_command(data: Dictionary) -> Dictionary:
	if str(data.get("type","")) not in WORLD_COMMANDS:
		return data
	var packet: Dictionary=data.duplicate()
	packet.epoch=npc_epoch
	return packet

func send(data: Dictionary) -> Error:
	if peer.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return ERR_CONNECTION_ERROR
	# State snapshots replace older frames; never queue them behind a slow link.
	if (str(data.get("type","")) in ["state","npc_update"] or (str(data.get("type",""))=="party_input" and int(data.get("attack",0))==0 and int(data.get("target",0))==0) or (str(data.get("type",""))=="arena_frame" and int(data.get("event",0))==0)) and peer.get_current_outbound_buffered_amount() > SNAPSHOT_BACKLOG:
		return ERR_BUSY
	if str(data.get("type","")) in WORLD_COMMANDS and npc_epoch<0:
		return ERR_UNAVAILABLE
	var packet: String=JSON.stringify(stamp_world_command(data))
	if compressed_world and str(data.get("type",""))=="npc_update":
		packet=compress_npc_packet(packet)
	return peer.send_text(packet)

func request_gang_treasury(action: String) -> String:
	if not ready_online or action!="support":
		return ""
	var request_id: String=Crypto.new().generate_random_bytes(16).hex_encode()
	if send({"type":"gang_treasury_action","action":action,"request_id":request_id})!=OK:
		return ""
	return request_id

func apply_gang_treasury(data: Variant) -> void:
	if not data is Dictionary:
		return
	var revision: Variant=data.get("revision",-1)
	if not (revision is int or revision is float) or not is_finite(float(revision)) or float(revision)<=float(gang_treasury.get("revision",-1)):
		return
	var team_value: Variant=data.get("team",-1)
	if not (team_value is int or team_value is float) or not is_finite(float(team_value)) or int(team_value)!=team_value or int(team_value)<-1 or int(team_value)>1:
		return
	var team_id:=int(team_value)
	var balance: Variant=data.get("balance",0)
	var bonus: Variant=data.get("influence_bonus",[])
	var support: Variant=data.get("pending_support",false)
	if not (balance is int or balance is float) or not is_finite(float(balance)) or float(balance)<0.0 or float(balance)>1000000.0:
		return
	if not bonus is Array or bonus.size()!=3 or not support is bool:
		return
	for value in bonus:
		if not (value is int or value is float) or not is_finite(float(value)) or absf(float(value))>20.0:
			return
	var balances: Array=[0,0]
	var supports: Array=[false,false]
	if team_id in [0,1]:
		balances[team_id]=int(balance)
		supports[team_id]=support
	var ledger: Variant=data.get("ledger",[])
	gang_treasury={"revision":int(revision),"team":team_id,"balance":int(balance),
		"balances":balances,"influence_bonus":[float(bonus[0]),float(bonus[1]),float(bonus[2])],
		"pending_support":supports,"team_support":support,
		"ledger":ledger.duplicate(true) if ledger is Array else []}
	gang_treasury_changed.emit()

static func compress_npc_packet(packet: String) -> String:
	var raw:=packet.to_utf8_buffer()
	if raw.size()<4096 or raw.size()>MAX_WORLD_BYTES:
		return packet
	var packed:=raw.compress(FileAccess.COMPRESSION_GZIP)
	if packed.is_empty():
		return packet
	var wrapper:=JSON.stringify({"type":"npc_zip","payload":Marshalls.raw_to_base64(packed)})
	return wrapper if wrapper.length()<raw.size() else packet

static func decompress_npc_packet(data: Dictionary) -> Dictionary:
	var payload: Variant=data.get("payload")
	if not payload is String or payload.length()>MAX_WORLD_BYTES:
		return {}
	var packed:=Marshalls.base64_to_raw(payload)
	if packed.is_empty():
		return {}
	var raw:=packed.decompress_dynamic(MAX_WORLD_BYTES,FileAccess.COMPRESSION_GZIP)
	if raw.is_empty():
		return {}
	var decoded: Variant=JSON.parse_string(raw.get_string_from_utf8())
	return decoded if decoded is Dictionary and decoded.get("type")=="npc_roster" else {}

func clear_world() -> void:
	ready_online = false
	connecting = false
	players.clear()
	player_sample_ms.clear()
	player_pose_frames.clear()
	npc_pose_frames.clear()
	npc_sample_ms=-1
	player_revisions.clear()
	arena_revision=-1
	rack_revision=-1
	server_weather_revision=-1
	server_weather_sample=-1.0
	weather_ping_ms=-1
	outfits.clear()
	player_plates.clear()
	record_board_revision=-1
	player_stations.clear()
	player_motion.clear()
	record_board.clear()
	record_board_changed.emit()
	npc_owner = ""
	npc_profiles.clear()
	npc_states.clear()
	npc_checkpoint.clear()
	npc_social_events.clear()
	npc_duel_actions.clear()
	npc_duel_replies.clear()
	npc_talk_actions.clear()
	npc_talk_replies.clear()
	npc_stations.clear()
	gang_treasury={"revision":-1,"team":-1,"balance":0,"balances":[0,0],"influence_bonus":[0.0,0.0,0.0],"pending_support":[false,false],"team_support":false,"ledger":[]}
	gang_treasury_replies.clear()
	arena_slots=[{},{}]
	party_supported=false
	party_state.clear()
	party_revision=-1
	party_inputs.clear()
	party_error=""
	arena_replies.clear()
	denied_station=-1
	last_world_frame_ms=0
	last_pong_ms=0
	last_packet_ms=0
	ping_clock=0.0
	heartbeat_supported=false
	compressed_world=false
	npc_ack_supported=false
	npc_ack_ms=-1
	world_warning=""
	npc_epoch = -1
	npc_sequence = -1
	npc_revision += 1
	count = 0
	peer.close()
	roster_changed.emit()

func fail_connection(reason: String) -> void:
	reconnecting=false
	clear_world()
	print("Online failure: ",reason)
	status=reason + (" Есть неподтверждённые сохранения." if not pending_operations.is_empty() else "")
	connection_failed.emit(status)

func schedule_retry(reason: String) -> void:
	if OS.has_feature("web") or resume_role.is_empty() or retries>=MAX_RETRIES:
		fail_connection(reason)
		return
	clear_world()
	reconnecting=true
	retry_delay=2.0+float(retries)*2.0
	status="Связь потеряна · переподключение %d/%d"% [retries+1, MAX_RETRIES]
	print("Online retry: ",reason)

func _process(dt: float) -> void:
	if reconnecting and not connecting and not ready_online:
		retry_delay-=dt
		if retry_delay<=0.0:
			retries+=1
			open_socket()
		return
	if not connecting and not ready_online:
		return
	peer.poll()
	var state := peer.get_ready_state()
	if state == WebSocketPeer.STATE_OPEN:
		if not hello_sent:
			hello_sent = true
			send({"type": "hello", "protocol": PROTOCOL, "key": key, "build": build, "save_session":save_session,"compressed_world":true,"npc_ack":true})
		var processed:=0
		while peer.get_available_packet_count() > 0 and processed<PACKETS_PER_FRAME:
			processed+=1
			var data = JSON.parse_string(peer.get_packet().get_string_from_utf8())
			if data is Dictionary:
				last_packet_ms=Time.get_ticks_msec()
				handle_packet(data)
				if not connecting and not ready_online:
					return
	elif state == WebSocketPeer.STATE_CLOSED:
		schedule_retry("Связь с сервером потеряна. Перезайди по исходной ссылке.")
		return
	if ready_online:
		var now: int = Time.get_ticks_msec()
		if heartbeat_supported:
			ping_clock+=dt
			if ping_clock>=PING_INTERVAL:
				ping_clock=0.0
				weather_ping_ms=Time.get_ticks_msec()
				send({"type":"ping","echo_ms":weather_ping_ms})
		if heartbeat_supported and last_pong_ms>0 and now-maxi(last_pong_ms,last_packet_ms)>PONG_TIMEOUT_MS:
			schedule_retry("Сервер перестал отвечать на проверку связи.")
			return
		if save_ack_expired(now):
			retry_pending_saves(now)
	if connecting:
		elapsed += dt
		if elapsed > 15.0:
			schedule_retry("Сервер не отвечает. Проверь, запущен ли он у хозяина.")

func save_ack_expired(now: int) -> bool:
	for value in pending_operations.values():
		if not value is Dictionary:
			continue
		var entry: Dictionary = value
		if entry.has("sent_ms") and now-int(entry.get("sent_ms", now))>SAVE_ACK_TIMEOUT_MS:
			return true
	return false

func retry_pending_saves(now: int) -> void:
	# Replaying ordered idempotent writes must not reset a healthy connection.
	var ids: Array=pending_operations.keys()
	ids.sort()
	for op in ids:
		var entry: Dictionary=pending_operations[op]
		if int(entry.get("attempts",0))>=SAVE_RETRIES:
			status="Сохранение ожидает ответа сервера. Не закрывай игру."
			entry.sent_ms=now
			continue
		var packet: Dictionary={"type":"delete" if entry.data==null else "save","slot":int(entry.slot),"op":int(op),"revision":int(entry.get("revision",0))}
		if entry.data!=null:
			packet.data=entry.data
		if send(packet)!=OK:
			break
		entry.attempts=int(entry.get("attempts",0))+1
		entry.sent_ms=now

func append_player_pose(id: String,state: Array,stamp: int) -> void:
	var frames: Array=player_pose_frames.get(id,[])
	frames.append({"state":state,"sample_ms":stamp,"received_ms":Time.get_ticks_msec()})
	while frames.size()>PLAYER_POSE_LIMIT:
		frames.pop_front()
	player_pose_frames[id]=frames

func take_player_poses(id: String) -> Array:
	var frames: Array=player_pose_frames.get(id,[])
	player_pose_frames.erase(id)
	return frames

func take_npc_poses() -> Array:
	var frames: Array=npc_pose_frames
	npc_pose_frames=[]
	return frames

func accept_player_revision(data: Dictionary,id: String) -> bool:
	if id not in ["host","guest"]:
		return false
	var revision:=int(data.get("revision",int(player_revisions.get(id,-1))+1))
	if revision<=int(player_revisions.get(id,-1)):
		return false
	player_revisions[id]=revision
	return true

func apply_racks(data: Dictionary) -> void:
	var racks: Variant=data.get("racks")
	var revision:=int(data.get("rack_revision",rack_revision+1))
	if revision<rack_revision or not racks is Array or racks.size()!=3:
		return
	rack_revision=revision
	rack_stacks=racks

func normalize_saves(value: Variant) -> Array:
	# Pad older snapshots without shifting existing profiles.
	var result: Array=[]
	result.resize(SaveSlots.SLOT_COUNT)
	result.fill(null)
	if value is Array:
		for i in range(mini(value.size(),SaveSlots.SLOT_COUNT)):
			if value[i] is Dictionary:
				result[i]=value[i].duplicate(true)
	return result

func normalize_save_states(value: Variant, profiles: Array) -> Array:
	var result: Array=[]
	for i in range(SaveSlots.SLOT_COUNT):
		var revision:=int(profiles[i].get("_coop_revision",0)) if i<profiles.size() and profiles[i] is Dictionary else 0
		var deleted:=false
		if value is Array and i<value.size() and value[i] is Dictionary:
			var raw: Variant=value[i].get("revision",revision)
			if (raw is int or raw is float) and is_finite(float(raw)) and float(raw)>=0.0 and float(raw)==floorf(float(raw)):
				revision=int(raw)
			deleted=bool(value[i].get("deleted",false))
		result.append({"revision":revision,"deleted":deleted})
	return result

func refresh_optimistic_slot(slot: int) -> void:
	saves[slot]=confirmed_saves[slot]
	var newest: int=-1
	for id in pending_operations:
		var entry: Dictionary=pending_operations[id]
		if int(entry.slot)==slot and int(id)>newest:
			newest=int(id)
			saves[slot]=entry.data

func acknowledge_save(op: int,reported_slot: int,reported_revision: int = -1) -> bool:
	if not pending_operations.has(op):
		return false
	var entry: Dictionary=pending_operations[op]
	var slot: int=int(entry.slot)
	if slot!=reported_slot or slot<0 or slot>=SaveSlots.SLOT_COUNT:
		return false
	var revision:=int(entry.get("revision",0))
	if reported_revision>=0:
		revision=reported_revision
	while save_states.size()<SaveSlots.SLOT_COUNT:
		save_states.append({"revision":0,"deleted":false})
	save_states[slot]={"revision":revision,"deleted":entry.data==null}
	confirmed_saves[slot]=entry.data
	# Every operation contains a full slot (or deletion). Once a newer
	# version is committed, older pending writes must never be replayed.
	for id in pending_operations.keys():
		if int(id)<=op and int(pending_operations[id].slot)==slot:
			pending_operations.erase(id)
	refresh_optimistic_slot(slot)
	save_acknowledged.emit(slot,revision,entry.data==null)
	return true

# Keep configuration revisions separate from clock samples. A newer
# heartbeat with the same revision corrects the day/night clock only.
func apply_weather_state(data: Dictionary, latency_seconds: float=0.0) -> void:
	var raw_mode: Variant=data.get("mode")
	var raw_revision: Variant=data.get("revision",server_weather_revision+1)
	if not (raw_mode is int or raw_mode is float) or not is_finite(float(raw_mode)) or float(raw_mode)<0.0 or float(raw_mode)>2.0 or float(raw_mode)!=floorf(float(raw_mode)):
		return
	if not (raw_revision is int or raw_revision is float) or not is_finite(float(raw_revision)) or float(raw_revision)<0.0 or float(raw_revision)!=floorf(float(raw_revision)):
		return
	var revision: int=int(raw_revision)
	if revision<server_weather_revision:
		return
	var raw_time: Variant=data.get("time_mode")
	var raw_hour: Variant=data.get("hour")
	var raw_sample: Variant=data.get("sample")
	var full: bool=(raw_time is int or raw_time is float) and (raw_hour is int or raw_hour is float) and (raw_sample is int or raw_sample is float)
	if full:
		if not is_finite(float(raw_time)) or float(raw_time)<0.0 or float(raw_time)>4.0 or float(raw_time)!=floorf(float(raw_time)) or not is_finite(float(raw_hour)) or float(raw_hour)<0.0 or float(raw_hour)>=24.0 or not is_finite(float(raw_sample)):
			return
		if revision==server_weather_revision and float(raw_sample)<=server_weather_sample:
			return
		if revision==server_weather_revision and (int(raw_mode)!=weather_mode or int(raw_time)!=weather_time_mode):
			return
		shared_time_supported=true
		weather_time_mode=int(raw_time)
		weather_hour_anchor=fposmod(float(raw_hour)+(clampf(latency_seconds,0.0,2.0)/60.0 if weather_time_mode==0 else 0.0),24.0)
		weather_received_ms=Time.get_ticks_msec()
		server_weather_sample=float(raw_sample)
	elif revision<=server_weather_revision or shared_time_supported:
		return
	server_weather_revision=revision
	weather_mode=int(raw_mode)
	weather_revision+=1

func weather_hour_now() -> float:
	if weather_time_mode!=0:
		return weather_hour_anchor
	return fposmod(weather_hour_anchor+maxf(0.0,float(Time.get_ticks_msec()-weather_received_ms))/60000.0,24.0)

func handle_packet(data: Dictionary) -> void:
	if data.get("type")=="npc_zip":
		if not compressed_world:
			return
		data=decompress_npc_packet(data)
		if data.is_empty():
			return
	var kind:=str(data.get("type",""))
	if kind in ["npc_talk_action","npc_talk_reply","npc_duel_action","npc_duel_reply","npc_social_event"] and int(data.get("epoch",npc_epoch))!=npc_epoch:
		return
	match kind:
		"pong":
			last_pong_ms=Time.get_ticks_msec()
			var sample: Variant=data.get("weather_state")
			if sample is Dictionary:
				var latency: float=0.0
				if weather_ping_ms>=0 and data.get("echo_ms",-1)==weather_ping_ms:
					latency=float(last_pong_ms-weather_ping_ms)/2000.0
				apply_weather_state(sample,latency)
		"welcome":
			if int(data.get("world_sync",0)) < WORLD_SYNC:
				fail_connection("Обнови online/host.py на компьютере хозяина и перезапусти сервер. Эта версия требует синхронизацию мира %d." % WORLD_SYNC)
				return
			apply_racks(data)
			apply_gang_treasury(data.get("gang_treasury",{}))
			player_revisions=data.get("player_revision",{}).duplicate(true)
			server_weather_revision=-1
			server_weather_sample=-1.0
			shared_time_supported=false
			var initial_weather: Variant=data.get("weather_state")
			if initial_weather is Dictionary:
				apply_weather_state(initial_weather)
			else:
				apply_weather_state({"mode":data.get("weather",0),"revision":maxi(0,int(data.get("weather_revision",0)))})
			player_stations = data.get("player_stations",{})
			player_motion = data.get("player_motion",{})
			var assigned_role:=str(data.get("role",""))
			if assigned_role not in ["host","guest"] or (reconnecting and assigned_role!=resume_role):
				fail_connection("Сервер вернул другой профиль.")
				return
			var resumed:=reconnecting
			role=assigned_role
			resume_role=role
			saves = normalize_saves(data.get("saves", []))
			save_states = normalize_save_states(data.get("save_states", []),saves)
			confirmed_saves = saves.duplicate(true)
			players = data.get("players", {})
			player_sample_ms=data.get("player_sample_ms",{})
			player_pose_frames.clear()
			for id in players:
				if id!=role and players[id] is Array and players[id].size()==19:
					append_player_pose(str(id),players[id],int(player_sample_ms.get(id,-1)))
			outfits = data.get("outfits", {})
			player_plates=data.get("player_plates",{})
			count = int(data.get("count", 1))
			ready_online = true
			party_supported=bool(data.get("party_supported",false))
			heartbeat_supported=bool(data.get("heartbeat",false))
			compressed_world=bool(data.get("compressed_world",false))
			npc_ack_supported=bool(data.get("npc_ack",false))
			last_pong_ms=Time.get_ticks_msec()
			last_packet_ms=last_pong_ms
			ping_clock=PING_INTERVAL
			connecting = false
			status = "В сети"
			reconnecting=false
			if resumed:
				# Retrying identical save/delete operations is idempotent. Replay in order.
				var ids: Array = pending_operations.keys()
				ids.sort()
				for op in ids:
					var entry: Dictionary=pending_operations[op]
					var packet: Dictionary={"type":"delete" if entry.data==null else "save","slot":int(entry.slot),"op":int(op),"revision":int(entry.get("revision",0))}
					if entry.data!=null: packet.data=entry.data
					if send(packet)!=OK:
						schedule_retry("Не удалось отправить сохранения после восстановления связи.")
						return
					entry.sent_ms=Time.get_ticks_msec()
					entry.attempts=0
					saves[int(entry.slot)]=entry.data
			# Do not reset the retry budget until the replayed writes are acknowledged.
			if pending_operations.is_empty():
				retries=0
			connected.emit()
			roster_changed.emit()
		"gang_treasury":
			apply_gang_treasury(data)
		"gang_treasury_reply":
			apply_gang_treasury(data.get("treasury",{}))
			if gang_treasury_replies.size()<16:
				gang_treasury_replies.append(data.duplicate(true))
		"party_state":
			var rev:int=int(data.get("revision",-1))
			if rev>party_revision:
				party_revision=rev
				party_state=data.duplicate(true)
		"party_input":
			if party_inputs.size()<64:
				party_inputs.append(data.duplicate(true))
		"party_error":
			party_error=str(data.get("message","Группа недоступна."))
		"arena_state":
			var rings: Variant=data.get("slots",[])
			var revision:=int(data.get("revision",arena_revision+1))
			if revision>arena_revision and rings is Array and rings.size()==2 and rings[0] is Dictionary and rings[1] is Dictionary:
				arena_revision=revision
				arena_slots=rings
		"arena_reply":
			# Claim replies carry the entire authoritative arena snapshot, not
			# just the local slot. Apply it before the director consumes the reply.
			if data.has("slots") and data.has("revision"):
				handle_packet({"type":"arena_state","slots":data.slots,"revision":data.revision})
			if arena_replies.size()<8:
				arena_replies.append(data)
		"record_board":
			var revision: int=int(data.get("revision",record_board_revision+1))
			var entries: Variant = data.get("entries",[])
			if revision>record_board_revision and entries is Array:
				record_board_revision=revision
				record_board = entries
				record_board_changed.emit()
		"npc_talk_action":
			if npc_talk_actions.size()<32:
				npc_talk_actions.append(data)
		"npc_talk_reply":
			if npc_talk_replies.size()<8:
				npc_talk_replies.append(data)
		"npc_duel_action":
			if npc_duel_actions.size()<16:
				npc_duel_actions.append(data)
		"npc_duel_reply":
			if npc_duel_replies.size()<16:
				npc_duel_replies.append(data)
		"npc_social_event":
			if npc_social_events.size()<32:
				npc_social_events.append(data)
		"npc_ack":
			if npc_ack_supported and npc_owner==role and int(data.get("epoch",-1))==npc_epoch:
				var seq:=int(data.get("sequence",-1))
				if seq>npc_sequence:
					npc_sequence=seq
					npc_ack_ms=Time.get_ticks_msec()
					last_world_frame_ms=npc_ack_ms
					world_warning=""
					apply_racks(data)
					apply_gang_treasury(data.get("gang_treasury",{}))
		"npc_roster":
			var epoch := int(data.get("epoch",-1))
			var sequence := int(data.get("sequence",-1))
			if epoch < npc_epoch or (epoch == npc_epoch and sequence <= npc_sequence):
				return
			if epoch!=npc_epoch:
				npc_pose_frames.clear()
				npc_social_events.clear()
				npc_duel_actions.clear()
				npc_duel_replies.clear()
				npc_talk_actions.clear()
				npc_talk_replies.clear()
			npc_epoch = epoch
			npc_sequence = sequence
			npc_sample_ms=int(data.get("sample_ms",-1))
			npc_owner = str(data.get("owner",""))
			npc_profiles = data.get("profiles",[])
			npc_states = data.get("states",[])
			if npc_owner!=role and not npc_states.is_empty():
				npc_pose_frames.append({"states":npc_states,"sample_ms":npc_sample_ms,"received_ms":Time.get_ticks_msec(),"epoch":epoch})
				while npc_pose_frames.size()>NPC_POSE_LIMIT:
					npc_pose_frames.pop_front()
			npc_checkpoint = data.get("checkpoint",[])
			npc_stations = data.get("stations",[])
			apply_racks(data)
			apply_gang_treasury(data.get("gang_treasury",{}))
			npc_revision += 1
			last_world_frame_ms = Time.get_ticks_msec()
			world_warning = ""
		"world_error":
			world_warning = str(data.get("message","Ошибка синхронизации NPC."))
		"weather":
			apply_weather_state(data)
		"station_denied":
			denied_station = int(data.get("station",-1))
		"state":
			apply_racks(data)
			var id := str(data.get("role", ""))
			var snapshot = data.get("state")
			if snapshot is Array and snapshot.size()==19 and accept_player_revision(data,id) and id!=role:
				players[id] = snapshot
				player_sample_ms[id]=int(data.get("sample_ms",-1))
				append_player_pose(id,snapshot,int(player_sample_ms[id]))
				outfits[id] = data.get("outfit",[])
				player_plates[id]=data.get("plates",null)
				player_stations[id]=int(data.get("station",-1))
				player_motion[id]=data.get("motion",{})
		"left":
			if not accept_player_revision(data,str(data.get("role",""))): return
			players.erase(str(data.get("role", "")))
			player_sample_ms.erase(str(data.get("role","")))
			player_pose_frames.erase(str(data.get("role","")))
			outfits.erase(str(data.get("role", "")))
			player_plates.erase(str(data.get("role","")))
			player_stations.erase(str(data.get("role","")))
			player_motion.erase(str(data.get("role","")))
		"count":
			count = int(data.get("count", 0))
			roster_changed.emit()
		"saved":
			var op := int(data.get("op",-1))
			if not acknowledge_save(op,int(data.get("slot",-1)),int(data.get("revision",-1))):
				return
			if pending_operations.is_empty():
				retries=0
				saves_confirmed.emit()
		"save_error":
			var op := int(data.get("op",-1))
			var reported_slot:=int(data.get("slot",-1))
			if reported_slot>=0 and reported_slot<SaveSlots.SLOT_COUNT:
				var state: Variant=data.get("save_state")
				if state is Dictionary:
					save_states[reported_slot]={"revision":int(state.get("revision",0)),"deleted":bool(state.get("deleted",false))}
				if data.has("save"):
					var remote: Variant=data.get("save")
					if remote==null or remote is Dictionary:
						saves[reported_slot]=remote
						confirmed_saves[reported_slot]=remote
			if not pending_operations.has(op):
				return
			var slot := int(pending_operations[op].slot)
			pending_operations.erase(op)
			refresh_optimistic_slot(slot)
			if pending_operations.is_empty():
				retries=0
			save_error_revision += 1
			save_failed.emit(str(data.get("message", "Ошибка сохранения на сервере.")))
		"error":
			var reason:=str(data.get("message", "Сервер отклонил подключение."))
			if reconnecting and reason.contains("уже подключён"):
				schedule_retry(reason)
			else:
				fail_connection(reason)

func write_slot(slot: int, data: Dictionary) -> Error:
	if slot<0 or slot>=SaveSlots.SLOT_COUNT:
		return ERR_INVALID_PARAMETER
	if not ready_online:
		return ERR_CONNECTION_ERROR
	while save_states.size()<SaveSlots.SLOT_COUNT:
		save_states.append({"revision":0,"deleted":false})
	operation += 1
	var snapshot := data.duplicate(true)
	var revision:=maxi(int(snapshot.get("_coop_revision",0)),int(save_states[slot].get("revision",0))+1)
	snapshot["_coop_revision"]=revision
	snapshot["saved_at"] = Time.get_datetime_string_from_system(false, true)
	var err := send({"type": "save", "slot": slot, "op": operation, "revision":revision,"data": snapshot})
	if err == OK:
		saves[slot] = snapshot
		pending_operations[operation] = {"slot":slot,"data":snapshot,"revision":revision,"sent_ms":Time.get_ticks_msec()}
	return err

func delete_slot(slot: int, requested_revision: int = -1) -> Error:
	if slot<0 or slot>=SaveSlots.SLOT_COUNT:
		return ERR_INVALID_PARAMETER
	if not ready_online:
		return ERR_CONNECTION_ERROR
	while save_states.size()<SaveSlots.SLOT_COUNT:
		save_states.append({"revision":0,"deleted":false})
	var revision:=maxi(requested_revision,int(save_states[slot].get("revision",0))+1)
	operation += 1
	var err := send({"type": "delete", "slot": slot, "op": operation,"revision":revision})
	if err == OK:
		saves[slot] = null
		pending_operations[operation] = {"slot":slot,"data":null,"revision":revision,"sent_ms":Time.get_ticks_msec()}
	return err

func wait_for_saves(error_revision: int, timeout_ms: int = 10000) -> bool:
	var deadline := Time.get_ticks_msec()+timeout_ms
	while (ready_online or reconnecting) and save_error_revision==error_revision and not pending_operations.is_empty() and Time.get_ticks_msec()<deadline:
		await get_tree().process_frame
	return ready_online and save_error_revision==error_revision and pending_operations.is_empty()

func leave_world() -> void:
	if ready_online:
		send({"type": "leave_world"})
		npc_owner = ""
		denied_station = -1
		npc_revision += 1
