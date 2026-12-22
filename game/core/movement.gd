extends RefCounted
## Walking, collisions, mounting, dismounting and station occupancy.

const State = preload("res://core/session_state.gd")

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
	g.yard.update_bench_racks(occupied,carried)
	if g.yard.has_method("update_free_weight_racks"):g.yard.call("update_free_weight_racks",occupied,g.scott_stack)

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
			if Vector2(point.x-g.yard.scale_position.x,point.z-g.yard.scale_position.z).length()<0.45:
				return false
	return true

static func start_floor(g: State) -> void:
	if g.athlete.ground_motion.airborne or g.watch_id>=0 or g.npc_crowd.duel_active():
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
	g.scale_active = false
	g.floor_position = g.athlete.position
	g.station_id = -1
	g.station = 1
	g.exercise = 1
	g.mass = 0.0
	g.mount_here()

static func mount_here(g: State) -> void:
	g.athlete.ground_motion.reset(Input.is_physical_key_pressed(KEY_SPACE))
	g.resting = false
	g.preview_stage = -1
	g.mounted = true
	g.dismounting = false
	g.dismount_elapsed = 0.0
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
	g.athlete.ground_motion.mount_from_yaw=g.athlete.rotation.y
	g.reset_set()
	if g.exercise==23 and g.athlete.has_method("set_scott_stack"):g.athlete.call("set_scott_stack",g.scott_stack)
	if g.exercise==6:
		g.bench_stack=State.PlateLoad.restore(g.bench_stack,g.bench_weight)
		g.mass=State.PlateLoad.total(g.bench_stack)
		g.athlete.set_bench_stack(g.bench_stack,g.mass)
	g.update_racks()
	g.message = "Пробел — начать подход; затем отпусти для приседания." if g.exercise==State.Balance.SQUAT else "Занимаешь исходное положение."

static func toggle_mount(g: State) -> void:
	if g.athlete.ground_motion.airborne or g.watch_id>=0 or g.dismounting:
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
		g.dismount_to=g.floor_position if g.station==1 else State.Stations.center(g.station_id)+Vector3(0,0,1.25)
		g.dismount_yaw=g.athlete.rotation.y
		g.walk_pos=g.dismount_to
		g.net_walk_speed=0.0
		g.walk_angular_velocity=0.0
		g.message="Слезаешь со снаряда..."
		return
	if is_instance_valid(g.competition_panel) and not g.modal_ui_open() and g.competition_panel.open_at_counter():return
	if is_instance_valid(g.campus_shop) and g.campus_shop.enter():return
	if g.locker_near():
		g.open_wardrobe()
		return
	if g.scale_active:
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

static func dismount_step(g: State, dt: float) -> void:
	# Keep the station reserved and the exercise pose active until the body
	# has actually released the apparatus. Movement and pose share one short arc.
	var duration:float=State.Athlete.FloorPushup.EXIT_SECONDS if g.exercise==1 and g.station==1 else State.EQUIPMENT_DISMOUNT_DURATION
	g.dismount_elapsed=minf(duration,g.dismount_elapsed+clampf(dt,0.0,0.10))
	var progress:=clampf(g.dismount_elapsed/duration,0.0,1.0)
	var move:=smoothstep(0.24,1.0,progress) if g.exercise==State.Balance.SQUAT else smoothstep(0.0,1.0,progress)
	g.mount_blend=g.dismount_start_blend*(1.0-progress)
	g.athlete.position=g.dismount_from.lerp(g.dismount_to,move)
	g.athlete.rotation.y=lerp_angle(g.dismount_yaw,0.0,move)
	var pose_ex:=0 if g.exercise in [7,8,9] else g.exercise
	var pose_height:=g.height*0.40 if g.exercise in [7,8] else (0.0 if g.exercise==9 else g.height)
	g.athlete.set_muscle_power(g.explosive_power)
	g.athlete.training_variant=g.current_technique()
	g.athlete.pose(pose_ex,pose_height,g.sway,g.form,g.mass,g.growth,g.grip,g.bench_failed,smoothstep(0.0,1.0,g.mount_blend),dt,g.exercise,g.visual_strength_ratio())
	g.yard.target=g.athlete.position+Vector3(0,1.10 if g.exercise==State.Balance.SQUAT else (0.95 if g.exercise in [1,6,14,15,16] else 1.65),0)
	if progress>=1.0:
		g.athlete.position=g.dismount_to
		g.athlete.ground_motion.reset(Input.is_physical_key_pressed(KEY_SPACE))
		g.athlete.rotation=Vector3.ZERO
		g.mounted=false
		g.dismounting=false
		g.mount_blend=0.0
		g.dismount_elapsed=0.0
		g.station=-1
		g.station_id=-1
		g.net_walk_speed=0.0
		g.update_racks()
		g.courtyard_audio.play_at("landing",g.athlete.position+Vector3(0,0.1,0),-15.0)
		g.message="Отошёл от снаряда."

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
	# A player may climb a riser, but not enter the deck through a tall side.
	if is_instance_valid(g.athlete) and g.yard.park.footing.height_at(candidate)>maxf(g.athlete.position.y,g.yard.park.footing.height_at(g.athlete.position))+preload("res://locomotion/ground_motion.gd").MAX_STEP:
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

static func walk_step(g: State,dt: float) -> void:
	preload("res://locomotion/player_controller.gd").walk_step(g,dt)

static func update_inspection(g: State,dt: float) -> void:
	preload("res://core/physique_inspection.gd").update_inspection(g,dt)
