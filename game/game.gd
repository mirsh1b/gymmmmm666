extends "res://core/session_state.gd"
## Scene entry point: engine lifecycle and stable API for startup, UI and tests.
## Implementations are grouped under core/; the session remains the sole owner of state.

const Residents = preload("res://core/residents.gd")
const PartnerYield=preload("res://core/partner_yield.gd")
const TrainingProgress = preload("res://core/training_progress.gd")
const SessionSave = preload("res://core/session_save.gd")
const Movement = preload("res://core/movement.gd")
const ExerciseMotion = preload("res://core/exercise.gd")
const HudBuild = preload("res://core/hud_build.gd")
const HudStatus = preload("res://core/hud_status.gd")
const Menus = preload("res://core/menus.gd")
const Wardrobe = preload("res://core/wardrobe.gd")
const ProgramAutoRunner=preload("res://core/program_auto_runner.gd")
const ProgramAdvice=preload("res://core/personal_program_advice.gd")
const AdvicePacing=preload("res://core/auto_pacing.gd")
var weekly_auto_runner:=ProgramAutoRunner.new()
const NO_AUTO_INTENT={"move":Vector2.ZERO,"e":false,"f":false,"effort":false,"shift":false}

const CareerDashboard=preload("res://ui/athlete_dashboard.gd")
var status_board:CareerDashboard
const EquipmentWorkbench=preload("res://ui/station_workbench.gd")
var load_workbench:EquipmentWorkbench

func competition_scope() -> String: return Residents.competition_scope(self)
func competition_status() -> Dictionary: return Residents.competition_status(self)
func register_competition(tier:int) -> bool: return Residents.register_competition(self, tier)
func nutrition_status() -> Dictionary: return Residents.nutrition_status(self)
func npc_count_settings() -> Dictionary: return Residents.npc_count_settings(self)
func request_npc_count(n:int) -> bool: return Residents.request_npc_count(self, n)

func _ready() -> void:
	if is_instance_valid(online_connection) and online_connection.role=="guest":walk_pos+=Vector3(1.6,0,0)
	load_game()
	practice_circuit.bind_weekly_save(save_game,func()->bool:return not active and not mounted and not dismounting and death_time<=0. and slip_time<=0. and not returning_to_menu and not weekly_auto_runner.active)
	practice_circuit.bind_automation(weekly_auto_runner.start.bind(self),stop_weekly_automation,weekly_auto_runner.view)
	practice_circuit.bind_weekly_advice(create_weekly_advice)
	capture_progress(true)
	yard = Yard.new()
	add_child(yard)
	yard.weather.load_preferences()
	if not is_instance_valid(online_connection): yard.weather.restore_local_front(saved_yard_front)
	apply_desktop_settings(PCSettings.load_values())
	if is_instance_valid(online_connection):
		sync_world_weather()
	athlete = Athlete.new()
	add_child(athlete)
	if not athlete.anatomical_model.loaded or not athlete.anatomical_model.d7_ready():
		push_error("D7 character resource failed to initialize")
		return
	athlete.set_height_cm(height_cm)
	# The owner inspects this athlete up close; Ultra uses the dense mesh.
	athlete.anatomical_model.set_high_geometry(true)
	athlete.anatomical_model.set_physique(physique,growth)
	if is_instance_valid(online_connection) and online_connection.role == "guest":
		walk_pos.x = 1.6
	athlete.position = walk_pos
	athlete.anatomical_model.set_hairstyle(hairstyle)
	athlete.anatomical_model.set_player_look(player_face,player_beard)
	athlete.anatomical_model.set_outfit(outfit)
	athlete.set_walk_style(walk_style_id)
	athlete.set_run_style(run_style_id)
	athlete.set_bench_stack(bench_stack,bench_weight)
	athlete.set_squat_stack(squat_stack,squat_weight)
	courtyard_audio = YardAudio.new()
	courtyard_audio.nature = yard.wildlife
	add_child(courtyard_audio)
	build_hud()
	status_board=CareerDashboard.new()
	status_board.setup(self,character_panel.get_parent())
	load_workbench=EquipmentWorkbench.new()
	load_workbench.setup(self,character_panel.get_parent())
	npc_crowd = NPCCrowd.new()
	add_child(npc_crowd)
	npc_crowd.setup(self)
	if not npc_crowd.online:npc_crowd.request_population(saved_population)
	if retired_league_save_pending:
		if not OS.get_cmdline_user_args().has("--benchmark"):
			save_game()
	apply_hud_text_scale()
	refresh_hud()
	session_ready = is_instance_valid(record_book) and is_instance_valid(status) and is_instance_valid(athlete) and is_instance_valid(yard.camera)

func weights(phase: int = -1) -> Array: return TrainingProgress.weights(self, phase)
func capacity(w: Array) -> float: return TrainingProgress.capacity(self, w)
func body_mass() -> float: return TrainingProgress.body_mass(self)
func bench_limit(rested: bool = false) -> float: return TrainingProgress.bench_limit(self, rested)
func visual_strength_ratio() -> float: return TrainingProgress.visual_strength_ratio(self)
func squat_capacity(rested: bool=false) -> float: return TrainingProgress.squat_capacity(self, rested)
func demand(phase: int = -1) -> float: return TrainingProgress.demand(self, phase)
func uses_grip() -> bool: return TrainingProgress.uses_grip(self)
func grip_load() -> float: return TrainingProgress.grip_load(self)
func grip_step(dt: float, productive: bool) -> bool: return TrainingProgress.grip_step(self, dt, productive)
func grip_slip() -> void: TrainingProgress.grip_slip(self)
func local_power_fatigue(w: Array) -> float: return TrainingProgress.local_power_fatigue(self, w)
func power_work(dt: float, ratio: float, speed: float, productive: bool = true, neutral_speed:float=-1.0) -> void: TrainingProgress.power_work(self, dt, ratio, speed, productive, neutral_speed)
func skill_ratio() -> float: return TrainingProgress.skill_ratio(self)
func credit_mastery() -> void: TrainingProgress.credit_mastery(self)
func consume(delta: float, w: Array, factor: float, productive: bool = false) -> void: TrainingProgress.consume(self, delta, w, factor, productive)
func credit_work(cap_per_unit: float) -> void: TrainingProgress.credit_work(self, cap_per_unit)
func discard_pending() -> void: TrainingProgress.discard_pending(self)
func decay_training_dose(dt: float) -> void: TrainingProgress.decay_training_dose(self, dt)
func credit_hold() -> void: TrainingProgress.credit_hold(self)
func control_attempt(w: Array, useful: bool) -> bool: return TrainingProgress.control_attempt(self, w, useful)
func max_fatigue() -> float: return TrainingProgress.max_fatigue(self)
func recover_step(dt: float) -> void: TrainingProgress.recover_step(self, dt)
func advance_autosave(delta: float) -> bool: return SessionSave.advance_autosave(self, delta)
func station_distance() -> float: return Movement.station_distance(self)
func nearest_station() -> int: return Movement.nearest_station(self)
func remote_occupied_stations() -> Array: return Movement.remote_occupied_stations(self)
func all_occupied_stations() -> Array: return Movement.all_occupied_stations(self)
func update_racks() -> void: Movement.update_racks(self)
func nearby_station_hint(id: int, available: bool) -> String: return Movement.nearby_station_hint(self, id, available)
func prepared_mass(ex:int) -> float: return Movement.prepared_mass(self, ex)
func station_options() -> Array: return Movement.station_options(self)
func floor_training_safe(origin: Vector3) -> bool: return Movement.floor_training_safe(self, origin)
func start_floor() -> void:
	if not posing.active:Movement.start_floor(self)
func mount_here() -> void: Movement.mount_here(self)
func toggle_mount() -> void:
	# A voluntary E cannot settle a swing while the hands have no apparatus
	# to release. Keep the existing catch/miss physics running, even if the
	# landing corridor is blocked. Server refusal uses its own path below.
	if mounted and active and exercise in [7,8] and trick_phase==1:
		toast="Ты в воздухе. Сначала поймай перекладину [Shift]."
		toast_time=1.5
		return
	if not posing.toggle(self):Movement.toggle_mount(self)
func dismount_step(dt: float) -> void: Movement.dismount_step(self, dt)
func begin_collision_fall(direction: Vector3,heavy: bool=false) -> void: Movement.begin_collision_fall(self, direction, heavy)
func collision_fall_step(dt: float) -> void: Movement.collision_fall_step(self, dt)
func try_npc_collision(displacement: Vector3,dt: float) -> bool: return Movement.try_npc_collision(self, displacement, dt)
func walk_static_blocked(candidate: Vector3) -> bool: return Movement.walk_static_blocked(self, candidate)
func walk_blocked(candidate: Vector3) -> bool: return Movement.walk_blocked(self, candidate)
func recover_locker_overlap() -> void: Movement.recover_locker_overlap(self)
func walk_step(dt: float) -> void: Movement.walk_step(self, dt)
func sync_world_weather() -> void: SessionSave.sync_world_weather(self)

# Network updates stay independent of physics/menu early returns.
func _process(delta: float) -> void:
	sync_world_weather()
	if is_instance_valid(yard) and is_instance_valid(yard.weather) and is_instance_valid(courtyard_audio):
		courtyard_audio.set_environment(yard.weather.daylight,yard.weather.mode,athlete.position if is_instance_valid(athlete) else Vector3.ZERO,yard.park.zone_at(athlete.position) if is_instance_valid(athlete) else "workout",yard.weather.climate.wetness,yard.weather.wind_strength())
	if is_instance_valid(visual_settings) and visual_settings.visible:
		pc_stats_clock+=delta
		if pc_stats_clock>=0.5:
			pc_stats_clock=0.0
			sync_graphics_ui()
	if record_popup_time>0.0:
		record_popup_time=maxf(0.0,record_popup_time-delta)
		if is_instance_valid(record_popup):
			record_popup.visible=record_popup_time>0.0 and not modal_ui_open()
			record_popup.modulate.a=clampf(minf((3.5-record_popup_time)/0.15,record_popup_time/0.35),0.0,1.0)
	if not session_ready or returning_to_menu:
		return
	sport_meet.tick(delta)
	athlete.anatomical_model.set_tournament_attire(mounted and sport_meet.locked())
	advance_autosave(delta)
	var current_fatigue: float=max_fatigue()
	athlete.set_gait_fatigue(current_fatigue/100.0)
	# Local muscle pump persists after sets; visual only, not a strength bonus.
	Physique.decay(local_pump,delta)
	var sweating: float=clampf(current_fatigue/85.0,0.0,1.0) if (mounted and active) else 0.0
	skin_sweat=move_toward(skin_sweat,sweating,delta*(0.14 if sweating>skin_sweat else 0.008))
	athlete.anatomical_model.set_physiology(local_pump,skin_sweat)
	var exertion: float = clampf(current_fatigue/85.0,0.0,1.0) if mounted and active and not failed else 0.0
	skin_pump = move_toward(skin_pump,exertion,delta*(0.6 if exertion>skin_pump else 0.025))
	athlete.anatomical_model.set_visual_pump(maxf(skin_pump,float(local_pump.max())))
	if is_instance_valid(online_connection):
		if online_connection.denied_station>=0:
			var denied := online_connection.denied_station
			online_connection.denied_station=-1
			if mounted and station_id==denied:
				Movement.release_denied(self)
				toast="Снаряд уже занят другим игроком."
				toast_time=3.0
	if is_instance_valid(npc_crowd):
		var humans := remote_occupied_stations()
		if mounted and station_id >= 0:
			humans.append(station_id)
		if not pause_interface_active() or (is_instance_valid(online_connection) and online_connection.ready_online):
			posing.attendance(self,delta)
			npc_crowd.step(delta,humans)
		if not OS.has_feature("web") and is_instance_valid(courtyard_audio):
			courtyard_audio.update_residents(npc_crowd.actors,yard.park)
		update_economy_events()
		update_player_invitation(delta,humans)
		update_racks()
		update_npc_features(delta)
		update_player_conversation(delta)
	if not is_instance_valid(online_connection):
		return
	if is_instance_valid(online_label):
		online_label.text = ("ОНЛАЙН • %d/2 • Единый двор" % online_connection.count) if online_connection.ready_online else online_connection.status
		if not online_connection.world_warning.is_empty():
			online_label.text = online_connection.world_warning
	net_timer += delta
	if net_timer < 0.085:
		return
	net_timer=fposmod(net_timer,0.085)
	for id in remote_players.keys():
		if not online_connection.ready_online and online_connection.reconnecting:
			remote_players[id].freeze_network_motion()
		elif not online_connection.players.has(id) or not online_connection.ready_online:
			remote_players[id].queue_free()
			remote_players.erase(id)
	update_racks()
	if not online_connection.ready_online:
		return
	for id in online_connection.players:
		if id == online_connection.role:
			continue
		if not remote_players.has(id):
			var remote := RemoteAthlete.new()
			add_child(remote)
			remote_players[id] = remote
		var frames: Array=online_connection.take_player_poses(str(id))
		if frames.is_empty():
			remote_players[id].set_snapshot(online_connection.players[id],str(id),int(online_connection.player_sample_ms.get(id,-1)))
		else:
			for frame in frames:
				remote_players[id].set_snapshot(frame.state,str(id),int(frame.sample_ms),-1,int(frame.received_ms))
		remote_players[id].set_outfit(online_connection.outfits.get(id,[]))
		remote_players[id].set_motion(online_connection.player_motion.get(id,{}))
		if int(online_connection.players[id][5])==23 and remote_players[id].actor.has_method("set_scott_stack"):
			remote_players[id].actor.call("set_scott_stack",FreeWeights.clean_stack(online_connection.player_plates.get(id,[])))
		elif int(online_connection.players[id][5])==6:
			remote_players[id].actor.set_bench_stack(online_connection.player_plates.get(id,null),float(online_connection.players[id][9]))
		elif int(online_connection.players[id][5])==Balance.SQUAT:
			remote_players[id].actor.set_squat_stack(online_connection.player_plates.get(id,null),float(online_connection.players[id][9]))
	var p: Vector3 = athlete.position
	var airborne := -1.0
	if exercise in [7,8] and trick_phase == 1 and mounted:
		airborne = clampf(trick_time / (trick_duration()*0.79), 0.0, 1.0)
	var walking := net_walk_speed if not mounted and not wardrobe_open and not record_book.visible and not visual_settings.visible and not npc_dialogue.visible and watch_id<0 and death_time <= 0.0 and slip_time <= 0.0 and collision_fall_time<0.0 else 0.0
	online_connection.send({"type": "state", "sample_ms":Time.get_ticks_msec(), "outfit": outfit, "station":station_id if mounted else -1, "motion": {"fall":clampf((2.2-death_time)/0.72,0.0,1.0) if death_time>0.0 else -1.0,"slip":smoothstep(0.0,1.0,1.0-slip_time/0.60) if slip_time>0.0 else -1.0,"collision_fall":collision_fall_time,"collision_direction":[collision_fall_direction.x,collision_fall_direction.z],"collision_heavy":collision_fall_heavy,"strength_ratio":visual_strength_ratio(),"walk_phase":athlete.walk_phase,"idle_clock":athlete.idle_clock,"gait_fatigue":clampf(max_fatigue()/100.0,0.0,1.0),"walk_style":walk_style_id,"run_style":run_style_id,"equipment_entry_style":athlete.equipment_entry_style,"bench_entry_style":athlete.bench_entry_style,"height_cm":height_cm,"physique":Physique.packet(physique,local_pump,skin_sweat),"gait_direction":[walk_gait_direction.x,walk_gait_direction.y],"profile":public_player_profile()}, "state": [
		p.x, p.y, p.z, wrapf(athlete.rotation.y, -PI, PI), int(mounted), exercise,
		clampf(height, 0.0, Burst.NETWORK_MAX_HEIGHT if mounted and Burst.allowed(exercise) else 1.0), clampf(sway, 0.0, 1.0), clampf(form, 0.0, 1.0),
		mass, grip, int(bench_failed), smoothstep(0.0,1.0,mount_blend), growth,
		hairstyle, airborne, walking, reps, hold_time
	], "plates": (scott_stack if exercise==23 else (squat_stack if exercise==Balance.SQUAT else bench_stack)) if mounted and exercise in [6,22,23] else []})


func _physics_process(delta: float) -> void:
	# A stale auto motion command cannot survive an early physics return.
	weekly_auto_move=Vector2.ZERO
	if not session_ready or returning_to_menu:
		weekly_auto_runner.stop()
		return
	if posing.active:
		var stage_e:=Input.is_physical_key_pressed(KEY_E)
		if stage_e and not last_e:posing.stop(self)
		last_e=stage_e
		if posing.step(self,delta):
			recover_step(delta)
			hud_timer+=delta
			if hud_timer>=0.1:
				hud_timer=0.0;refresh_hud()
			return
	if weekly_auto_runner.active:weekly_auto_runner.guard(self)
	if is_instance_valid(load_workbench) and load_workbench.visible:
		sync_menu_keys();net_walk_speed=0.0;return
	if is_instance_valid(campus_shop) and campus_shop.visible:
		sync_menu_keys()
		net_walk_speed=0.0
		if campus_shop.nearby()!=campus_shop.store:campus_shop.close()
		recover_step(delta)
		return
	if is_instance_valid(character_panel) and character_panel.visible:
		sync_menu_keys()
		net_walk_speed=0.0
		recover_step(delta)
		return
	if pause_interface_active():
		sync_menu_keys()
		net_walk_speed=0.0
		return
	if watch_id<0:
		yard.set_camera_context(mounted, exercise)
	control_cooldown = maxf(0.0, control_cooldown - delta)
	decay_training_dose(delta)
	if death_time > 0.0:
		death_step(delta)
		return
	if slip_time > 0.0:
		slip_step(delta)
		return
	character_collision_cooldown=maxf(0.0,character_collision_cooldown-delta)
	if collision_fall_time>=0.0:
		collision_fall_step(delta)
		previous_control=Input.is_physical_key_pressed(KEY_SHIFT)
		last_e=Input.is_physical_key_pressed(KEY_E)
		last_f=Input.is_physical_key_pressed(KEY_F)
		last_f2=Input.is_physical_key_pressed(KEY_F2)
		last_j=Input.is_physical_key_pressed(KEY_J)
		last_t=Input.is_physical_key_pressed(KEY_T)
		recover_step(delta)
		return
	if is_instance_valid(physique_studio) and physique_studio.visible:
		net_walk_speed=0.0
		athlete.walk(delta,0.0,growth)
		last_e=Input.is_physical_key_pressed(KEY_E)
		last_f=Input.is_physical_key_pressed(KEY_F)
		last_f2=Input.is_physical_key_pressed(KEY_F2)
		last_j=Input.is_physical_key_pressed(KEY_J)
		last_t=Input.is_physical_key_pressed(KEY_T)
		previous_control=Input.is_physical_key_pressed(KEY_SHIFT)
		recover_step(delta)
		return
	if wardrobe_open:
		net_walk_speed=0.0
		previous_control=Input.is_physical_key_pressed(KEY_SHIFT)
		var e_wardrobe: bool = Input.is_physical_key_pressed(KEY_E)
		if e_wardrobe and not last_e:
			close_wardrobe(false)
		last_e = e_wardrobe
		last_f = Input.is_physical_key_pressed(KEY_F)
		last_f2 = Input.is_physical_key_pressed(KEY_F2)
		last_j = Input.is_physical_key_pressed(KEY_J)
		last_t = Input.is_physical_key_pressed(KEY_T)
		if wardrobe_open:
			athlete.walk(delta,0.0,growth)
			recover_step(delta)
		return
	if watch_id>=0 or npc_dialogue.visible:
		last_e=Input.is_physical_key_pressed(KEY_E)
		last_f=Input.is_physical_key_pressed(KEY_F)
		last_f2=Input.is_physical_key_pressed(KEY_F2)
		last_j=Input.is_physical_key_pressed(KEY_J)
		last_t=Input.is_physical_key_pressed(KEY_T)
		net_walk_speed=0.0
		if npc_dialogue.visible and npc_dialogue.target_id>=0 and npc_dialogue.target_id<npc_crowd.actors.size() and is_instance_valid(npc_crowd.actors[npc_dialogue.target_id]):
			var other: Vector3=npc_crowd.actors[npc_dialogue.target_id].position
			var diff:=other-athlete.position
			if Vector2(diff.x,diff.z).length_squared()>0.01:
				athlete.rotation.y=lerp_angle(athlete.rotation.y,atan2(-diff.x,-diff.z),1.0-exp(-delta*7.0))
			yard.target=(athlete.position+other)*0.5+Vector3(0,1.3,0)
		if not PartnerYield.step(self,delta):athlete.walk(delta,0.0,growth)
		recover_step(delta)
		return
	if visual_settings.visible:
		net_walk_speed=0.0
		previous_control=Input.is_physical_key_pressed(KEY_SHIFT)
		athlete.walk(delta,0.0,growth)
		last_e = Input.is_physical_key_pressed(KEY_E)
		last_f = Input.is_physical_key_pressed(KEY_F)
		last_f2 = Input.is_physical_key_pressed(KEY_F2)
		last_j = Input.is_physical_key_pressed(KEY_J)
		last_t = Input.is_physical_key_pressed(KEY_T)
		recover_step(delta)
		return
	var j := Input.is_physical_key_pressed(KEY_J)
	if j and not last_j and not mounted and not journal_typing():
		toggle_record_book()
	last_j = j
	var t := Input.is_physical_key_pressed(KEY_T)
	if t and not last_t and not mounted and not journal_typing():
		toggle_tree()
	last_t = t
	if record_book.visible:
		net_walk_speed=0.0
		previous_control=Input.is_physical_key_pressed(KEY_SHIFT)
		athlete.walk(delta,0.0,growth)
		last_e = Input.is_physical_key_pressed(KEY_E)
		last_f = Input.is_physical_key_pressed(KEY_F)
		last_f2 = Input.is_physical_key_pressed(KEY_F2)
		recover_step(delta)
		hud_timer += delta
		if hud_timer >= 0.1:
			hud_timer = 0.0
			refresh_hud()
		return
	var f2 := Input.is_physical_key_pressed(KEY_F2)
	if f2 and not last_f2 and not mounted:
		toggle_model_preview()
	last_f2 = f2
	# These are virtual one-frame intent edges, not injected OS events.
	# Manual key history remains solely physical; empty auto intent is
	# exactly the old branches, including ordinary mount and Finish.
	var automatic:Dictionary=weekly_auto_runner.tick(self,delta) if weekly_auto_runner.active else NO_AUTO_INTENT
	weekly_auto_move=automatic.move
	var f := Input.is_physical_key_pressed(KEY_F)
	if ((f and not last_f) or bool(automatic.f)) and not mounted:
		start_floor()
	last_f = f
	var e := Input.is_physical_key_pressed(KEY_E)
	if (e and not last_e) or bool(automatic.e):
		toggle_mount()
	last_e = e
	if posing.active:return
	if wardrobe_open or (is_instance_valid(campus_shop) and campus_shop.visible):
		return
	var editing_plan := is_instance_valid(set_plan_panel) and set_plan_panel.editing_options()
	var raw_effort := (not editing_plan and Input.is_physical_key_pressed(KEY_SPACE)) or effort_touch or bool(automatic.effort)
	var effort := set_plan.effort(raw_effort)
	# A held key/button from mounting or ending the last hang is not a new start.
	if hang_wait_release:
		hang_wait_release = effort
		effort = false
	var control := Input.is_physical_key_pressed(KEY_SHIFT) or control_touch
	var tap := (control and not previous_control) or bool(automatic.shift)
	previous_control = control
	if dismounting:
		dismount_step(delta)
	elif not mounted:
		walk_step(delta)
		recover_step(delta)
	else:
		var prior_blend := mount_blend
		mount_blend = minf(1.0, mount_blend + delta / EQUIPMENT_MOUNT_DURATION)
		if prior_blend < 1.0 and mount_blend >= 1.0:
			courtyard_audio.play_at("grip" if uses_grip() else "cloth", athlete.position + Vector3(0,1.1,0), -11.0)
			if mass > 0.0:
				courtyard_audio.play_at("plate_clink", athlete.position + Vector3(0,0.8,0), -14.0)
		var blend := smoothstep(0.0, 1.0, mount_blend)
		var destination: Vector3 = floor_position if station == 1 else Stations.center(station_id)
		var approach: float=smoothstep(0.0,0.76,mount_blend) if exercise==Balance.SQUAT else blend
		athlete.position = mount_from.lerp(destination,approach)
		yard.target = athlete.position + Vector3(0,1.10 if exercise==Balance.SQUAT else (0.95 if exercise in [1,6,14,15,16] else 1.65),0)
		if mount_blend >= 1.0:
			courtyard_audio.exert(delta, athlete.position + Vector3(0,1.55,0), effort and not failed, max_fatigue())
			var gripping: bool=uses_grip() and not (exercise in [7,8] and trick_phase==1)
			courtyard_audio.exercise_equipment(delta,athlete,exercise,mass,height,effort,gripping)
			if effort and not active and not failed:
				weekly_scored_at_start=SetPlan.scored_attempt(self)
				weekly_started_with_plan=practice_circuit.weekly_attempt_active()
				set_plan.begin_explosive(weekly_scored_at_start)
				active = true
				message = "Отпусти пробел, чтобы присесть." if exercise==Balance.SQUAT else "Подход начат"
			if exercise == 5 and not active and not failed:
				message = "Ты в упоре. Пробел — начать, отпусти для опускания."
			# Grip is loaded even between reps, before a set, and after failure.
			# During an airborne trick the hands are off the bar.
			if uses_grip() and not (exercise in [7,8] and trick_phase == 1):
				var productive_grip := active and not failed and (exercise == 9 or effort or height > 0.0) and not reached_top and not hold_broken and not (exercise in [7,8] and trick_phase == 2)
				if (not FreeWeights.is_iron(exercise) or (active and not failed)) and not grip_step(delta, productive_grip):
					grip_slip()
					refresh_hud()
					return
			if active and not failed:
				var prior_reps := reps
				var prior_top := reached_top
				var prior_transition := transitioned
				var prior_phase := trick_phase
				if (effort or height > 0.0 or exercise == 9 or (exercise in [7,8] and trick_phase == 1)) and (exercise!=Balance.SQUAT or height<0.999):
					total_training += delta
				if exercise in Balance.STATICS:
					static_step(delta, effort, tap)
					if hold_broken and str(npc_crowd.duel.get("phase",""))=="player":
						npc_crowd.submit_duel_player(exercise,mass,grip,reps,best_hold)
				elif exercise in [7,8]:
					trick_step(delta, effort, tap)
				elif exercise == 9:
					hang_step(delta, effort)
				elif exercise==Balance.SQUAT:
					squat_step(delta,effort,tap)
				else:
					dynamic_step(delta, effort, tap)
				if mounted and (reps > prior_reps or (reached_top and not prior_top)):
					courtyard_audio.play_at("plate_clink" if mass > 0.0 or exercise == 6 else "cloth", athlete.position + Vector3(0,1.2,0), -16.0)
				if mounted and ((transitioned and not prior_transition) or (prior_phase == 1 and trick_phase == 2)):
					courtyard_audio.play_at("grip", athlete.position + Vector3(0,2.4,0), -9.0)
			elif failed:
				height = move_toward(height, 0.0, delta * (3.4 if exercise == 6 else 1.4))
		if not weekly_auto_runner.owns_attempt() and set_plan.should_stop(self):
			var achieved:=hold_time
			finish_set()
			message="Цель удержания выполнена · %.1f с. Подход завершён." % achieved
			refresh_hud()
		if death_time > 0.0 or slip_time > 0.0:
			return
		if exercise in [7,8] and trick_phase == 1:
			# Complete visual flight at the start of the existing catch window.
			var p := clampf(trick_time / (trick_duration()*0.79), 0.0, 1.0)
			athlete.position = destination + Vector3(0, sin(p * PI) * (0.62 if exercise == 8 else 0.46), sin(p * PI) * 0.32)
			athlete.rotation.y = smoothstep(0.0,1.0,p) * (TAU if exercise == 8 else PI)
			athlete.airborne_pose(p, growth,exercise==8)
		else:
			if not (exercise == 7 and trick_phase == 2):
				athlete.rotation = Vector3.ZERO
			var pose_ex := 0 if exercise in [7,8,9] else exercise
			var pose_height := height * 0.40 if exercise in [7,8] else (0.0 if exercise == 9 else height)
			athlete.set_muscle_power(explosive_power)
			athlete.pose(pose_ex, pose_height, sway, form, mass, growth, grip, bench_failed, blend, delta,exercise,visual_strength_ratio())
	hud_timer += delta
	var transfer_active := mounted and active and Balance.has_transfer(exercise) and is_instance_valid(readiness_timing)
	if hud_timer >= 0.1 or (transfer_active and failed and readiness_title.visible):
		hud_timer = 0.0
		refresh_hud()
	elif transfer_active and not failed:
		# The narrowest transfer window can pass between two 10 Hz HUD ticks.
		refresh_transfer_timing(effort)
		status.text = message

func muscle_up_window() -> Vector2: return ExerciseMotion.muscle_up_window(self)
func muscle_up_min_speed() -> float: return ExerciseMotion.muscle_up_min_speed(self)
func transfer_blocker(effort: bool) -> String: return ExerciseMotion.transfer_blocker(self, effort)
func squat_step(dt: float,effort: bool,tap: bool) -> void: ExerciseMotion.squat_step(self, dt, effort, tap)
func dynamic_step(dt: float, effort: bool, tap: bool) -> void: ExerciseMotion.dynamic_step(self, dt, effort, tap)
func static_step(dt: float, effort: bool, tap: bool) -> void: ExerciseMotion.static_step(self, dt, effort, tap)
func fail(reason: String) -> void: ExerciseMotion.fail(self, reason)
func record_key() -> String: return TrainingProgress.record_key(self)
func detail_entry() -> Dictionary: return TrainingProgress.detail_entry(self)
func record_clean_rep() -> void: TrainingProgress.record_clean_rep(self)
func record_clean_hold(dt: float) -> void: TrainingProgress.record_clean_hold(self, dt)
func finish_record_details() -> void: TrainingProgress.finish_record_details(self)
func update_record(value: float) -> void: TrainingProgress.update_record(self, value)
func capture_progress(force: bool = false) -> void: TrainingProgress.capture_progress(self, force)
func commit_record_notice() -> void: TrainingProgress.commit_record_notice(self)
func make_record_chime() -> AudioStreamWAV: return TrainingProgress.make_record_chime(self)
func finish_set() -> void: TrainingProgress.finish_set(self)
func reset_set() -> void: TrainingProgress.reset_set(self)
func rest() -> void: TrainingProgress.rest(self)
func can_buy_recovery(kind: String = "massage") -> bool: return TrainingProgress.can_buy_recovery(self, kind)
func buy_recovery(kind: String = "massage") -> void: TrainingProgress.buy_recovery(self, kind)
func choose(index: int) -> void: TrainingProgress.choose(self, index)
func change_grip() -> void: TrainingProgress.change_grip(self)
func weight_available() -> bool: return TrainingProgress.weight_available(self)
func change_weight(direction: int) -> void: TrainingProgress.change_weight(self, direction)
func edit_bench_plates(action: int) -> void: TrainingProgress.edit_bench_plates(self, action)
func public_player_profile() -> Dictionary: return SessionSave.public_player_profile(self)
func save_game() -> bool: return SessionSave.save_game(self)
func load_game() -> void: SessionSave.load_game(self)
# A disposable, read-only snapshot for an explicitly requested plan preview.
# The preview never runs in this Game's physics or save lifecycle.
func create_weekly_advice(preset:String)->RefCounted:
	if not session_ready or returning_to_menu or mounted or active or dismounting or weekly_auto_runner.active or practice_circuit.weekly_selected() or practice_circuit.active():return null
	if death_time>0.0 or slip_time>0.0 or collision_fall_time>=0.0 or watch_id>=0 or ProgramAutoRunner.scored(self):return null
	if is_instance_valid(online_connection) and (online_connection.reconnecting or not online_connection.ready_online):return null
	var preview:=ProgramAdvice.new()
	if not preview.begin(AdvicePacing.snapshot(self),records,record_history,total_training,preset):return null
	return preview

func stop_weekly_automation()->void:
	weekly_auto_runner.stop()
	weekly_auto_move=Vector2.ZERO
func leave_to_menu() -> void:
	stop_weekly_automation()
	await SessionSave.leave_to_menu(self)
func nearby_npc() -> int: return Residents.nearby_npc(self)
func nearest_remote_player() -> String: return Residents.nearest_remote_player(self)
func toggle_npc_dialogue() -> void: Residents.toggle_npc_dialogue(self)
func end_player_conversation(id: int) -> void: Residents.end_player_conversation(self, id)
func update_player_conversation(dt: float) -> void: Residents.update_player_conversation(self, dt)
func journal_typing() -> bool: return Menus.journal_typing(self)
func leave_field_controls() -> void: Menus.leave_field_controls(self)
func toggle_field_controls() -> void: Menus.toggle_field_controls(self)
func controller_back() -> bool: return Menus.controller_back(self)

func _input(event: InputEvent) -> void:
	if session_ready and not returning_to_menu and weekly_auto_runner.active:
		weekly_auto_runner.on_manual_event(self,event)
		if not weekly_auto_runner.active:weekly_auto_move=Vector2.ZERO
	# Leave desktop shortcuts to the global handler even during combat.
	if PCSettings.native_display() and PCSettings.shortcut(event)!=0:
		return
	if not session_ready or returning_to_menu:
		return
	if posing.active and event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode in [KEY_LEFT,KEY_RIGHT,KEY_ESCAPE]:
			if event.physical_keycode==KEY_ESCAPE:posing.stop(self)
			else:posing.cycle(self,-1 if event.physical_keycode==KEY_LEFT else 1)
			get_viewport().set_input_as_handled();return
	if status_board.handle(event):
		get_viewport().set_input_as_handled();return
	if is_instance_valid(load_workbench) and load_workbench.visible:return
	if (event is InputEventMouseButton or event is InputEventKey) and not field_pad_controls.is_empty():leave_field_controls()
	if event is InputEventJoypadButton and event.pressed:
		if event.button_index==JOY_BUTTON_BACK and not modal_ui_open():
			toggle_field_controls();get_viewport().set_input_as_handled();return
		if event.is_action_pressed("ui_cancel") and controller_back():
			get_viewport().set_input_as_handled();return
		if event.button_index==JOY_BUTTON_START:
			leave_field_controls()
			if not modal_ui_open():open_pause_menu()
			elif is_instance_valid(pause_panel) and pause_panel.visible:controller_back()
			get_viewport().set_input_as_handled();return
	var escape: bool=event is InputEventKey and (event.keycode==KEY_ESCAPE or event.physical_keycode==KEY_ESCAPE)
	if is_instance_valid(competition_panel) and competition_panel.visible:
		if event is InputEventKey and event.pressed and not event.echo and (escape or event.physical_keycode==KEY_E):
			competition_panel.close();get_viewport().set_input_as_handled()
		return
	if is_instance_valid(campus_shop) and campus_shop.visible:
		if escape and event.pressed and UI.dismiss_dropdown(campus_shop):
			get_viewport().set_input_as_handled();return
		if event is InputEventKey and event.pressed and not event.echo and (escape or event.physical_keycode==KEY_E):
			campus_shop.close()
			last_e=event.physical_keycode==KEY_E
			get_viewport().set_input_as_handled()
		return
	if is_instance_valid(character_panel) and character_panel.visible:
		if escape and event.pressed and not event.echo:
			close_character_menu()
			get_viewport().set_input_as_handled()
		return
	if escape and event.pressed and not event.echo:
		for menu in [visual_settings,pause_panel,record_book,npc_dialogue,wardrobe_panel,physique_studio]:
			if UI.dismiss_dropdown(menu):
				get_viewport().set_input_as_handled()
				return
	# Escape is never a direct exit. Each modal owns its own back action.
	if pause_interface_active():
		if escape and event.pressed:
			if not event.echo and not pause_busy:
				if visual_settings.visible:
					toggle_visual_settings()
				elif pause_confirmation.visible:
					cancel_pause_exit()
				else:
					close_pause_menu()
			get_viewport().set_input_as_handled()
		elif event is InputEventKey and event.pressed and not event.echo and event.physical_keycode==KEY_F3 and visual_settings.visible and not pause_busy:
			toggle_visual_settings()
			get_viewport().set_input_as_handled()
		return
	# The wardrobe owns input until explicitly closed; escape cannot be
	# intercepted by another modal or combat shortcut.
	if wardrobe_open:
		if event is InputEventKey and event.pressed and not event.echo and (event.physical_keycode==KEY_E or event.keycode==KEY_ESCAPE or event.physical_keycode==KEY_ESCAPE):
			last_e=event.physical_keycode==KEY_E or Input.is_physical_key_pressed(KEY_E)
			close_wardrobe(false)
			get_viewport().set_input_as_handled()
		return
	if is_instance_valid(physique_studio) and physique_studio.visible:
		if event is InputEventKey and event.pressed and not event.echo and (event.physical_keycode==KEY_F4 or event.keycode==KEY_ESCAPE):
			physique_studio.close_studio()
			get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode==KEY_F4 and not modal_ui_open():
		toggle_physique_studio()
		get_viewport().set_input_as_handled()
		return
	# Active modals own keyboard/mouse input; B/G/V/R must not mutate
	# the world while a settings, journal or achievement screen is open.
	if visual_settings.visible:
		if event is InputEventKey and event.pressed and not event.echo and (event.physical_keycode==KEY_F3 or event.keycode==KEY_ESCAPE):
			toggle_visual_settings()
			get_viewport().set_input_as_handled()
		return
	if record_book.visible:
		if event is InputEventKey and event.pressed and not event.echo:
			if event.ctrl_pressed and event.physical_keycode==KEY_F:
				record_book.focus_search()
				get_viewport().set_input_as_handled()
				return
			# A focused text field owns letters, including physical J/T.
			if journal_typing() and event.physical_keycode in [KEY_J,KEY_T]:
				last_j=Input.is_physical_key_pressed(KEY_J) or event.physical_keycode==KEY_J
				last_t=Input.is_physical_key_pressed(KEY_T) or event.physical_keycode==KEY_T
				return
			match event.physical_keycode:
				KEY_J: toggle_record_book()
				KEY_T: toggle_tree()
				KEY_F3: toggle_visual_settings()
				_:
					if event.keycode==KEY_ESCAPE:
						record_book.hide()
			last_j=event.physical_keycode==KEY_J or Input.is_physical_key_pressed(KEY_J)
			last_t=event.physical_keycode==KEY_T or Input.is_physical_key_pressed(KEY_T)
			# Consume handled keyboard shortcuts but allow focused UI keys.
			if event.physical_keycode in [KEY_J,KEY_T,KEY_F3] or event.keycode==KEY_ESCAPE:
				get_viewport().set_input_as_handled()
		return
	if watch_id>=0 and event is InputEventKey and event.pressed and not event.echo and (event.physical_keycode==KEY_V or event.keycode==KEY_ESCAPE):
		stop_npc_watch()
		get_viewport().set_input_as_handled()
		return
	if not npc_dialogue.visible and event is InputEventKey and event.pressed and not event.echo and event.physical_keycode==KEY_V:
		toggle_npc_watch()
		get_viewport().set_input_as_handled()
		return
	if watch_id>=0:
		return
	if npc_dialogue.visible:
		if event is InputEventKey and event.pressed and not event.echo and (event.physical_keycode==KEY_G or event.keycode==KEY_ESCAPE):
			npc_dialogue.close_dialogue()
			get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode==KEY_G:
		toggle_npc_dialogue()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_F3 or (visual_settings.visible and event.keycode == KEY_ESCAPE):
			toggle_visual_settings()
			get_viewport().set_input_as_handled()
			return
	if visual_settings.visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_C and not wardrobe_open and not record_book.visible:
			cycle_camera()
			get_viewport().set_input_as_handled()
			return
		if event.physical_keycode == KEY_M:
			toggle_audio()
			get_viewport().set_input_as_handled()
			return
		if event.physical_keycode == KEY_R and not wardrobe_open:
			yard.reset_camera()
			get_viewport().set_input_as_handled()
			return
	if is_instance_valid(set_plan_panel) and set_plan_panel.explosive_editing() and event is InputEventKey and event.pressed and not event.echo:
		var editor_key:int=event.physical_keycode if event.physical_keycode else event.keycode
		if editor_key in [KEY_ENTER,KEY_KP_ENTER,KEY_ESCAPE]:
			set_plan_panel.finish_explosive_edit();get_viewport().set_input_as_handled();return
	if escape and event.pressed:
		if not event.echo:
			open_pause_menu()
		get_viewport().set_input_as_handled()


# Num +/- use the same validated, visible buttons as the station preparation UI.
func _unhandled_key_input(event:InputEvent) -> void:
	if not session_ready or returning_to_menu or not event is InputEventKey or not event.pressed or event.echo:return
	var dir:=1 if event.keycode==KEY_KP_ADD else (-1 if event.keycode==KEY_KP_SUBTRACT else 0)
	if dir!=0 and not (is_instance_valid(set_plan_panel) and set_plan_panel.editing_options()) and SetPlanPanel.adjust_load(self,dir):get_viewport().set_input_as_handled()

func _notification(what: int) -> void:
	if what==NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		if set_plan!=null:set_plan.release_input(Input.is_physical_key_pressed(KEY_SPACE))
		effort_touch=false
		control_touch=false
		net_walk_speed=0.0
	# Startup owns window close; do not settle the same set twice or
	# mutate the world while a save/quit request is already in progress.

func cycle_camera() -> void: Menus.cycle_camera(self)
func toggle_audio() -> void: Menus.toggle_audio(self)
func label(parent: Node, value: String, size: int = 16) -> Label: return HudBuild.label(self, parent, value, size)
func button(parent: Node, value: String, callback: Callable) -> Button: return HudBuild.button(self, parent, value, callback)
func panel(root: Control, anchor: Vector4, offsets: Vector4) -> VBoxContainer: return HudBuild.panel(self, root, anchor, offsets)
func readiness_rows() -> Array: return HudStatus.readiness_rows(self)
func refresh_transfer_timing(effort: bool) -> void: HudStatus.refresh_transfer_timing(self, effort)
func refresh_readiness() -> void: HudStatus.refresh_readiness(self)
func hud_style(bg: Color, edge: Color, radius: int = 5, padding: float = 6.0) -> StyleBoxFlat: return HudBuild.hud_style(self, bg, edge, radius, padding)
func make_hud_theme() -> Theme: return HudBuild.make_hud_theme(self)
func hud_dock(root: Control, anchor: Vector4, offsets: Vector4, at_bottom: bool) -> VBoxContainer: return HudBuild.hud_dock(self, root, anchor, offsets, at_bottom)
func toggle_readiness_details() -> void: HudBuild.toggle_readiness_details(self)
func hud_scroll(parent: VBoxContainer) -> VBoxContainer: return HudBuild.hud_scroll(self, parent)
func fit_exercise_list(content: VBoxContainer) -> void: HudBuild.fit_exercise_list(self, content)
func fit_readiness_panel() -> void: HudBuild.fit_readiness_panel(self)
func modal_ui_open() -> bool: return HudStatus.modal_ui_open(self)
func sync_hud_visibility() -> void: HudStatus.sync_hud_visibility(self)
func hud_action_row(parent: Control) -> HFlowContainer: return HudBuild.hud_action_row(self, parent)
func hud_action(parent: Control, title: String, callback: Callable, primary: bool = false) -> Button: return HudBuild.hud_action(self, parent, title, callback, primary)
func toggle_field_tools() -> void: HudBuild.toggle_field_tools(self)
func score_column(row: HBoxContainer,ratio: float) -> VBoxContainer: return HudBuild.score_column(self, row, ratio)
func score_title(group: VBoxContainer,caption: String) -> Label: return HudBuild.score_title(self, group, caption)
func status_meter(parent: VBoxContainer, fatigue: bool) -> ProgressBar: return HudBuild.status_meter(self, parent, fatigue)
func build_hud() -> void: HudBuild.build_hud(self)
func character_section(parent: VBoxContainer,title: String) -> void: Menus.character_section(self, parent, title)
func character_number(row: HBoxContainer,width: int) -> Label: return Menus.character_number(self, row, width)
func build_character_menu(root: Control) -> void: Menus.build_character_menu(self, root)
func choose_profile_sheet(idx:int) -> void: Menus.choose_profile_sheet(self, idx)
func fit_character_menu() -> void: Menus.fit_character_menu(self)
func open_character_menu() -> void: Menus.open_character_menu(self)
func close_character_menu() -> void: Menus.close_character_menu(self)
func add_graphics_option(parent: VBoxContainer, title: String, key: String, items: Array) -> void: Menus.add_graphics_option(self, parent, title, key, items)
func apply_desktop_settings(values: Dictionary) -> void: Menus.apply_desktop_settings(self, values)
func apply_hud_text_scale() -> void: Menus.apply_hud_text_scale(self)
func sync_graphics_ui() -> void: Menus.sync_graphics_ui(self)
func pause_interface_active() -> bool: return Menus.pause_interface_active(self)
func sync_menu_keys() -> void: Menus.sync_menu_keys(self)
func build_pause_menu(root: Control) -> void: Menus.build_pause_menu(self, root)
func open_pause_child(journal:bool) -> void: Menus.open_pause_child(self, journal)
func restore_pause_parent(child:Control) -> void: Menus.restore_pause_parent(self, child)
func open_pause_menu() -> void: Menus.open_pause_menu(self)
func close_pause_menu() -> void: Menus.close_pause_menu(self)
func open_pause_settings() -> void: Menus.open_pause_settings(self)
func request_pause_exit(kind: String) -> void: Menus.request_pause_exit(self, kind)
func cancel_pause_exit() -> void: Menus.cancel_pause_exit(self)
func pause_exit_failed(reason: String) -> void: Menus.pause_exit_failed(self, reason)
func confirm_pause_exit() -> void: await Menus.confirm_pause_exit(self)
func save_from_pause() -> void: await Menus.save_from_pause(self)
func settings_section(pages: TabContainer, tab_title: String, title: String) -> VBoxContainer: return Menus.settings_section(self, pages, tab_title, title)
func build_visual_settings(root: Control) -> void: Menus.build_visual_settings(self, root)
func change_walk_style(value: int) -> void: Menus.change_walk_style(self, value)
func change_run_style(value: int) -> void: Menus.change_run_style(self, value)
func toggle_gait_preview() -> void: Menus.toggle_gait_preview(self)
func toggle_visual_settings() -> void: Menus.toggle_visual_settings(self)
func request_world_weather(data: Dictionary) -> void: Menus.request_world_weather(self, data)
func change_time_mode(value: int) -> void: Menus.change_time_mode(self, value)
func change_weather(value: int) -> void: Menus.change_weather(self, value)
func change_visual_quality(value: int) -> void: Menus.change_visual_quality(self, value)
func change_graphics_option(value: int, key: String) -> void: Menus.change_graphics_option(self, value, key)
func save_visual_preferences() -> void: Menus.save_visual_preferences(self)
func yard_competitors() -> Array: return HudStatus.yard_competitors(self)
func refresh_yard_board() -> void: HudStatus.refresh_yard_board(self)
func journal_available() -> bool: return HudStatus.journal_available(self)
func open_journal(page: int) -> void: HudStatus.open_journal(self, page)
func toggle_record_book() -> void: HudStatus.toggle_record_book(self)
func toggle_tree() -> void: HudStatus.toggle_tree(self)
func toggle_bag() -> void: HudStatus.toggle_bag(self)
func open_bag_from_pause() -> void: HudStatus.open_bag_from_pause(self)
func refresh_bag() -> void: HudStatus.refresh_bag(self)
func refresh_hud() -> void: HudStatus.refresh_hud(self)
func hang_step(dt: float, effort: bool) -> void: ExerciseMotion.hang_step(self, dt, effort)
func trick_duration() -> float: return ExerciseMotion.trick_duration(self)
func trick_step(dt: float, effort: bool, tap: bool) -> void: ExerciseMotion.trick_step(self, dt, effort, tap)
func die(reason: String) -> void: ExerciseMotion.die(self, reason)
func death_step(dt: float) -> void: ExerciseMotion.death_step(self, dt)
func slip_step(dt: float) -> void: ExerciseMotion.slip_step(self, dt)
func toggle_physique_studio() -> void: Wardrobe.toggle_physique_studio(self)
func toggle_model_preview() -> void: Wardrobe.toggle_model_preview(self)
func locker_near() -> bool: return Wardrobe.locker_near(self)
func build_wardrobe(root: Control) -> void: Wardrobe.build_wardrobe(self, root)
func refresh_outfit_options() -> void: Wardrobe.refresh_outfit_options(self)
func select_outfit_item(item: int, category: int) -> void: Wardrobe.select_outfit_item(self, item, category)
func refresh_wardrobe_wallet() -> void: Wardrobe.refresh_wardrobe_wallet(self)
func toggle_wardrobe_camera() -> void: Wardrobe.toggle_wardrobe_camera(self)
func open_wardrobe() -> void: Wardrobe.open_wardrobe(self)
func preview_skin_tone(value: int) -> void: Wardrobe.preview_skin_tone(self, value)
func select_hairstyle(value: int) -> void: Wardrobe.select_hairstyle(self, value)
func close_wardrobe(apply: bool) -> void: Wardrobe.close_wardrobe(self, apply)
func start_npc_watch(id: int) -> void: Residents.start_npc_watch(self, id)
func stop_npc_watch() -> void: Residents.stop_npc_watch(self)
func toggle_npc_watch() -> void: Residents.toggle_npc_watch(self)
func begin_sport_match_reward() -> void: Residents.begin_sport_match_reward(self)
func process_sport_match_reward() -> void: Residents.process_sport_match_reward(self)
func update_economy_events() -> void: Residents.update_economy_events(self)
func player_can_receive_invitation() -> bool: return Residents.player_can_receive_invitation(self)
func update_player_invitation(dt: float, humans: Array) -> void: Residents.update_player_invitation(self, dt, humans)
func answer_player_invitation(accepted: bool) -> void: Residents.answer_player_invitation(self, accepted)
func request_npc_duel(id: int,ex: int,kg: float,shared: bool=false) -> void: Residents.request_npc_duel(self, id, ex, kg, shared)
func cancel_npc_duel() -> void: Residents.cancel_npc_duel(self)
func update_npc_features(dt: float) -> void: Residents.update_npc_features(self, dt)
