extends RefCounted
## Local/online persistence, autosave, exit and shared weather.

const State = preload("res://core/session_state.gd")

# A periodic durable checkpoint limits crash loss even during long active sets.
# Unsettled repetitions are deliberately not serialized as earned progression.
static func advance_autosave(g: State, delta: float) -> bool:
	if not g.session_ready or g.returning_to_menu:
		return false
	g.autosave_clock+=maxf(delta,0.0)
	if g.autosave_clock<State.AUTOSAVE_INTERVAL:
		return false
	# Failed writes retry after a short cooldown rather than stalling every frame.
	g.autosave_clock=State.AUTOSAVE_INTERVAL-State.AUTOSAVE_RETRY_INTERVAL
	return g.save_game()

static func sync_world_weather(g: State) -> void:
	if not is_instance_valid(g.online_connection) or not is_instance_valid(g.yard) or not is_instance_valid(g.yard.weather) or not g.online_connection.ready_online:
		return
	if g.world_weather_revision==g.online_connection.weather_revision:
		return
	g.world_weather_revision=g.online_connection.weather_revision
	if g.online_connection.shared_time_supported:
		g.yard.weather.set_world_environment(g.online_connection.weather_mode,g.online_connection.weather_time_mode,g.online_connection.weather_hour_now(),g.online_connection.weather_wetness,g.online_connection.weather_climate_age)
	elif g.yard.weather.mode!=g.online_connection.weather_mode:
		g.yard.weather.set_weather(g.online_connection.weather_mode)
	if is_instance_valid(g.weather_select):
		g.weather_select.select(g.yard.weather.climate.selection)
	if is_instance_valid(g.time_select):
		g.time_select.select(g.yard.weather.time_mode)

static func public_player_profile(g: State) -> Dictionary:
	return {
		"nickname":State.SaveSlots.clean_nickname(g.nickname),
		"height_cm":g.height_cm,
		"role":"Игрок",
		"style":0,
		"strength":g.strength.duplicate(),
		"endurance":g.endurance.duplicate(),
		"growth":g.growth.duplicate(),
		"fatigue":g.fatigue.duplicate(),
		"grip":g.grip_strength,
		"grip_endurance":g.grip_endurance,
		"grip_fatigue":g.grip_fatigue,
		"power":g.explosive_power,
		"power_fatigue":g.power_fatigue,
		"deaths":g.deaths,
		"mastery":g.mastery.duplicate()
	}

static func save_game(g: State) -> bool:
	# Benchmark runs are read-only with respect to the player's save slot.
	if OS.get_cmdline_user_args().has("--benchmark"):
		return true
	if not g.save_store.valid_slot(g.slot_index):
		return false
	var clean_name := State.SaveSlots.clean_nickname(g.nickname)
	if not State.SaveSlots.valid_nickname(clean_name):
		clean_name="Игрок %02d" % (g.slot_index+1)
	g.nickname=clean_name
	g.physique=State.Physique.clean(g.physique,g.growth)
	g.composition_v1=State.CareerComposition.project(g.composition_v1,g.height_cm,g.growth,g.physique)
	var snapshot := {"meet_career_key":g.meet_career_key,"sport_meet":g.sport_meet.meet.snapshot(),"nutrition":g.nutrition.status(),"yard_population":g.saved_population,"nickname":g.nickname,"physique":g.physique,"composition_v1":g.composition_v1,"height_cm":g.height_cm,"strength": g.strength, "endurance": g.endurance, "fatigue": g.fatigue, "records": g.records, "record_details": g.record_details, "progress_history": g.progress_history, "record_history": g.record_history, "mastered": g.mastered, "mastery": g.mastery, "mastery_work_seconds": g.mastery_work_seconds, "training": g.total_training, "growth": g.growth, "bench_weight": g.bench_weight, "squat_weight": g.squat_weight, "squat_plates":g.squat_stack, "bench_plates": g.bench_stack,"scott_stack":g.scott_stack,"dumbbells":g.bell_loads,"ring_weight":g.ring_weight, "version": 11, "hairstyle": g.hairstyle,"player_face":g.player_face,"player_beard":g.player_beard, "outfit": g.outfit, "walk_style":g.walk_style_id,"run_style":g.run_style_id, "recent_dose": g.recent_dose, "recent_grip": g.recent_grip, "recent_power": g.recent_power, "deaths": g.deaths, "grip_strength": g.grip_strength, "grip_endurance": g.grip_endurance, "grip_fatigue": g.grip_fatigue, "explosive_power": g.explosive_power, "power_fatigue": g.power_fatigue, "economy":g.economy.snapshot()}
	var program:=g.practice_circuit.weekly_snapshot()
	if not program.is_empty():snapshot["weekly_program_v1"]=program
	if not is_instance_valid(g.online_connection) and is_instance_valid(g.yard):
		snapshot["yard_climate"]=g.yard.weather.climate.snapshot()
	var err := g.save_store.write_slot(g.slot_index, snapshot)
	if err != OK:
		g.message = "Ошибка сохранения: " + error_string(err)
		return false
	g.autosave_clock=0.0
	return true

static func load_game(g: State) -> void:
	var data := g.save_store.read_slot(g.slot_index)
	g.practice_circuit.restore_weekly(data.get("weekly_program_v1"))
	g.saved_yard_front=data.get("yard_climate")
	g.nutrition.restore(data.get("nutrition",null))
	var slot_meet_identity:Variant=data.get("meet_career_key","")
	if slot_meet_identity is String and slot_meet_identity.begins_with("career:") and slot_meet_identity.length()<=80:g.meet_career_key=slot_meet_identity
	elif not data.is_empty():
		# Legacy slots without a career identity must not reroll the tournament
		# merely because they were reopened before the first autosave.
		var old_identity:="%d|%s|%s|%s"%[g.slot_index,str(data.get("nickname","")),str(data.get("saved_at","")),str(data.get("height_cm",""))]
		g.meet_career_key="career:legacy:"+old_identity.sha256_text().substr(0,32)
	g.sport_meet.restore(data.get("sport_meet",null),g.meet_career_key,is_instance_valid(g.online_connection))
	var pref:Variant=data.get("yard_population",State.NPCCrowd.COUNT)
	g.saved_population=clampi(int(pref),1,State.NPCCrowd.COUNT) if pref is int or (pref is float and is_finite(pref)) else State.NPCCrowd.COUNT
	var legacy_pending: Variant=data.fight_league.get("pending") if data.get("fight_league") is Dictionary else null
	g.retired_league_save_pending=legacy_pending is Dictionary and not legacy_pending.is_empty()
	var saved_nickname := State.SaveSlots.clean_nickname(data.get("nickname",""))
	g.nickname=saved_nickname if State.SaveSlots.valid_nickname(saved_nickname) else "Игрок %02d" % (g.slot_index+1)
	g.height_cm=State.Genetics.clean(data.get("height_cm",State.Genetics.REFERENCE_HEIGHT))
	if not data.is_empty():
		for key in ["strength", "endurance", "fatigue", "growth"]:
			if data.has(key) and data[key] is Array and data[key].size() == 6:
				var values: Array=data[key].duplicate()
				if key in ["fatigue","growth"]:
					for i in range(6):
						values[i]=clampf(float(values[i]),0.0,State.Balance.MAX_GROWTH if key=="growth" else 100.0)
				g.set(key,values)
		if data.get("records", {}) is Dictionary:
			g.records = data.get("records", {})
		g.record_details = State.RecordBook.clean_details(data.get("record_details",{}))
		g.outfit = State.Cosmetics.unlocked_outfit(data.get("outfit",[]),g.records)
		g.progress_history = State.RecordBook.clean_history(data.get("progress_history",[]),false)
		g.record_history = State.RecordBook.clean_history(data.get("record_history",[]),true)
		g.total_training = float(data.get("training", 0.0))
		g.deaths = int(data.get("deaths", 0))
		g.walk_style_id=State.WalkStyle.clean(data.get("walk_style",0))
		g.run_style_id=State.RunStyle.clean(data.get("run_style",0))
		g.player_face=State.HeadAccessories.choice(data.get("player_face",0),State.HeadAccessories.FACE_NAMES.size())
		g.player_beard=State.HeadAccessories.choice(data.get("player_beard",0),State.HeadAccessories.BEARD_NAMES.size())
		var saved_style: Variant = data.get("hairstyle",2)
		if saved_style is int or (saved_style is float and is_finite(float(saved_style))):
			g.hairstyle = clampi(int(saved_style),0,State.HeadAccessories.STYLE_NAMES.size()-1)
		# Migrate existing athletes from their actual strength/endurance.
		var old_pull_gain := maxf(0.0, minf(float(g.strength[0]) - 32.0, float(g.strength[3]) - 30.0))
		var old_push_gain := maxf(0.0, minf(float(g.strength[1]) - 30.0, float(g.strength[4]) - 28.0))
		g.grip_strength = clampf(float(data.get("grip_strength", State.WorkoutPerformance.BASE_GRIP + old_pull_gain * 1.45)), 1.0, 1000.0)
		g.grip_endurance = clampf(float(data.get("grip_endurance", State.WorkoutPerformance.BASE_GRIP_ENDURANCE + maxf(0.0, float(g.endurance[3]) - 32.0) * 0.8)), 1.0, 1000.0)
		g.explosive_power = clampf(float(data.get("explosive_power", State.WorkoutPerformance.BASE_POWER + maxf(old_pull_gain, old_push_gain) * 0.55)), 1.0, 1000.0)
		g.grip_fatigue = clampf(float(data.get("grip_fatigue", 0.0)), 0.0, 100.0)
		g.power_fatigue = clampf(float(data.get("power_fatigue", 0.0)), 0.0, 100.0)
		var saved_dose = data.get("recent_dose", [])
		if saved_dose is Array and saved_dose.size() == 6:
			for i in range(6):
				g.recent_dose[i] = clampf(float(saved_dose[i]), 0.0, 48.0)
		g.recent_grip = clampf(float(data.get("recent_grip", 0.0)), 0.0, 48.0)
		g.recent_power = clampf(float(data.get("recent_power", 0.0)), 0.0, 48.0)
		g.bench_weight = clampf(float(data.get("bench_weight", 50.0)), 20.0, State.Balance.max_weight(6))
		g.squat_weight=clampf(float(data.get("squat_weight",20.0)),20.0,State.Balance.max_weight(State.Balance.SQUAT))
		g.squat_stack=State.PlateLoad.restore(data.get("squat_plates",null),g.squat_weight)
		g.squat_weight=State.PlateLoad.total(g.squat_stack)
		g.scott_stack=State.FreeWeights.clean_stack(data.get("scott_stack",[]))
		g.bell_loads=State.FreeWeights.clean_bells(data.get("dumbbells",[]))
		var rw:Variant=data.get("ring_weight",2.5)
		g.ring_weight=clampf(snappedf(float(rw),2.5),2.5,60.0) if (rw is int or rw is float) and is_finite(float(rw)) else 2.5
		g.bench_stack=State.PlateLoad.restore(data.get("bench_plates",null),g.bench_weight)
		g.bench_weight=State.PlateLoad.total(g.bench_stack)
		if data.get("mastered", []) is Array:
			for i in range(mini(State.Balance.EXERCISE_COUNT, data.get("mastered", []).size())):
				g.mastered[i] = bool(data["mastered"][i])
		g.mastered[6] = true
		var saved_mastery: Variant = data.get("mastery", [])
		if saved_mastery is Array:
			for i in range(mini(State.Balance.EXERCISE_COUNT, saved_mastery.size())):
				var value: Variant = saved_mastery[i]
				if (value is int or value is float) and is_finite(float(value)):
					g.mastery[i] = clampf(float(value), 0.0, 100.0)
		var saved_mastery_time: Variant = data.get("mastery_work_seconds", [])
		if saved_mastery_time is Array and saved_mastery_time.size() in [22,23,State.Balance.EXERCISE_COUNT]:
			for i in range(saved_mastery_time.size()):
				var value: Variant = saved_mastery_time[i]
				if (value is int or value is float) and is_finite(float(value)):
					g.mastery_work_seconds[i] = clampf(float(value), 0.0, State.Balance.MASTERY_FULL_SECONDS)
				g.mastery[i] = State.Balance.mastery_gain(i, float(g.mastery_work_seconds[i]))
		else:
			# Version 10 and older stored mastery as rep/hold counters, not time.
			for i in range(State.Balance.EXERCISE_COUNT):
				g.mastery_work_seconds[i] = State.Balance.legacy_mastery_seconds(i, float(g.mastery[i]))
				g.mastery[i] = State.Balance.mastery_gain(i, float(g.mastery_work_seconds[i]))
			# Keep the journal graph on the same rebased scale as current mastery.
			for history_row in g.progress_history:
				if not history_row is Array or history_row.size() != 16 + State.Balance.EXERCISE_COUNT:
					continue
				for i in range(State.Balance.EXERCISE_COUNT):
					var history_value: Variant = history_row[16 + i]
					if (history_value is int or history_value is float) and is_finite(float(history_value)):
						history_row[16 + i] = State.Balance.mastery_gain(i, State.Balance.legacy_mastery_seconds(i, float(history_value)))
		if not data.has("growth"):
			for i in range(6):
				g.growth[i] = clampf((float(g.strength[i]) - 30.0) / 110.0, 0.0, 1.0)
		for key in g.records.keys():
			if str(key).begins_with("0:") and str(key).split(":").size() == 2 and not g.records.has(str(key) + ":0"):
				g.records[str(key) + ":0"] = g.records[key]
	g.economy.restore(data.get("economy",null),g.records,g.outfit,g.total_training)
	g.physique=State.Physique.clean(data.get("physique",{}),g.growth)
	g.composition_v1=State.CareerComposition.project(data.get("composition_v1",{}),g.height_cm,g.growth,g.physique)

static func leave_to_menu(g: State) -> void:
	if g.returning_to_menu:
		return
	if is_instance_valid(g.npc_dialogue):
		g.npc_dialogue.close_dialogue()
	if is_instance_valid(g.npc_crowd):
		g.npc_crowd.cancel_duel()
	if g.wardrobe_open:
		g.close_wardrobe(false)
	if g.returning_to_menu:
		return
	var error_revision := g.online_connection.save_error_revision if is_instance_valid(g.online_connection) else 0
	g.finish_set()
	if not g.save_game():
		g.refresh_hud()
		g.pause_exit_failed(g.message)
		return
	g.returning_to_menu = true
	g.set_physics_process(false)
	if is_instance_valid(g.online_connection):
		g.message = "Ожидаем подтверждения сохранения…"
		if is_instance_valid(g.pause_notice) and g.pause_panel.visible:
			g.pause_notice.text=g.message
		g.refresh_hud()
		if not await g.save_store.wait_for_saves(error_revision):
			g.returning_to_menu = false
			g.set_physics_process(true)
			g.message = "Не удалось сохранить ни на сервере, ни в локальную копию."
			g.refresh_hud()
			g.pause_exit_failed(g.message)
			return
		g.message = "Локальная копия сохранена. Синхронизация ожидает подключения." if g.save_store.has_pending_local_backups() else "Прогресс сохранён локально и подтверждён сервером."
	if is_instance_valid(g.npc_crowd):
		g.npc_crowd.persist()
	g.set_physics_process(false)
	g.return_to_menu.emit()
