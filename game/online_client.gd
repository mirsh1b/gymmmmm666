extends "res://online_client_state.gd"
## Connection lifecycle, packet dispatch and outgoing writes.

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

const WORLD_COMMANDS = ["npc_talk_action","npc_talk_reply","npc_duel_action","npc_duel_reply","npc_social_event","npc_population_request","npc_meet_request"]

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
	if str(data.get("type","")) in ["state","npc_update"] and peer.get_current_outbound_buffered_amount() > SNAPSHOT_BACKLOG:
		return ERR_BUSY
	if str(data.get("type","")) in WORLD_COMMANDS and npc_epoch<0:
		return ERR_UNAVAILABLE
	var packet: String=JSON.stringify(stamp_world_command(data))
	if compressed_world and str(data.get("type",""))=="npc_update":
		packet=compress_npc_packet(packet)
	return peer.send_text(packet)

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

func handle_packet(data: Dictionary) -> void:
	if data.get("type")=="npc_zip":
		if not compressed_world:
			return
		data=decompress_npc_packet(data)
		if data.is_empty():
			return
	var kind:=str(data.get("type",""))
	if kind in ["npc_talk_action","npc_talk_reply","npc_duel_action","npc_duel_reply","npc_social_event","npc_population_request","npc_meet_request"] and int(data.get("epoch",npc_epoch))!=npc_epoch:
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
			meet_clock=float(data.get("meet_clock",0));meet_ms=Time.get_ticks_msec();meet_key=str(int(data.get("meet_key",0)))
			if int(data.get("world_sync",0)) < WORLD_SYNC:
				fail_connection("Обнови online/host.py на компьютере хозяина и перезапусти сервер. Эта версия требует синхронизацию мира %d." % WORLD_SYNC)
				return
			apply_racks(data)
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
		"record_board":
			var revision: int=int(data.get("revision",record_board_revision+1))
			var entries: Variant = data.get("entries",[])
			if revision>record_board_revision and entries is Array:
				record_board_revision=revision
				record_board = entries
				record_board_changed.emit()
		"npc_meet_request":
			if role==npc_owner and npc_meet_requests.size()<8:npc_meet_requests.append(data)
		"npc_population_request":
			var amount:Variant=data.get("count")
			if (amount is int or amount is float) and is_finite(float(amount)) and int(amount)==amount and amount>=1 and amount<=30 and role==npc_owner:
				requested_population=int(amount)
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
				npc_talk_actions.clear();requested_population=-1;npc_meet_requests.clear()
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
