extends Node3D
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
	var n:=0
	for a in rows:
		if a is Dictionary and not bool(a.get("population_absent",false)):n+=1
	return n

func population_settings() -> Dictionary:
	var rows:=agents
	if not authority:
		rows=owner_game.online_connection.npc_checkpoint if online and is_instance_valid(owner_game.online_connection) else []
	var n:=population_count(rows)
	var ready:=rows.size()==COUNT
	var can_edit:bool=ready and (authority if not online else role_key()=="host" and owner_game.online_connection.ready_online and not owner_game.online_connection.npc_owner.is_empty())
	var result:={"min":1,"max":COUNT,"current":n,"editable":can_edit}
	if not can_edit:result.reason="Число спортсменов задаёт хозяин двора." if ready else "Состав двора загружается."
	var target:=int(rows[0].get("population_target",n)) if ready else n
	if not authority and population_requested>0:
		if population_requested==target or Time.get_ticks_msec()>request_expiry:
			population_requested=-1
		else:target=population_requested
	if target!=n:result.pending=target
	return result

func request_population(n:int) -> bool:
	if n<1 or n>COUNT or not bool(population_settings().editable):return false
	if not authority:
		if owner_game.online_connection.send({"type":"npc_population_request","count":n})!=OK:return false
		population_requested=n;request_expiry=Time.get_ticks_msec()+6000
		return true
	apply_population_target(n)
	return true

func apply_population_target(n:int)->void:
	if n<1 or n>COUNT or not authority:return
	population_target=n
	agents[0].population_target=n
	reconcile_population()
	network_clock=NETWORK_INTERVAL

func protected_resident(id:int) -> bool:
	if Meet.protected(self,id):return true
	var a:Dictionary=agents[id]
	if (world_duel_active() and int(world_duel.get("id",-1))==id) or Events.reserved(self,id) or not str(a.get("talk_role","")).is_empty():return true
	if str(a.phase) in ["mount","train","failed","fall","exit"] or float(a.get("collision_fall",-1.0))>=0:return true
	if is_instance_valid(owner_game) and "watch_id" in owner_game:
		if owner_game.watch_id==id or (is_instance_valid(owner_game.npc_dialogue) and owner_game.npc_dialogue.target_id==id) or int(owner_game.npc_invitation.offer.get("id",-1))==id:return true
	return false

func population_spawn(id:int) -> Vector3:
	var p:Vector3=District.resident_spawn(id)
	if not navigation_ready:return p
	# If the existing yard resident or either player is already at this entry,
	# use an adjacent walkable cell rather than piling bodies onto one point.
	for distance in range(0,7):
		for step in range(1 if distance==0 else 8):
			var q:Vector3=p+Vector3.RIGHT.rotated(Vector3.UP,float(step)*PI/4)*float(distance)*.8
			if _path_blocked(q) or not pedestrian_clear(id,q+Vector3(1,0,1),q):continue
			return q
	return safe_destination(p)

func reconcile_population() -> void:
	if not authority or agents.size()!=COUNT:return
	var n:=population_count(agents)
	if n==population_target:return
	if n>population_target:
		for id in range(COUNT-1,-1,-1):
			var a:Dictionary=agents[id]
			if bool(a.get("population_absent",false)) or protected_resident(id):continue
			release_pair(id)
			a.merge({"population_absent":true,"away":true,"phase":"away","station":-1,"path":[],"speed":0.0,"seat":-1,"social_kind":"","social_target":-1,"speech":"","speech_left":0.0},true)
			a.erase("party_id")
			if id<actors.size() and is_instance_valid(actors[id]):
				remove_child(actors[id]);actors[id].queue_free();actors[id]=null
			n-=1
			if n==population_target:break
	else:
		for id in range(COUNT):
			var a:Dictionary=agents[id]
			if not bool(a.get("population_absent",false)):continue
			a.erase("population_absent")
			a.merge({"away":false,"phase":"rest","timer":1.0+float(id%3)*.25,"pos":population_spawn(id),"collision_velocity":Vector3.ZERO},true)
			n+=1
			if n==population_target:break
	_render_local_roster(true)
	network_clock=NETWORK_INTERVAL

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
	owner_game = game
	if "hud_root" in game and is_instance_valid(game.hud_root):
		event_banner=Label.new()
		game.hud_root.add_child(event_banner)
		# Separate district events from the wallet and invitation dock.
		event_banner.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		event_banner.offset_left=-420.0
		event_banner.offset_right=-16.0
		event_banner.offset_top=8.0
		event_banner.offset_bottom=78.0
		event_banner.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		event_banner.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		event_banner.add_theme_font_size_override("font_size",15)
		event_banner.add_theme_color_override("font_outline_color",Color.BLACK)
		event_banner.add_theme_constant_override("outline_size",7)
		event_banner.mouse_filter=Control.MOUSE_FILTER_IGNORE
		event_banner.hide()
	online = is_instance_valid(game.online_connection)
	# Benchmarks use a fresh in-memory resident roster and never touch player saves.
	local_storage = not online and DisplayServer.get_name()!="headless" and not OS.get_cmdline_user_args().has("--benchmark")
	if not online:
		prepare_navigation()
	if online:
		game.online_connection.send({"type":"npc_join"})
	else:
		load_local_roster()

# Only scenery belongs in the path grid and lookahead. The player movement
# query uses the player's origin and includes this resident's own visible
# model, so even the first few centimetres would be rejected. Actual steps
# still go through pedestrian_clear() against all peers and human players.
func _path_blocked(candidate: Vector3) -> bool:
	if owner_game.has_method(&"walk_static_blocked"):
		return owner_game.walk_static_blocked(candidate)
	# Lightweight park-only owners expose the original scenery query.
	return owner_game.walk_blocked(candidate)

func prepare_navigation() -> void:
	if navigation_ready or not is_instance_valid(owner_game):
		return
	grid.region = Rect2i(int(District.MIN_X*2),int(District.MIN_Z*2),int((District.MAX_X-District.MIN_X)*2)+1,int((District.MAX_Z-District.MIN_Z)*2)+1)
	grid.cell_size = Vector2(0.5,0.5)
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()
	for x in range(grid.region.position.x,grid.region.end.x):
		for z in range(grid.region.position.y,grid.region.end.y):
			var point:=Vector3(float(x)*0.5,0,float(z)*0.5)
			if _path_blocked(point):
				grid.set_point_solid(Vector2i(x,z),true)
	build_home_points()
	build_training_spots()
	navigation_ready=true

func load_local_roster() -> void:
	var saved: Array = []
	var checkpoint: Array = []
	if local_storage:
		for suffix in ["",".bak"]:
			var parsed: Variant=DiskSave.read(roster_path()+suffix)
			var candidate: Array=[]
			var states: Array=[]
			if parsed is Array:
				candidate=parsed
			elif parsed is Dictionary:
				candidate=parsed.profiles
				states=parsed.checkpoint
			if valid_profiles(candidate,true):
				saved=candidate
				checkpoint=states
				break
	become_authority(saved,checkpoint)

static func finite_number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))

func valid_profiles(value: Array, legacy: bool = false) -> bool:
	if value.size()!=COUNT and not (legacy and value.size()==5):
		return false
	for i in range(value.size()):
		if not value[i] is Dictionary:
			return false
		var p: Dictionary = value[i]
		var style: Variant=p.get("style",-1)
		if not finite_number(style) or int(style)<0 or int(style)>=Train.STYLES.size() or (i<5 and int(style)!=i) or not p.get("name") is String or not p.get("records") is Dictionary:
			return false
		for field in ["strength","endurance","growth","fatigue","recent"]:
			if not p.get(field) is Array or p[field].size()!=6:
				return false
			for item in p[field]:
				if not finite_number(item):
					return false
		for field in ["grip","grip_endurance","grip_fatigue","power","training","cursor","sets","hair"]:
			if not finite_number(p.get(field)):
				return false
		for record in p.records.values():
			if not finite_number(record):
				return false
	return true

func become_authority(saved: Array, checkpoint: Array = []) -> void:
	prepare_navigation()
	world_duel.clear()
	guest_duel.clear()
	duel_pending=0.0
	var has_saved: bool = valid_profiles(saved,true)
	_checked_local_profiles=[]
	profiles = saved.duplicate(true) if has_saved else Train.create_roster()
	var saved_count: int = profiles.size() if has_saved else 0
	if profiles.size()==5:
		profiles.append_array(DistrictPopulation.make_profiles())
	for i in range(profiles.size()):
		var p: Dictionary = profiles[i]
		for key in ["arena_skill","arena_elo","arena_ranked_wins","arena_ranked_losses","arena_relations","face_damage"]: p.erase(key)
		DistrictPopulation.civilian_profile(p)
		Train.migrate(p)
		Origins.initialize(p,i,i>=saved_count)
		p.physique_id=i
		p.physique=Physique.clean(p.get("physique",{}),p.growth,i)
		p.local_pump=Physique.clean_pump(p.get("local_pump",[]))
		Social.migrate(p)
	agents.clear()
	for i in range(COUNT):
		var spawn: Vector3 = District.resident_spawn(i)
		agents.append({"pos":spawn,"yaw":0.0,"phase":"rest","timer":0.8+float((i*7)%13)*0.63,"station":-1,"ex":1,"kg":0.0,"reps":0,"hold":0.0,"unit":0.0,"duration":2.0,"target":5,"path":[],"speed":0.0,"height":0.0,"air":-1.0,"blend":0.0,"mount_yaw":0.0,"exit_from":Vector3.ZERO,"exit_to":Vector3.ZERO,"intensity":1,"grip":0})
		Train.reset_set(agents[i])
		init_social(agents[i],i)
		Life.migrate(agents[i],i,profiles[i])
	traffic.clear()
	traffic.resize(COUNT)
	traffic.fill(Vector3.ZERO)
	traffic_clock=0.0
	notice_clock=0.0
	if has_saved and checkpoint.size()==saved.size():
		restore_checkpoint(checkpoint)
	authority = true
	population_target=clampi(int(agents[0].get("population_target",population_count(agents))),1,COUNT)
	network_clock = 1.0
	npc_alive_clock=2.0

# JSON does not preserve Vector3; serialize the actual simulation, not just poses.
func checkpoint_data() -> Array:
	var result := agents.duplicate(true)
	for i in range(result.size()):
		var a: Dictionary=result[i]
		if i<actors.size() and is_instance_valid(actors[i]):
			a.motion={"walk_phase":actors[i].actor.walk_phase,"idle_clock":actors[i].actor.idle_clock}
		for field in ["pos","exit_from","exit_to","collision_velocity"]:
			var v: Vector3 = a[field]
			a[field]=[v.x,v.y,v.z]
		var path: Array = []
		for v in a.path:
			path.append([v.x,v.y,v.z])
		a.path=path
	if not result.is_empty():
		result[0]["duel_state"]=world_duel.duplicate(true)
	return result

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
	return Vector3(float(v[0]),float(v[1]),float(v[2]))

static func valid_vector_data(value: Variant) -> bool:
	if not value is Array or value.size()!=3:
		return false
	for item in value:
		if not finite_number(item):
			return false
	return true

func restore_checkpoint(value: Array) -> void:
	if value.size() not in [5,COUNT] or value.size()>agents.size():
		return
	var restored: Array=[]
	for i in range(value.size()):
		if not value[i] is Dictionary:
			return
		var a: Dictionary=value[i].duplicate(true)
		# Reject a malformed motion checkpoint without discarding the
		# validated athlete progression. Older checkpoints have no transient
		# collision impulse, so restore that one field to a neutral vector.
		if not a.has("collision_velocity"):
			a.collision_velocity=[0.0,0.0,0.0]
		for field in ["pos","exit_from","exit_to","collision_velocity"]:
			if not valid_vector_data(a.get(field)):
				return
			a[field]=decode_vector(a[field])
		if not a.get("path") is Array:
			return
		var path: Array=[]
		for v in a.path:
			if not valid_vector_data(v):
				return
			path.append(decode_vector(v))
		a.path=path
		var defaults: Dictionary=agents[i]
		for field in defaults:
			var fallback: Variant=defaults[field]
			if not a.has(field):
				a[field]=fallback.duplicate(true) if fallback is Array or fallback is Dictionary else fallback
			elif (fallback is int or fallback is float) and not finite_number(a[field]):
				return
			elif fallback is String and not a[field] is String:
				return
			elif fallback is Array and not a[field] is Array:
				return
		if int(a.ex)<0 or int(a.ex)>=CheckpointBalance.EXERCISE_COUNT:
			return
		for field in ["pending_s","pending_e","pending_g","earned_s","earned_e","earned_g"]:
			if a[field].size()!=6:
				return
			for item in a[field]:
				if not finite_number(item):
					return
		retire_fight_state(a, i, value[0].get("gang_state",{}))
		restored.append(a)
		# A disconnected player's private world_duel ends, but the NPC's set
		# and earned work continue without teleporting or resetting stats.
		a.erase("duel_state")
		a.challenge=false
		if int(a.target)>=100000:
			a.target=maxi(1,int(a.reps)+1)
	if restored.size()==5 and agents.size()==COUNT:
		for i in range(5):
			agents[i]=restored[i]
	elif restored.size()==COUNT:
		agents=restored
	if agents[0].has("meet_field") and not Meet.valid(agents[0].meet_field,agents.size()):agents[0].erase("meet_field")
	Meet.sync_scope(self)
	var claimed_mats: Array[int]=[]
	for i in range(agents.size()):
		init_social(agents[i],i)
		Life.migrate(agents[i],i,profiles[i])
		Invitation.clear_stale_hold(agents[i])
		# Never restore an interactive invite, old dialogue or queued speech from disk.
		if not str(agents[i].get("talk_role","")).is_empty():
			end_player_talk(i,str(agents[i].talk_role))
		elif str(agents[i].get("social_kind",""))=="player_chat":
			agents[i].phase="rest"
			agents[i].social_kind=""
			agents[i].speech=""
			agents[i].speech_left=0.0
			agents[i].erase("talk_lease")
		# Legacy away state becomes a visible on-map rest; no residents disappear.
		if not bool(agents[i].get("population_absent",false)) and (bool(agents[i].away) or str(agents[i].phase)=="away"):
			agents[i].away=false
			agents[i].phase="rest"
			agents[i].social_kind=""
			agents[i].timer=1.0
		if agents[i].social_kind=="leave":
			agents[i].social_kind="arrive"
		if navigation_ready:
			var a: Dictionary=agents[i]
			var phase:=str(a.phase)
			var goal: Vector3=a.path[-1] if phase in ["walk","social_walk"] and not a.path.is_empty() else a.pos
			var floor_active:=int(a.station)<0 and Train.is_floor(int(a.ex)) and phase in FLOOR_RESERVATION_PHASES
			if floor_active and phase in ["fall","exit"]:
				goal=a.exit_from
			var mat_id:=floor_spot_index(goal) if floor_active else -1
			var duplicate_floor:=floor_active and (mat_id<0 or claimed_mats.has(mat_id))
			if duplicate_floor or (int(a.station)<0 and phase in ["walk","mount","train","failed"] and not Life.training_zone(District.zone_at(goal))):
				if phase in ["train","failed","fall"]:
					Train.apply_earned(profiles[i],a)
				Train.reset_set(a)
				a.phase="rest"
				a.station=-1
				a.timer=0.5
				a.path=[]
				a.speed=0.0
				a.height=0.0
				a.blend=0.0
				a.air=-1.0
			elif floor_active:
				claimed_mats.append(mat_id)
			elif phase in ["social","social_walk"] and not Life.allows(str(a.social_kind),District.zone_at(goal)):
				a.phase="rest"
				a.timer=0.5
				a.social_kind=""
				a.seat=-1
				a.path=[]
				a.speed=0.0

func init_social(a: Dictionary,i: int) -> void:
	var defaults: Dictionary={"visit_left":95.0+float((i*37)%101),"social_kind":"","social_time":0.0,"social_duration":0.0,"social_target":-1,"seat":-1,"speech":"","speech_left":0.0,"invite_left":45.0+float(i)*12.0,"rest_count":0,"away":false,"social_next":"","social_cooldown":0.0,"collision_fall":-1.0,"collision_direction":[0.0,0.0,0.0],"collision_heavy":false,"collision_cooldown":0.0,"collision_velocity":Vector3.ZERO}
	for key in defaults:
		if not a.has(key):
			a[key]=defaults[key]

# Conversation reservation: only the world authority may stop a resident.
# Requests never grant rewards, and partial training uses the normal finish path.
func talk_role_for(id: int) -> String:
	if id<0 or id>=COUNT:
		return ""
	if authority and id<agents.size():
		return str(agents[id].get("talk_role",""))
	if online and is_instance_valid(owner_game.online_connection) and owner_game.online_connection.npc_checkpoint.size()==COUNT:
		return str(owner_game.online_connection.npc_checkpoint[id].get("talk_role",""))
	return ""

func talk_ready(id: int) -> bool:
	if talk_role_for(id)!=role_key():
		return false
	var a: Dictionary=agents[id] if authority else owner_game.online_connection.npc_checkpoint[id]
	return str(a.phase)=="social" and str(a.social_kind)=="player_chat"

func talk_busy(id: int) -> bool:
	return not talk_role_for(id).is_empty()

func begin_player_talk(id: int,role: String,point: Vector3) -> String:
	if Meet.active(self):return "Сейчас идёт турнир. Личный вызов доступен после него."
	if not authority or id<0 or id>=agents.size():
		return "Спортсмен недоступен."
	var a: Dictionary=agents[id]
	if bool(a.away) or Vector3(a.pos).distance_to(point)>3.5:
		return "Подойди ближе к спортсмену."
	if str(a.phase) in ["mount","train","exit","failed","fall"] or float(a.get("collision_fall",-1.0))>=0.0:
		return "Спортсмен заканчивает подход. Вызови его после отдыха."
	if world_duel_active() and int(world_duel.id)==id:
		return "Соперник уже выступает. Дождись конца старта."
	if Events.reserved(self,id):
		return "Спортсмен участвует в другом событии."
	if not str(a.get("talk_role","")).is_empty() and str(a.talk_role)!=role:
		return "Другой игрок уже выбирает дисциплину с этим спортсменом."
	for j in range(agents.size()):
		if j!=id and str(agents[j].get("talk_role",""))==role:
			end_player_talk(j,role)
	var first: bool=str(a.get("talk_role","")).is_empty()
	a.talk_role=role
	a.talk_lease=10.0
	if first:
		if str(a.social_kind) in ["chat","chat_wait"]:
			release_pair(id)
		a.life.look_left=0.0
		a.life.observed=-1
		a.speech_left=0.0
		enter_player_talk(id,point)
	return ""

func enter_player_talk(id: int,point: Vector3) -> void:
	var a: Dictionary=agents[id]
	a.station=-1
	a.path=[]
	a.phase="social"
	a.social_kind="player_chat"
	a.social_target=-1
	a.social_time=0.0
	a.social_duration=1000.0
	a.seat=-1
	a.speed=0.0
	a.air=-1.0
	a.blend=0.0
	a.fall=-1.0
	a.failed=false
	face_point(a,point,0.2)
	a.speech=""
	a.speech_left=0.0

func end_player_talk(id: int,role: String) -> void:
	if id<0 or id>=agents.size():
		return
	var a: Dictionary=agents[id]
	if str(a.get("talk_role",""))!=role or role.is_empty():
		return
	a.erase("talk_role")
	a.erase("talk_lease")
	if str(a.social_kind)=="player_chat":
		a.phase="rest"
		a.social_kind=""
		a.timer=2.0
		a.speed=0.0
		a.speech=""
		a.speech_left=0.0

func player_talk_tick(i: int,dt: float) -> bool:
	var a: Dictionary=agents[i]
	var role:=str(a.get("talk_role",""))
	if role.is_empty():
		return false
	a.talk_lease=maxf(0.0,float(a.get("talk_lease",0.0))-dt)
	if float(a.talk_lease)<=0.0 or not human_points.has(role):
		end_player_talk(i,role)
		return false
	var point: Vector3=human_points[role]
	if Vector3(a.pos).distance_to(point)>4.8:
		end_player_talk(i,role)
		return false
	if str(a.phase) in ["fall","failed","exit"]:
		return false
	if str(a.phase) in ["mount","train"]:
		end_player_talk(i,role)
		return false
	if str(a.social_kind)!="player_chat":
		enter_player_talk(i,point)
	Train.recover(profiles[i],dt)
	a.social_time=fposmod(float(a.social_time)+dt,120.0)
	a.speech_left=maxf(0.0,float(a.speech_left)-dt)
	face_point(a,point,dt)
	return true

func talk_action(id: int,action: String) -> String:
	if id<0 or id>=COUNT:
		return "Спортсмен недоступен."
	if authority:
		return apply_talk_action(id,role_key(),action,owner_game.athlete.position)
	if not online or not owner_game.online_connection.ready_online:
		return "Нет связи с районом."
	var error: Error=owner_game.online_connection.send({"type":"npc_talk_action","id":id,"action":action})
	return "" if error==OK else "Не удалось связаться с районом."

func apply_talk_action(id: int,role: String,action: String,point: Vector3,_legacy_line: String="") -> String:
	if id<0 or id>=agents.size():
		return "Спортсмен недоступен."
	var a: Dictionary=agents[id]
	match action:
		"begin":
			return begin_player_talk(id,role,point)
		"end":
			end_player_talk(id,role)
		"keep":
			if str(a.get("talk_role",""))==role and Vector3(a.pos).distance_to(point)<=4.8:
				a.talk_lease=10.0
			else:
				return "Приглашение больше не активно."
		_:
			return "Недоступное действие приглашения."
	return ""

func role_key() -> String:
	return str(owner_game.online_connection.role) if online and is_instance_valid(owner_game) and is_instance_valid(owner_game.online_connection) else "solo"

func say(i: int,words: String,duration: float=4.5) -> void:
	if words.is_empty() or i<0 or i>=agents.size():
		return
	agents[i].speech=words
	agents[i].speech_left=duration

func resolve_character_collision(role: String,point: Vector3,id: int,attacker_mass: float,speed: float) -> void:
	if id<0 or id>=agents.size() or id>=profiles.size() or bool(agents[id].get("population_absent",false)) or not point.is_finite():
		return
	if not is_finite(attacker_mass) or not is_finite(speed) or speed<0.0 or speed>4.5:
		return
	var a: Dictionary=agents[id]
	var phase:=str(a.get("phase",""))
	if bool(a.get("away",false)) or talk_busy(id):
		return
	if phase in ["mount","train","exit","failed","fall"] or float(a.get("collision_fall",-1.0))>=0.0 or float(a.get("collision_cooldown",0.0))>0.0:
		return
	var target_position: Vector3=Vector3(a.pos)
	if point.distance_to(target_position)>2.0:
		return
	var direction:=target_position-point
	direction.y=0.0
	if direction.length_squared()<0.0001:
		direction=Vector3.FORWARD.rotated(Vector3.UP,float(a.yaw))
	direction=direction.normalized()
	var attacker_power: float=35.0
	if is_instance_valid(owner_game):
		if role==role_key():
			attacker_power=float(owner_game.explosive_power)
		elif online and is_instance_valid(owner_game.online_connection):
			var remote_motion: Dictionary=owner_game.online_connection.player_motion.get(role,{})
			var profile: Variant=remote_motion.get("profile",{})
			if profile is Dictionary:
				attacker_power=float(profile.get("power",35.0))
	var defender: Dictionary=profiles[id]
	var attacker_velocity:=direction*clampf(speed,0.0,4.5)
	var defender_direction:=Vector3.FORWARD.rotated(Vector3.UP,float(a.yaw))
	var defender_velocity:=defender_direction*clampf(float(a.get("speed",0.0)),0.0,4.0)
	var result: Dictionary=CharacterCollision.resolve_motion(attacker_mass,attacker_power,Train.mass(defender),float(defender.get("power",35.0)),attacker_velocity,defender_velocity,direction,1.0)
	var outcome:=str(result.get("result","block"))
	a.collision_cooldown=0.55 if outcome=="block" else 2.0
	if outcome=="block":
		var impulse:=float(result.get("defender_recoil",0.0))
		if impulse>0.0:
			var carried:=Vector3(a.get("collision_velocity",Vector3.ZERO))+direction*impulse
			a.collision_velocity=carried.limit_length(1.05)
			a.speed=maxf(0.0,float(a.speed)-impulse*0.18)
		if online:
			network_clock=NETWORK_INTERVAL
		return
	if outcome!="defender_falls":
		return
	Meet.finalize(self,id)
	a.collision_velocity=Vector3.ZERO
	a.phase="rest"
	a.station=-1
	a.path=[]
	a.social_kind=""
	a.social_target=-1
	a.speech=""
	a.speech_left=0.0
	a.speed=0.0
	a.air=-1.0
	a.blend=0.0
	a.timer=4.0
	a.collision_fall=0.0
	a.collision_direction=[direction.x,0.0,direction.z]
	a.collision_heavy=bool(result.get("heavy",false))
	if online:
		network_clock=NETWORK_INTERVAL

func event_for(role: String,kind: String,point: Vector3,id: int=-1,ex: int=0,kg: float=0.0,grip: int=0,value: float=0.0) -> void:
	if not authority:
		return
	if kind=="collision":
		resolve_character_collision(role,point,id,kg,value)
		return
	# Only the three live social notifications may change attention or relationships.
	if kind not in ["hello","record","fall"]:
		return
	var nearest: int=-1
	var distance: float=5.0
	for i in range(agents.size()):
		if bool(agents[i].get("away",false)) or (id>=0 and i!=id) or talk_busy(i) or str(agents[i].social_kind) in ["chat","chat_wait"]:
			continue
		if kind in ["hello","record","fall"] and (not can_chat(i) or float(agents[i].social_cooldown)>0.0 or not clear_view(agents[i].pos,point)):
			continue
		var dist: float=Vector3(agents[i].pos).distance_to(point)
		if dist<distance:
			distance=dist
			nearest=i
	if nearest<0:
		return
	var a: Dictionary=agents[nearest]
	if float(a.social_cooldown)>0.0 and kind in ["hello","record","fall"]:
		return
	a.social_cooldown=12.0 if kind=="hello" else 6.0
	if str(a.phase) in ["rest","social","walk","social_walk"] and not bool(a.get("challenge",false)) and str(a.social_kind) not in ["sit","chat","chat_wait"]:
		a.life.look_left=7.0 if kind=="hello" else 3.0
		if str(a.phase)=="rest":
			a.timer=maxf(float(a.timer),float(a.life.look_left))
		a.life.look_role=role
	say(nearest,Social.apply_event(profiles[nearest],role,kind,ex,kg,grip,value))

func player_event(kind: String,point: Vector3,id: int=-1,ex: int=0,kg: float=0.0,grip: int=0,value: float=0.0) -> void:
	if authority:
		event_for(role_key(),kind,point,id,ex,kg,grip,value)
	elif online:
		owner_game.online_connection.send({"type":"npc_social_event","kind":kind,"id":id,"ex":ex,"kg":kg,"grip":grip,"value":value})

func social_route(i: int,destination: Vector3,kind: String,duration: float) -> bool:
	var a: Dictionary=agents[i]
	destination=safe_destination(destination)
	# Leave room for other residents on the south exercise court.
	if on_south_court(destination) and kind in ["stroll","water","lookaround","coach","spectate"]:
		var available: Variant=open_court_destination(i,destination)
		if available==null: return false
		destination=available
	var points: Array=route(a.pos,destination)
	if points.is_empty():
		return false
	a.station=-1
	a.path=points
	a.phase="social_walk"
	a.social_kind=kind
	a.social_duration=duration
	a.social_time=0.0
	a.speed=0.0
	return true


func safe_destination(p: Vector3) -> Vector3:
	if is_instance_valid(owner_game) and _path_blocked(p):
		var id := open_cell(p)
		return Vector3(float(id.x)*0.5,0,float(id.y)*0.5)
	return p

func clear_view(from: Vector3,to: Vector3) -> bool:
	if not is_instance_valid(owner_game):
		return true
	var steps:=maxi(2,ceili(from.distance_to(to)/0.5))
	for j in range(1,steps):
		if _path_blocked(from.lerp(to,float(j)/steps)):
			return false
	return true

func face_point(a: Dictionary,to: Vector3,dt: float) -> void:
	var diff:=to-Vector3(a.pos)
	diff.y=0.0
	if diff.length_squared()>0.003:
		a.yaw=lerp_angle(float(a.yaw),atan2(-diff.x,-diff.z),1.0-exp(-dt*5.0))

func local_point(i: int,alternate: bool=false) -> Vector3:
	var h:=Life.home(profiles[i])
	var point:=home_point(i,alternate)
	if District.zone_at(point)==h or h=="street":
		return point
	var anchor: Vector3=District.ANCHORS.get(h,point)
	return safe_destination(anchor+Vector3(float(i%3)-1.0,0,float(i%5)-2.0))

func stroll_point(i: int) -> Vector3:
	var a: Dictionary=agents[i]
	var first:=local_point(i,false)
	var second:=local_point(i,true) if i>=5 else GATE
	return second if Vector3(a.pos).distance_to(first)<Vector3(a.pos).distance_to(second) else first

func take_seat(i: int,duration: float) -> bool:
	var a: Dictionary=agents[i]
	var zone:=District.zone_at(a.pos)
	var options: Array=[]
	for seat in range(BENCHES.size()):
		var bench: Vector3=BENCHES[seat]
		if District.zone_at(bench)!=zone:
			continue
		var taken:=false
		for other in agents:
			if int(other.get("seat",-1))==seat:
				taken=true
				break
		if not taken:
			options.append([Vector3(a.pos).distance_to(bench),seat])
	options.sort_custom(func(x,y): return x[0]<y[0])
	for option in options:
		var seat:=int(option[1])
		var target: Vector3=BENCHES[seat]+Vector3(0,0,0.68)
		if social_route(i,target,"sit",duration):
			a.seat=seat
			return true
	return false

func build_training_spots() -> void:
	training_spots.clear()
	for point in TRAINING_SPOTS:
		var dest: Vector3=point
		var cell:=Vector2i(roundi(dest.x*2.0),roundi(dest.z*2.0))
		if not grid.region.has_point(cell) or grid.is_point_solid(cell):
			continue
		training_spots.append(dest)

func floor_spot_index(point: Vector3) -> int:
	for i in range(training_spots.size()):
		var spot: Vector3=training_spots[i]
		if Vector2(point.x-spot.x,point.z-spot.z).length()<=0.55:
			return i
	return -1

func floor_spot_allowed(point: Vector3) -> bool:
	return floor_spot_index(point)>=0

func floor_training_point(i: int) -> Variant:
	var a: Dictionary=agents[i]

	var best: Variant=null
	var score:=INF
	var options: Array=training_spots if navigation_ready else TRAINING_SPOTS
	for point in options:
		var dest: Vector3=point
		var zone:=District.zone_at(dest)
		if zone!="workout":
			continue
		var occupied:=false
		for human in human_points.values():
			if Vector3(human).distance_to(dest)<1.6:
				occupied=true
				break
		for j in range(agents.size()):
			if j==i:
				continue
			var other: Dictionary=agents[j]
			if int(other.station)>=0 or not Train.is_floor(int(other.ex)) or str(other.phase) not in FLOOR_RESERVATION_PHASES:
				continue
			var reserved: Vector3=other.pos
			if str(other.phase)=="walk" and not other.path.is_empty():
				reserved=other.path[-1]
			elif str(other.phase) in ["fall","exit"]:
				reserved=other.exit_from
			if Vector2(reserved.x-dest.x,reserved.z-dest.z).length()<1.4:
				occupied=true
				break
		if occupied:
			continue
		var distance:=Vector3(a.pos).distance_to(dest)
		if distance<score:
			score=distance
			best=dest
	return best


func can_chat(i: int) -> bool:
	if Meet.protected(self,i):return false
	if i<0 or i>=agents.size() or Events.reserved(self,i):
		return false
	var a: Dictionary=agents[i]
	if world_duel_active() and int(world_duel.id)==i:
		return false
	if not str(a.get("talk_role","")).is_empty():
		return false
	var available:=str(a.phase)=="rest" or (str(a.phase)=="social" and str(a.social_kind) in ["lookaround","stroll","breathe"])
	return available and not bool(a.away) and int(a.station)<0 and float(a.get("collision_fall",-1.0))<0.0 and float(a.life.look_left)<=0.0 and float(a.speech_left)<=0.0

func seek_chat(i: int) -> bool:
	var a: Dictionary=agents[i]
	var p: Dictionary=profiles[i]
	if float(a.social_cooldown)>0.0 or Life.fatigue(p)>55.0:
		return false
	var candidates: Array=[]
	for j in range(agents.size()):
		if j==i or not can_chat(j) or float(agents[j].social_cooldown)>0.0 or Life.fatigue(profiles[j])>55.0:
			continue
		var distance:=Vector3(a.pos).distance_to(Vector3(agents[j].pos))
		if distance<0.4 or distance>6.5 or not clear_view(a.pos,agents[j].pos):
			continue
		candidates.append([Life.match_score(p,profiles[j],a.life,j,distance),j])
	candidates.sort_custom(func(x,y): return x[0]<y[0])
	for candidate in candidates:
		var j:=int(candidate[1])
		var other: Dictionary=agents[j]
		var direction: Vector3=(Vector3(a.pos)-Vector3(other.pos)).normalized()
		var destination:=safe_destination(Vector3(other.pos)+direction*1.15)
		if destination.distance_to(Vector3(other.pos))<0.7 or destination.distance_to(Vector3(other.pos))>1.8:
			continue
		var length:=Life.duration("chat",a.life,p)
		if not social_route(i,destination,"chat",length):
			continue
		a.social_target=j
		a.life.chat_turn=0
		other.social_target=i
		other.social_kind="chat_wait"
		other.social_time=0.0
		other.social_duration=14.0
		other.phase="social"
		other.speed=0.0
		other.life.chat_turn=-1
		return true
	return false

func pair_valid(i: int,j: int) -> bool:
	return j>=0 and j<agents.size() and j!=i and int(agents[j].social_target)==i and str(agents[j].phase) in ["social","social_walk"] and str(agents[j].social_kind) in ["chat","chat_wait"]

func release_pair(i: int) -> void:
	var a: Dictionary=agents[i]
	var j:=int(a.social_target)
	if pair_valid(i,j):
		var other: Dictionary=agents[j]
		other.social_target=-1
		other.social_kind=""
		other.phase="rest"
		other.timer=1.5
		other.speed=0.0
		other.life.chat_turn=0
		other.social_cooldown=maxf(float(other.social_cooldown),24.0)
		other.speech_left=0.0
		other.erase("chat_next")
	if j>=0:
		a.social_cooldown=maxf(float(a.social_cooldown),24.0)
	a.social_target=-1
	a.life.chat_turn=0
	a.speech_left=0.0
	a.erase("chat_next")

func arrive_chat(i: int) -> bool:
	var a: Dictionary=agents[i]
	var j:=int(a.social_target)
	if not pair_valid(i,j) or Vector3(a.pos).distance_to(Vector3(agents[j].pos))>2.0:
		release_pair(i)
		return false
	var other: Dictionary=agents[j]
	var length:=65.0
	other.social_kind="chat"
	other.social_duration=length
	other.social_time=0.0
	other.life.chat_turn=-1
	a.social_duration=length
	a.life.chat_turn=1
	a.life.last_partner=j
	other.life.last_partner=i
	a.life.chat_count=int(a.life.chat_count)+1
	other.life.chat_count=int(other.life.chat_count)+1
	Life.remember(profiles[i],j)
	Life.remember(profiles[j],i)
	var topic:=Conversation.pick_topic(profiles[i],profiles[j],Life.roll(a.life),int(a.get("chat_topic",-1)))
	a.chat_topic=topic
	other.chat_topic=topic
	a.social_time=0.0
	other.speech_left=0.0
	var line:=Conversation.line(topic,0,profiles[i],Life.roll(a.life))
	if Life.familiar(profiles[i],j)<=1:
		line=str(profiles[j].name)+", привет! "+line
	var hold:=Conversation.duration(line)
	say(i,line,hold)
	a.chat_next=hold+0.38
	return true

func seek_observation(i: int,kind: String,duration: float) -> bool:
	var a: Dictionary=agents[i]
	var best:=-1
	var distance:=8.0
	for j in range(agents.size()):
		if i==j or str(agents[j].phase) not in ["train","social"]:
			continue
		var other: Dictionary=agents[j]
		if District.zone_at(other.pos)!=District.zone_at(a.pos) or (str(other.phase)=="social" and str(other.social_kind)!="stretch"):
			continue
		var d:=Vector3(a.pos).distance_to(Vector3(agents[j].pos))
		if d<distance and d>0.5 and clear_view(a.pos,agents[j].pos):
			distance=d
			best=j
	if best<0:
		return false
	var toward: Vector3=(Vector3(a.pos)-Vector3(agents[best].pos)).normalized()
	var dest:=safe_destination(Vector3(agents[best].pos)+toward*2.0)
	if dest.distance_to(Vector3(agents[best].pos))<1.6:
		return false
	if not social_route(i,dest,kind,duration):
		return false
	a.life.observed=best
	a.life.next_comment=2.0
	return true

func begin_social(i: int,humans: Array=[]) -> bool:
	var a: Dictionary=agents[i]
	var p: Dictionary=profiles[i]
	var l: Dictionary=a.life
	var home:=Life.home(p)
	var zone:=District.zone_at(a.pos)
	var regular:=Life.training_regular(p)
	# Non-sport residents return to their district after a real training trip.
	if not regular and zone!=home:
		if social_route(i,local_point(i,false),"stroll",2.0):
			return true
		a.timer=3.0
		return false
	if not regular and float(l.training_left)<=0.0 and Life.fatigue(p)<35.0:
		begin_plan(i,humans)
		if str(a.phase)=="walk":
			l.training_left=Life.training_interval(p,l)
			return true
		l.training_left=18.0
	if regular and float(a.visit_left)<=0.0:
		a.visit_left=100.0+float((i*37+int(l.breaks)*13)%95)
		a.rest_count=0
		p.visits=int(p.visits)+1
		if social_route(i,stroll_point(i),"water",6.0):
			return true
	if regular and Life.training_zone(zone) and world_duel_active() and int(world_duel.id)!=i and str(world_duel.phase) in ["npc","player"] and Vector3(a.pos).distance_to(Layout.center(int(world_duel.station)))<9.0 and Life.roll(l)<0.25:
		var pos: Vector3=Layout.center(int(world_duel.station))+Vector3(-1.6+float(i%5)*0.7,0,2.1)
		if social_route(i,pos,"watch",10.0):
			return true
	if regular and int(l.leisure_left)<=0 and int(l.attempts)<Life.quota(p,i) and Life.fatigue(p)<48.0:
		begin_plan(i,humans)
		return true
	if regular:
		if int(l.leisure_left)<=0:
			l.attempts=0
			l.leisure_left=Life.leisure_count(p,l)
		l.leisure_left=maxi(0,int(l.leisure_left)-1)
	a.rest_count=int(a.rest_count)+1
	var kind:=Life.next_break(p,l,zone)
	var duration:=Life.duration(kind,l,p)
	if kind=="chat":
		if seek_chat(i):
			return true
		kind="lookaround"
	if kind in ["coach","spectate"]:
		if seek_observation(i,kind,duration):
			return true
		kind="stretch" if zone=="mobility_walk" else "lookaround"
	if kind=="stroll":
		if social_route(i,stroll_point(i),kind,duration):
			return true
		kind="lookaround"
	if kind=="stretch" and zone=="mobility_walk" and Vector3(a.pos).distance_to(local_point(i,false))>1.0:
		if social_route(i,local_point(i,false),kind,duration):
			return true
	if kind=="sit" or (kind=="phone" and zone in Life.SPORT and Life.roll(l)<0.5):
		if take_seat(i,duration+5.0):
			return true
		kind="phone"
	if not Life.allows(kind,zone):
		kind="lookaround"
	a.social_kind=kind
	a.social_duration=duration
	a.phase="social"
	a.social_time=0.0
	a.speed=0.0
	return true

func social_tick(i: int,dt: float,humans: Array) -> void:
	var a: Dictionary=agents[i]
	var p: Dictionary=profiles[i]
	var l: Dictionary=a.life
	Train.recover(p,dt,str(a.phase)!="social_walk")
	if str(a.phase)=="away":
		a.away=false
		a.phase="rest"
		a.timer=1.0
		return
	if str(a.phase)=="social_walk":
		if str(a.social_kind)=="chat" and not pair_valid(i,int(a.social_target)):
			release_pair(i)
			a.phase="rest"
			a.timer=1.0
			a.speed=0.0
			return
		if not advance_path(i,dt,Life.walk_speed(p,i,true)):
			return
		a.speed=0.0
		a.phase="social"
		a.social_time=0.0
		if a.social_kind=="leave":
			a.away=false
			a.social_kind="water"
			a.social_duration=6.0
			a.seat=-1
		elif a.social_kind=="sit":
			if int(a.seat)>=0 and int(a.seat)<BENCHES.size():
				a.yaw=PI
			else:
				a.social_kind="phone"
		elif not Life.allows(str(a.social_kind),District.zone_at(a.pos)):
			a.social_kind="lookaround"
			a.social_duration=2.0
		elif a.social_kind=="chat" and not arrive_chat(i):
			a.social_kind="lookaround"
			a.social_duration=2.0
		return
	a.social_time=float(a.social_time)+dt
	var kind:=str(a.social_kind)
	if kind=="sit" and int(a.seat)>=0 and int(a.seat)<BENCHES.size():
		var bench: Vector3=BENCHES[int(a.seat)]
		var seated:=smoothstep(0.0,0.9,float(a.social_time))*(1.0-smoothstep(float(a.social_duration)-0.9,float(a.social_duration),float(a.social_time)))
		a.pos=(bench+Vector3(0,0,0.68)).lerp(bench,seated)
	if kind in ["chat","chat_wait"]:
		var j:=int(a.social_target)
		if not pair_valid(i,j):
			a.social_time=a.social_duration
		else:
			face_point(a,agents[j].pos,dt)
			if kind=="chat":
				if Vector3(a.pos).distance_to(Vector3(agents[j].pos))>2.6:
					a.social_time=a.social_duration
				elif int(l.chat_turn)>=1 and float(a.social_time)>=float(a.get("chat_next",3.1)):
					var turn:=int(l.chat_turn)
					if turn>=6:
						a.social_time=a.social_duration
					else:
						var speaker:=i if turn%2==0 else j
						var listener:=j if speaker==i else i
						agents[listener].speech_left=0.0
						var line:=Conversation.line(int(a.get("chat_topic",0)),turn,profiles[speaker],Life.roll(agents[speaker].life))
						var hold:=Conversation.duration(line)
						say(speaker,line,hold)
						a.chat_next=float(a.social_time)+hold+0.38
						l.chat_turn=turn+1
	elif kind in ["coach","spectate"]:
		var j:=int(l.observed)
		if j<0 or j>=agents.size() or (str(agents[j].phase) not in ["train","failed","fall"] and not (str(agents[j].phase)=="social" and str(agents[j].social_kind)=="stretch")) or Vector3(a.pos).distance_to(Vector3(agents[j].pos))>9.0:
			a.social_time=a.social_duration
		else:
			face_point(a,agents[j].pos,dt)
			if float(a.social_time)>=float(l.next_comment):
				var line:= "Тянись плавно, дыши ровно." if str(agents[j].social_kind)=="stretch" else Life.observe_line(p,profiles[j],agents[j],l)
				if line!=str(a.speech) and float(a.speech_left)<=0.0:
					say(i,line)
				l.next_comment=float(a.social_time)+12.0+Life.roll(l)*6.0
	elif kind=="watch" and world_duel_active():
		face_point(a,Layout.center(int(world_duel.station)),dt)
	if float(a.social_time)>=float(a.social_duration):
		if a.social_kind=="sit" and int(a.seat)>=0 and int(a.seat)<BENCHES.size():
			a.pos=BENCHES[int(a.seat)]+Vector3(0,0,0.68)
		release_pair(i)
		a.seat=-1
		a.social_kind=""
		a.phase="rest"
		a.timer=0.5
		l.observed=-1
		# Re-enter the shared quota/fatigue gate after any social action.
		a.timer=1.0+Life.roll(l)*2.0

# Traffic steering is bounded and does not change training or station reservations.
func near_walk_blocked(from: Vector3,to: Vector3) -> bool:
	if not is_instance_valid(owner_game): return false
	var end:=from.move_toward(to,0.65)
	var count:=maxi(1,ceili(from.distance_to(end)/0.20))
	for step in range(1,count+1):
		if _path_blocked(from.lerp(end,float(step)/float(count))):
			return true
	return false

# Walking contacts use the same closing-gap rule as the player.
func pedestrian_clear(i: int,from: Vector3,to: Vector3) -> bool:
	const GAP:=0.64
	for j in range(agents.size()):
		if j==i:
			continue
		var other: Dictionary=agents[j]
		if bool(other.get("away",false)):
			continue
		var p: Vector3=other.pos
		# The exact rule requires the destination to be inside GAP. Reject
		# distant residents before computing both distances. Leave a margin
		# for conversion to Vector2 real_t at the contact boundary.
		if absf(to.x-p.x)>GAP+0.001 or absf(to.z-p.z)>GAP+0.001 or absf(p.y-from.y)>0.8:
			continue
		if CharacterCollision.should_block_approach(Vector2(from.x-p.x,from.z-p.z).length_squared(),Vector2(to.x-p.x,to.z-p.z).length_squared(),GAP):
			return false
	for point in human_points.values():
		var p: Vector3=point
		if absf(p.y-from.y)>0.8:
			continue
		if CharacterCollision.should_block_approach(Vector2(from.x-p.x,from.z-p.z).length_squared(),Vector2(to.x-p.x,to.z-p.z).length_squared(),GAP):
			return false
	return true

func abandon_walk(i: int) -> void:
	Meet.finalize(self,i)
	var a: Dictionary=agents[i]
	if str(a.social_kind) in ["chat","chat_wait"]:
		release_pair(i)
	a.path=[]
	a.station=-1
	a.seat=-1
	a.social_kind=""
	a.phase="rest"
	a.speed=0.0
	a.timer=1.5+float(i%5)*0.25
	a.erase("walk_stall")
	if world_duel_active() and int(world_duel.id)==i and str(world_duel.phase)=="npc":
		world_duel.phase="cancelled"
		world_duel.reason="Не удалось безопасно подойти к снаряду."
		a.challenge=false

func advance_path(i: int,dt: float,limit: float) -> bool:
	var a: Dictionary=agents[i]
	var points: Array=a.path
	var pos: Vector3=a.pos
	while not points.is_empty() and pos.distance_to(Vector3(points[0]))<0.035:
		points.pop_front()
	if points.is_empty():
		a.erase("walk_stall")
		return true
	var goal: Vector3=points[0]
	# A saved path may no longer fit the current scenery.
	if near_walk_blocked(pos,goal):
		a.path=route(pos,Vector3(points[-1]))
		points=a.path
		a.speed=0.0
		while not points.is_empty() and pos.distance_to(Vector3(points[0]))<0.035:
			points.pop_front()
		if points.is_empty() or near_walk_blocked(pos,Vector3(points[0])):
			abandon_walk(i)
			return false
		goal=points[0]
	var remaining: float=pos.distance_to(Vector3(points[0]))
	# Above 5 m the braking and jogging decisions saturate; still compute
	# the exact tail below that threshold. Limit may be greater than walking speed.
	var needed: float=maxf(5.0,limit*limit/8.0)
	for k in range(1,points.size()):
		if remaining>needed:
			break
		remaining+=Vector3(points[k-1]).distance_to(Vector3(points[k]))
	var desired:=minf(limit,sqrt(2.0*4.0*remaining))
	# Only the authoritative simulation decides when to jog: open long
	# routes, sufficient recovery, and a straight next segment. Slow down
	# before a corner or the goal; nearby traffic prevents sprinting.
	if str(a.phase) in ["walk","social_walk"] and remaining>5.0 and pos.distance_to(goal)>3.2 and i<profiles.size():
		var fatigue_peak:=0.0
		for f in profiles[i].get("fatigue",[]):
			fatigue_peak=maxf(fatigue_peak,float(f))
		var clear:=i>=traffic.size() or traffic[i].length()<0.20
		if fatigue_peak<45.0 and clear and (not str(a.phase)=="social_walk" or i%3==0):
			var run_limit:=3.25+float(posmod(i*7,8))*0.075
			desired=maxf(desired,minf(run_limit,sqrt(2.0*2.7*maxf(0.0,pos.distance_to(goal)-1.0))))
	a.speed=move_toward(float(a.speed),desired,dt*(2.5 if desired>float(a.speed) else 4.5))
	var budget:=maxf(0.02,float(a.speed))*dt
	var blocked_by_body:=false
	while not points.is_empty() and budget>0.0:
		goal=points[0]
		var distance:=pos.distance_to(goal)
		if near_walk_blocked(pos,goal):
			# Stop at a safe corner; replan on the next simulation step.
			break
		var candidate:=pos.move_toward(goal,budget)
		if not pedestrian_clear(i,pos,candidate):
			blocked_by_body=true
			var forward: Vector3=(goal-pos).normalized()
			var lateral:=Vector3(-forward.z,0,forward.x)
			for sign_value in [1.0,-1.0]:
				var side_step: Vector3=pos+(-forward*0.12+lateral*float(sign_value)).normalized()*minf(budget,1.1*dt)
				if pedestrian_clear(i,pos,side_step) and clear_view(pos,side_step) and (not is_instance_valid(owner_game) or not _path_blocked(side_step)):
					pos=side_step
					break
			break
		if distance<=budget:
			pos=goal
			budget-=distance
			points.pop_front()
		else:
			pos=candidate
			budget=0.0
	if i<traffic.size() and (remaining>1.1 or (on_south_court(pos) and remaining>0.25 and int(a.get("seat",-1))<0)) and not points.is_empty() and is_instance_valid(owner_game):
		var adjusted:=pos+traffic[i]*dt
		if pedestrian_clear(i,pos,adjusted) and not _path_blocked(adjusted) and clear_view(pos,adjusted):
			pos=adjusted
	var moved:=pos-Vector3(a.pos)
	if blocked_by_body:
		a.speed=minf(float(a.speed),moved.length()/maxf(dt,0.0001))
		a.walk_stall=float(a.get("walk_stall",0.0))+dt
	else:
		a.walk_stall=maxf(0.0,float(a.get("walk_stall",0.0))-dt*2.0)
	if float(a.walk_stall)>4.0:
		a.pos=pos
		abandon_walk(i)
		return false
	if moved.length_squared()>0.0000001:
		a.yaw=lerp_angle(float(a.yaw),atan2(-moved.x,-moved.z),1.0-exp(-dt*10.0))
	a.pos=pos
	return false

func update_traffic() -> void:
	const AI=preload("res://npc_ai_workers.gd")
	var worker:=AI.new()
	# Only the read-only numeric fields needed by collision avoidance.
	var ids:Array[int]=[]
	for i in range(agents.size()):
		var a:Dictionary=agents[i]
		if bool(a.get("population_absent",false)):continue
		ids.append(i)
		worker.agents.append({"pos":a.pos,"phase":a.phase,"yaw":a.yaw})
	worker.humans=human_points.values()
	var moves:=worker.calculate(AI.enabled())
	traffic.resize(agents.size());traffic.fill(Vector3.ZERO)
	for k in range(ids.size()):traffic[ids[k]]=moves[k]

func collect_humans() -> void:
	human_points.clear()
	if not is_instance_valid(owner_game):
		return
	if is_instance_valid(owner_game.athlete):
		human_points[role_key()]=owner_game.athlete.position
	if online:
		for role in owner_game.online_connection.players:
			var state: Variant=owner_game.online_connection.players[role]
			if state is Array and state.size()==19:
				human_points[role]=Vector3(float(state[0]),float(state[1]),float(state[2]))

func notice_players() -> void:
	for role in human_points:
		if float(player_notice.get(role,0.0))>0.0:
			continue
		var best:=-1
		var distance:=3.3
		var point: Vector3=human_points[role]
		for i in range(agents.size()):
			var a: Dictionary=agents[i]
			if not can_chat(i) or float(a.life.notice_left)>0.0 or str(a.phase)!="rest":
				continue
			var d:=Vector3(a.pos).distance_to(point)
			if d<distance and clear_view(a.pos,point):
				distance=d
				best=i
		if best>=0:
			var a: Dictionary=agents[best]
			a.life.notice_left=45.0+Life.roll(a.life)*45.0
			a.life.look_left=3.5
			a.timer=maxf(float(a.timer),3.5)
			a.life.look_role=str(role)
			say(best,Life.greeting(profiles[best],Social.relationship(profiles[best],str(role)),a.life))
			player_notice[role]=18.0

func cell(p: Vector3) -> Vector2i:
	return Vector2i(roundi(p.x*2.0),roundi(p.z*2.0))

# Local, authoritative crowd spacing. No physics bodies or extra agents.
static func on_south_court(p: Vector3) -> bool:
	return absf(p.x)<=9.0 and p.z>=26.0 and p.z<=35.0

func court_clearance(i: int,point: Vector3,reserve_goals: bool=false) -> float:
	var gap:=INF
	for j in range(agents.size()):
		if j==i or bool(agents[j].get("away",false)): continue
		var other: Dictionary=agents[j]
		gap=minf(gap,Vector2(point.x-Vector3(other.pos).x,point.z-Vector3(other.pos).z).length())
		if reserve_goals and not other.path.is_empty():
			var goal: Vector3=other.path[-1]
			gap=minf(gap,Vector2(point.x-goal.x,point.z-goal.z).length())
	for human in human_points.values():
		var p: Vector3=human
		gap=minf(gap,Vector2(point.x-p.x,point.z-p.z).length())
	return gap

func open_court_destination(i: int,desired: Vector3) -> Variant:
	# Prefer the requested point, then deterministic nearby alternatives.
	# Check both physical occupants and already assigned destinations.
	for shell in range(5):
		for step in range(1 if shell==0 else 16):
			var angle:=TAU*float((step+i*5)%16)/16.0
			var candidate:=desired+Vector3(cos(angle),0,sin(angle))*float(shell)*0.45
			if not cell_available(cell(candidate)) or owner_game.walk_blocked(candidate):
				continue
			if court_clearance(i,candidate,true)<COURT_BODY_GAP: continue
			return candidate
	return null

func court_spacing_priority(a: Dictionary) -> int:
	if int(a.get("seat",-1))>=0 or not str(a.get("talk_role","")).is_empty():
		return 2
	return 0 if str(a.phase) in ["walk","social_walk"] else 1

func resolve_court_crowding() -> void:
	if not navigation_ready or not is_instance_valid(owner_game): return
	# Walkers yield before standing NPCs; seats and conversations yield last.
	# Only actual close contacts trigger repair, so normal NPC routines are untouched.
	for priority in range(3):
		for i in range(agents.size()):
			var a: Dictionary=agents[i]
			var pos: Vector3=a.pos
			if not on_south_court(pos) or bool(a.get("away",false)) or court_spacing_priority(a)!=priority:
				continue
			if int(a.station)>=0 or str(a.phase) not in ["rest","social","social_walk","walk"]: continue
			var gap:=court_clearance(i,pos)
			if gap>=0.72: continue
			# Do not displace a seated NPC from its bench animation.
			if int(a.get("seat",-1))>=0 and str(a.social_kind)=="sit": continue
			# Resolve exact overlaps too; the per-ID angle avoids identical pushes.
			var found:=false
			for shell in range(1,7):
				for step in range(16):
					var angle:=TAU*float((step+i*5)%16)/16.0
					var candidate:=pos+Vector3(cos(angle),0,sin(angle))*float(shell)*0.30
					if not cell_available(cell(candidate)) or owner_game.walk_blocked(candidate):
						continue
					if not clear_view(pos,candidate):
						continue
					if court_clearance(i,candidate)<COURT_BODY_GAP: continue
					# If the assigned endpoint is occupied, do not immediately walk back into it.
					if not a.path.is_empty() and candidate.distance_to(Vector3(a.path[-1]))<2.0 and court_clearance(i,Vector3(a.path[-1]))<0.72:
						if not Events.reserved(self,i) and str(a.social_kind) not in ["chat","chat_wait"]:
							a.path=[]
							a.phase="rest"
							a.social_kind=""
							a.speed=0.0
							a.timer=2.0
					a.pos=candidate
					found=true
					break
				if found: break

func cell_available(id: Vector2i) -> bool:
	return grid.region.has_point(id) and not grid.is_point_solid(id)

func open_cell(p: Vector3) -> Vector2i:
	var id := cell(p)
	if cell_available(id):
		return id
	var best:=id
	var distance:=INF
	# Nearest valid cell rather than the first corner of a search square.
	for x in range(-8,9):
		for z in range(-8,9):
			var c:=id+Vector2i(x,z)
			if not cell_available(c):
				continue
			var d:=Vector2(float(c.x)*0.5-p.x,float(c.y)*0.5-p.z).length_squared()
			if d<distance:
				best=c
				distance=d
	return best

func home_point(i: int, alternate: bool) -> Vector3:
	if i<5:
		return FLOOR[i]
	var points := rest_points if alternate else floor_points
	return points[i-5] if points.size()==COUNT-5 else DistrictPopulation.home(i,alternate)

func build_home_points() -> void:
	floor_points.clear()
	rest_points.clear()
	for i in range(5,COUNT):
		var home := DistrictPopulation.home(i,false)
		var alternate := DistrictPopulation.home(i,true)
		var a := open_cell(home)
		var c := open_cell(alternate)
		var best := a
		var distance := INF
		for x in range(-5,6):
			for z in range(-5,6):
				var candidate := a+Vector2i(x,z)
				var clear := true
				for dx in range(-1,2):
					for dz in range(-2,3):
						var id := candidate+Vector2i(dx,dz)
						if not grid.region.has_point(id) or grid.is_point_solid(id):
							clear=false
				var p := Vector3(float(candidate.x)*0.5,0,float(candidate.y)*0.5)
				for other in floor_points:
					if p.distance_to(other)<1.9:
						clear=false
				if clear and p.distance_to(home)<distance:
					best=candidate
					distance=p.distance_to(home)
		floor_points.append(Vector3(float(best.x)*0.5,0,float(best.y)*0.5))
		rest_points.append(Vector3(float(c.x)*0.5,0,float(c.y)*0.5))

func cached_route(start: Vector2i,end: Vector2i) -> Array:
	var key:=Vector4i(start.x,start.y,end.x,end.y)
	if not route_cache.has(key):
		if route_cache.size()>=ROUTE_CACHE_LIMIT:
			# Evict just the oldest entry, including fallback-route inserts.
			route_cache.erase(route_cache.keys()[0])
		route_cache[key]=compress_route(grid.get_id_path(start,end))
	return route_cache[key].duplicate()

func route(from: Vector3,to: Vector3) -> Array:
	# Blocked targets must resolve to a reachable cell,
	# not simply the nearest free cell, which may be on an isolated island.
	var forbidden: bool=is_instance_valid(owner_game) and _path_blocked(to)
	var start:=open_cell(from)
	var end:=open_cell(to)
	if not cell_available(start) or not cell_available(end): return []
	var start_point:=Vector3(float(start.x)*0.5,0,float(start.y)*0.5)
	if not clear_view(from,start_point):
		var origin:=cell(from)
		var best_distance:=INF
		for x in range(-4,5):
			for z in range(-4,5):
				var candidate:=origin+Vector2i(x,z)
				if not cell_available(candidate): continue
				var p:=Vector3(float(candidate.x)*0.5,0,float(candidate.y)*0.5)
				var d:=from.distance_squared_to(p)
				if d<best_distance and clear_view(from,p):
					best_distance=d
					start=candidate
		if best_distance==INF: return []
	var result: Array=cached_route(start,end)
	if result.is_empty() and forbidden:
		var candidates: Array=[]
		var goal:=cell(to)
		for x in range(-10,11):
			for z in range(-10,11):
				var candidate:=goal+Vector2i(x,z)
				if candidate!=end and cell_available(candidate):
					var score:=Vector2(float(candidate.x)*0.5-to.x,float(candidate.y)*0.5-to.z).length_squared()
					candidates.append([score,candidate])
		candidates.sort_custom(func(a,b): return float(a[0])<float(b[0]))
		for item in candidates.slice(0,32):
			var candidate: Vector2i=item[1]
			result=cached_route(start,candidate)
			if not result.is_empty():
				break
	# Never append a physical obstacle or an original forbidden goal.
	if not forbidden and not result.is_empty() and clear_view(Vector3(result[-1]),to):
		result.append(to)
	return result

func compress_route(ids: Array[Vector2i]) -> Array:
	var result: Array=[]
	var last_direction:=Vector2i.ZERO
	var previous:=Vector2i.ZERO
	for id in ids:
		var point:=Vector3(float(id.x)*0.5,0,float(id.y)*0.5)
		var direction: Vector2i=id-previous
		if result.size()>1 and direction==last_direction:
			result[result.size()-1]=point
		else:
			result.append(point)
		last_direction=direction
		previous=id
	return result

func start_meet_heat(event_id:int,tier:int,ex:int,kg:float,player_station:int)->bool:
	return Meet.start(self,event_id,tier,ex,kg,player_station)

func meet_scores(event_id:int)->Array:
	if authority:return Meet.scores(agents,profiles,event_id,true,Meet.scope(self))
	if online and is_instance_valid(owner_game.online_connection):
		return Meet.scores(owner_game.online_connection.npc_checkpoint,owner_game.online_connection.npc_profiles,event_id,false,Meet.scope(self))
	return []

# Mount entry checks this independently of rendered bar ownership: until a
# resident actually mounts, the physical bar stays visible on its rack.
func meet_lane_reserved(station:int)->bool:
	if station<0:return false
	var f:Dictionary={}
	if authority:f=Meet.state(self)
	elif online and is_instance_valid(owner_game.online_connection):
		var rows:Array=owner_game.online_connection.npc_checkpoint
		if rows.is_empty() or not rows[0] is Dictionary or not Meet.valid(rows[0].get("meet_field"),rows.size()):return false
		f=rows[0].meet_field
	if not f.get("active",false) or f.get("scope","")!=Meet.scope(self):return false
	for lane in f.lanes:
		if int(lane.station)==station and not lane.done:return true
	return false

func end_meet_heat(event_id:int)->void:
	Meet.close(self,event_id)

func occupied() -> Array:
	var result: Array = []
	if authority:
		for a in agents:
			if int(a.station)>=0 and str(a.phase) in ["mount","train","exit","failed","fall"]:
				result.append(int(a.station))
	elif online and is_instance_valid(owner_game.online_connection):
		for id in owner_game.online_connection.npc_stations:
			result.append(int(id))
	var reservation: Dictionary=world_duel if authority else (owner_game.online_connection.npc_checkpoint[0].get("duel_state",{}) if online and owner_game.online_connection.npc_checkpoint.size()==COUNT else {})
	if str(reservation.get("phase","")) in ["ready","player"] and str(reservation.get("role",role_key()))!=role_key():
		result.append(int(reservation.station))
	return result

func pick_station(ex: int, i: int, humans: Array) -> int:
	var kind := Layout.family(ex)
	var taken := humans.duplicate()
	if Meet.active(self):taken.append(int(Meet.state(self).player_station))
	if str(world_duel.get("phase","")) in ["ready","player"]:
		taken.append(int(world_duel.station))
	for j in range(agents.size()):
		if j==i:
			continue
		var id := int(agents[j].station)
		if id>=0:
			taken.append(id)

	var best := -1
	var dist := INF
	var pos: Vector3 = agents[i].pos
	for id in range(Layout.CENTERS.size()):
		if Layout.station_type(id)!=kind or taken.has(id):
			continue
		var approach: Vector3=Layout.center(id)+Vector3(0,0,1.25)
		var d := pos.distance_to(approach)
		if navigation_ready:
			var points:=route(pos,approach)
			if points.is_empty() or Vector3(points[-1]).distance_to(approach)>0.08:
				continue
			d=0.0
			var previous:=pos
			for point in points:
				d+=previous.distance_to(Vector3(point))
				previous=point
		for j in range(agents.size()):
			if j!=i and not bool(agents[j].get("away",false)) and Vector3(agents[j].pos).distance_to(approach)<1.1:
				d+=3.0
		for person in human_points.values():
			if Vector3(person).distance_to(approach)<1.1:
				d+=4.0
		if d<dist:
			dist=d
			best=id
	return best

func begin_plan(i: int, humans: Array) -> void:
	var p: Dictionary = profiles[i]
	var a: Dictionary = agents[i]
	if talk_busy(i):
		a.timer=2.0
		return
	var ex := Social.planned_exercise(p)
	var id := -1 if Train.is_floor(ex) else pick_station(ex,i,humans)
	# Push-ups are occasional planned work, never a fallback for full racks.
	# The approach, work and exit reserve a physical mat, never every mat.
	var skip_pushup:=ex==1 and (floor_training_point(i)==null or randf()>=PUSHUP_CHANCE)
	if skip_pushup or (not Train.is_floor(ex) and id<0) or not Train.can_train(p,ex,20.0 if ex==6 else 0.0):
		ex=-1
		var alternatives: Array=[6,5,0] if int(p.style) in [2,3] else [0,5,6]
		var best_score: float=-INF
		for candidate in alternatives:
			var kind: int=int(candidate)
			if not Train.can_train(p,kind,20.0 if kind==6 else 0.0):
				continue
			var free_id:=pick_station(kind,i,humans)
			if free_id>=0:
				var previous: int=int(a.ex) if int(a.life.attempts)>0 else -1
				var score: float=Train.alternative_score(p,kind,previous)
				if score>best_score:
					best_score=score
					ex=kind
					id=free_id
		if ex<0:
			a.timer=randf_range(3.0,7.0)
			a.life.leisure_left=maxi(1,int(a.life.leisure_left))
			return
	var effort:=Train.effort_mode(p,Life.roll(a.life))
	var intensity := Train.effort_intensity(p,effort,Life.roll(a.life))
	var grip := randi_range(0,2) if ex==0 and int(p.style)!=0 else 0
	var kg := Train.load_for(p,ex,intensity,grip)
	var goal: Array=Social.goal(p)
	if int(p.goal_cursor)%3==0 and int(goal[0])==ex and float(goal[1])>0.0 and Train.weight_unlocked(p,ex) and Train.reserve(p,ex,float(goal[1]),grip)>=1.05:
		kg=float(goal[1])
	if Train.reserve(p,ex,kg,grip)<(0.94 if intensity==3 else 1.05):
		a.timer=4.0
		return
	var floor_point: Variant=floor_training_point(i) if Train.is_floor(ex) else null
	if Train.is_floor(ex) and floor_point==null:
		a.timer=4.0
		return
	var destination: Vector3 = floor_point if Train.is_floor(ex) else Layout.center(id)+Vector3(0,0,1.25)
	var points := route(a.pos,destination)
	# A route can legally end at a nearby free cell. Training cannot: it
	# needs the exact apparatus approach or a marked floor mat.
	if points.is_empty() or Vector3(points[-1]).distance_to(destination)>0.08:
		a.timer=3.0
		return
	a.ex=ex
	a.kg=kg
	a.grip=grip
	a.intensity=intensity
	a.station=id
	a.path=points
	a.phase="walk"
	a.reps=0
	a.hold=0.0
	a.blend=0.0
	Train.reset_set(a)
	a.effort_mode=effort
	a.life.record_before=record_value(p,a)
	a.challenge=false
	a.bad_unit=randf()<Train.risk(p,a)
	# Rep ranges are goals only, never guaranteed completions.
	if Train.is_hold(ex):
		a.target=randi_range(6,14) if intensity==0 else randi_range(4,10) if intensity==1 else randi_range(2,7)
	elif ex in [7,8]:
		a.target=1
	elif intensity==0:
		a.target=randi_range(12,20)
	elif intensity==1:
		a.target=randi_range(8,15) if int(p.style)==3 else randi_range(6,12)
	elif intensity==2:
		a.target=randi_range(3,6)
	else:
		a.target=randi_range(1,3)
	if effort=="easy" and ex not in [7,8]:
		a.target=maxi(2,roundi(float(a.target)*0.55))
	a.duration=Train.duration(p,ex,kg)

func record_value(p: Dictionary,a: Dictionary) -> float:
	var ex:=int(a.ex)
	var key: String="%d:%d"%[ex,roundi(float(a.kg)*2.0)]
	if ex==0:
		key+=":"+str(int(a.grip))
	return float(p.records.get(key,0.0))

func react_to_set(i: int,failed: bool) -> void:
	var a: Dictionary=agents[i]
	var p: Dictionary=profiles[i]
	var best:=-1
	var distance:=5.0
	for j in range(agents.size()):
		if j==i or not can_chat(j) or float(agents[j].social_cooldown)>0.0:
			continue
		var d:=Vector3(a.pos).distance_to(Vector3(agents[j].pos))
		if d<distance and d>0.6 and clear_view(agents[j].pos,a.pos):
			best=j
			distance=d
	if best<0:
		return
	var other: Dictionary=agents[best]
	other.life.notice_left=maxf(float(other.life.notice_left),15.0)
	other.social_cooldown=18.0
	if failed:
		say(best,Origins.display_name(p)+", всё нормально? Восстановись.")
	else:
		say(best,Origins.display_name(p)+", новый личный рекорд! Отлично.")
	face_point(other,a.pos,0.10)

func finish(i: int) -> void:
	Meet.finalize(self,i)
	Events.finish_set(self,i)
	var a: Dictionary = agents[i]
	var p: Dictionary = profiles[i]
	Train.apply_earned(p,a)
	a.life.attempts=int(a.life.attempts)+1
	if record_value(p,a)>float(a.life.get("record_before",0.0))+0.01 and not bool(a.failed):
		react_to_set(i,false)
	if str(world_duel.get("phase",""))=="npc" and int(world_duel.id)==i and bool(a.get("challenge",false)):
		world_duel.npc_score=score(int(a.ex),int(a.reps),float(a.hold))
		world_duel.phase="exit"
	a.challenge=false
	if int(a.reps)>0 or float(a.hold)>=2.0:
		p.sets=int(p.sets)+1
	var was_on_equipment:=str(a.phase) in ["mount","train","failed"]
	a.exit_from=a.pos
	a.exit_to=Layout.center(int(a.station))+Vector3(0,0,1.25) if int(a.station)>=0 else a.pos
	a.phase="exit"
	a.timer=0.0
	a.speed=0.0
	a.air=-1.0
	a.blend=1.0 if was_on_equipment else 0.0

func simulate(dt: float, humans: Array) -> void:
	traffic_clock+=dt
	if traffic_clock>=0.15:
		traffic_clock=0.0
		update_traffic()
	court_spacing_clock+=dt
	for i in range(agents.size()):
		var a: Dictionary = agents[i]
		if bool(a.get("population_absent",false)):continue
		var p: Dictionary = profiles[i]
		if float(a.get("collision_cooldown",0.0))>0.0:
			a.collision_cooldown=maxf(0.0,float(a.collision_cooldown)-dt)
		if float(a.get("collision_fall",-1.0))>=0.0:
			a.collision_fall+=dt
			if float(a.collision_fall)>=1.90:
				a.collision_fall=-1.0
				a.collision_direction=[0.0,0.0,0.0]
				a.collision_heavy=false
				a.timer=maxf(float(a.timer),2.0)
			continue
		var current_phase:=str(a.get("phase",""))
		var collision_velocity: Vector3=Vector3(a.get("collision_velocity",Vector3.ZERO))
		if current_phase in ["mount","train","exit","failed","fall"]:
			collision_velocity=Vector3.ZERO
			a.collision_velocity=Vector3.ZERO
		if collision_velocity.length_squared()>0.0001:
			var pushed:=Vector3(a.pos)+collision_velocity*dt
			var blocked:=not pedestrian_clear(i,Vector3(a.pos),pushed)
			if is_instance_valid(owner_game) and is_instance_valid(owner_game.yard):
				blocked=blocked or owner_game.yard.park.blocked(pushed)
			if not blocked:
				a.pos=pushed
			collision_velocity=collision_velocity.move_toward(Vector3.ZERO,dt*3.2)
			a.collision_velocity=Vector3.ZERO if collision_velocity.length_squared()<0.0004 else collision_velocity
		if player_talk_tick(i,dt):
			continue
		var l: Dictionary=a.life
		l.elapsed=fposmod(float(l.elapsed)+dt,100000.0)
		l.training_left=maxf(0.0,float(l.training_left)-dt)
		l.notice_left=maxf(0.0,float(l.notice_left)-dt)
		l.look_left=maxf(0.0,float(l.look_left)-dt)
		var attending:=false
		if float(l.look_left)>0.0 and str(a.phase) in ["rest","social","walk","social_walk"] and str(a.social_kind) not in ["sit","chat","chat_wait"] and human_points.has(l.look_role):
			var person: Vector3=human_points[l.look_role]
			if Vector3(a.pos).distance_to(person)<4.0:
				face_point(a,person,dt)
				attending=true
			else:
				l.look_left=0.0
		a.speech_left=maxf(0.0,float(a.speech_left)-dt)
		a.social_cooldown=maxf(0.0,float(a.social_cooldown)-dt)
		a.invite_left=maxf(0.0,float(a.invite_left)-dt)
		if not bool(a.away):
			a.visit_left=maxf(0.0,float(a.visit_left)-dt)
		if attending and str(a.phase) in ["walk","social_walk"] and not bool(a.get("challenge",false)):
			a.speed=move_toward(float(a.speed),0.0,dt*6.0)
			Train.recover(p,dt)
			continue
		if str(a.phase) in ["social","social_walk","away"]:
			social_tick(i,dt,humans)
			continue
		var id := int(a.station)
		if id>=0 and humans.has(id) and str(a.phase) in ["walk","mount","train"]:
			if str(world_duel.get("phase",""))=="npc" and int(world_duel.id)==i:
				world_duel.phase="cancelled"
				world_duel.reason="Снаряд занял другой игрок."
				a.challenge=false
			if str(a.phase)=="walk":
				Meet.finalize(self,i)
				a.station=-1
				a.phase="rest"
				a.timer=2.0
				a.speed=0.0
			else:
				finish(i)
			continue
		match str(a.phase):
			"fall":
				a.timer+=dt
				a.fall=clampf(float(a.timer)/0.72,0.0,1.0)
				var origin: Vector3 = a.exit_from
				a.pos=origin+Vector3(0,-origin.y*smoothstep(0.0,0.65,float(a.fall)),0.90*smoothstep(0.0,1.0,float(a.fall))).rotated(Vector3.UP,float(a.yaw))
				if float(a.timer)>=2.2:
					finish(i)
			"failed":
				a.timer+=dt
				a.height=move_toward(float(a.height),0.0,dt*(3.4 if int(a.ex)==6 else 1.4))
				if float(a.timer)>=0.8:
					finish(i)
			"exit":
				a.timer=minf(EQUIPMENT_EXIT_DURATION,float(a.timer)+dt)
				a.blend=equipment_exit_blend(float(a.timer)) if a.blend>0.0 else 0.0
				var from: Vector3 = a.exit_from
				var to: Vector3 = a.exit_to
				a.pos=from.lerp(to,smoothstep(0.0,EQUIPMENT_EXIT_DURATION,float(a.timer)))
				if float(a.timer)>=EQUIPMENT_EXIT_DURATION:
					if str(world_duel.get("phase",""))=="exit" and int(world_duel.id)==i:
						world_duel.phase="ready"
					a.station=-1
					a.phase="rest"
					a.timer=Life.rest_seconds(p,l)
					if bool(a.failed) or str(a.get("effort_mode","balanced"))=="failure":
						a.timer+=4.0+minf(8.0,Life.fatigue(p)*0.10)
					a.failed=false
					a.height=0.0
					a.blend=0.0
			"rest":
				Train.recover(p,dt)
				a.timer=float(a.timer)-dt
				if float(a.timer)<=0.0:
					if str(world_duel.get("phase","")) in ["ready","player"] and int(world_duel.id)==i:
						a.timer=1.0
					else:
						begin_social(i,humans)
			"walk":
				Train.recover(p,dt,false)
				if advance_path(i,dt,Life.walk_speed(p,i,false)):
					var reached:=floor_spot_allowed(a.pos) if id<0 else Vector3(a.pos).distance_to(Layout.center(id)+Vector3(0,0,1.25))<0.15
					if not reached:
						Meet.finalize(self,i)
						a.phase="rest"
						a.station=-1
						a.speed=0.0
						a.timer=2.0
						continue
					a.phase="mount"
					a.speed=0.0
					a.height=1.0 if int(a.ex)==5 else 0.0
					a.mount_yaw=a.yaw
					continue
			"mount":
				a.blend=minf(1.0,float(a.blend)+dt/EQUIPMENT_MOUNT_DURATION)
				var blend := smoothstep(0.0,1.0,float(a.blend))
				if id>=0:
					a.pos=Layout.center(id)+Vector3(0,0,1.25*(1.0-blend))
				a.yaw=lerp_angle(float(a.mount_yaw),0.0,blend)
				if float(a.blend)>=1.0:
					a.phase="train"
					if Train.uses_grip(int(a.ex)) and not Train.grip_step(p,a,dt,false):
						start_failure(i,true)
			"train":
				var outcome := Train.tick(p,a,dt)
				if float(a.air)>=0.0 and int(a.ex) in [7,8]:
					var flight := float(a.air)
					a.pos=Layout.center(id)+Vector3(0,sin(flight*PI)*(0.62 if int(a.ex)==8 else 0.46),sin(flight*PI)*0.32)
					a.yaw=wrapf(smoothstep(0.0,1.0,flight)*(TAU if int(a.ex)==8 else PI),-PI,PI)
				match outcome:
					"done": finish(i)
					"failed": start_failure(i,false)
					"fall": start_failure(i,true)

	if court_spacing_clock>=0.15:
		court_spacing_clock=0.0
		resolve_court_crowding()

func start_failure(i: int,fall: bool) -> void:
	var a: Dictionary = agents[i]
	var p: Dictionary = profiles[i]
	Train.discard(a)
	p.failures=int(p.failures)+1
	a.failed=true
	react_to_set(i,true)
	a.timer=0.0
	a.air=-1.0
	a.speed=0.0
	if fall:
		p.deaths=int(p.deaths)+1
		a.phase="fall"
		a.fall=0.0
		a.exit_from=a.pos
	else:
		a.phase="failed"


func snapshots() -> Array:
	var result: Array = []
	for i in range(agents.size()):
		var a: Dictionary = agents[i]
		var p: Dictionary = profiles[i]
		var pos: Vector3 = a.pos
		var mounted := snapshot_mounted(str(a.phase),float(a.blend))
		result.append([pos.x,pos.y,pos.z,float(a.yaw),int(mounted),int(a.ex),float(a.height),clampf(float(a.sway),0.0,1.0),clampf(float(a.form),0.0,1.0),float(a.kg),int(a.grip),int(str(a.phase) in ["fall","failed"]),smoothstep(0.0,1.0,float(a.blend)),p.growth,int(p.hair),float(a.fall) if str(a.phase)=="fall" else float(a.air),float(a.speed),int(a.reps),float(a.hold)])
	return result

# Short path lookahead only affects head/torso anticipation and clip matching.
# Host uses Vector3 waypoints; guests receive the existing encoded arrays.
func visual_gait_intent(state: Array,a: Dictionary) -> float:
	if state.size()!=19 or str(a.get("phase","")) not in ["walk","social_walk"] or float(state[16])<0.15:
		return 0.0
	var points: Variant=a.get("path",[])
	if not points is Array or points.is_empty():
		return 0.0
	var origin:=Vector3(float(state[0]),float(state[1]),float(state[2]))
	for i in range(mini(4,points.size())):
		var raw: Variant=points[i]
		var goal: Vector3
		if raw is Vector3:
			goal=raw
		elif raw is Array and raw.size()==3:
			goal=decode_vector(raw)
		else:
			continue
		var delta: Vector3=goal-origin
		delta.y=0.0
		if delta.length_squared()<0.16:
			continue
		return wrapf(atan2(-delta.x,-delta.z)-float(state[3]),-PI,PI)
	return 0.0

func render_roster(ps: Array, states: Array, checkpoint: Array = [], refresh_metadata: bool = true, sample_ms: int=-1, stream_epoch: int=-1, pose_frames: Array=[]) -> void:
	if not valid_profiles(ps) or states.size()!=COUNT:
		return
	_present_roster(ps, states, checkpoint, refresh_metadata, sample_ms, stream_epoch, pose_frames)

func _render_local_roster(refresh_metadata: bool) -> void:
	if not authority or profiles.size()!=COUNT or agents.size()!=COUNT:
		return
	# Never trust an incoming roster by a caller-supplied flag. Recheck on
	# ownership/array change, after an invalid result, and on every existing
	# metadata refresh. No snapshot, pose or training value is cached.
	if refresh_metadata or not is_same(_checked_local_profiles,profiles):
		if not valid_profiles(profiles):
			_checked_local_profiles=[]
			return
		_checked_local_profiles=profiles
	_present_roster(profiles, snapshots(), [], refresh_metadata, -1, -1, [])

func _present_roster(ps: Array, states: Array, checkpoint: Array, refresh_metadata: bool, sample_ms: int, stream_epoch: int, pose_frames: Array) -> void:
	# Resolve shared scene state once per render pass, not once per resident.
	var player_available: bool=is_instance_valid(owner_game) and is_instance_valid(owner_game.athlete)
	var full_pose: bool=player_available and is_instance_valid(owner_game.yard) and is_instance_valid(owner_game.yard.weather) and owner_game.yard.weather.npc_pose_quality==1
	actors.resize(COUNT)
	for i in range(COUNT):
		var social_state: Dictionary=agents[i] if authority else (checkpoint[i] if checkpoint.size()==COUNT and checkpoint[i] is Dictionary else {})
		if bool(social_state.get("population_absent",false)):
			if is_instance_valid(actors[i]):
				remove_child(actors[i]);actors[i].queue_free();actors[i]=null
			continue
		if not is_instance_valid(actors[i]):
			var actor := Remote.new()
			add_child(actor)
			actor.npc_identity=i
			actor.actor.anatomical_model.set_face_identity(i)
			actor.actor.set_walk_style(AthleteWalkStyle.resident_style(i,Life.home(ps[i]),Life.temperament(ps[i])),i)
			actor.actor.set_run_style(AthleteRunStyle.npc_style(i),i)
			actor.actor.bench_entry_style=posmod(i+int(ps[i].style),4)
			actor.actor.equipment_entry_style=posmod(i*3+int(ps[i].style)+int(ps[i].get("hair",0)),4)
			actor.actor.idle_clock=float(i)*1.71
			actors[i]=actor
		var p: Dictionary = ps[i]
		actors[i].actor.set_height_cm(Genetics.clean(p.get("height_cm"),Genetics.npc_height(i)))
		var state: Array = states[i]
		var previous_phase:=str(actors[i].get_meta("rendered_training_phase",""))
		actors[i].set_social(social_state,true)
		# Pick a fresh but deterministic entry variant only when a new set starts.
		# Keep it unchanged throughout training and the reverse dismount path.
		var current_phase:=str(social_state.get("phase",""))
		if current_phase=="mount" and previous_phase!="mount":
			var completed_sets:=int(p.get("sets",0))
			actors[i].actor.bench_entry_style=posmod(i+int(p.style)+completed_sets,4)
			actors[i].actor.equipment_entry_style=posmod(i*3+int(p.style)+int(p.get("hair",0))+completed_sets,4)
		actors[i].set_meta("rendered_training_phase",current_phase)
		# Names are only consumed when the label actually refreshes.
		var label_refresh: bool=refresh_metadata or actors[i].tag.text.is_empty()
		var display_name: String=Origins.display_name(p,i) if label_refresh else ""
		var specialty: String=str(p.get("role",Train.STYLES[int(p.style)])) if label_refresh else ""
		if label_refresh and int(social_state.get("party_id",0))>0:
			specialty="Друзья · %d" % int(social_state.party_id)
		# Same relative-force input as the player. Keep the existing snapshot format.
		var ratio: float=1.65
		if int(state[4])==1:
			var ex: int=int(state[5])
			var kg: float=float(state[9])
			var grip: int=int(state[10])
			var transition: bool=bool(social_state.get("transition",false))
			actors[i].actor.set_muscle_power(p.get("power"))
			ratio=Train.ratio(p,ex,kg,grip,transition) if ex!=9 else Train.reserve(p,ex,kg,grip)
		# Intermediate packets contribute position samples only. The newest
		# checkpoint still owns all social, training and reservation state.
		if not authority and actors[i].npc:
			for frame in pose_frames:
				if frame.states.size()==COUNT and frame.states[i] is Array:
					actors[i].set_snapshot(frame.states[i],"npc",int(frame.sample_ms),int(frame.epoch),int(frame.received_ms))
		actors[i].set_npc_snapshot(state,display_name,specialty,authority,label_refresh,ratio,sample_ms,stream_epoch)
		if not authority and checkpoint.size()==COUNT and checkpoint[i] is Dictionary:
			var motion: Variant=checkpoint[i].get("motion",{})
			if motion is Dictionary:
				actors[i].set_motion(motion)
		if refresh_metadata or not actors[i].has_meta("cosmetic_records"):
			actors[i].actor.anatomical_model.set_physique(p.get("physique",{}),p.growth,i)
			actors[i].actor.set_gait_fatigue(Life.fatigue(p)/100.0)
			actors[i].actor.set_gait_intent(visual_gait_intent(state,social_state))
			var pump: Array=Physique.clean_pump(p.get("local_pump",[]))
			actors[i].actor.anatomical_model.set_physiology(pump,clampf(float(p.fatigue.max())/100.0,0.0,1.0))
			var signature := hash([p.get("records",{}),p.get("outfit",[])])
			if not actors[i].has_meta("cosmetic_records") or int(actors[i].get_meta("cosmetic_records")) != signature:
				actors[i].set_meta("cosmetic_records",signature)
				actors[i].set_outfit(Cosmetics.npc_outfit(p))
		var body_model=actors[i].actor.anatomical_model
		var distance: float=actors[i].position.distance_to(owner_game.athlete.position) if player_available else 1.0e20
		var geometry_level:=0
		if player_available and body_model.skin_quality>=3:
			geometry_level=2 if distance<3.25 else (1 if distance<9.0 else 0)
		body_model.set_geometry_level(geometry_level)
		if player_available:
			# Only visual skeleton work is throttled. All 30 agents simulate at MAX_STEP.
			actors[i].pose_interval = Weather.pose_interval_for(distance,full_pose)
	if player_available:
		update_nameplates()

func update_nameplates() -> void:
	var camera: Camera3D=owner_game.get_viewport().get_camera_3d()
	var candidates: Array=[]
	var modal: bool=owner_game.modal_ui_open() if owner_game.has_method("modal_ui_open") else false
	for resident in actors:
		if not is_instance_valid(resident) or not resident.visible:
			continue
		var distance: float=resident.position.distance_to(owner_game.athlete.position)
		if distance>=5.5 or modal:
			continue
		if is_instance_valid(camera) and camera.is_position_behind(resident.tag.global_position):
			continue
		candidates.append({"resident":resident,"distance":distance})
	candidates.sort_custom(func(a: Dictionary,b: Dictionary): return float(a.distance)<float(b.distance))
	var used: Array[Rect2]=[]
	# Reserve the projected player silhouette before placing any NPC label.
	# Use viewport coordinates so the exclusion follows camera zoom and stature.
	if is_instance_valid(camera):
		var player=owner_game.athlete
		var base: Vector3=player.global_position
		if not camera.is_position_behind(base+Vector3.UP):
			var feet: Vector2=camera.unproject_position(base)
			var top: Vector2=camera.unproject_position(base+Vector3.UP*2.0*player.stature_scale)
			var side: Vector2=camera.unproject_position(base+Vector3.UP+camera.global_basis.x*0.52*player.stature_scale)
			var middle: Vector2=camera.unproject_position(base+Vector3.UP)
			var width: float=maxf(30.0,side.distance_to(middle))
			var body_rect:=Rect2(Vector2(minf(feet.x,top.x)-width,minf(feet.y,top.y)-12.0),Vector2(absf(feet.x-top.x)+width*2.0,absf(feet.y-top.y)+24.0))
			used.append(body_rect)
	var shown: int=0
	var speech_used: bool=false
	var chosen: Dictionary={}
	for item in candidates:
		if shown>=3:
			break
		var resident=item.resident
		var talking: bool=not resident.speech_tag.text.is_empty() and not speech_used and float(item.distance)<3.5
		if is_instance_valid(camera):
			var anchor: Vector2=camera.unproject_position(resident.tag.global_position)
			var rect:=Rect2(anchor-Vector2(105,28),Vector2(210,60))
			if not owner_game.get_viewport().get_visible_rect().encloses(rect):
				continue
			if talking:
				rect=rect.merge(Rect2(camera.unproject_position(resident.speech_tag.global_position)-Vector2(145,40),Vector2(290,80)))
			var overlaps: bool=false
			for prior in used:
				if prior.intersects(rect):
					overlaps=true
					break
			if overlaps:
				continue
			used.append(rect)
		chosen[resident.get_instance_id()]=talking
		speech_used=speech_used or talking
		shown+=1
	for resident in actors:
		if not is_instance_valid(resident):
			continue
		var id: int=resident.get_instance_id()
		var name_visible: bool=chosen.has(id)
		var speech_visible: bool=bool(chosen.get(id,false))
		if resident.tag.visible!=name_visible:
			resident.tag.visible=name_visible
		resident.speech_distance=speech_visible
		if resident.speech_tag.visible!=speech_visible:
			resident.speech_tag.visible=speech_visible

func wait_disk_save() -> void:
	if disk_save_task>=0:
		WorkerThreadPool.wait_for_task_completion(disk_save_task)
		disk_save_task=-1

func _exit_tree() -> void:
	wait_disk_save()

func persist(background: bool=false) -> void:
	if not authority or profiles.size()!=COUNT:
		return
	if online:
		if not owner_game.online_connection.can_send_snapshot():
			return
		world_sequence+=1
		owner_game.online_connection.send({"type":"npc_update","sample_ms":Time.get_ticks_msec(),"epoch":world_epoch,"sequence":world_sequence,"profiles":profiles,"states":snapshots(),"checkpoint":checkpoint_data()})
	elif local_storage:
		var use_worker: bool=background and not OS.has_feature("web") and OS.get_processor_count()>=4 and not OS.get_cmdline_user_args().has("--single-thread-save")
		# Never wait for disk I/O in a periodic frame callback. Keep at most
		# one in-flight write and retry with fresh state after one second.
		# Explicit saves and scene teardown still join before continuing.
		if use_worker and disk_save_task>=0 and not WorkerThreadPool.is_task_completed(disk_save_task):
			save_clock=9.0
			return
		wait_disk_save()
		var target: String=ProjectSettings.globalize_path(roster_path())
		var data: Dictionary={"profiles":profiles,"checkpoint":checkpoint_data()}
		if use_worker:
			# The worker owns a deep copy; all live simulation stays on main.
			disk_save_task=WorkerThreadPool.add_task(DiskSave.write.bind(target,data.duplicate(true)),false,"NPC checkpoint save")
		else:
			DiskSave.write(target,data)

func handle_duel_action(data: Dictionary,humans: Array) -> void:
	var role: String=str(data.get("role",""))
	if role not in ["host","guest"] or role==role_key():
		return
	var action: String=str(data.get("action",""))
	var error: String=""
	if action=="request":
		var id: int=int(data.get("id",-1))
		var pos: Array=data.get("pos",[])
		if id<0 or id>=agents.size() or pos.size()!=3 or bool(agents[id].away) or Vector3(agents[id].pos).distance_to(decode_vector(pos))>4.0:
			error="Подойди ближе к спортсмену."
		else:
			error=start_world_duel(id,int(data.ex),float(data.kg),humans,bool(data.get("shared",false)),role)
	elif str(world_duel.get("role",""))!=role:
		error="Соревнование уже завершено или отменено."
	else:
		match action:
			"begin":
				var pos: Array=data.get("pos",[])
				if str(world_duel.phase)=="ready" and int(data.station)==int(world_duel.station) and pos.size()==3 and decode_vector(pos).distance_to(Layout.center(int(data.station)))<=2.1:
					world_duel.phase="player"
					duel_lease=180.0
				else:
					error="Снаряд для соревнования ещё не готов."
			"submit":
				if not submit_world_duel(int(data.ex),float(data.kg),int(data.grip),int(data.reps),float(data.hold)):
					error="Попытка не засчитана."
			"cancel": cancel_world_duel()
			"dismiss":
				if not world_duel_active():
					world_duel.clear()
	var state: Dictionary=world_duel if str(world_duel.get("role",""))==role else {}
	owner_game.online_connection.send({"type":"npc_duel_reply","recipient":role,"error":error,"duel":state})

func invitation_agent(id: int) -> Dictionary:
	if id<0:
		return {}
	if authority:
		return agents[id] if id<agents.size() else {}
	if online and is_instance_valid(owner_game.online_connection):
		var cp: Array=owner_game.online_connection.npc_checkpoint
		if id<cp.size() and cp[id] is Dictionary:
			return cp[id]
	return {}

func invitation_busy() -> bool:
	if authority:
		return world_duel_active() or Meet.active(self)
	if online and is_instance_valid(owner_game.online_connection) and owner_game.online_connection.ready_online:
		var cp: Array=owner_game.online_connection.npc_checkpoint
		if cp.size()==COUNT and cp[0] is Dictionary:
			return str(cp[0].get("duel_state",{}).get("phase","")) in ["npc","exit","ready","player"] or (Meet.valid(cp[0].get("meet_field"),cp.size()) and cp[0].meet_field.active and cp[0].meet_field.scope==Meet.scope(self))
	return true

func invitation_valid(id: int, pending: bool=false) -> bool:
	if invitation_busy() or id<0 or id>=actors.size() or not is_instance_valid(actors[id]) or not actors[id].visible:
		return false
	var a:=invitation_agent(id)
	var own_hold: bool=pending and authority and str(a.get("life",{}).get("look_role",""))==role_key()
	if not Invitation.available_state(a,own_hold):
		return false
	if authority and (Events.reserved(self,id)):
		return false
	var point: Vector3=actors[id].position
	var player: Vector3=owner_game.athlete.position
	return point.distance_to(player)<=3.2 and Life.training_zone(District.zone_at(point)) and clear_view(point,player)

# A guest can check reservations from the existing checkpoint, including
# NPCs walking to a station (not yet included in occupied()). The host still
# authoritatively rechecks when the player accepts.
func invitation_station_available(ex: int,id: int,humans: Array) -> bool:
	if authority:
		return pick_station(ex,id,humans)>=0
	if invitation_busy():
		return false
	var kind: int=0 if Train.uses_grip(ex) else ex
	var taken: Array=humans.duplicate()
	var cp: Array=owner_game.online_connection.npc_checkpoint
	for j in range(cp.size()):
		if j!=id and cp[j] is Dictionary:
			var station: int=int(cp[j].get("station",-1))
			if station>=0:
				taken.append(station)
	for station in range(Layout.CENTERS.size()):
		if Layout.station_type(station)==kind and not taken.has(station):
			return true
	return false

func make_player_invitation(last_id: int, humans: Array, bench_limit: float, front_ready: bool) -> Dictionary:
	if invitation_busy():
		return {}
	var roster: Array=profiles if authority else owner_game.online_connection.npc_profiles
	var best: Dictionary={}
	var repeat: Dictionary={}
	var distance:=3.2
	for id in range(mini(actors.size(),roster.size())):
		if not invitation_valid(id) or Life.fatigue(roster[id])>45.0:
			continue
		var point: Vector3=actors[id].position
		var d:=point.distance_to(owner_game.athlete.position)
		if d>=distance and id!=last_id:
			continue
		var p: Dictionary=roster[id]
		var goal: Array=Social.goal(p)
		var ex:=0
		var kg:=0.0
		if int(goal[0])==6 and bench_limit>=20.0:
			ex=6
			kg=maxf(20.0,floorf(minf(60.0,bench_limit)/2.5)*2.5)
		elif int(goal[0])==4 and front_ready:
			ex=4
		if not Train.can_train(p,ex,kg) or not invitation_station_available(ex,id,humans):
			ex=0
			kg=0.0
		if not Train.can_train(p,ex,kg) or not invitation_station_available(ex,id,humans):
			continue
		var candidate: Dictionary={"id":id,"name":Origins.display_name(p,id),"ex":ex,"kg":kg,"shared":false}
		if id==last_id:
			repeat=candidate
		else:
			distance=d
			best=candidate
	# Avoid immediate repeats when possible, but do not permanently exclude
	# the only nearby resident after the multi-minute cooldown.
	return repeat if best.is_empty() else best

func hold_player_invitation(id: int) -> void:
	if not authority or not invitation_valid(id):
		return
	var a: Dictionary=agents[id]
	a.phase="social"
	a.social_kind="invite"
	a.social_time=0.0
	a.social_duration=Invitation.ANSWER_TIME+1.0
	a.social_target=-1
	a.speed=0.0
	a.life.look_left=Invitation.ANSWER_TIME+1.0
	a.life.look_role=role_key()
	# Only a neutral greeting is replicated to other clients; the actual offer is private.
	say(id,"Есть минутка?",3.0)

func release_player_invitation(id: int) -> void:
	if not authority or id<0 or id>=agents.size():
		return
	var a: Dictionary=agents[id]
	if str(a.social_kind)=="invite" and str(a.life.look_role)==role_key():
		Invitation.clear_stale_hold(a)

func refresh_event_banner() -> void:
	if not is_instance_valid(event_banner):
		return
	var e: Dictionary={}
	if authority and not agents.is_empty():
		e=agents[0].get("district_event",{})
	elif online and owner_game.online_connection.ready_online:
		var cp: Array=owner_game.online_connection.npc_checkpoint
		if cp.size()==COUNT:
			e=cp[0].get("district_event",{})
	event_banner.text=Events.banner(e)
	event_banner.visible=not event_banner.text.is_empty() and not owner_game.modal_ui_open()

# Rare, authority-owned leisure groups. Membership is presentation-only
# and expires as soon as a member leaves the shared walk.
var party_clock:float=35.0
var party_serial:int=0
func tick_parties(dt:float)->void:
	party_clock-=dt
	var groups:Dictionary={}
	for i in range(agents.size()):
		var a:Dictionary=agents[i]
		var key:int=int(a.get("party_id",0))
		if key>0:
			if not groups.has(key): groups[key]=[]
			groups[key].append(i)
			party_serial=maxi(party_serial,key)
	for key in groups:
		var members:Array=groups[key]
		var valid:bool=members.size()>=2 and members.size()<=3
		for i in members:
			var a:Dictionary=agents[i]
			if str(a.phase)!="social_walk" or str(a.social_kind)!="stroll" or Events.reserved(self,i) or talk_busy(i):
				valid=false
		if not valid:
			for i in members: agents[i].erase("party_id")
		else:
			return
	if party_clock>0.0: return
	party_clock=90.0+randf()*90.0
	for i in range(agents.size()):
		if not can_chat(i) or str(agents[i].phase)!="rest" or on_south_court(agents[i].pos): continue
		var members:Array=[i]
		for j in range(i+1,agents.size()):
			if not can_chat(j) or str(agents[j].phase)!="rest" or on_south_court(agents[j].pos): continue
			if Vector3(agents[i].pos).distance_to(agents[j].pos)>3.5: continue
			if Life.match_score(profiles[i],profiles[j],agents[i].life,j,Vector3(agents[i].pos).distance_to(agents[j].pos))>6.0: continue
			members.append(j)
			if members.size()>=3: break
		if members.size()<2: continue
		if members.size()==3 and randf()<0.65: members.pop_back()
		var destination:Vector3=stroll_point(i)
		if on_south_court(destination): continue
		var plans:Array=[]
		for k in range(members.size()):
			var goal:Vector3=safe_destination(destination+Vector3(float(k)*1.25,0,0))
			if on_south_court(goal): break
			var path_points:Array=route(agents[members[k]].pos,goal)
			if path_points.is_empty(): break
			plans.append(path_points)
		if plans.size()!=members.size(): continue
		party_serial+=1
		for k in range(members.size()):
			var a:Dictionary=agents[members[k]]
			a.party_id=party_serial
			a.path=plans[k]
			a.station=-1
			a.phase="social_walk"
			a.social_kind="stroll"
			a.social_duration=3.0
			a.social_time=0.0
			a.speed=0.0
		return

func step(dt: float, humans: Array) -> void:
	refresh_event_banner()
	if online:
		var pending_before: float=duel_pending
		duel_pending=maxf(0.0,duel_pending-dt)
		if pending_before>0.0 and duel_pending<=0.0 and not authority:
			if not guest_duel.is_empty() and int(guest_duel.get("station",-1))<0:
				guest_duel.phase="cancelled"
				guest_duel.reason="Нет ответа от ведущего."
				owner_game.stop_npc_watch()
				owner_game.toast="Нет ответа на вызов NPC."
				owner_game.toast_time=3.0
		var net = owner_game.online_connection
		if not net.ready_online:
			authority=false
			guest_duel.clear()
			duel_pending=0.0
			# Preserve visual actors while reconnecting. Never continue the
			# authoritative simulation without a server lease.
			if net.reconnecting:
				for actor in actors:
					if is_instance_valid(actor):
						actor.freeze_network_motion()
				return
			for actor in actors:
				if is_instance_valid(actor):actor.queue_free()
			actors.clear()
			return
		if net.npc_owner.is_empty():
			join_clock+=dt
			if join_clock>=2.0:
				join_clock=0.0
				net.send({"type":"npc_join"})
		if net.npc_revision!=last_packet:
			last_packet=net.npc_revision
			var should_lead: bool = net.npc_owner==net.role and not net.npc_owner.is_empty()
			if should_lead and (not authority or world_epoch!=net.npc_epoch):
				world_epoch=net.npc_epoch
				world_sequence=maxi(0,net.npc_sequence)
				become_authority(net.npc_profiles,net.npc_checkpoint)
			elif not should_lead:
				authority=false
				render_roster(net.npc_profiles,net.npc_states,net.npc_checkpoint,true,net.npc_sample_ms,net.npc_epoch,net.take_npc_poses())
				if duel_pending<=0.0:
					var state: Dictionary=net.npc_checkpoint[0].get("duel_state",{}) if net.npc_checkpoint.size()==COUNT else {}
					guest_duel=state.duplicate(true) if str(state.get("role",""))==role_key() else {}
		for reply in net.npc_duel_replies:
			duel_pending=0.0
			var state: Dictionary=reply.get("duel",{})
			if not str(reply.get("error","")).is_empty():
				if not guest_duel.is_empty():
					guest_duel.phase="cancelled"
					guest_duel.reason=str(reply.error)
				owner_game.toast=str(reply.error)
				owner_game.toast_time=3.0
			else:
				guest_duel=state.duplicate(true)
		net.npc_duel_replies.clear()
	if not authority:
		return
	Meet.sync_scope(self)
	if online:
		var target:int=owner_game.online_connection.requested_population
		if target>0:
			owner_game.online_connection.requested_population=-1
			apply_population_target(target)
		for action in owner_game.online_connection.npc_duel_actions:
			handle_duel_action(action,humans)
		owner_game.online_connection.npc_duel_actions.clear()
		for action in owner_game.online_connection.npc_talk_actions:
			var point: Array=action.get("pos",[])
			if point.size()==3:
				var error:=apply_talk_action(int(action.id),str(action.role),str(action.action),decode_vector(point),str(action.get("line","")))
				if not error.is_empty():
					owner_game.online_connection.send({"type":"npc_talk_reply","recipient":str(action.role),"id":int(action.id),"error":error})
		owner_game.online_connection.npc_talk_actions.clear()
		if world_duel_active() and str(world_duel.get("role",role_key()))!=role_key():
			duel_lease-=dt
			if duel_lease<=0.0 or not owner_game.online_connection.players.has(str(world_duel.role)):
				cancel_world_duel()
		for event in owner_game.online_connection.npc_social_events:
			var pos: Array=event.get("pos",[])
			if pos.size()==3:
				event_for(str(event.role),str(event.kind),decode_vector(pos),int(event.id),int(event.ex),float(event.kg),int(event.grip),float(event.value))
		owner_game.online_connection.npc_social_events.clear()
	collect_humans()
	population_retry+=dt
	if population_retry>=0.5:
		population_retry=0.0;reconcile_population()
	tick_parties(minf(dt,0.20))
	Events.tick(self,minf(dt,0.20))
	for role in player_notice:
		player_notice[role]=maxf(0.0,float(player_notice[role])-dt)
	notice_clock+=dt
	if notice_clock>=0.55:
		notice_clock=0.0
		notice_players()
	# Update motion at display cadence, integrating long frames in small steps.
	var remaining := minf(dt,0.20)
	while remaining>0.000001:
		var tick := minf(remaining,MAX_STEP)
		simulate(tick,humans)
		remaining-=tick
	render_metadata_clock+=dt
	var refresh_metadata := render_metadata_clock>=0.25
	if refresh_metadata:
		render_metadata_clock=fposmod(render_metadata_clock,0.25)
	_render_local_roster(refresh_metadata)
	network_clock+=dt
	save_clock+=dt
	if online:
		var net = owner_game.online_connection
		npc_alive_clock+=dt
		if net.npc_ack_supported and npc_alive_clock>=2.0:
			npc_alive_clock=fposmod(npc_alive_clock,2.0)
			net.send({"type":"npc_alive","epoch":world_epoch})
		# Never serialize another large checkpoint while the last ones
		# remain unacknowledged. Local NPC simulation still runs each tick.
		var outstanding: int=world_sequence-int(net.npc_sequence)
		var interval: float=NETWORK_INTERVAL
		if net.npc_ack_supported and outstanding>=2:
			interval=0.8 if outstanding<5 else 1.5
		if network_clock>=interval:
			network_clock=fposmod(network_clock,interval)
			persist()
	elif not online and save_clock>=10.0:
		save_clock=0.0
		persist(true)

# A dialogue reads the same authoritative roster that drives visible actors.
func conversation_data(id: int) -> Dictionary:
	if id<0 or id>=actors.size() or not is_instance_valid(actors[id]):
		return {}
	var roster: Array=profiles
	if online:
		if not is_instance_valid(owner_game.online_connection) or not owner_game.online_connection.ready_online:
			return {}
		if not authority:
			roster=owner_game.online_connection.npc_profiles
	if not valid_profiles(roster) or id>=roster.size():
		return {}
	var state: Array=actors[id].snapshot
	if state.size()!=19 or not actors[id].visible:
		return {}
	return {"id":id,"profile":roster[id],"state":state}

func can_converse(id: int,point: Vector3,radius: float=2.4) -> bool:
	# Range checks run every rendered frame; do not build contacts, sort or format dialogue text here.
	if id<0 or id>=actors.size() or not is_instance_valid(actors[id]):
		return false
	if not actors[id].visible or actors[id].snapshot.size()!=19 or actors[id].position.distance_squared_to(point)>radius*radius:
		return false
	var roster: Array=profiles
	if online:
		if not is_instance_valid(owner_game.online_connection) or not owner_game.online_connection.ready_online:
			return false
		if not authority:
			roster=owner_game.online_connection.npc_profiles
	if not valid_profiles(roster) or id>=roster.size():
		return false
	return true

func nearest_conversation(point: Vector3,radius: float=2.4) -> int:
	var nearest := -1
	var best := radius
	for id in range(actors.size()):
		if not is_instance_valid(actors[id]) or actors[id].snapshot.size()!=19 or not actors[id].visible or (talk_busy(id) and talk_role_for(id)!=role_key()):
			continue
		var distance: float=actors[id].position.distance_to(point)
		if distance<=best:
			nearest=id
			best=distance
	return nearest

static func score(ex: int,reps: int,hold: float) -> float:
	return floorf(maxf(hold,0.0)*10.0)/10.0 if ex==4 else float(maxi(reps,0))

func world_duel_active() -> bool:
	return str(world_duel.get("phase","")) in ["npc","exit","ready","player"]

func duel_active() -> bool:
	return str(duel.get("phase","")) in ["npc","exit","ready","player"]

func start_duel(i: int,ex: int,kg: float,humans: Array,shared: bool=false) -> String:
	if not authority:
		if not online or not owner_game.online_connection.ready_online or duel_pending>0.0 or duel_active():
			return "Соревнование сейчас недоступно."
		var data: Dictionary=conversation_data(i)
		if data.is_empty():
			return "Спортсмен недоступен."
		guest_duel={"id":i,"name":Origins.display_name(data.profile,i),"ex":ex,"kg":kg,"station":-1,"phase":"npc","npc_score":0.0,"player_score":0.0,"shared":shared,"role":role_key()}
		duel_pending=5.0
		if owner_game.online_connection.send({"type":"npc_duel_action","action":"request","id":i,"ex":ex,"kg":kg,"shared":shared})!=OK:
			guest_duel.clear()
			duel_pending=0.0
			return "Не удалось отправить вызов."
		return ""
	return start_world_duel(i,ex,kg,humans,shared,role_key())

func start_world_duel(i: int,ex: int,kg: float,humans: Array,shared: bool,participant: String) -> String:
	if Meet.active(self):return "Сначала закончи турнир."
	if world_duel_active():
		return "Сначала закончи текущее соревнование."
	if i<0 or i>=agents.size() or bool(agents[i].get("population_absent",false)) or ex not in [0,4,6]:
		return "Недоступное соревнование."
	if ex==6 and (kg<20.0 or kg>300.0 or not is_equal_approx(kg/2.5,roundf(kg/2.5))):
		return "Выбери общий вес от 20 до 300 кг."
	if ex!=6 and kg!=0.0:
		return "В этом соревновании используется собственный вес."
	var a: Dictionary=agents[i]
	if not str(a.get("talk_role","")).is_empty() and str(a.talk_role)!=participant:
		return "У этого спортсмена уже есть приглашение."
	if Events.reserved(self,i):
		return "Сейчас я участвую в районном соревновании."
	if str(a.phase) not in ["rest","walk","social"] or a.get("social_kind","")=="sit":
		return "Я сейчас в подходе. Давай после него!"
	var id := pick_station(ex,i,humans)
	if id<0:
		return "Подожди, пока освободится снаряд."
	var destination := Layout.center(id)+Vector3(0,0,1.25)
	var points := route(a.pos,destination)
	if points.is_empty():
		return "Не могу добраться до снаряда."
	end_player_talk(i,participant)
	release_pair(i)
	a.social_kind=""
	a.life.observed=-1
	world_duel={"id":i,"name":Origins.display_name(profiles[i],i),"ex":ex,"kg":kg,"station":id,"phase":"npc","npc_score":0.0,"player_score":0.0,"shared":shared,"role":participant}
	duel_lease=180.0
	a.ex=ex
	a.kg=kg
	a.grip=0
	a.intensity=3
	a.station=id
	a.path=points
	a.phase="walk"
	a.reps=0
	a.hold=0.0
	a.blend=0.0
	Train.reset_set(a)
	a.life.record_before=record_value(profiles[i],a)
	a.challenge=true
	a.bad_unit=randf()<Train.risk(profiles[i],a)
	# No planned repetition cap: stop on actual strength, form or grip failure.
	a.target=5 if shared and ex!=4 else (3 if shared else 100000)
	return ""

func begin_duel_player(station: int) -> bool:
	var current: Dictionary=duel
	if str(current.get("phase",""))!="ready" or station!=int(current.get("station",-1)):
		return false
	if not authority:
		if owner_game.online_connection.send({"type":"npc_duel_action","action":"begin","station":station})!=OK:
			return false
		duel_pending=5.0
	current.phase="player"
	return true

func submit_duel_player(ex: int,kg: float,grip: int,reps: int,hold: float) -> bool:
	if str(duel.get("phase",""))!="player":
		return false
	if not authority:
		if owner_game.online_connection.send({"type":"npc_duel_action","action":"submit","ex":ex,"kg":kg,"grip":grip,"reps":reps,"hold":hold})!=OK:
			return false
		guest_duel.player_score=score(ex,reps,hold)
		guest_duel.phase="done"
		duel_pending=5.0
		return true
	return submit_world_duel(ex,kg,grip,reps,hold)

func submit_world_duel(ex: int,kg: float,grip: int,reps: int,hold: float) -> bool:
	if str(world_duel.get("phase",""))!="player":
		return false
	if ex!=int(world_duel.ex) or not is_equal_approx(kg,float(world_duel.kg)) or (ex==0 and grip!=0):
		world_duel.phase="cancelled"
		world_duel.reason="Условия подхода изменились."
		return false
	world_duel.player_score=score(ex,reps,hold)
	world_duel.phase="done"
	var result: String="draw" if is_equal_approx(float(world_duel.player_score),float(world_duel.npc_score)) else ("win" if float(world_duel.player_score)>float(world_duel.npc_score) else "loss")
	say(int(world_duel.id),Social.apply_event(profiles[int(world_duel.id)],str(world_duel.get("role",role_key())),"shared" if bool(world_duel.get("shared",false)) else result))
	return true

func cancel_duel() -> void:
	if not duel_active():
		return
	if not authority:
		owner_game.online_connection.send({"type":"npc_duel_action","action":"cancel"})
		guest_duel.phase="cancelled"
		guest_duel.reason="Соревнование отменено."
		duel_pending=5.0
		return
	cancel_world_duel()

func dismiss_duel() -> void:
	if not authority:
		owner_game.online_connection.send({"type":"npc_duel_action","action":"dismiss"})
		guest_duel.clear()
		duel_pending=5.0
	elif not duel.is_empty():
		world_duel.clear()

func cancel_world_duel() -> void:
	if not world_duel_active():
		return
	var i := int(world_duel.id)
	var was_npc := str(world_duel.phase)=="npc"
	world_duel.phase="cancelled"
	world_duel.reason="Соревнование отменено."
	if was_npc and i>=0 and i<agents.size():
		var a: Dictionary=agents[i]
		a.challenge=false
		if str(a.phase)=="walk":
			a.phase="rest"
			a.station=-1
			a.speed=0.0
			a.timer=2.0
		elif str(a.phase) in ["mount","train"]:
			finish(i)
