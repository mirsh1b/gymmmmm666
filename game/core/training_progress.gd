extends RefCounted
## Workout capacity, fatigue, progression, recovery, records and equipment load.

const Dose = preload("res://training_dose.gd")
const FatBalance=preload("res://core/paid_fat_balance.gd")
const PaidBodyGrowth=preload("res://core/paid_body_growth.gd")
const EarnedGripGrowth=preload("res://core/earned_grip_growth.gd")
const ClubStandards=preload("res://core/club_standards.gd")
const State = preload("res://core/session_state.gd")

static func weights(g: State, phase: int = -1) -> Array:
	return State.Balance.exercise_weights(g.exercise,g.grip,g.transitioned if phase == -1 else phase == 1)

static func capacity(g: State, w: Array) -> float:
	var result := 1000.0
	for i in range(6):
		if float(w[i]) >= 0.48:
			result = minf(result, float(g.strength[i]) * (1.0 - float(g.fatigue[i]) * 0.0065) / float(w[i]))
	if State.Rings.is_ring(g.exercise):result*=State.Rings.capacity_modifier(g.exercise,float(g.mastery[g.exercise]),float(g.mastery[State.Rings.base_exercise(g.exercise)]))
	return result

static func body_mass(g: State) -> float:
	return State.Balance.body_mass(g.growth)

static func bench_limit(g: State, rested: bool = false) -> float:
	var chest := float(g.strength[1]) / 30.0
	var triceps := float(g.strength[4]) / 28.0
	var shoulders := float(g.strength[2]) / 28.0
	var potential := 57.0 * minf(chest, minf(triceps * 1.08, shoulders * 1.40))
	var tired := 0.0 if rested else maxf(float(g.fatigue[1]), maxf(float(g.fatigue[4]) * 0.85, float(g.fatigue[2]) * 0.5))
	return potential * (1.0 - tired * 0.0065)

static func visual_strength_ratio(g: State) -> float:
	if not g.mounted:
		return 1.65
	if g.exercise==9:
		return clampf(State.WorkoutPerformance.grip_ratio(g.grip_strength,g.grip_fatigue,g.grip_load()),0.0,4.0)
	return clampf((g.squat_capacity() if g.exercise==State.Balance.SQUAT else (g.bench_limit() if g.exercise==6 else g.capacity(g.weights())))/maxf(g.demand(),1.0),0.0,4.0)

static func squat_capacity(g: State, rested: bool=false) -> float:
	return State.Balance.squat_capacity(g.physique.get("groups",[]),float(g.strength[5]),0.0 if rested else float(g.fatigue[5]))

static func demand(g: State, phase: int = -1) -> float:
	return State.Balance.exercise_demand(g.exercise,g.mass,g.body_mass(),g.transitioned if phase == -1 else phase == 1)

# Grip is independent of the six muscle channels used by the body model.
static func uses_grip(g: State) -> bool:
	return State.Balance.exercise_uses_grip(g.exercise)

static func grip_load(g: State) -> float:
	return State.Balance.exercise_grip_load(g.exercise,g.mass,g.body_mass(),g.grip,g.velocity,g.transitioned,g.sway)

static func grip_step(g: State, dt: float, productive: bool) -> bool:
	var load := g.grip_load()
	var relative := load / maxf(g.grip_strength, 1.0)
	var long_set := State.Balance.pull_set_fatigue(g.reps) if g.exercise in [0,28,29] else 1.0
	g.grip_fatigue = minf(100.0, g.grip_fatigue + State.WorkoutPerformance.grip_cost(g.grip_strength, g.grip_endurance, load) * dt * (1.0 - 0.12 * g.skill_ratio()) * long_set)
	if State.WorkoutPerformance.grip_ratio(g.grip_strength, g.grip_fatigue, load) < 1.0:
		return false
	if productive:
		var quality := Dose.form_quality(g.exercise, g.technique, g.form, g.sway)
		g.pending_grip += Dose.effective_work(dt * clampf((relative - 0.25) / 0.65, 0.0, 1.0), quality, g.grip_fatigue)
	return true

static func grip_slip(g: State) -> void:
	if State.FreeWeights.is_iron(g.exercise):
		g.fail("Хват ослаб. Верни снаряд на стойку и отдохни.")
		return
	if is_instance_valid(g.npc_crowd):
		g.npc_crowd.player_event("fall",g.athlete.position)
	if is_instance_valid(g.courtyard_audio):
		g.courtyard_audio.play_at("landing", g.athlete.position + Vector3(0,0.2,0), -5.0)
	g.fail("Хват разжался — сорвался с перекладины.")
	g.finish_set()
	g.slip_origin = State.Stations.center(g.station_id) if g.station_id >= 0 else g.athlete.position
	g.mounted = false
	g.slip_time = 0.60
	g.toast = "Хват разжался — предплечьям нужен отдых."
	g.toast_time = 2.8
	g.message = g.toast
	g.station = -1
	g.station_id = -1
	g.update_racks()
	g.save_game()

static func local_power_fatigue(g: State, w: Array) -> float:
	var local := 0.0
	for i in range(6):
		local = maxf(local, float(g.fatigue[i]) * float(w[i]))
	return maxf(g.power_fatigue, local * 0.70)

static func power_work(g: State, dt: float, ratio: float, speed: float, productive: bool = true, neutral_speed:float=-1.0) -> void:
	if productive:
		g.pending_power += dt * State.WorkoutPerformance.power_training_stimulus(g.exercise, ratio, speed) * g.set_plan.realized_power(g.exercise,speed,neutral_speed)
	g.power_fatigue = minf(100.0, g.power_fatigue + dt * State.WorkoutPerformance.power_fatigue_rate(g.exercise, ratio, speed) * g.set_plan.explosive_fatigue(g.exercise))

static func skill_ratio(g: State) -> float:
	return State.Balance.mastery_ratio(float(g.mastery[g.exercise]))

static func credit_mastery(g: State) -> void:
	var work_seconds: float = maxf(0.0, g.pending_mastery_seconds)
	g.pending_mastery_seconds = 0.0
	if g.exercise < 0 or g.exercise >= State.Balance.EXERCISE_COUNT or work_seconds <= 0.0:
		return
	g.mastery_work_seconds[g.exercise] = minf(State.Balance.MASTERY_FULL_SECONDS, float(g.mastery_work_seconds[g.exercise]) + work_seconds)
	g.mastery[g.exercise] = State.Balance.mastery_gain(g.exercise, float(g.mastery_work_seconds[g.exercise]))

static func consume(g: State, delta: float, w: Array, factor: float, productive: bool = false) -> void:
	var pull_fatigue := 2.35 * State.Balance.pull_set_fatigue(g.reps) if g.exercise in [0,28,29] else 1.0
	State.Physique.charge(g.local_pump,w,maxf(0.0,factor*delta))
	if productive:
		g.pending_mastery_seconds += maxf(delta, 0.0)
	var required := g.demand()
	var quality := Dose.form_quality(g.exercise, g.technique, g.form, g.sway) if productive else 0.0
	for i in range(6):
		var load := float(w[i]) * factor * delta
		g.work[i] += load
		var relative_load := required * float(w[i]) / maxf(float(g.strength[i]), 1.0)
		if productive:
			Dose.accumulate(i, load, relative_load, quality, g.fatigue[i], g.pending_work, g.pending_endurance, g.pending_growth)
		var cost := load * 145.0 / maxf(float(g.endurance[i]), 1.0) * State.WorkoutPerformance.fatigue_factor(relative_load)
		if g.exercise in [0,28,29]:
			cost *= pull_fatigue
		elif g.exercise == 1:
			cost *= 0.85
		elif g.exercise == 6:
			cost *= clampf(g.mass / maxf(g.bench_limit(), 1.0), 0.45, 1.8)
		g.fatigue[i] = minf(100.0, float(g.fatigue[i]) + cost * (1.0 - 0.12 * g.skill_ratio()))
		if g.fatigue[i] >= 75.0 and g.first_tired == -1:
			g.first_tired = i

# A completed clean unit grants capped training stimulus. Failed/partial
# movements, hanging at the top and control spam still fatigue the athlete.
static func credit_work(g: State, cap_per_unit: float) -> void:
	# Intensity is captured per phase in consume(), so a muscle-up credits
	# both the pulling and pressing muscles instead of just the final phase.
	var nutrition_dose:=maxf(minf(g.pending_grip,cap_per_unit),minf(g.pending_power,cap_per_unit*0.65))
	for i in range(6):
		nutrition_dose=maxf(nutrition_dose,minf(cap_per_unit,maxf(float(g.pending_work[i]),maxf(float(g.pending_endurance[i]),float(g.pending_growth[i])))))
	var mods:=g.nutrition.pay_work(nutrition_dose)
	if bool(mods.composition_paid):
		# Starter quality is a small positive adipose contribution; settle it
		# together with the signed food budget, never replace lean mid-set.
		g.paid_fat_kg+=float(mods.fat_kg)+float(mods.extra_fat)*g.body_mass()*.01
	# Retain the fully nourished endurance component for durable fat adaptation.
	# Track it per credited unit, so unpaid repetitions cannot alter an earlier paid set.
	if bool(mods.composition_paid):
		for i in range(6):
			g.nourished_endurance[i] += clampf(float(g.pending_endurance[i]),0.0,cap_per_unit) * State.Balance.reserve_factor(float(g.recent_dose[i]))
	Dose.commit_unit(cap_per_unit, g.recent_dose, g.pending_work, g.pending_endurance, g.pending_growth,
			g.earned_work, g.earned_endurance, g.earned_growth, mods.strength, mods.growth)
	var grip_dose := minf(g.pending_grip, cap_per_unit)
	var power_dose := minf(g.pending_power, cap_per_unit * 0.65)
	g.earned_grip += grip_dose * State.Balance.reserve_factor(g.recent_grip)
	g.earned_power += power_dose * State.Balance.reserve_factor(g.recent_power) * float(mods.power)
	g.earned_visual_grip += grip_dose * State.Balance.reserve_factor(g.recent_grip) * float(mods.growth)
	g.recent_grip = minf(48.0, g.recent_grip + grip_dose)
	g.recent_power = minf(48.0, g.recent_power + power_dose)
	g.discard_pending()

static func discard_pending(g: State) -> void:
	g.pending_work.fill(0.0)
	g.pending_endurance.fill(0.0)
	g.pending_growth.fill(0.0)
	g.pending_grip = 0.0
	g.pending_power = 0.0
	g.pending_mastery_seconds = 0.0

static func decay_training_dose(g: State, dt: float) -> void:
	for i in range(6):
		g.recent_dose[i] = State.Balance.dose_decay(float(g.recent_dose[i]), dt)
	g.recent_grip = State.Balance.dose_decay(g.recent_grip, dt)
	g.recent_power = State.Balance.dose_decay(g.recent_power, dt)

static func credit_hold(g: State) -> void:
	# Two continuous valid seconds are needed before any static stimulus.
	if g.hold_time - g.credited_hold >= 2.0:
		g.credit_mastery()
		g.credit_work(1.6)
		# Each actual credit branch is exactly one two-second unit; do not
		# inflate a long streak with frame overshoot accumulated by hold_time.
		if g.credited_hold<=0.:g.weekly_hold_streak=0.0
		g.weekly_hold_streak+=2.0
		g.weekly_continuous_hold=maxf(g.weekly_continuous_hold,g.weekly_hold_streak)
		g.credited_hold = g.hold_time

static func control_attempt(g: State, w: Array, useful: bool) -> bool:
	if g.control_cooldown > 0.0:
		return false
	g.control_cooldown = State.CONTROL_INTERVAL * (1.0 - 0.15 * g.skill_ratio()) if useful else State.CONTROL_INTERVAL + 0.25
	# Early corrections cost effort and occupy the timing window.
	g.consume(0.10 if useful else 0.24, w, 0.55)
	return useful

static func max_fatigue(g: State) -> float:
	var result := 0.0
	for value in g.fatigue:
		result = maxf(result, float(value))
	return maxf(result, maxf(g.grip_fatigue, g.power_fatigue))

static func recover_step(g: State, dt: float) -> void:
	if g.max_fatigue() <= 0.0:
		g.resting = false
		return
	var rate := State.REST_RECOVERY if g.resting else State.PASSIVE_RECOVERY
	for i in range(6):
		g.fatigue[i] = move_toward(float(g.fatigue[i]), 0.0, rate * dt)
	g.grip_fatigue = move_toward(g.grip_fatigue, 0.0, rate * dt)
	g.power_fatigue = move_toward(g.power_fatigue, 0.0, rate * dt)
	g.recovery_save_timer += dt
	if g.recovery_save_timer >= 5.0 or g.max_fatigue() <= 0.0:
		g.recovery_save_timer = 0.0
		g.save_game()
	if g.max_fatigue() <= 0.0:
		g.resting = false
		g.toast = "Мышцы восстановлены."
		g.toast_time = 2.0

static func record_key(g: State) -> String:
	return str(g.exercise) + ":" + str(roundi(g.mass * 2.0)) + (":" + str(g.grip) if g.exercise == 0 else "")

# Advanced statistics are measured only on credited units; legacy records
# stay valid, but unobserved timing/volume cannot be reconstructed.
static func detail_entry(g: State) -> Dictionary:
	var key: String = str(g.exercise)
	if not g.record_details.has(key):
		g.record_details[key] = {}
	return g.record_details[key]

static func record_clean_rep(g: State) -> void:
	var d: Dictionary = g.detail_entry()
	d["reps"] = float(d.get("reps",0.0))+1.0
	var lifted_mass:float=g.mass*2.0 if g.exercise in [24,25,26] else g.mass
	d["volume"] = float(d.get("volume",0.0))+lifted_mass
	if g.mass > 0.0:
		d["relative"] = maxf(float(d.get("relative",0.0)),g.mass/g.body_mass())
	if g.exercise not in [7,8] and g.last_ascent_time > 0.0:
		if not d.has("fastest") or g.last_ascent_time < float(d["fastest"]):
			d["fastest"] = g.last_ascent_time
			d["fastest_kg"] = g.mass
	var quality := Dose.form_quality(g.exercise, g.technique, g.form, g.sway)
	g.set_quality_sum += quality
	g.set_quality_units += 1.0

static func record_clean_hold(g: State, dt: float) -> void:
	var d: Dictionary = g.detail_entry()
	d["hold"] = float(d.get("hold",0.0))+dt
	g.set_quality_sum += clampf(g.form,0.0,1.0)*dt
	g.set_quality_units += dt
	if g.mass > 0.0:
		d["relative"] = maxf(float(d.get("relative",0.0)),g.mass/g.body_mass())

static func finish_record_details(g: State) -> void:
	if g.set_quality_units > 0.0:
		var d: Dictionary = g.detail_entry()
		d["sets"] = float(d.get("sets",0.0))+1.0
		d["quality"] = maxf(float(d.get("quality",0.0)),g.set_quality_sum/g.set_quality_units)
	if g.exercise in [7,8] and g.active:
		var d: Dictionary = g.detail_entry()
		var streak: float = float(d.get("streak",0.0))+1.0 if g.reps > 0 else 0.0
		d["streak"] = streak
		d["best_streak"] = maxf(float(d.get("best_streak",0.0)),streak)
		d["attempts"] = float(d.get("attempts",0.0))+1.0

static func update_record(g: State, value: float) -> void:
	var key := g.record_key()
	var previous: float = float(g.records.get(key,0.0))
	if value > previous:
		if g.set_record_before < 0.0:
			g.set_record_before = previous
		g.set_record_after = value
	g.records[key] = maxf(previous, value)
	if g.mass == 0.0:
		var thresholds := [5.0, 10.0, 1.0, 5.0, 3.0, 5.0, 1.0, 1.0, 1.0, 8.0, 5.0, 5.0, 5.0, 5.0, 5.0, 5.0, 5.0, 1.0, 1.0, 1.0, 5.0, 1.0]
		if g.exercise<thresholds.size() and value >= thresholds[g.exercise]:
			g.mastered[g.exercise] = true

# History uses measured training time, not the wall clock or invented past data.
static func capture_progress(g: State, force: bool = false) -> void:
	var stamp: float = snappedf(g.total_training,0.1)
	if not g.progress_history.is_empty() and not force and stamp-float(g.progress_history[-1][0])<60.0:
		return
	var point: Array = [stamp,snappedf(g.body_mass(),0.01),snappedf(g.grip_strength,0.01),snappedf(g.explosive_power,0.01)]
	for values in [g.strength,g.endurance,g.mastery]:
		for value in values:
			point.append(snappedf(float(value),0.01))
	if not g.progress_history.is_empty() and is_equal_approx(stamp,float(g.progress_history[-1][0])):
		g.progress_history[-1]=point
	else:
		g.progress_history.append(point)
	while g.progress_history.size()>180:
		g.progress_history.remove_at(1)

static func commit_record_notice(g: State) -> void:
	if g.set_record_before<0.0 or g.set_record_after<=g.set_record_before:
		return
	var hold: bool = g.exercise==9 or g.exercise in State.Balance.STATICS
	# Avoid notifications for tiny fractional improvements and unfinished holds.
	if hold and (g.set_record_after<1.0 or floori(g.set_record_after*10.0)<=floori(g.set_record_before*10.0)):
		return
	if is_instance_valid(g.npc_crowd):
		g.npc_crowd.player_event("record",g.athlete.position,-1,g.exercise,g.mass,g.grip,g.set_record_after)
	g.record_history.append([snappedf(g.total_training,0.1),g.exercise,g.mass,g.grip if g.exercise==0 else 0,snappedf(g.set_record_after,0.01)])
	while g.record_history.size()>300:
		g.record_history.pop_front()
	if not is_instance_valid(g.record_popup):
		return
	var units: String = "%.1f с" % g.set_record_after if hold else "%d повт." % roundi(g.set_record_after)
	var improvement: String = "Первый результат" if g.set_record_before<=0.0 else ("+%.1f с" % (g.set_record_after-g.set_record_before) if hold else "+%d повт." % roundi(g.set_record_after-g.set_record_before))
	var new_tier:=ClubStandards.promotion(g.records,g.record_key(),g.set_record_before)
	if not new_tier.is_empty():improvement="Ступень: "+new_tier
	var weight_label: String = " · %.1f кг" % g.mass if g.mass>0.0 else ""
	g.record_popup_text.text = "%s%s · %s  /  %s" % [State.NAMES[g.exercise],weight_label,units,improvement]
	g.record_popup_time=3.5
	g.record_popup.modulate.a=0.0
	g.record_popup.visible = not g.modal_ui_open()
	if is_instance_valid(g.record_sound) and is_instance_valid(g.courtyard_audio) and not g.courtyard_audio.muted:
		g.record_sound.play()

static func make_record_chime(_g: State) -> AudioStreamWAV:
	var rate: int = 22050
	var frames: int = int(rate*0.52)
	var pcm := PackedByteArray()
	pcm.resize(frames*2)
	for i in range(frames):
		var time: float = float(i)/float(rate)
		var value: float = 0.0
		for note in range(3):
			var age: float = time-float(note)*0.085
			if age>=0.0:
				var hz: float = float([523.25,659.25,783.99][note])
				value+=sin(TAU*hz*age)*minf(1.0,age/0.009)*exp(-age*12.0)*0.18
		pcm.encode_s16(i*2,roundi(clampf(value,-1.0,1.0)*32767.0))
	var stream := AudioStreamWAV.new()
	stream.format=AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate=rate
	stream.data=pcm
	return stream

static func finish_set(g: State) -> void:
	var personal_set:bool=not g.sport_meet.locked() and (not is_instance_valid(g.npc_crowd) or not g.npc_crowd.duel_active())
	if g.sport_meet.locked():g.sport_meet.finish(g.station_id,g.exercise,g.mass,g.grip,g.reps if g.active else 0,g.best_hold if g.active else 0.)
	if is_instance_valid(g.npc_crowd):
		g.npc_crowd.submit_duel_player(g.exercise,g.mass,g.grip,g.reps,g.best_hold)
	if g.active:
		g.finish_record_details()
		g.commit_record_notice()
		g.last_load = g.work.duplicate()
		# If this is the first payout, seed morphology before adding the current dose.
		g.physique=State.Physique.clean(g.physique,g.growth)
		var total := 0.0
		for work in g.work:
			total += float(work)
		var prior_growth:=g.growth.duplicate()
		Dose.adapt(g.strength, g.endurance, g.growth, g.earned_work, g.earned_endurance, g.earned_growth)
		var paid_regions:=State.Physique.region_doses(g.earned_growth,g.earned_visual_grip,g.exercise,g.grip)
		var body:=PaidBodyGrowth.advance(prior_growth,g.physique,paid_regions,g.exercise)
		if absf(g.paid_fat_kg)>1.e-10:
			g.composition_v1=State.CareerComposition.anchor_nutrition(g.composition_v1,g.height_cm,prior_growth,g.physique)
			var budget:=FatBalance.settle(prior_growth,body.growth,float(g.physique.fat),g.paid_fat_kg)
			g.growth=budget.growth
			g.physique.fat=budget.fat
		else:g.growth=body.growth
		g.physique.groups=body.groups
		# Keep the original, unscaled and fully nourished local-dose ledger.
		# Save and wire already carry the bounded authoritative morphology.
		g.composition_v1=State.CareerComposition.credit_paid(g.composition_v1,g.height_cm,g.growth,g.physique,paid_regions)
		if is_instance_valid(g.athlete) and is_instance_valid(g.athlete.anatomical_model):
			g.athlete.anatomical_model.set_physique(g.physique,g.growth)
		if g.first_tired < 0 and total > 0.0:
			var highest := 0.0
			for i in range(6):
				if float(g.fatigue[i]) > highest:
					highest = float(g.fatigue[i])
					g.first_tired = i
		# Only credited repetitions / valid holds can improve these attributes.
		g.grip_strength = minf(1000.0,g.grip_strength + EarnedGripGrowth.strength_gain(g.grip_strength,g.earned_grip))
		g.grip_endurance = minf(1000.0,g.grip_endurance + EarnedGripGrowth.endurance_gain(g.grip_endurance,g.earned_grip))
		g.explosive_power = minf(1000.0,g.explosive_power + State.Balance.attribute_gain(g.explosive_power, State.WorkoutPerformance.BASE_POWER, g.earned_power, 0.13, 35.0))
		var limiting: String = "Хват" if g.uses_grip() and State.WorkoutPerformance.grip_ratio(g.grip_strength, g.grip_fatigue, g.grip_load()) < 1.05 else (str(State.MUSCLES[g.first_tired]) if g.first_tired >= 0 else "нет")
		if is_instance_valid(g.load_label):
			g.load_label.text = "Последний подход · лимит: " + limiting
		g.message = "Подход завершён. Прогресс сохранён." if g.reps > 0 or g.best_hold >= 2.0 else "Нет чистых повторов / удержания 2 с — только усталость."
		if g.set_record_before>=0.0:g.economy.award_achievements(g.records)
		g.capture_progress(g.set_record_before>=0.0)
		if g.practice_circuit.weekly_selected():
			if g.weekly_started_with_plan:g.practice_circuit.observe(g.exercise,g.mass,g.reps,g.best_hold,g.credited_hold,g.grip,g.weekly_continuous_hold,g.failed or g.bench_failed,g.weekly_scored_at_start or not personal_set)
		elif personal_set:g.practice_circuit.observe(g.exercise,g.mass,g.reps,g.best_hold,g.credited_hold)
	g.reset_set()
	g.save_game()

static func reset_set(g: State) -> void:
	g.set_plan.reset(g.effort_touch or Input.is_physical_key_pressed(KEY_SPACE))
	g.burst_active=false;g.burst_used=false;g.burst_height=1.0;g.burst_peak_speed=0.0
	g.set_record_before=-1.0
	g.set_record_after=0.0
	g.set_quality_sum = 0.0
	g.set_quality_units = 0.0
	g.bench_failed = false
	g.trick_phase = 0
	g.trick_time = 0.0
	g.trick_power = 0.0
	g.kip_charge = 0.0
	g.dip_lowered = false
	g.active = false
	g.hang_wait_release = g.exercise == 9 and (g.effort_touch or Input.is_physical_key_pressed(KEY_SPACE))
	g.failed = false
	g.height = 1.0 if g.exercise in [5,32,State.Balance.SQUAT] else 0.0
	g.velocity = 0.0
	g.sway = 0.0
	g.form = 0.0 if g.exercise == 21 else 1.0
	g.reps = 0
	g.hold_time = 0.0
	g.best_hold = 0.0
	g.reached_top = false
	g.transitioned = false
	g.hold_broken = false
	g.technique = 1.0
	g.first_tired = -1
	g.work.fill(0.0)
	g.discard_pending()
	g.earned_work.fill(0.0)
	g.earned_endurance.fill(0.0)
	g.nourished_endurance.fill(0.0)
	g.paid_fat_kg=0.0
	g.earned_growth.fill(0.0)
	g.earned_grip = 0.0
	g.earned_visual_grip = 0.0
	g.earned_power = 0.0
	g.ascent_time = 0.0
	g.last_ascent_time = 0.0
	g.credited_hold = 0.0
	g.weekly_continuous_hold=0.0
	g.weekly_hold_streak=0.0
	g.weekly_scored_at_start=false
	g.weekly_started_with_plan=false

static func rest(g: State) -> void:
	if g.wardrobe_open or g.record_book.visible or g.death_time > 0.0 or g.slip_time > 0.0:
		return
	if g.mounted:
		if not g.dismounting:g.toggle_mount()
		if not g.dismounting or g.rest_after_dismount:return
		g.rest_after_dismount=g.max_fatigue()>0.
		if g.rest_after_dismount:
			g.message="Отдых начнётся после схода."
			g.save_game()
		g.refresh_hud()
		return
	else:
		g.resting = not g.resting and g.max_fatigue() > 0.0
	g.message = "Отдых начат." if g.resting else "Отдых остановлен." if g.max_fatigue() > 0.0 else "Мышцы уже восстановлены."
	g.save_game()
	g.refresh_hud()

static func can_buy_recovery(g: State, kind: String = "massage") -> bool:
	if g.economy.stock_count(kind)<=0 or not is_instance_valid(g.npc_crowd) or g.mounted or g.modal_ui_open() or g.watch_id>=0 or g.death_time>0.0 or g.slip_time>0.0 or g.collision_fall_time>=0.0 or g.npc_crowd.duel_active():
		return false
	match kind:
		"drink":
			return maxf(g.grip_fatigue,g.power_fatigue)>=20.0
		"meal":
			return g.max_fatigue()>=20.0 or g.nutrition.can_use(kind)
		"massage":
			return g.max_fatigue()>=30.0
		"stew","snack","protein","spark":return g.nutrition.can_use(kind)
	return false

static func buy_recovery(g: State, kind: String = "massage") -> void:
	if not g.can_buy_recovery(kind):
		return
	var points: float=State.Economy.recovery_points(kind)
	var before := g.economy.snapshot()
	var prior_food:=g.nutrition.status()
	var old_fatigue := g.fatigue.duplicate()
	var old_grip := g.grip_fatigue
	var old_power := g.power_fatigue
	if not g.economy.consume_stock(kind):
		return
	if State.SportNutrition.ITEMS.has(kind):g.nutrition.consume(kind)
	match kind:
		"drink":
			g.grip_fatigue=maxf(0.0,g.grip_fatigue-points)
			g.power_fatigue=maxf(0.0,g.power_fatigue-points)
		"meal":
			for i in range(6):
				g.fatigue[i]=maxf(0.0,float(g.fatigue[i])-points)
			g.grip_fatigue=maxf(0.0,g.grip_fatigue-points*0.60)
			g.power_fatigue=maxf(0.0,g.power_fatigue-points*0.60)
		"massage":
			for i in range(6):
				g.fatigue[i]=maxf(0.0,float(g.fatigue[i])-points)
			g.grip_fatigue=maxf(0.0,g.grip_fatigue-points)
			g.power_fatigue=maxf(0.0,g.power_fatigue-points)
	if not g.save_game():
		g.economy.restore(before,g.records,g.outfit,g.total_training)
		g.nutrition.restore(prior_food)
		g.fatigue=old_fatigue
		g.grip_fatigue=old_grip
		g.power_fatigue=old_power
	else:
		if kind=="spark":State.CampusShop.show_spark(g.athlete)
		g.message="Использовано: "+State.CampusShop.item_title(kind)
	g.refresh_hud()

static func choose(g: State, index: int) -> void:
	if g.sport_meet.locked():return
	if str(g.npc_crowd.duel.get("phase",""))=="player":
		return
	if not g.mounted or index not in g.station_options() or g.death_time > 0.0 or g.dismounting:
		return
	if g.station==1 and not g.floor_training_safe(g.floor_position):
		g.message="Площадка занята или неровная. Заверши упражнение и найди свободное место."
		g.refresh_hud()
		return
	g.finish_set()
	g.exercise = index
	g.mass = g.prepared_mass(g.exercise)
	g.athlete.rotation = Vector3.ZERO
	g.reset_set()
	g.message = "Готов к подходу."
	g.refresh_hud()

static func change_grip(g: State) -> void:
	if g.sport_meet.locked():return
	if str(g.npc_crowd.duel.get("phase",""))=="player":
		return
	if g.exercise != 0:
		return
	g.finish_set()
	g.grip = (g.grip + 1) % 3
	g.message = "Хват: " + State.GRIPS[g.grip]

static func weight_available(g: State) -> bool:
	return State.FreeWeights.is_iron(g.exercise) or g.exercise==29 or g.exercise in [1,5,6,State.Balance.SQUAT] or (g.exercise < 7 and bool(g.mastered[g.exercise]))

static func change_weight(g: State, direction: int) -> void:
	if g.sport_meet.locked():return
	if g.mounted and (State.FreeWeights.is_dumbbell(g.exercise) or g.exercise==29):
		if g.active or g.failed or g.dismounting or direction not in [-1,1] or str(g.npc_crowd.duel.get("phase",""))=="player":return
		if g.exercise==29:
			g.ring_weight=clampf(g.ring_weight+direction*2.5,2.5,60.0)
		else:
			var index:int=State.FreeWeights.DB_LOADS.find(g.bell_loads[g.exercise-24])
			g.bell_loads[g.exercise-24]=State.FreeWeights.DB_LOADS[clampi(index+direction,0,State.FreeWeights.DB_LOADS.size()-1)]
		g.mass=g.prepared_mass(g.exercise)
		g.save_game()
		g.refresh_hud()
		return
	if str(g.npc_crowd.duel.get("phase",""))=="player":
		return
	if not g.mounted or (g.exercise >= 7 and g.exercise!=State.Balance.SQUAT) or g.exercise==6 or (g.exercise==State.Balance.SQUAT and g.active):
		return
	if not g.weight_available():
		g.message = "Сначала освой упражнение без веса."
		return
	g.finish_set()
	g.mass = State.PlateLoad.next_weight(g.mass,direction) if g.exercise==State.Balance.SQUAT else clampf(g.mass + direction * 2.5, 0.0, State.Balance.max_weight(g.exercise))
	if g.exercise==State.Balance.SQUAT:
		g.squat_weight=g.mass
		g.squat_stack=State.PlateLoad.for_weight(g.mass)
		g.athlete.set_squat_stack(g.squat_stack,g.mass)
		g.save_game()
	g.courtyard_audio.play_at("plate_clink", g.athlete.position + Vector3(0,0.8,0), -9.0)
	g.refresh_hud()

static func edit_bench_plates(g: State, action: int) -> void:
	if g.sport_meet.locked():return
	if g.mounted and g.exercise==23:
		if g.active or g.failed or g.dismounting or str(g.npc_crowd.duel.get("phase",""))=="player":return
		var ix:=g.bench_plate_select.selected
		if action==1:
			if ix<0 or ix>=State.FreeWeights.SCOTT_VALUES.size():return
			var plate:float=State.FreeWeights.SCOTT_VALUES[ix]
			if not State.FreeWeights.can_add_scott(g.scott_stack,plate):return
			g.scott_stack.append(plate)
		elif action==-1:
			if g.scott_stack.is_empty():return
			g.scott_stack.pop_back()
		elif action==0:g.scott_stack.clear()
		else:return
		g.mass=State.FreeWeights.scott_total(g.scott_stack)
		if g.athlete.has_method("set_scott_stack"):g.athlete.call("set_scott_stack",g.scott_stack)
		g.update_racks()
		g.save_game()
		g.refresh_hud()
		return
	if not g.mounted or g.exercise not in [6,State.Balance.SQUAT] or g.active or g.failed or g.dismounting or str(g.npc_crowd.duel.get("phase",""))=="player":return
	var stack:Array=g.squat_stack if g.exercise==State.Balance.SQUAT else g.bench_stack
	if action==1:
		var ix:=g.bench_plate_select.selected
		if ix<0 or ix>=State.PlateLoad.VALUES.size():return
		var value:=float(State.PlateLoad.VALUES[ix])
		if not State.PlateLoad.can_add(stack,value):return
		stack.append(value)
	elif action==-1:
		if stack.is_empty():return
		stack.pop_back()
	elif action==0:stack.clear()
	else:return
	g.mass=State.PlateLoad.total(stack)
	if g.exercise==State.Balance.SQUAT:
		g.squat_weight=g.mass;g.athlete.set_squat_stack(stack,g.mass)
	else:
		g.bench_weight=g.mass;g.athlete.set_bench_stack(stack,g.mass)
	g.update_racks()
	g.courtyard_audio.play_at("plate_clink",g.athlete.position+Vector3(0,0.8,0),-9.0)
	g.message="Штанга: %.1f кг · %d/%d мм на сторону"%[g.mass,State.PlateLoad.used_mm(stack),State.PlateLoad.SLEEVE_MM]
	g.save_game()
	g.refresh_hud()
