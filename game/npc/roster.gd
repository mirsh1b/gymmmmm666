extends RefCounted
const Crowd = preload("res://npc_crowd.gd")

static func population_count(crowd: Crowd, rows: Array) -> int:
	var n:=0
	for a in rows:
		if a is Dictionary and not bool(a.get("population_absent",false)):n+=1
	return n

static func population_settings(crowd: Crowd) -> Dictionary:
	var rows:=crowd.agents
	if not crowd.authority:
		rows=crowd.owner_game.online_connection.npc_checkpoint if crowd.online and is_instance_valid(crowd.owner_game.online_connection) else []
	var n:=crowd.population_count(rows)
	var ready:=rows.size()==Crowd.COUNT
	var can_edit:bool=ready and (crowd.authority if not crowd.online else crowd.role_key()=="host" and crowd.owner_game.online_connection.ready_online and not crowd.owner_game.online_connection.npc_owner.is_empty())
	var result:={"min":1,"max":Crowd.COUNT,"current":n,"editable":can_edit}
	if not can_edit:result.reason="Число спортсменов задаёт хозяин двора." if ready else "Состав двора загружается."
	var target:=int(rows[0].get("population_target",n)) if ready else n
	if not crowd.authority and crowd.population_requested>0:
		if crowd.population_requested==target or Time.get_ticks_msec()>crowd.request_expiry:
			crowd.population_requested=-1
		else:target=crowd.population_requested
	if target!=n:result.pending=target
	return result

static func request_population(crowd: Crowd, n:int) -> bool:
	if n<1 or n>Crowd.COUNT or not bool(crowd.population_settings().editable):return false
	if not crowd.authority:
		if crowd.owner_game.online_connection.send({"type":"npc_population_request","count":n})!=OK:return false
		crowd.population_requested=n;crowd.request_expiry=Time.get_ticks_msec()+6000
		return true
	crowd.apply_population_target(n)
	return true

static func apply_population_target(crowd: Crowd, n:int) -> void:
	if n<1 or n>Crowd.COUNT or not crowd.authority:return
	crowd.population_target=n
	crowd.agents[0].population_target=n
	crowd.reconcile_population()
	crowd.network_clock=Crowd.NETWORK_INTERVAL

static func protected_resident(crowd: Crowd, id:int) -> bool:
	if Crowd.Meet.protected(crowd,id):return true
	var a:Dictionary=crowd.agents[id]
	if (crowd.world_duel_active() and int(crowd.world_duel.get("id",-1))==id) or Crowd.Events.reserved(crowd,id) or not str(a.get("talk_role","")).is_empty():return true
	if str(a.phase) in ["mount","train","failed","fall","exit"] or float(a.get("collision_fall",-1.0))>=0:return true
	if is_instance_valid(crowd.owner_game) and "watch_id" in crowd.owner_game:
		if crowd.owner_game.watch_id==id or (is_instance_valid(crowd.owner_game.npc_dialogue) and crowd.owner_game.npc_dialogue.target_id==id) or int(crowd.owner_game.npc_invitation.offer.get("id",-1))==id:return true
	return false

static func population_spawn(crowd: Crowd, id:int) -> Vector3:
	var p:Vector3=Crowd.District.resident_spawn(id)
	if not crowd.navigation_ready:return p
	# If the existing yard resident or either player is already at this entry,
	# use an adjacent walkable cell rather than piling bodies onto one point.
	for distance in range(0,7):
		for step in range(1 if distance==0 else 8):
			var q:Vector3=p+Vector3.RIGHT.rotated(Vector3.UP,float(step)*PI/4)*float(distance)*.8
			if crowd._path_blocked(q) or not crowd.pedestrian_clear(id,q+Vector3(1,0,1),q):continue
			return q
	return crowd.safe_destination(p)

static func reconcile_population(crowd: Crowd) -> void:
	if not crowd.authority or crowd.agents.size()!=Crowd.COUNT:return
	var n:=crowd.population_count(crowd.agents)
	if n==crowd.population_target:return
	if n>crowd.population_target:
		for id in range(Crowd.COUNT-1,-1,-1):
			var a:Dictionary=crowd.agents[id]
			if bool(a.get("population_absent",false)) or crowd.protected_resident(id):continue
			crowd.release_pair(id)
			a.merge({"population_absent":true,"away":true,"phase":"away","station":-1,"path":[],"speed":0.0,"seat":-1,"social_kind":"","social_target":-1,"speech":"","speech_left":0.0},true)
			a.erase("party_id")
			if id<crowd.actors.size() and is_instance_valid(crowd.actors[id]):
				crowd.remove_child(crowd.actors[id]);crowd.actors[id].queue_free();crowd.actors[id]=null
			n-=1
			if n==crowd.population_target:break
	else:
		for id in range(Crowd.COUNT):
			var a:Dictionary=crowd.agents[id]
			if not bool(a.get("population_absent",false)):continue
			a.erase("population_absent")
			a.merge({"away":false,"phase":"rest","timer":1.0+float(id%3)*.25,"pos":crowd.population_spawn(id),"collision_velocity":Vector3.ZERO},true)
			n+=1
			if n==crowd.population_target:break
	crowd._render_local_roster(true)
	crowd.network_clock=Crowd.NETWORK_INTERVAL

static func setup(crowd: Crowd, game: Node) -> void:
	crowd.owner_game = game
	if "hud_root" in game and is_instance_valid(game.hud_root):
		crowd.event_banner=Label.new()
		game.hud_root.add_child(crowd.event_banner)
		# Separate district events from the wallet and invitation dock.
		crowd.event_banner.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		crowd.event_banner.offset_left=-420.0
		crowd.event_banner.offset_right=-16.0
		crowd.event_banner.offset_top=8.0
		crowd.event_banner.offset_bottom=78.0
		crowd.event_banner.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		crowd.event_banner.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		crowd.event_banner.add_theme_font_size_override("font_size",15)
		crowd.event_banner.add_theme_color_override("font_outline_color",Color.BLACK)
		crowd.event_banner.add_theme_constant_override("outline_size",7)
		crowd.event_banner.mouse_filter=Control.MOUSE_FILTER_IGNORE
		crowd.event_banner.hide()
	crowd.online = is_instance_valid(game.online_connection)
	# Benchmarks use a fresh in-memory resident roster and never touch player saves.
	crowd.local_storage = not crowd.online and DisplayServer.get_name()!="headless" and not OS.get_cmdline_user_args().has("--benchmark")
	if not crowd.online:
		crowd.prepare_navigation()
	if crowd.online:
		game.online_connection.send({"type":"npc_join"})
	else:
		crowd.load_local_roster()

static func load_local_roster(crowd: Crowd) -> void:
	var saved: Array = []
	var checkpoint: Array = []
	if crowd.local_storage:
		for suffix in ["",".bak"]:
			var parsed: Variant=Crowd.DiskSave.read(crowd.roster_path()+suffix)
			var candidate: Array=[]
			var states: Array=[]
			if parsed is Array:
				candidate=parsed
			elif parsed is Dictionary:
				candidate=parsed.profiles
				states=parsed.checkpoint
			if crowd.valid_profiles(candidate,true):
				saved=candidate
				checkpoint=states
				break
	crowd.become_authority(saved,checkpoint)

static func valid_profiles(crowd: Crowd, value: Array, legacy: bool = false) -> bool:
	if value.size()!=Crowd.COUNT and not (legacy and value.size()==5):
		return false
	for i in range(value.size()):
		if not value[i] is Dictionary:
			return false
		var p: Dictionary = value[i]
		var style: Variant=p.get("style",-1)
		if not Crowd.finite_number(style) or int(style)<0 or int(style)>=Crowd.Train.STYLES.size() or (i<5 and int(style)!=i) or not p.get("name") is String or not p.get("records") is Dictionary:
			return false
		for field in ["strength","endurance","growth","fatigue","recent"]:
			if not p.get(field) is Array or p[field].size()!=6:
				return false
			for item in p[field]:
				if not Crowd.finite_number(item):
					return false
		for field in ["grip","grip_endurance","grip_fatigue","power","training","cursor","sets","hair"]:
			if not Crowd.finite_number(p.get(field)):
				return false
		for record in p.records.values():
			if not Crowd.finite_number(record):
				return false
	return true

static func become_authority(crowd: Crowd, saved: Array, checkpoint: Array = []) -> void:
	crowd.prepare_navigation()
	crowd.world_duel.clear()
	crowd.guest_duel.clear()
	crowd.duel_pending=0.0
	var has_saved: bool = crowd.valid_profiles(saved,true)
	crowd._checked_local_profiles=[]
	crowd.profiles = saved.duplicate(true) if has_saved else Crowd.Train.create_roster()
	var saved_count: int = crowd.profiles.size() if has_saved else 0
	if crowd.profiles.size()==5:
		crowd.profiles.append_array(Crowd.DistrictPopulation.make_profiles())
	for i in range(crowd.profiles.size()):
		var p: Dictionary = crowd.profiles[i]
		for key in ["arena_skill","arena_elo","arena_ranked_wins","arena_ranked_losses","arena_relations","face_damage"]: p.erase(key)
		Crowd.DistrictPopulation.civilian_profile(p)
		Crowd.Train.migrate(p)
		Crowd.Origins.initialize(p,i,i>=saved_count)
		p.physique_id=i
		p.physique=Crowd.Physique.clean(p.get("physique",{}),p.growth,i)
		p.local_pump=Crowd.Physique.clean_pump(p.get("local_pump",[]))
		Crowd.Social.migrate(p)
	crowd.agents.clear()
	for i in range(Crowd.COUNT):
		var spawn: Vector3 = crowd.population_spawn(i)
		crowd.agents.append({"pos":spawn,"yaw":0.0,"phase":"rest","timer":0.8+float((i*7)%13)*0.63,"station":-1,"ex":1,"kg":0.0,"reps":0,"hold":0.0,"unit":0.0,"duration":2.0,"target":5,"path":[],"speed":0.0,"height":0.0,"air":-1.0,"blend":0.0,"mount_yaw":0.0,"exit_from":Vector3.ZERO,"exit_to":Vector3.ZERO,"intensity":1,"grip":0})
		Crowd.Train.reset_set(crowd.agents[i])
		crowd.init_social(crowd.agents[i],i)
		Crowd.Life.migrate(crowd.agents[i],i,crowd.profiles[i])
	crowd.traffic.clear()
	crowd.traffic.resize(Crowd.COUNT)
	crowd.traffic.fill(Vector3.ZERO)
	crowd.traffic_clock=0.0
	crowd.notice_clock=0.0
	if has_saved and checkpoint.size()==saved.size():
		crowd.restore_checkpoint(checkpoint)
	crowd.authority = true
	crowd.population_target=clampi(int(crowd.agents[0].get("population_target",crowd.population_count(crowd.agents))),1,Crowd.COUNT)
	crowd.network_clock = 1.0
	crowd.npc_alive_clock=2.0

# JSON does not preserve Vector3; serialize the actual simulation, not just poses.
static func checkpoint_data(crowd: Crowd) -> Array:
	var result := crowd.agents.duplicate(true)
	for i in range(result.size()):
		var a: Dictionary=result[i]
		if i<crowd.actors.size() and is_instance_valid(crowd.actors[i]):
			a.motion={"walk_phase":crowd.actors[i].actor.walk_phase,"idle_clock":crowd.actors[i].actor.idle_clock}
		for field in ["pos","exit_from","exit_to","collision_velocity"]:
			var v: Vector3 = a[field]
			a[field]=[v.x,v.y,v.z]
		var path: Array = []
		for v in a.path:
			path.append([v.x,v.y,v.z])
		a.path=path
	if not result.is_empty():
		result[0]["duel_state"]=crowd.world_duel.duplicate(true)
	return result

static func decode_vector(crowd: Crowd, v: Array) -> Vector3:
	return Vector3(float(v[0]),float(v[1]),float(v[2]))

static func restore_checkpoint(crowd: Crowd, value: Array) -> void:
	if value.size() not in [5,Crowd.COUNT] or value.size()>crowd.agents.size():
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
			if not Crowd.valid_vector_data(a.get(field)):
				return
			a[field]=crowd.decode_vector(a[field])
		if not a.get("path") is Array:
			return
		var path: Array=[]
		for v in a.path:
			if not Crowd.valid_vector_data(v):
				return
			path.append(crowd.decode_vector(v))
		a.path=path
		var defaults: Dictionary=crowd.agents[i]
		for field in defaults:
			var fallback: Variant=defaults[field]
			if not a.has(field):
				a[field]=fallback.duplicate(true) if fallback is Array or fallback is Dictionary else fallback
			elif (fallback is int or fallback is float) and not Crowd.finite_number(a[field]):
				return
			elif fallback is String and not a[field] is String:
				return
			elif fallback is Array and not a[field] is Array:
				return
		if int(a.ex)<0 or int(a.ex)>=Crowd.CheckpointBalance.EXERCISE_COUNT:
			return
		for field in ["pending_s","pending_e","pending_g","earned_s","earned_e","earned_g"]:
			if a[field].size()!=6:
				return
			for item in a[field]:
				if not Crowd.finite_number(item):
					return
		Crowd.retire_fight_state(a, i, value[0].get("gang_state",{}))
		restored.append(a)
		# A disconnected player's private world_duel ends, but the NPC's set
		# and earned work continue without teleporting or resetting stats.
		a.erase("duel_state")
		a.challenge=false
		if int(a.target)>=100000:
			a.target=maxi(1,int(a.reps)+1)
	if restored.size()==5 and crowd.agents.size()==Crowd.COUNT:
		for i in range(5):
			crowd.agents[i]=restored[i]
	elif restored.size()==Crowd.COUNT:
		crowd.agents=restored
	if crowd.agents[0].has("meet_field") and not Crowd.Meet.valid(crowd.agents[0].meet_field,crowd.agents.size()):crowd.agents[0].erase("meet_field")
	Crowd.Meet.sync_scope(crowd)
	var claimed_mats: Array[int]=[]
	for i in range(crowd.agents.size()):
		crowd.init_social(crowd.agents[i],i)
		Crowd.Life.migrate(crowd.agents[i],i,crowd.profiles[i])
		Crowd.Invitation.clear_stale_hold(crowd.agents[i])
		# Never restore an interactive invite, old dialogue or queued speech from disk.
		if not str(crowd.agents[i].get("talk_role","")).is_empty():
			crowd.end_player_talk(i,str(crowd.agents[i].talk_role))
		elif str(crowd.agents[i].get("social_kind",""))=="player_chat":
			crowd.agents[i].phase="rest"
			crowd.agents[i].social_kind=""
			crowd.agents[i].speech=""
			crowd.agents[i].speech_left=0.0
			crowd.agents[i].erase("talk_lease")
		# Legacy away state becomes a visible on-map rest; no residents disappear.
		if not bool(crowd.agents[i].get("population_absent",false)) and (bool(crowd.agents[i].away) or str(crowd.agents[i].phase)=="away"):
			crowd.agents[i].away=false
			crowd.agents[i].phase="rest"
			crowd.agents[i].social_kind=""
			crowd.agents[i].timer=1.0
		if crowd.agents[i].social_kind=="leave":
			crowd.agents[i].social_kind="arrive"
		if crowd.navigation_ready:
			var a: Dictionary=crowd.agents[i]
			var phase:=str(a.phase)
			# When the playable site changes, retain the resident's identity, history,
			# and earned work. Only a physically invalid transient state is restarted.
			if repair_exterior(crowd,i,a):
				continue
			var goal: Vector3=a.path[-1] if phase in ["walk","social_walk"] and not a.path.is_empty() else a.pos
			var floor_active:=int(a.station)<0 and Crowd.Train.is_floor(int(a.ex)) and phase in Crowd.FLOOR_RESERVATION_PHASES
			if floor_active and phase in ["fall","exit"]:
				goal=a.exit_from
			var mat_id:=crowd.floor_spot_index(goal) if floor_active else -1
			var duplicate_floor:=floor_active and (mat_id<0 or claimed_mats.has(mat_id))
			if duplicate_floor or (int(a.station)<0 and phase in ["walk","mount","train","failed"] and not Crowd.Life.training_zone(Crowd.District.zone_at(goal))):
				if phase in ["train","failed","fall"]:
					Crowd.Train.apply_earned(crowd.profiles[i],a)
				Crowd.Train.reset_set(a)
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
			elif phase in ["social","social_walk"] and not Crowd.Life.allows(str(a.social_kind),Crowd.District.zone_at(goal)):
				a.phase="rest"
				a.timer=0.5
				a.social_kind=""
				a.seat=-1
				a.path=[]
				a.speed=0.0

static func repair_exterior(crowd: Crowd, id:int,a:Dictionary)->bool:
	var outside:=not Crowd.District.contains_resident(a.pos)
	var invalid:=outside
	if not invalid:
		for waypoint in a.path:
			if not Crowd.District.contains_resident(waypoint):invalid=true;break
	if str(a.phase) in ["fall","exit"] and (not Crowd.District.contains_resident(a.exit_from) or not Crowd.District.contains_resident(a.exit_to)):
		invalid=true
	if not invalid:return false
	if str(a.phase) in ["mount","train","failed","fall","exit"]:
		Crowd.Train.apply_earned(crowd.profiles[id],a)
	Crowd.Train.reset_set(a)
	var dest:Vector3=crowd.population_spawn(id) if outside else a.pos
	a.merge({"pos":dest,"phase":"rest","station":-1,"timer":1.0,"path":[],"speed":0.0,"seat":-1,
		"social_kind":"","social_target":-1,"social_next":"","speech":"","speech_left":0.0,"height":0.0,
		"blend":0.0,"air":-1.0,"collision_velocity":Vector3.ZERO,"collision_fall":-1.0,"exit_from":dest,"exit_to":dest},true)
	a.erase("party_id")
	if bool(a.get("population_absent",false)):
		a.phase="away";a.away=true
	return true

static func init_social(crowd: Crowd, a: Dictionary,i: int) -> void:
	var defaults: Dictionary={"visit_left":95.0+float((i*37)%101),"social_kind":"","social_time":0.0,"social_duration":0.0,"social_target":-1,"seat":-1,"speech":"","speech_left":0.0,"invite_left":45.0+float(i)*12.0,"rest_count":0,"away":false,"social_next":"","social_cooldown":0.0,"collision_fall":-1.0,"collision_direction":[0.0,0.0,0.0],"collision_heavy":false,"collision_cooldown":0.0,"collision_velocity":Vector3.ZERO}
	for key in defaults:
		if not a.has(key):
			a[key]=defaults[key]

static func wait_disk_save(crowd: Crowd) -> void:
	if crowd.disk_save_task>=0:
		WorkerThreadPool.wait_for_task_completion(crowd.disk_save_task)
		crowd.disk_save_task=-1

static func persist(crowd: Crowd, background: bool=false) -> void:
	if not crowd.authority or crowd.profiles.size()!=Crowd.COUNT:
		return
	if crowd.online:
		if not crowd.owner_game.online_connection.can_send_snapshot():
			return
		crowd.world_sequence+=1
		var states:=crowd.snapshots()
		var checkpoint:=crowd.checkpoint_data()
		# lerp_angle may legitimately accumulate turns over a long route. Keep
		# valid legacy packets bit-for-bit unchanged. Only equivalent headings
		# outside the existing bounds of host_protocol.clean_state/valid_checkpoint
		# need conversion, and only on these detached outbound copies.
		for i in states.size():
			var yaw:=float(states[i][3])
			if is_finite(yaw) and absf(yaw)>20.0:
				var canonical:=wrapf(yaw,-PI,PI)
				states[i][3]=canonical
				if yaw < -100.0 or yaw > 1e7:checkpoint[i].yaw=canonical
		crowd.owner_game.online_connection.send({"type":"npc_update","sample_ms":Time.get_ticks_msec(),"epoch":crowd.world_epoch,"sequence":crowd.world_sequence,"profiles":crowd.profiles,"states":states,"checkpoint":checkpoint})
	elif crowd.local_storage:
		var use_worker: bool=background and not OS.has_feature("web") and OS.get_processor_count()>=4 and not OS.get_cmdline_user_args().has("--single-thread-save")
		# Never wait for disk I/O in a periodic frame callback. Keep at most
		# one in-flight write and retry with fresh state after one second.
		# Explicit saves and scene teardown still join before continuing.
		if use_worker and crowd.disk_save_task>=0 and not WorkerThreadPool.is_task_completed(crowd.disk_save_task):
			crowd.save_clock=9.0
			return
		crowd.wait_disk_save()
		var target: String=ProjectSettings.globalize_path(crowd.roster_path())
		var data: Dictionary={"profiles":crowd.profiles,"checkpoint":crowd.checkpoint_data()}
		if use_worker:
			# The worker owns a deep copy; all live simulation stays on main.
			crowd.disk_save_task=WorkerThreadPool.add_task(Crowd.DiskSave.write.bind(target,data.duplicate(true)),false,"NPC checkpoint save")
		else:
			Crowd.DiskSave.write(target,data)
