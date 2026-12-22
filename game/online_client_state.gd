extends Node
## Replicated world, weather and save state; transport and dispatch live in online_client.gd.
signal connected
signal connection_failed(reason: String)
signal save_failed(reason: String)
signal save_acknowledged(slot: int, revision: int, deleted: bool)
signal saves_confirmed
signal roster_changed
signal record_board_changed
const PROTOCOL = 1
const WORLD_SYNC = 14
const SaveSlots = preload("res://save_slots.gd")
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
var npc_meet_requests:Array=[]
var meet_clock:float=0.0
var meet_ms:int=0
var meet_key:String=""
func meet_now()->float:return meet_clock+maxf(0.0,float(Time.get_ticks_msec()-meet_ms)/1000.0)
var requested_population: int=-1
var npc_talk_replies: Array = []
var npc_stations: Array = []
var player_stations: Dictionary = {}
var player_motion: Dictionary = {}
var denied_station := -1
var weather_wetness:=-1.0
var weather_climate_age:=-1.0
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

func clear_world() -> void:
	ready_online = false
	connecting = false
	players.clear()
	player_sample_ms.clear()
	player_pose_frames.clear()
	npc_pose_frames.clear()
	npc_sample_ms=-1
	player_revisions.clear()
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
	npc_talk_actions.clear();requested_population=-1;npc_meet_requests.clear()
	npc_talk_replies.clear()
	npc_stations.clear()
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
	if not (raw_mode is int or raw_mode is float) or not is_finite(float(raw_mode)) or float(raw_mode)<0.0 or float(raw_mode)>7.0 or float(raw_mode)!=floorf(float(raw_mode)):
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
		var water:Variant=data.get("wetness",-1.0)
		var age:Variant=data.get("climate_age",-1.0)
		if data.has("wetness") or data.has("climate_age"):
			if not (water is int or water is float) or not (age is int or age is float) or not is_finite(float(water)) or not is_finite(float(age)) or float(water)<0.0 or float(water)>1.0 or float(age)<0.0 or float(age)>=480.0: return
			var climate:=preload("res://weather/climate.gd").new()
			climate.choose(int(raw_mode),float(water),float(age))
			climate.advance(clampf(latency_seconds,0.0,2.0))
			weather_wetness=climate.wetness
			weather_climate_age=climate.age
		else:
			weather_wetness=-1.0
			weather_climate_age=-1.0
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
