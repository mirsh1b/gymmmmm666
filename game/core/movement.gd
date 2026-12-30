extends RefCounted
## Walking, collisions, mounting, dismounting and station occupancy.

const State = preload("res://core/session_state.gd")
const ExitSpace=preload("res://core/equipment_exit.gd")

static func station_distance(g: State) -> float:
	if g.mounted and g.station_id >= 0:
		return g.athlete.position.distance_to(State.Stations.center(g.station_id))
	var id := State.Stations.nearest(g.athlete.position)
	return g.athlete.position.distance_to(State.Stations.center(id)) if id >= 0 else INF

static func nearest_station(g: State) -> int:
	return State.Stations.station_type(State.Stations.nearest(g.athlete.position))

static func remote_occupied_stations(g: State) -> Array:
	var occupied: Array = []
	if not is_instance_valid(g.online_connection) or not g.online_connection.ready_online:
		return occupied
	for id in g.online_connection.players:
		if id == g.online_connection.role:
			continue
		var snapshot: Variant = g.online_connection.players[id]
		if snapshot is Array:
			var remote_id: int=int(g.online_connection.player_stations[id]) if g.online_connection.player_stations.has(id) else State.Stations.remote_station(snapshot)
			if remote_id >= 0 and not occupied.has(remote_id):
				occupied.append(remote_id)
	return occupied

static func all_occupied_stations(g: State) -> Array:
	var occupied := g.remote_occupied_stations()
	if is_instance_valid(g.npc_crowd):
		occupied.append_array(g.npc_crowd.occupied())
	return occupied

static func update_racks(g: State) -> void:
	var occupied := g.all_occupied_stations()
	var local_rack: int=-1
	if g.mounted and g.station_id >= 0:
		occupied.append(g.station_id)
		if g.exercise==6:
			local_rack=State.Stations.rack_index(g.station_id)
	if is_instance_valid(g.online_connection) and g.online_connection.ready_online:
		for row in range(mini(g.yard.rack_bars.size(),g.online_connection.rack_stacks.size())):
			if row!=local_rack and g.online_connection.rack_stacks[row] is Array:
				g.yard.set_rack_stack(row,g.online_connection.rack_stacks[row])
	if local_rack>=0:
		g.yard.set_rack_stack(local_rack,g.bench_stack)
	# Reservations and rendered bar attachment are different: reserve a
	# rack during entry/exit, but keep its rod visible until it is in hands.
	var carried: Array=occupied.duplicate()
	if g.mounted and g.exercise==State.Balance.SQUAT and g.station_id>=9:
		if not g.athlete.bar.visible or smoothstep(0.0,1.0,g.mount_blend)<State.Athlete.SQUAT_BAR_CONTACT:
			carried.erase(g.station_id)
	for id in g.remote_players:
		var remote=g.remote_players[id]
		if not is_instance_valid(remote) or remote.snapshot.size()!=19 or int(remote.snapshot[5])!=State.Balance.SQUAT:
			continue
		var sid: int=State.Stations.remote_station(remote.snapshot)
		if sid>=9 and not remote.actor.bar.visible:
			carried.erase(sid)
	g.yard.squat_return_display.observe(g,occupied,State.Athlete.SQUAT_BAR_CONTACT)
	# The measured bench/Scott presence witness below owns these four rods.
	# Do not hide them by reservation first and then show them by contact.
	g.yard.update_bench_racks(occupied,carried,true)
	if g.yard.has_method("update_free_weight_racks"):
		# A reserved ring station is not yet a carried implement. Keep the
		# stationary hoops/straps until the local athlete's live props exist,
		# and restore them as the hand equipment is cleared during release.
		var displayed:=occupied.duplicate()
		if g.mounted and g.station==28 and g.station_id>=0 and occupied.count(g.station_id)==1:
			var gear=g.athlete.hand_equipment
			if not is_instance_valid(gear) or not gear.is_visible_in_tree() or (gear.active_ex<28 or gear.active_ex>33):
				displayed.erase(g.station_id)
		g.yard.specialty.dumbbells.after_remote_pose(g,occupied)
		var bell_gear=preload("res://world/dumbbell_stock.gd").observed_gear(g,occupied)
		g.yard.call("update_free_weight_racks",displayed,g.scott_stack,bell_gear,true)
	g.yard.bench_prop_visibility.observe(g,occupied)

static func nearby_station_hint(_g: State, id: int, available: bool) -> String:
	var name_value: String = "Турник" if State.Stations.station_type(id) == 0 else str(State.NAMES[State.Stations.station_type(id)])
	var result: String="%s %d · %s" % [name_value, State.Stations.number(id), "E — занять" if available else "занят"]
	return result+"\n"+("Тяга, руки, кор — зависит от упражнения" if State.Stations.station_type(id)==0 else State.Physique.training_focus(State.Stations.station_type(id)))

static func prepared_mass(g: State, ex:int) -> float:
	if ex==23:return State.FreeWeights.scott_total(g.scott_stack)
	if State.FreeWeights.is_dumbbell(ex):return float(g.bell_loads[ex-24])
	if ex==29:return g.ring_weight
	return g.bench_weight if ex==6 else (g.squat_weight if ex==State.Balance.SQUAT else 0.0)

static func station_options(g: State) -> Array:
	match g.station:
		0: return [9,0,2,3,4,7,8,10,11,12,13,17,18,19,20,21]
		1: return [1,14,15,16]
		5: return [5]
		6: return [6]
		22: return [22]
		23: return [23]
		24: return [24,25,26,27]
		28: return [28,29,30,31,32,33]
		_: return []

# Floor poses face -Z and extend towards +Z (push-up ankles at 1.54 m).
# Test the whole conservative footprint once, at interaction time.
static func floor_training_safe(g: State, origin: Vector3) -> bool:
	var material: String=g.yard.park.surface_at(origin)
	for x in [-0.48,0.0,0.48]:
		for z in [-0.40,0.0,0.40,0.80,1.20,1.60,1.92]:
			var point: Vector3=origin+Vector3(x,0,z)*g.athlete.stature_scale
			if preload("res://district_map.gd").HALL.has_point(Vector2(point.x,point.z)) or not g.yard.park.constrain(point).is_equal_approx(point) or g.walk_blocked(point):
				return false
			if g.yard.park.surface_at(point)!=material:
				return false
	return true

static func start_floor(g: State) -> void:
	if g.watch_id>=0 or g.npc_crowd.duel_active():
		return
	if g.wardrobe_open or g.record_book.visible or g.death_time > 0.0 or g.slip_time > 0.0:
		return
	if g.mounted:
		g.toggle_mount()
		return
	if not g.floor_training_safe(g.athlete.position):
		g.message="Здесь неровно или тесно. Перейди на свободный участок резиновой площадки или тренировочный мат [F]."
		if preload("res://district_map.gd").HALL.has_point(Vector2(g.athlete.position.x,g.athlete.position.z)):
			g.message="Для упражнений на полу выйди на маты уличной площадки [F]."
		g.toast=g.message
		g.toast_time=3.0
		g.refresh_hud()
		return
	g.floor_position = g.athlete.position
	g.station_id = -1
	g.station = 1
	g.exercise = 1
	g.mass = 0.0
	g.mount_here()

static func mount_here(g: State) -> void:
	g.resting = false
	g.preview_stage = -1
	g.mounted = true
	g.dismounting = false
	g.dismount_elapsed = 0.0
	g.dismount_retry_in = 0.0
	g.dismount_revoked = false
	g.rest_after_dismount = false
	g.mount_blend = 0.0
	g.athlete.equipment_entry_style=g.equipment_entry_variant
	g.equipment_entry_variant=(g.equipment_entry_variant+1)%4
	if g.exercise==6:
		g.athlete.bench_entry_style=g.bench_entry_variant
		g.bench_entry_variant=(g.bench_entry_variant+1)%4
	g.mount_from = g.athlete.position
	g.net_walk_speed = 0.0
	g.walk_motion_direction=Vector3.FORWARD
	g.walk_gait_direction=Vector2(0.0,-1.0)
	g.athlete.rotation = Vector3.ZERO
	g.reset_set()
	if g.exercise==23 and g.athlete.has_method("set_scott_stack"):g.athlete.call("set_scott_stack",g.scott_stack)
	if g.exercise==6:
		g.bench_stack=State.PlateLoad.restore(g.bench_stack,g.bench_weight)
		g.mass=State.PlateLoad.total(g.bench_stack)
		g.athlete.set_bench_stack(g.bench_stack,g.mass)
	elif g.exercise==State.Balance.SQUAT:
		g.squat_stack=State.PlateLoad.restore(g.squat_stack,g.squat_weight)
		g.mass=State.PlateLoad.total(g.squat_stack)
		g.athlete.set_squat_stack(g.squat_stack,g.mass)
	g.update_racks()
	g.message = "Пробел — начать подход; затем отпусти для приседания." if g.exercise==State.Balance.SQUAT else "Занимаешь исходное положение."

static func toggle_mount(g: State) -> void:
	if g.watch_id>=0 or g.dismounting:
		return
	if not g.mounted and str(g.npc_crowd.duel.get("phase","")) in ["npc","exit"]:
		g.message="Сначала заверши попытку соперника."
		return
	if g.wardrobe_open:
		g.close_wardrobe(false)
		return
	if g.record_book.visible or g.death_time > 0.0 or g.slip_time > 0.0:
		return
	if g.mounted:
		var last_height: float=g.height
		g.finish_set()
		if g.exercise==State.Balance.SQUAT:
			g.height=last_height
		g.dismounting=true
		g.dismount_elapsed=0.0
		g.dismount_start_blend=clampf(g.mount_blend,0.0,1.0)
		g.dismount_from=g.athlete.position
		var landing:=ExitSpace.choose(g,g.dismount_from,g.mount_blend<1.)
		g.dismount_to=landing if landing.is_finite() else g.dismount_from
		g.dismount_retry_in=0.0 if landing.is_finite() else ExitSpace.RETRY_SECONDS
		g.dismount_yaw=g.athlete.rotation.y
		g.walk_pos=g.dismount_to
		g.net_walk_speed=0.0
		g.walk_angular_velocity=0.0
		g.message="Слезаешь со снаряда..." if g.dismount_retry_in<=0. else "Выход пока занят. Подожди немного."
		return
	if is_instance_valid(g.competition_panel) and not g.modal_ui_open() and g.competition_panel.open_at_counter():return
	if is_instance_valid(g.campus_shop) and g.campus_shop.enter():return
	if g.locker_near():
		g.open_wardrobe()
		return
	g.station_id = State.Stations.nearest(g.athlete.position)
	if g.station_id == -1:
		g.message = "Подойди к турнику, брусьям, скамье или стойке для приседаний."
		return
	if g.all_occupied_stations().has(g.station_id) or (g.npc_crowd.has_method("meet_lane_reserved") and g.npc_crowd.meet_lane_reserved(g.station_id)):
		g.station_id = -1
		g.message = "Снаряд занят. Выбери второй."
		return
	g.station = State.Stations.station_type(g.station_id)
	if g.sport_meet.mount_if_entered(g.station_id):return
	if str(g.npc_crowd.duel.get("phase",""))=="ready":
		var duel: Dictionary=g.npc_crowd.duel
		var required := 6 if int(duel.ex)==6 else 0
		if g.station!=required or g.station_id!=int(duel.station):
			g.station=-1
			g.station_id=-1
			g.message="Подойди к снаряду для соревнования."
			return
		g.exercise=int(duel.ex)
		g.mass=float(duel.kg)
		g.grip=0
		if g.exercise==6:
			g.bench_weight=g.mass
			g.bench_stack=State.PlateLoad.for_weight(g.bench_weight)
		if not g.npc_crowd.begin_duel_player(g.station_id):
			g.station=-1
			g.station_id=-1
			g.message="Не удалось начать попытку."
			return
		g.mount_here()
		g.message="Твоя попытка! Обычное управление, один чистый подход."
		return
	g.exercise = 9 if g.station == 0 else g.station
	g.mass = g.prepared_mass(g.exercise)
	g.mount_here()
	if g.station == 0:
		g.message = "Выбери упражнение слева или нажми пробел для виса."

# The server has already refused ownership: a crowd must not pin the local
# reservation indefinitely. Prefer an ordinary clear route; if enclosed,
# step down on the current footprint when clear. Only if neither is valid
# retain the pre-existing forced landing, never an infinite/airborne wait.
static func release_denied(g:State)->void:
	if not g.mounted or g.dismount_revoked:return
	if not g.dismounting:toggle_mount(g)
	if not g.dismounting:return
	g.dismount_revoked=true
	if g.dismount_retry_in>0.:
		var here:Vector3=g.athlete.position
		var floor_here:=Vector3(here.x,0.,here.z)
		g.dismount_to=floor_here if ExitSpace.usable(g,here,floor_here) else (g.floor_position if g.station==1 else State.Stations.center(g.station_id)+ExitSpace.FRONT)
		g.dismount_retry_in=0.;g.dismount_elapsed=0.
		g.dismount_from=here;g.dismount_start_blend=g.mount_blend;g.dismount_yaw=g.athlete.rotation.y
		g.walk_pos=g.dismount_to

static func dismount_step(g: State, dt: float) -> void:
	# Keep the station reserved and the exercise pose active until the body
	# has actually released the apparatus. Movement and pose share one short arc.
	# A person can step into a once-clear landing during the release. Preserve
	# the current physical position/pose; do not jump to a new trajectory or
	# finish the set twice. If surrounded, release resumes when space opens.
	var here:Vector3=g.athlete.position
	var waiting:=g.dismount_retry_in>0.
	if waiting:
		g.dismount_retry_in=maxf(0.,g.dismount_retry_in-clampf(dt,0.,.10))
		if g.dismount_retry_in>0.:return
	if not g.dismount_revoked and (waiting or not ExitSpace.people_clear(g,here,g.dismount_to)):
		var landing:=ExitSpace.choose(g,here)
		if not landing.is_finite():
			g.dismount_retry_in=ExitSpace.RETRY_SECONDS
			g.dismount_to=here
			g.walk_pos=here
			g.message="Выход пока занят. Подожди немного."
			return
		g.message="Слезаешь со снаряда..."
		g.dismount_to=landing
		g.walk_pos=landing
		g.dismount_from=here
		g.dismount_yaw=g.athlete.rotation.y
		g.dismount_start_blend=g.mount_blend
		g.dismount_elapsed=0.
	g.dismount_elapsed=minf(State.EQUIPMENT_DISMOUNT_DURATION,g.dismount_elapsed+clampf(dt,0.0,0.10))
	var progress:=clampf(g.dismount_elapsed/State.EQUIPMENT_DISMOUNT_DURATION,0.0,1.0)
	var move:=smoothstep(0.24,1.0,progress) if g.exercise==State.Balance.SQUAT else smoothstep(0.0,1.0,progress)
	g.mount_blend=g.dismount_start_blend*(1.0-progress)
	g.athlete.position=g.dismount_from.lerp(g.dismount_to,move)
	g.athlete.rotation.y=lerp_angle(g.dismount_yaw,0.0,move)
	var pose_ex:=0 if g.exercise in [7,8,9] else g.exercise
	var pose_height:=g.height*0.40 if g.exercise in [7,8] else (0.0 if g.exercise==9 else g.height)
	g.athlete.set_muscle_power(g.explosive_power)
	g.athlete.pose(pose_ex,pose_height,g.sway,g.form,g.mass,g.growth,g.grip,g.bench_failed,smoothstep(0.0,1.0,g.mount_blend),dt,g.exercise,g.visual_strength_ratio())
	g.yard.target=g.athlete.position+Vector3(0,1.10 if g.exercise==State.Balance.SQUAT else (0.95 if g.exercise in [1,6,14,15,16] else 1.65),0)
	if progress>=1.0:
		g.athlete.position=g.dismount_to
		g.athlete.rotation=Vector3.ZERO
		g.mounted=false
		g.dismounting=false
		g.dismount_revoked=false
		g.mount_blend=0.0
		g.dismount_elapsed=0.0
		g.station=-1
		g.station_id=-1
		g.net_walk_speed=0.0
		g.update_racks()
		g.courtyard_audio.play_at("landing",g.athlete.position+Vector3(0,0.1,0),-15.0)
		g.resting=g.rest_after_dismount and g.max_fatigue()>0.
		g.rest_after_dismount=false
		g.message="Отдых начат." if g.resting else "Отошёл от снаряда."

static func begin_collision_fall(g: State, direction: Vector3,heavy: bool=false) -> void:
	if g.collision_fall_time>=0.0 or g.mounted or g.death_time>0.0 or g.slip_time>0.0:
		return
	direction.y=0.0
	if direction.length_squared()<0.0001:
		direction=Vector3.BACK.rotated(Vector3.UP,g.athlete.rotation.y)
	g.collision_fall_direction=direction.normalized()
	g.collision_fall_heavy=heavy
	g.collision_fall_time=0.0
	g.collision_recoil_velocity=Vector3.ZERO
	g.character_collision_cooldown=1.15
	g.net_walk_speed=0.0
	g.walk_angular_velocity=0.0

static func collision_fall_step(g: State, dt: float) -> void:
	g.collision_fall_time+=dt
	g.net_walk_speed=0.0
	g.walk_angular_velocity=0.0
	if g.collision_fall_time<1.20:
		g.athlete.physical_fall_pose(minf(1.0,g.collision_fall_time/0.75),g.growth,dt,g.collision_fall_direction,g.collision_fall_heavy)
	else:
		g.athlete.physical_getup_pose((g.collision_fall_time-1.20)/0.70,g.growth)
	g.yard.target=g.athlete.position+Vector3(0,1.14,0)
	if g.collision_fall_time>=1.90:
		g.collision_fall_time=-1.0
		g.collision_fall_direction=Vector3.ZERO
		g.collision_fall_heavy=false

static func try_npc_collision(g: State, displacement: Vector3,dt: float) -> bool:
	if g.athlete.motion_mode!=-1 or g.character_collision_cooldown>0.0 or not is_instance_valid(g.npc_crowd) or dt<=0.0:
		return false
	var player_velocity:=displacement/maxf(dt,0.0001)
	# A passing resident is not an attack. Ordinary pedestrian contacts use
	# the solid walk_blocked shell, with no unsolicited recoil or fall. Keep
	# the existing intentional sprint-impact model only for a directed charge.
	if not Input.is_physical_key_pressed(KEY_SHIFT) or player_velocity.length()<State.CharacterCollision.MIN_IMPACT_SPEED:
		return false
	var best_fraction:=INF
	var best_id:=-1
	var best_position:=Vector3.ZERO
	var best_velocity:=Vector3.ZERO
	for i in range(g.npc_crowd.actors.size()):
		var resident=g.npc_crowd.actors[i]
		if not is_instance_valid(resident) or not resident.visible or i>=g.npc_crowd.profiles.size():
			continue
		if absf(g.athlete.position.y-resident.position.y)>=0.75:
			continue
		if resident.social_collision_fall>=0.0:
			continue
		var resident_social: Dictionary=resident.social_state
		if int(resident_social.get("arena_ring",-1))>=0 or float(resident_social.get("speech_left",0.0))>0.0 or str(resident_social.get("social_kind",""))=="player_chat":
			continue
		if resident.snapshot.size()==19 and (int(resident.snapshot[4])==1 or int(resident.snapshot[11])==1):
			continue
		var resident_speed:=clampf(float(resident.visual_speed),0.0,4.0)
		var resident_direction:=Vector3.FORWARD
		if is_instance_valid(resident.actor):
			resident_direction=Vector3.FORWARD.rotated(Vector3.UP,resident.actor.rotation.y)
		var resident_velocity:=resident_direction*resident_speed
		var target_direction:Vector3=(resident.position-g.athlete.position).normalized()
		if player_velocity.dot(target_direction)<State.CharacterCollision.MIN_IMPACT_SPEED:continue
		var fraction:=State.CharacterCollision.contact_fraction(g.athlete.position,displacement,resident.position,State.CharacterCollision.CONTACT_RADIUS,resident_velocity*dt)
		if fraction>=0.0 and fraction<best_fraction:
			best_fraction=fraction
			best_id=i
			best_position=resident.position
			best_velocity=resident_velocity
	if best_id<0:
		return false
	var to_target: Vector3=(best_position-g.athlete.position).normalized()
	var relative_motion:=player_velocity-best_velocity
	var approach_dot:=relative_motion.normalized().dot(to_target) if relative_motion.length_squared()>0.0001 else 0.0
	var profile: Dictionary=g.npc_crowd.profiles[best_id]
	var npc_growth: Variant=profile.get("growth",[])
	if not npc_growth is Array or npc_growth.size()!=6:
		g.character_collision_cooldown=0.25
		return true
	var result: Dictionary=State.CharacterCollision.resolve_motion(g.body_mass(),g.explosive_power,State.Balance.body_mass(npc_growth),float(profile.get("power",35.0)),player_velocity,best_velocity,to_target,approach_dot)
	var outcome:=str(result.get("result","block"))
	g.character_collision_cooldown=0.55 if outcome=="block" else 1.15
	match outcome:
		"attacker_falls":
			g.begin_collision_fall(g.athlete.position-best_position,bool(result.get("heavy",false)))
		"defender_falls":
			var server_speed:=maxf(0.0,player_velocity.dot(to_target))
			if approach_dot<State.CharacterCollision.MIN_HEAD_ON_DOT:
				server_speed=minf(server_speed,State.CharacterCollision.MIN_IMPACT_SPEED*0.90)
			g.npc_crowd.player_event("collision",g.athlete.position,best_id,0,g.body_mass(),0,server_speed)
		_:
			var recoil:=float(result.get("attacker_recoil",0.0))
			if recoil>0.0:
				g.collision_recoil_velocity=(g.collision_recoil_velocity-to_target*recoil).limit_length(1.05)
			var server_speed:=maxf(0.0,player_velocity.dot(to_target))
			if approach_dot<State.CharacterCollision.MIN_HEAD_ON_DOT:
				server_speed=minf(server_speed,State.CharacterCollision.MIN_IMPACT_SPEED*0.90)
			g.npc_crowd.player_event("collision",g.athlete.position,best_id,0,g.body_mass(),0,server_speed)
	return true

# Fixed scenery only. A navigation query has no player origin and cannot
# decide whether a moving character is closing an existing gap.
static func walk_static_blocked(g: State, candidate: Vector3) -> bool:
	if g.yard.park.blocked(candidate) or State.Stations.blocked(candidate):
		return true
	# Built scenery is already checked by the campus obstacle index above.
	if absf(candidate.x-g.yard.locker_position.x)<0.68 and absf(candidate.z-g.yard.locker_position.z)<0.42:
		return true
	return false

static func walk_blocked(g: State, candidate: Vector3) -> bool:
	if g.walk_static_blocked(candidate):
		return true
	# Use the same rendered positions, vertical gates and contact radii.
	# Compute the current distance only for a candidate inside contact range.
	var origin: Vector3=g.athlete.position if is_instance_valid(g.athlete) else candidate
	if is_instance_valid(g.npc_crowd):
		for resident in g.npc_crowd.actors:
			if not is_instance_valid(resident) or not resident.visible:
				continue
			var point: Vector3=resident.position
			if absf(candidate.y-point.y)>=0.75:
				continue
			var candidate_distance:=Vector2(candidate.x-point.x,candidate.z-point.z).length_squared()
			if candidate_distance>=State.CharacterCollision.CONTACT_RADIUS*State.CharacterCollision.CONTACT_RADIUS:
				continue
			var current_distance:=Vector2(origin.x-point.x,origin.z-point.z).length_squared()
			if State.CharacterCollision.should_block_approach(current_distance,candidate_distance):
				return true
	for id in g.remote_players:
		var remote=g.remote_players[id]
		if not is_instance_valid(remote) or not remote.visible:
			continue
		var point: Vector3=remote.position
		if absf(candidate.y-point.y)>=0.75:
			continue
		var candidate_distance:=Vector2(candidate.x-point.x,candidate.z-point.z).length_squared()
		if candidate_distance>=0.78*0.78:
			continue
		var current_distance:=Vector2(origin.x-point.x,origin.z-point.z).length_squared()
		if State.CharacterCollision.should_block_approach(current_distance,candidate_distance,0.78):
			return true
	return false

# Recover only invalid locker overlaps (old saves/teleports); ordinary
# walking still uses the existing swept movement guard.
static func recover_locker_overlap(g: State) -> void:
	var pos: Vector3=g.athlete.position
	var center: Vector3=g.yard.locker_position
	if absf(pos.x-center.x)>=0.68 or absf(pos.z-center.z)>=0.42:
		return
	var candidates: Array[Vector3]=[
		Vector3(pos.x,pos.y,center.z-0.50),
		Vector3(pos.x,pos.y,center.z+0.50),
		Vector3(center.x-0.76,pos.y,pos.z),
		Vector3(center.x+0.76,pos.y,pos.z),
		center+Vector3(0,0,-0.76)]
	var best: Vector3=pos
	var distance: float=INF
	for candidate in candidates:
		var safe: Vector3=g.yard.park.constrain(candidate)
		if not g.walk_blocked(safe) and pos.distance_squared_to(safe)<distance:
			best=safe
			distance=pos.distance_squared_to(safe)
	if best!=pos:
		g.athlete.position=best
		g.net_walk_speed=0.0
		g.walk_angular_velocity=0.0
		g.walk_motion_direction=Vector3.FORWARD.rotated(Vector3.UP,g.athlete.rotation.y)
		g.walk_gait_direction=Vector2(0.0,-1.0)

static func walk_step(g: State, dt: float) -> void:
	g.recover_locker_overlap()
	var recoil_delta:=Vector3.ZERO
	if g.athlete.motion_mode==-1:
		recoil_delta=g.collision_recoil_velocity*dt
		g.collision_recoil_velocity=g.collision_recoil_velocity.move_toward(Vector3.ZERO,dt*3.2)
	else:
		g.collision_recoil_velocity=Vector3.ZERO
	# Input axes use forward = -Y and retreat = +Y.
	var local := State.LocomotionSteering.read_axes()
	# The optional driver requests world X/Z; the ordinary steering,
	# acceleration, collision and gait branches remain the only movers.
	# Any real manual axis or sprint key always has precedence.
	if local==Vector2.ZERO and not Input.is_physical_key_pressed(KEY_SHIFT) and g.weekly_auto_move.is_finite() and g.weekly_auto_move.length_squared()>0.0:
		var world:=Vector3(g.weekly_auto_move.x,0.0,g.weekly_auto_move.y).rotated(Vector3.UP,-g.yard.rendered_yaw)
		local=Vector2(world.x,world.z).limit_length(1.0)
	var speed: float=g.net_walk_speed
	if g.athlete.motion_mode!=-1:
		g.walk_angular_velocity=0.0
	var target_speed: float=0.0
	var intended_turn: float=0.0
	var target_direction: Vector3=g.walk_motion_direction
	if local.length_squared()>0.0001:
		g.resting=false
		var move_intent: Dictionary=State.LocomotionSteering.intent(local,g.yard.rendered_yaw,g.athlete.rotation.y)
		var sprinting:=Input.is_physical_key_pressed(KEY_SHIFT)
		var desired:float=(State.Athlete.RUN_SPEED if sprinting else State.Athlete.WALK_SPEED)*local.length()
		var heading:=float(move_intent.heading)
		intended_turn=wrapf(heading-g.athlete.rotation.y,-PI,PI)
		# Separate requested travel from current body orientation: a character
		# facing an obstruction can turn and step away rather than push into it.
		var steering:=State.LocomotionSteering.step(g.athlete.rotation.y,g.walk_angular_velocity,heading,speed,desired,dt)
		g.athlete.rotation.y=float(steering.yaw)
		g.walk_angular_velocity=float(steering.angular)
		target_speed=float(steering.speed)
		target_direction=move_intent.world
	else:
		g.walk_angular_velocity=State.LocomotionSteering.release(g.walk_angular_velocity,dt)
		g.athlete.rotation.y+=g.walk_angular_velocity*dt
	# A full reversal brakes before changing travel direction. Side changes
	# blend velocity smoothly, so collision recovery never snaps through props.
	if State.LocomotionSteering.reversing(g.walk_motion_direction,target_direction,speed):
		speed=move_toward(speed,0.0,4.05*dt)
		if speed<=0.08:
			g.walk_motion_direction=target_direction.normalized()
	else:
		if target_speed>0.08:
			g.walk_motion_direction=State.LocomotionSteering.blend_direction(g.walk_motion_direction,target_direction,speed,dt)
		# Stop within one planted step when input is released.
		speed=move_toward(speed,0.0,5.4*dt) if local.is_zero_approx() else State.Athlete.locomotion_speed(speed,target_speed,dt)
	var displacement:=g.walk_motion_direction*speed*dt
	var base_candidate:=g.athlete.position
	if g.try_npc_collision(displacement,dt):
		speed=0.0
	else:
		base_candidate=State.MovementGuard.move(g.athlete.position,displacement,g.walk_blocked,g.yard.park.constrain)
		var base_delta:=base_candidate-g.athlete.position
		speed=base_delta.length()/maxf(dt,0.00001)
	var recoil_candidate:=State.MovementGuard.move(base_candidate,recoil_delta,g.walk_blocked,g.yard.park.constrain)
	var actual_delta:=recoil_candidate-g.athlete.position
	var recoil_actual:=recoil_candidate-base_candidate
	g.athlete.position=recoil_candidate
	if actual_delta.length_squared()>0.000001:
		g.walk_motion_direction=actual_delta.normalized()
	var recoil_speed:=recoil_actual.length()/maxf(dt,0.00001)
	var visual_speed:=maxf(speed,recoil_speed*0.55)
	if visual_speed>0.04:
		# Project onto the athlete's local axes. Positive 3D yaw rotates
		# clockwise on X/Z, the opposite of a positive Vector2 angle.
		var local_motion:=g.walk_motion_direction.rotated(Vector3.UP,-g.athlete.rotation.y)
		g.walk_gait_direction=Vector2(local_motion.x,local_motion.z).normalized()
		if g.walk_gait_direction.length_squared()<0.0001:
			g.walk_gait_direction=Vector2(0.0,-1.0)
	else:
		g.walk_gait_direction=Vector2(0.0,-1.0)
	g.athlete.set_gait_direction(g.walk_gait_direction)
	g.net_walk_speed=speed
	if speed>0.0:
		g.preview_stage=-1
	var display_growth: Array = g.growth
	var display_physique: Dictionary = g.physique
	if g.preview_stage >= 0:
		update_inspection(g, dt)
		display_growth = g.inspect_draw_growth
		display_physique = g.inspect_draw_profile
	else:
		g.inspect_stage = -1
	g.athlete.anatomical_model.set_physique(display_physique,display_growth)
	g.athlete.set_gait_intent(intended_turn)
	g.athlete.walk(dt, visual_speed, display_growth)
	g.courtyard_audio.walk_pose(g.athlete,visual_speed,g.yard.park)
	g.courtyard_audio.exert(dt, g.athlete.position + Vector3(0,1.55,0), visual_speed>State.Athlete.WALK_SPEED+0.2, maxf(g.max_fatigue(),30.0 if visual_speed>State.Athlete.WALK_SPEED+0.2 else 0.0))
	g.courtyard_audio.loaded_bar(dt,g.athlete.position,0.0,false)
	g.yard.target = g.athlete.position + Vector3(0, 1.14, 0)
	var near := State.Stations.nearest(g.athlete.position)
	# Reuse one availability decision for the prompt and the mouse shortcut.
	# toggle_mount still checks live reservations again at input time.
	g.station_open_for_training = near >= 0 and not g.all_occupied_stations().has(near)
	if g.resting:
		g.message = "Восстанавливаешься… Движение или E отменят отдых."
	elif g.toast_time > 0.0:
		g.toast_time = maxf(0.0, g.toast_time - dt)
		g.message = g.toast
	else:
		g.message = ("ОСМОТР · %s · F2 — следующий · ПКМ — камера" % (State.Composition.preview_name(g.preview_stage))) if g.preview_stage >= 0 else ("E — шкафчик / причёски" if g.locker_near() else (g.nearby_station_hint(near, g.station_open_for_training) if near >= 0 else "WASD / левый стик — идти относительно камеры  ·  Shift — бег  ·  F2 — осмотр"))

# Only the privately inspected athlete changes. Limit shape reconstruction during
# an F2 transition; on completion reuse the same arrays instead of allocating per frame.
static func update_inspection(g: State, dt: float) -> void:
	if g.inspect_stage != g.preview_stage:
		var continuing := g.inspect_stage >= 0 and not g.inspect_draw_profile.is_empty()
		g.inspect_start_growth = (g.inspect_draw_growth if continuing else g.growth).duplicate()
		g.inspect_start_profile = (g.inspect_draw_profile if continuing else State.Physique.clean(g.physique,g.growth)).duplicate(true)
		g.inspect_draw_growth = g.inspect_start_growth.duplicate()
		g.inspect_draw_profile = g.inspect_start_profile.duplicate(true)
		g.inspect_stage = g.preview_stage
		g.inspect_age = 0.0
		g.inspect_last_sample = -1
		g.inspect_target_profile=State.Composition.preview_profile(g.inspect_stage,g.inspect_start_profile.tone,g.height_cm)
		var distance:=0.0
		for old:float in g.inspect_start_growth: distance=maxf(distance,absf(State.Composition.preview_growth(g.inspect_stage)-old))
		# A large wrap (130 -> 50 kg) gets more time rather than skipping a
		# tenth of the entire weight range on a single geometry-rebuild tick.
		g.inspect_duration=lerpf(.60,1.10,smoothstep(.55,1.60,distance))
	if g.inspect_age>=g.inspect_duration and g.inspect_last_sample>=0: return
	g.inspect_age=minf(g.inspect_duration,g.inspect_age+maxf(dt,0.0))
	var progress:=clampf(g.inspect_age/g.inspect_duration,0.,1.)
	# Fat is a shader channel, so it can interpolate every frame without a
	# mesh rebuild. Bound only the expensive durable region/shape rebuilds.
	var dest:Dictionary=g.inspect_target_profile
	g.inspect_draw_profile.fat=lerpf(float(g.inspect_start_profile.fat),float(dest.fat),smoothstep(0.,1.,progress))
	var steps:=ceili(24.0*g.inspect_duration)
	var sample:=mini(steps,floori(progress*steps))
	if sample==g.inspect_last_sample: return
	g.inspect_last_sample=sample
	var t:=smoothstep(0.,1.,float(sample)/steps)
	var value:=State.Composition.preview_growth(g.inspect_stage)
	for i in 16:
		g.inspect_draw_profile.groups[i]=lerpf(float(g.inspect_start_profile.groups[i]),float(dest.groups[i]),t)
	for i in 6:
		g.inspect_draw_growth[i]=lerpf(float(g.inspect_start_growth[i]),value,t)
