extends Node3D
## NPC crowd entry point. State and API remain here; subsystems are in res://npc/.
const Roster = preload("res://npc/roster.gd")
const PlayerInteractions = preload("res://npc/player_interactions.gd")
const Leisure = preload("res://npc/leisure.gd")
const Navigation = preload("res://npc/navigation.gd")
const Training = preload("res://npc/training.gd")
const Presentation = preload("res://npc/presentation.gd")
const Duels = preload("res://npc/duels.gd")
const Tick = preload("res://npc/tick.gd")

const ResidentEvents=preload("res://npc/resident_events.gd")
signal resident_sport_event(id:int,kind:String,data:Dictionary)
var sport_replica_seq: int=-1
func resident_event_total(role:String,kind:String)->int:
	return ResidentEvents.total(self,role,kind)
func record_sport_event(id:int,kind:String,data:Dictionary={})->bool:
	return ResidentEvents.collect(self,id,kind,data)

const Cosmetics = preload("res://cosmetic_catalog.gd")
const Train = preload("res://npc_training.gd")
const Meet=preload("res://meet_residents.gd")
const CheckpointBalance=preload("res://training_balance.gd")
const Origins = preload("res://npc_origins.gd")
const Physique=preload("res://anatomical_physique.gd")
const Genetics = preload("res://genetics.gd")
const Social = preload("res://npc_social.gd")
const Life = preload("res://npc_life.gd")
const Invitation = preload("res://npc_invitation.gd")
const Events = preload("res://district_events.gd")
const Conversation = preload("res://npc_conversation_bank.gd")
var event_banner: Label
var human_points: Dictionary = {}
var notice_clock := 0.0
var traffic_clock := 0.0
var court_spacing_clock := 0.0
const COURT_BODY_GAP := 0.85
var traffic: Array[Vector3] = []
var player_notice: Dictionary = {}
const Layout = preload("res://station_layout.gd")
const Remote = preload("res://remote_athlete.gd")
const CharacterCollision=preload("res://character_collision.gd")
const AthleteWalkStyle = preload("res://walk_style.gd")
const AthleteRunStyle = preload("res://run_style.gd")
const DistrictPopulation = preload("res://district_population.gd")
const District = preload("res://district_map.gd")
const COUNT = DistrictPopulation.COUNT
var floor_points: Array[Vector3] = []
var rest_points: Array[Vector3] = []
var route_cache: Dictionary = {}
const ROUTE_CACHE_LIMIT=256
const Weather = preload("res://visual_weather.gd")
var navigation_ready := false
var render_metadata_clock := 1.0
const PATH = "user://park_npcs.json"

func roster_path() -> String:
	if OS.get_cmdline_user_args().has("--smoke-save"):
		return "user://park_npcs_smoke_%d.json" % OS.get_process_id()
	return PATH
const SPAWNS = [Vector3(-1.6,0,5.4),Vector3(1.8,0,5.5),Vector3(4.0,0,-4.4),Vector3(-4.4,0,-4.4),Vector3(0,0,-4.1)]
const FLOOR = [Vector3(-2.2,0,2.8),Vector3(1.2,0,3.0),Vector3(5.5,0,2.1),Vector3(-2.1,0,-4.0),Vector3(1.2,0,-4.0)]
var profiles: Array = []
# Only the host's private, migrated copy can use the local presentation path.
# External/network callers always pass through render_roster's full validation.
var _checked_local_profiles: Array = []
var agents: Array = []
var actors: Array = []
# Slots are stable network identities, not a population headcount. Dormant slots
# own their career history but no scene node, collision, station or simulation.
var population_target: int=COUNT
var population_retry:=0.0
var population_requested:=-1
var request_expiry:=0

func population_count(rows: Array) -> int:
	return Roster.population_count(self, rows)

func population_settings() -> Dictionary:
	return Roster.population_settings(self)

func request_population(n:int) -> bool:
	return Roster.request_population(self, n)

func apply_population_target(n:int)->void:
	Roster.apply_population_target(self, n)

func protected_resident(id:int) -> bool:
	return Roster.protected_resident(self, id)

func population_spawn(id:int) -> Vector3:
	return Roster.population_spawn(self, id)

func reconcile_population() -> void:
	Roster.reconcile_population(self)

var owner_game: Node
var authority := false
var online := false
var grid := AStarGrid2D.new()
const MAX_STEP = 1.0 / 60.0
const NETWORK_INTERVAL = 0.35
const EQUIPMENT_MOUNT_DURATION := 0.62
const EQUIPMENT_EXIT_DURATION := 0.62

static func equipment_exit_blend(elapsed: float) -> float:
	return clampf(1.0-clampf(elapsed,0.0,EQUIPMENT_EXIT_DURATION)/EQUIPMENT_EXIT_DURATION,0.0,1.0)

static func snapshot_mounted(phase: String,blend: float) -> bool:
	return phase in ["mount","train","failed"] or (phase=="exit" and blend>0.001)
var network_clock := 0.0
var npc_alive_clock := 0.0
var save_clock := 0.0
var last_packet := -1
var world_epoch := -1
var world_sequence := 0
var join_clock := 0.0
var local_storage := true
var disk_save_task: int=-1
const DiskSave=preload("res://npc_disk_save.gd")
# A world_duel is a real sequential pair of sets, not a predicted or stored record.
var world_duel: Dictionary = {}
var guest_duel: Dictionary = {}
var duel_pending := 0.0
var duel_lease := 0.0
var duel: Dictionary:
	get:
		if not authority:
			return guest_duel
		return world_duel if str(world_duel.get("role",role_key()))==role_key() else {}
var local_event_clock := 0.0
# Use the actual built benches. One reservation per physical bench.
const BENCHES = District.SEAT_CENTERS
const TRAINING_SPOTS = Layout.FLOOR_POINTS
const PUSHUP_CHANCE := 0.12
const FLOOR_RESERVATION_PHASES = ["walk","mount","train","exit","failed","fall"]
var training_spots: Array[Vector3] = []
const GATE = Vector3(0,0,8.5)

func setup(game: Node) -> void:
	Roster.setup(self, game)

func _path_blocked(candidate: Vector3) -> bool:
	return Navigation._path_blocked(self, candidate)

func prepare_navigation() -> void:
	Navigation.prepare_navigation(self)

func load_local_roster() -> void:
	Roster.load_local_roster(self)

static func finite_number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))

func valid_profiles(value: Array, legacy: bool = false) -> bool:
	return Roster.valid_profiles(self, value, legacy)

func become_authority(saved: Array, checkpoint: Array = []) -> void:
	Roster.become_authority(self, saved, checkpoint)

func checkpoint_data() -> Array:
	return Roster.checkpoint_data(self)

# Retire transient reservations only. Do not disturb a workout, its station,
# earned repetitions, progression, neighbours, position or team membership.
static func retire_fight_state(a: Dictionary, id: int, old_gang: Dictionary) -> void:
	var retired: bool=bool(a.get("gang_fighting",false)) or bool(a.get("arena_fighting",false)) or int(a.get("arena_ring",-1))>=0 or a.get("social_kind","") in ["argument","arena_prepare","arena_watch","shadowbox"] or (old_gang.get("kind","") in ["gather","battle"] and id in old_gang.get("ids",[]))
	if retired and a.get("phase","rest") in ["social","social_walk","rest"]:
		a.merge({"phase":"rest","social_kind":"","path":[],"seat":-1,"social_target":-1,"speed":0.0,"timer":2.0,"speech":"","speech_left":0.0},true)
	for k in a.keys():
		if str(k).begins_with("arena_") or k in ["gang_fighting","gang_frame","conflict_cooldown"]: a.erase(k)
	var e: Dictionary=a.get("district_event",{})
	if e.get("kind","") in ["cup","rivalry"] or e.get("stage","") in ["cup","arena"]:
		a.district_event=Events.fresh()
		a.district_event.serial=e.get("serial",0)
	var g: Dictionary=a.get("gang_state",{})
	if g.get("kind","") in ["gather","battle"] or g.get("request","")=="contest":
		if not a.has("retired_group_v11"): a.retired_group_v11=g.duplicate(true)
		# Keep historic balances/receipts and normalize only the obsolete pending event.
		g.merge({"kind":"","left":12.0,"ids":[],"scores":[],"line":"","request":"","request_team":-1,"next":300.0},true)

func decode_vector(v: Array) -> Vector3:
	return Roster.decode_vector(self, v)

static func valid_vector_data(value: Variant) -> bool:
	if not value is Array or value.size()!=3:
		return false
	for item in value:
		if not finite_number(item):
			return false
	return true

func restore_checkpoint(value: Array) -> void:
	Roster.restore_checkpoint(self, value)

func init_social(a: Dictionary,i: int) -> void:
	Roster.init_social(self, a, i)

func talk_role_for(id: int) -> String:
	return PlayerInteractions.talk_role_for(self, id)

func talk_ready(id: int) -> bool:
	return PlayerInteractions.talk_ready(self, id)

func talk_busy(id: int) -> bool:
	return PlayerInteractions.talk_busy(self, id)

func begin_player_talk(id: int,role: String,point: Vector3) -> String:
	return PlayerInteractions.begin_player_talk(self, id, role, point)

func enter_player_talk(id: int,point: Vector3) -> void:
	PlayerInteractions.enter_player_talk(self, id, point)

func end_player_talk(id: int,role: String) -> void:
	PlayerInteractions.end_player_talk(self, id, role)

func player_talk_tick(i: int,dt: float) -> bool:
	return PlayerInteractions.player_talk_tick(self, i, dt)

func talk_action(id: int,action: String) -> String:
	return PlayerInteractions.talk_action(self, id, action)

func apply_talk_action(id: int,role: String,action: String,point: Vector3,_legacy_line: String="") -> String:
	return PlayerInteractions.apply_talk_action(self, id, role, action, point, _legacy_line)

func role_key() -> String:
	return str(owner_game.online_connection.role) if online and is_instance_valid(owner_game) and is_instance_valid(owner_game.online_connection) else "solo"

func say(i: int,words: String,duration: float=4.5) -> void:
	PlayerInteractions.say(self, i, words, duration)

func resolve_character_collision(role: String,point: Vector3,id: int,attacker_mass: float,speed: float) -> void:
	PlayerInteractions.resolve_character_collision(self, role, point, id, attacker_mass, speed)

func event_for(role: String,kind: String,point: Vector3,id: int=-1,ex: int=0,kg: float=0.0,grip: int=0,value: float=0.0) -> void:
	PlayerInteractions.event_for(self, role, kind, point, id, ex, kg, grip, value)

func player_event(kind: String,point: Vector3,id: int=-1,ex: int=0,kg: float=0.0,grip: int=0,value: float=0.0) -> void:
	PlayerInteractions.player_event(self, kind, point, id, ex, kg, grip, value)

func social_route(i: int,destination: Vector3,kind: String,duration: float,exact:bool=false) -> bool:
	return Leisure.social_route(self, i, destination, kind, duration,exact)


func safe_destination(p: Vector3) -> Vector3:
	return Navigation.safe_destination(self, p)

func clear_view(from: Vector3,to: Vector3) -> bool:
	return Navigation.clear_view(self, from, to)

func face_point(a: Dictionary,to: Vector3,dt: float) -> void:
	Navigation.face_point(self, a, to, dt)

func local_point(i: int,alternate: bool=false) -> Vector3:
	return Navigation.local_point(self, i, alternate)

func stroll_point(i: int) -> Vector3:
	return Navigation.stroll_point(self, i)

func take_seat(i: int,duration: float) -> bool:
	return Leisure.take_seat(self, i, duration)

func build_training_spots() -> void:
	Navigation.build_training_spots(self)

func floor_spot_index(point: Vector3) -> int:
	return Navigation.floor_spot_index(self, point)

func floor_spot_allowed(point: Vector3) -> bool:
	return Navigation.floor_spot_allowed(self, point)

func floor_training_point(i: int) -> Variant:
	return Navigation.floor_training_point(self, i)


func can_chat(i: int) -> bool:
	return Leisure.can_chat(self, i)

func seek_chat(i: int) -> bool:
	return Leisure.seek_chat(self, i)

func pair_valid(i: int,j: int) -> bool:
	return Leisure.pair_valid(self, i, j)

func release_pair(i: int) -> void:
	Leisure.release_pair(self, i)

func arrive_chat(i: int) -> bool:
	return Leisure.arrive_chat(self, i)

func seek_observation(i: int,kind: String,duration: float) -> bool:
	return Leisure.seek_observation(self, i, kind, duration)

func begin_social(i: int,humans: Array=[]) -> bool:
	return Leisure.begin_social(self, i, humans)

func social_tick(i: int,dt: float,humans: Array) -> void:
	Leisure.social_tick(self, i, dt, humans)

func near_walk_blocked(from: Vector3,to: Vector3) -> bool:
	return Navigation.near_walk_blocked(self, from, to)

func pedestrian_clear(i: int,from: Vector3,to: Vector3) -> bool:
	return Navigation.pedestrian_clear(self, i, from, to)

func abandon_walk(i: int) -> void:
	Navigation.abandon_walk(self, i)

func advance_path(i: int,dt: float,limit: float) -> bool:
	return Navigation.advance_path(self, i, dt, limit)

func update_traffic() -> void:
	Navigation.update_traffic(self)

func collect_humans() -> void:
	Tick.collect_humans(self)

func notice_players() -> void:
	Tick.notice_players(self)

func cell(p: Vector3) -> Vector2i:
	return Navigation.cell(self, p)

# Local, authoritative crowd spacing. No physics bodies or extra agents.
static func on_south_court(p: Vector3) -> bool:
	return absf(p.x)<=9.0 and p.z>=26.0 and p.z<=35.0

func court_clearance(i: int,point: Vector3,reserve_goals: bool=false) -> float:
	return Navigation.court_clearance(self, i, point, reserve_goals)

func open_court_destination(i: int,desired: Vector3) -> Variant:
	return Navigation.open_court_destination(self, i, desired)

func court_spacing_priority(a: Dictionary) -> int:
	return Navigation.court_spacing_priority(self, a)

func resolve_court_crowding() -> void:
	Navigation.resolve_court_crowding(self)

func cell_available(id: Vector2i) -> bool:
	return Navigation.cell_available(self, id)

func open_cell(p: Vector3) -> Vector2i:
	return Navigation.open_cell(self, p)

func home_point(i: int, alternate: bool) -> Vector3:
	return Navigation.home_point(self, i, alternate)

func build_home_points() -> void:
	Navigation.build_home_points(self)

func cached_route(start: Vector2i,end: Vector2i) -> Array:
	return Navigation.cached_route(self, start, end)

func route(from: Vector3,to: Vector3) -> Array:
	return Navigation.route(self, from, to)

func compress_route(ids: Array[Vector2i]) -> Array:
	return Navigation.compress_route(self, ids)

func start_meet_heat(event_id:int,tier:int,ex:int,kg:float,player_station:int)->bool:
	return Training.start_meet_heat(self, event_id, tier, ex, kg, player_station)

func start_meet_series_heat(event_id:int,tier:int,ex:int,kg:float,player_station:int,series_id:int,round_index:int,wanted:Array,cards:Array)->bool:
	return Meet.start(self,event_id,tier,ex,kg,player_station,series_id,round_index,wanted,cards)

func retry_meet_series_unstarted(event_id:int)->bool:
	return Meet.retry_unstarted(self,event_id)

func end_meet_series_heat(event_id:int,keep_series:bool)->void:
	Meet.close(self,event_id,keep_series)

func meet_scores(event_id:int)->Array:
	return Training.meet_scores(self, event_id)

func meet_lane_reserved(station:int)->bool:
	return Training.meet_lane_reserved(self, station)

func end_meet_heat(event_id:int)->void:
	Training.end_meet_heat(self, event_id)

func occupied() -> Array:
	return Training.occupied(self)

func pick_station(ex: int, i: int, humans: Array, competition:bool=false) -> int:
	return Training.pick_station(self, ex, i, humans, competition)

func begin_plan(i: int, humans: Array) -> void:
	Training.begin_plan(self, i, humans)

func record_value(p: Dictionary,a: Dictionary) -> float:
	return Training.record_value(self, p, a)

func react_to_set(i: int,failed: bool) -> void:
	Training.react_to_set(self, i, failed)

func finish(i: int) -> void:
	Training.finish(self, i)

func simulate(dt: float, humans: Array) -> void:
	Training.simulate(self, dt, humans)

func start_failure(i: int,fall: bool) -> void:
	Training.start_failure(self, i, fall)


func snapshots() -> Array:
	return Presentation.snapshots(self)

func visual_gait_intent(state: Array,a: Dictionary) -> float:
	return Presentation.visual_gait_intent(self, state, a)

func render_roster(ps: Array, states: Array, checkpoint: Array = [], refresh_metadata: bool = true, sample_ms: int=-1, stream_epoch: int=-1, pose_frames: Array=[]) -> void:
	Presentation.render_roster(self, ps, states, checkpoint, refresh_metadata, sample_ms, stream_epoch, pose_frames)

func _render_local_roster(refresh_metadata: bool) -> void:
	Presentation._render_local_roster(self, refresh_metadata)

func _present_roster(ps: Array, states: Array, checkpoint: Array, refresh_metadata: bool, sample_ms: int, stream_epoch: int, pose_frames: Array) -> void:
	Presentation._present_roster(self, ps, states, checkpoint, refresh_metadata, sample_ms, stream_epoch, pose_frames)

func update_nameplates() -> void:
	Presentation.update_nameplates(self)

func wait_disk_save() -> void:
	Roster.wait_disk_save(self)

func _exit_tree() -> void:
	wait_disk_save()

func persist(background: bool=false) -> void:
	Roster.persist(self, background)

func handle_duel_action(data: Dictionary,humans: Array) -> void:
	Duels.handle_duel_action(self, data, humans)

func invitation_agent(id: int) -> Dictionary:
	return Duels.invitation_agent(self, id)

func invitation_busy() -> bool:
	return Duels.invitation_busy(self)

func invitation_valid(id: int, pending: bool=false) -> bool:
	return Duels.invitation_valid(self, id, pending)

func invitation_station_available(ex: int,id: int,humans: Array) -> bool:
	return Duels.invitation_station_available(self, ex, id, humans)

func make_player_invitation(last_id: int, humans: Array, bench_limit: float, front_ready: bool) -> Dictionary:
	return Duels.make_player_invitation(self, last_id, humans, bench_limit, front_ready)

func hold_player_invitation(id: int) -> void:
	Duels.hold_player_invitation(self, id)

func release_player_invitation(id: int) -> void:
	Duels.release_player_invitation(self, id)

func refresh_event_banner() -> void:
	Presentation.refresh_event_banner(self)

# Rare, authority-owned leisure groups. Membership is presentation-only
# and expires as soon as a member leaves the shared walk.
var party_clock:float=35.0
var party_serial:int=0
func tick_parties(dt:float)->void:
	Leisure.tick_parties(self, dt)

func step(dt: float, humans: Array) -> void:
	Tick.step(self, dt, humans)

func conversation_data(id: int) -> Dictionary:
	return PlayerInteractions.conversation_data(self, id)

func can_converse(id: int,point: Vector3,radius: float=2.4) -> bool:
	return PlayerInteractions.can_converse(self, id, point, radius)

func nearest_conversation(point: Vector3,radius: float=2.4) -> int:
	return PlayerInteractions.nearest_conversation(self, point, radius)

static func score(ex: int,reps: int,hold: float) -> float:
	return floorf(maxf(hold,0.0)*10.0)/10.0 if ex==4 else float(maxi(reps,0))

func world_duel_active() -> bool:
	return Duels.world_duel_active(self)

func duel_active() -> bool:
	return Duels.duel_active(self)

func start_duel(i: int,ex: int,kg: float,humans: Array,shared: bool=false) -> String:
	return Duels.start_duel(self, i, ex, kg, humans, shared)

func start_world_duel(i: int,ex: int,kg: float,humans: Array,shared: bool,participant: String) -> String:
	return Duels.start_world_duel(self, i, ex, kg, humans, shared, participant)

func begin_duel_player(station: int) -> bool:
	return Duels.begin_duel_player(self, station)

func submit_duel_player(ex: int,kg: float,grip: int,reps: int,hold: float) -> bool:
	return Duels.submit_duel_player(self, ex, kg, grip, reps, hold)

func submit_world_duel(ex: int,kg: float,grip: int,reps: int,hold: float) -> bool:
	return Duels.submit_world_duel(self, ex, kg, grip, reps, hold)

func cancel_duel() -> void:
	Duels.cancel_duel(self)

func dismiss_duel() -> void:
	Duels.dismiss_duel(self)

func cancel_world_duel() -> void:
	Duels.cancel_world_duel(self)
