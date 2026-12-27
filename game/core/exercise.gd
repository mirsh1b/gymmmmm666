extends RefCounted
## Dynamic and static exercise motion, tricks, holds, slips and respawn.

const State = preload("res://core/session_state.gd")

# A broader crossover window is forgiving; the strict one-arm transfer is exacting.
static func muscle_up_window(g: State) -> Vector2:
	return State.Balance.muscle_up_window(g.exercise)

static func muscle_up_min_speed(g: State) -> float:
	return State.Balance.muscle_up_min_speed(g.exercise)

# One source of truth for the Shift prompt and the actual transfer.
# This is the original order of rejection, including the unadjusted power gate.
static func transfer_blocker(g: State, effort: bool) -> String:
	var window := g.muscle_up_window()
	if g.height < window.x:
		return "Слишком рано: подтяни кольца к груди." if State.Rings.is_ring(g.exercise) else "Слишком рано: грудь упёрлась в перекладину."
	if g.height > window.y or g.velocity < g.muscle_up_min_speed():
		return "Опоздал с переходом."
	if not effort:
		return "Переход без тяги: потеря высоты."
	if g.explosive_power < State.Balance.muscle_up_min_power(g.exercise):
		return "Не хватает взрывной силы. Тренируй быстрые подтягивания и выходы."
	return ""

# Descend from standing, then drive through the full range. Partial attempts
# spend energy but never credit a repetition; no bench failure path.
static func squat_step(g: State, dt: float,effort: bool,tap: bool) -> void:
	var w: Array=g.weights()
	var ratio: float=g.squat_capacity()/maxf(g.demand(),1.0)
	if tap and g.control_attempt(w,g.sway>0.15):
		g.sway*=0.35
	if not effort:
		if g.height>0.0:
			g.velocity=move_toward(g.velocity,g.set_plan.limit_speed(-0.65,g.exercise),dt*2.7)
			g.height=maxf(0.0,g.height+g.velocity*dt)
			g.consume(dt,w,0.40,true)
		if g.height<=0.0:
			g.dip_lowered=true
			g.velocity=0.0
			g.message="Нижняя точка · пробел — подъём."
		return
	if g.height>=1.0:
		g.message="Отпусти пробел для приседания."
		return
	if ratio<0.78:
		g.discard_pending()
		g.fail("Ноги не держат вес. Опусти штангу на страховку.")
		return
	var natural_speed:float=State.WorkoutPerformance.concentric_speed(ratio,g.explosive_power,float(g.fatigue[5]),g.height,g.mass/200.0)
	var neutral_target:float=g.set_plan.limit_speed(clampf(natural_speed,0.18,1.05),g.exercise)
	var speed:float=clampf(natural_speed*g.set_plan.explosive_speed(g.exercise),0.18,1.05)
	g.velocity=move_toward(g.velocity,g.set_plan.limit_speed(speed,g.exercise),dt*2.8*g.set_plan.explosive_acceleration(g.exercise))
	g.height=minf(1.0,g.height+g.velocity*dt)
	g.ascent_time+=dt
	g.sway=clampf(g.sway+dt*maxf(0.04,1.05-ratio)*0.45,0.0,1.0)
	g.consume(dt,w,1.0+g.mass/150.0,true)
	g.power_work(dt,ratio,maxf(0.0,g.velocity),true,neutral_target)
	if g.height>=1.0:
		g.last_ascent_time=g.ascent_time
		g.ascent_time=0.0
		if g.dip_lowered and g.sway<=0.84:
			g.reps+=1
			g.record_clean_rep()
			g.credit_mastery()
			g.credit_work(3.2)
			g.update_record(float(g.reps))
			g.message="Чистый присед!"
		else:
			g.discard_pending()
			g.message="Неполная глубина · повтор не засчитан."
		g.dip_lowered=false
		g.velocity=0.0
		g.sway=0.0

# The actual target and neutral comparator share the same old exercise,
# transfer, burst and cadence caps. No analog choice grants extra clearance.
static func limited_ascent(g:State,speed:float,tired:float,ratio:float)->float:
	if State.FreeWeights.is_iron(g.exercise):speed=minf(speed,1.10 if g.exercise in [24,25] else 0.92)
	if State.Balance.has_transfer(g.exercise):
		var speed_cap:float=State.Balance.muscle_up_pull_speed_cap(g.exercise) if not g.transitioned else State.Balance.muscle_up_press_speed_cap(g.exercise)
		speed=minf(speed,State.Burst.transfer_cap(speed_cap,g.explosive_power,tired,g.transitioned))
	if g.burst_active:speed*=State.Burst.drive(g.explosive_power,tired)
	if ratio<0.87:speed*=maxf(0.35,1.0-g.height*1.4)
	return speed if g.burst_active else g.set_plan.limit_speed(speed,g.exercise)

static func dynamic_step(g: State, dt: float, effort: bool, tap: bool) -> void:
	var w := g.weights()
	var corrected := false
	if State.Rings.is_ring(g.exercise) and effort and not g.reached_top:
		var instability:=State.Rings.instability(g.exercise,float(g.mastery[g.exercise]),float(g.mastery[State.Rings.base_exercise(g.exercise)]))
		g.sway=clampf(g.sway+dt*instability*0.16,0.0,1.0)
	# Enter the horizontal front lever before the first pull.
	if g.exercise == 21 and g.form < 0.999 and g.height <= 0.0 and not g.reached_top:
		if effort:
			var entry_ratio: float = g.capacity(w)/g.demand()
			if entry_ratio < 1.0 and g.form >= clampf(entry_ratio*0.68,0.06,0.68):
				g.fail("Не хватает силы для переднего виса.")
				return
			var natural_entry:=clampf(entry_ratio*.75,.16,1.1)
			var actual_entry:=clampf(entry_ratio*.75*g.set_plan.explosive_speed(g.exercise),.16,1.1)
			var before_entry:=g.form
			g.form=minf(1.0,g.form+dt*actual_entry)
			g.power_fatigue=minf(100.,g.power_fatigue+g.set_plan.entry_power_cost(g.exercise,g.form-before_entry))
			g.consume(dt,w,.8*g.set_plan.entry_cost(g.exercise,actual_entry,natural_entry))
			g.message = "Вход в передний вис: %d%%" % floori(g.form*100.0)
		else:
			g.form = move_toward(g.form,0.0,dt*1.1)
		return
	# A kip needs a deliberate wind-up before each ascent. No skill is
	# awarded for swinging without completing the full repetition.
	if g.exercise in [18,31] and g.height <= 0.0 and not g.reached_top and not g.transitioned and g.kip_charge < 1.0:
		if effort:
			var natural_charge:=1.6*State.WorkoutPerformance.power_factor(g.explosive_power,g.local_power_fatigue(w))*State.Burst.windup_multiplier(g.explosive_power,g.local_power_fatigue(w))
			var actual_charge:=natural_charge*g.set_plan.explosive_speed(g.exercise)
			var before_charge:=g.kip_charge
			g.kip_charge=minf(1.0,g.kip_charge+dt*actual_charge)
			g.power_fatigue=minf(100.,g.power_fatigue+g.set_plan.entry_power_cost(g.exercise,g.kip_charge-before_charge))
			g.sway=0.5*absf(sin(g.kip_charge*PI))
			g.consume(dt,w,.30*g.set_plan.entry_cost(g.exercise,actual_charge,natural_charge))
			if g.kip_charge >= 1.0:
				g.sway = 0.12
			g.message = "Разгон для выхода: %d%%" % floori(g.kip_charge*100.0)
		else:
			g.kip_charge = move_toward(g.kip_charge,0.0,dt*1.5)
			g.sway = 0.0
		return
	if g.exercise in [5,32] and not g.dip_lowered:
		if effort:
			g.message = "Отпусти пробел, опустись, затем жми вверх."
			g.consume(dt, w, 0.20)
		else:
			g.height = move_toward(g.height, 0.0, dt * 0.72)
			g.consume(dt, w, 0.28)
			if g.height <= 0.0:
				g.dip_lowered = true
				g.message = "Нижняя точка. Пробел — дожим."
		return
	var ratio := (g.bench_limit() if g.exercise == 6 else g.capacity(w)) / maxf(g.demand(), 1.0)
	if g.exercise == 21 and ratio < 0.95 and (effort or g.height > 0.0):
		g.form = maxf(0.0,g.form-dt*0.35)
		if g.form < 0.90:
			g.fail("Потерял горизонталь переднего виса.")
			return
	var window: Vector2 = g.muscle_up_window()
	if State.Balance.has_transfer(g.exercise) and not g.transitioned and tap:
		var blocker := g.transfer_blocker(effort)
		if not blocker.is_empty():
			g.fail(blocker)
			return
		g.transitioned = true
		w = g.weights()
		ratio = g.capacity(w)/maxf(g.demand(),1.0)
		g.message = "Переход! Продолжай дожим."
	elif tap and effort and not g.reached_top and not g.burst_used and g.control_cooldown<=0.0 and State.Burst.can_launch(g.exercise,g.height,g.velocity,ratio,g.sway,g.technique):
		g.burst_active=true
		g.burst_used=true
		g.burst_height=State.Burst.peak_height(g.explosive_power,g.local_power_fatigue(w),ratio)
		g.burst_peak_speed=g.velocity
		g.control_cooldown=State.CONTROL_INTERVAL
		g.message="Взрывная тяга! Дойди вверх и вернись подконтрольно."
	elif tap:
		corrected = g.control_attempt(w, g.sway >= 0.27)
		if corrected:
			g.sway *= 0.30 if g.sway <= 0.70 else 0.65
			g.technique = minf(1.0, g.technique + 0.08)
	if effort:
		if g.reached_top:
			g.message = "Верхняя точка. Отпусти усилие."
			g.consume(dt, w, 0.28)
			return
		if State.Balance.has_transfer(g.exercise) and not g.transitioned and g.height > window.y + 0.01:
			g.fail("Опоздал с переходом: потерял высоту.")
			return
		if ratio < (0.97 if g.exercise == 6 else 0.87):
			var limit := clampf(ratio * 0.61, 0.07, 0.52)
			if g.exercise == 6:
				limit = clampf(ratio * 0.52, 0.06, 0.48)
			if State.Balance.has_transfer(g.exercise) and g.transitioned:
				limit = 0.66
			if g.height >= limit or ratio < 0.28:
				if g.exercise == 6:
					g.bench_failed = true
					g.fail("Не выжал! Штанга рухнула на грудь.")
				else:
					g.fail("Не хватило силы трицепсов для дожима." if State.Balance.has_transfer(g.exercise) and g.transitioned else "Не хватило высоты / силы.")
				return
		var tired := g.local_power_fatigue(w)
		var natural_speed:=State.WorkoutPerformance.concentric_speed(ratio,g.explosive_power,tired,g.height,maxf(g.mass-20.0,0.0)/200.0 if g.exercise==6 else g.mass/70.0)
		var neutral_target:=limited_ascent(g,natural_speed,tired,ratio)
		var speed:=limited_ascent(g,minf(2.55,natural_speed*g.set_plan.explosive_speed(g.exercise)),tired,ratio)
		g.velocity=move_toward(g.velocity,speed,dt*State.WorkoutPerformance.acceleration(g.explosive_power,tired)*g.set_plan.explosive_acceleration(g.exercise)*(State.Burst.drive(g.explosive_power,tired) if g.burst_active else 1.0))
		if g.burst_active:g.burst_peak_speed=maxf(g.burst_peak_speed,g.velocity)
		g.height += g.velocity * dt
		g.ascent_time += dt
		# Existing timed Shift burst already rewards the measured high arc.
		# Do not multiply that same active arc by analog realized-work bonus.
		g.power_work(dt, ratio, maxf(g.velocity, 0.0),true,-1.0 if g.burst_active else neutral_target)
		# A strong athlete moves quickly without automatically losing form.
		var strain := clampf(1.35 - ratio, 0.0, 0.65)
		g.sway = clampf(g.sway + dt * (0.12 + strain * 0.60 + maxf(g.velocity - 1.6, 0.0) * 0.10) * (1.0 - 0.20 * g.skill_ratio()), 0.0, 1.0)
		g.consume(dt, w, (1.0 + (g.mass / 150.0 if g.exercise == 6 else g.mass / 65.0)) * (1.0 + g.sway * 0.40), true)
		if State.Balance.has_transfer(g.exercise) and not g.transitioned and g.height >= window.x:
			g.message = "Кольца у груди." if State.Rings.is_ring(g.exercise) else "Перекладина у груди."
		if g.height >= (g.burst_height if g.burst_active else 1.0):
			g.height = g.burst_height if g.burst_active else 1.0
			if g.burst_active:
				g.pending_power+=State.Burst.extra_dose(g.burst_peak_speed,g.height,ratio)
				g.power_fatigue=minf(100.,g.power_fatigue+1.5)
				g.burst_active=false
			g.last_ascent_time = g.ascent_time
			g.ascent_time = 0.0
			g.reached_top = true
			if g.exercise in [5,32]:
				if g.sway <= 0.84:
					g.reps += 1
					g.record_clean_rep()
					g.credit_mastery()
					g.credit_work(3.2)
					g.update_record(float(g.reps))
				else:
					g.discard_pending()
				g.dip_lowered = false
				g.reached_top = false
				g.velocity = 0.0
				g.sway = 0.0
				g.message = "Чистый повтор! Отпусти пробел для следующего."
				return
			g.velocity = 0.0
			if g.sway > 0.78:
				g.technique = 0.65
			g.message = "Верхняя точка. Плавно опускайся."
	else:
		if not g.reached_top:g.burst_active=false
		g.velocity = move_toward(g.velocity, g.set_plan.limit_speed(-0.75,g.exercise), dt * 2.8)
		if corrected:
			g.velocity = maxf(g.velocity, -0.52)
		g.height = maxf(0.0, g.height + g.velocity * dt)
		if g.height > 0.0:
			g.consume(dt, w, 0.16 + g.sway * 0.16, g.reached_top)
		if g.height <= 0.0:
			if g.reached_top:
				if g.technique >= 0.80 and g.sway <= 0.84:
					g.reps += 1
					g.record_clean_rep()
					g.credit_mastery()
					g.credit_work(3.2)
					g.update_record(float(g.reps))
					g.message = "Чистый повтор!"
				else:
					g.message = "Повтор не засчитан: раскачка."
			elif State.Balance.has_transfer(g.exercise) and g.transitioned:
				g.message = "Незавершённый дожим."
			g.discard_pending()
			g.ascent_time = 0.0
			g.burst_active=false;g.burst_used=false;g.burst_height=1.0;g.burst_peak_speed=0.0
			g.reached_top = false
			g.transitioned = false
			g.kip_charge = 0.0
			g.sway = 0.0
			g.technique = 1.0
			g.velocity = 0.0

static func static_step(g: State, dt: float, effort: bool, tap: bool) -> void:
	var w := g.weights()
	var ratio := g.capacity(w) / g.demand()
	if not effort:
		if g.height > 0.95:
			g.hold_broken = true
		g.height = move_toward(g.height, 0.0, dt * 1.1)
		if g.height <= 0.0:
			g.hold_time = 0.0
			g.credited_hold = 0.0
			g.discard_pending()
			g.hold_broken = false
			g.form = 1.0
		return
	if g.height < 0.99:
		if ratio < 1.0 and g.height >= clampf(ratio * 0.68, 0.06, 0.68):
			g.fail("Не хватило силы для входа в статику.")
			return
		var natural_entry:=clampf(ratio*.75,.16,1.1)
		var actual_entry:=clampf(ratio*.75*g.set_plan.explosive_speed(g.exercise),.16,1.1)
		var before_entry:=g.height
		g.height=minf(1.0,g.height+dt*actual_entry)
		g.power_fatigue=minf(100.,g.power_fatigue+g.set_plan.entry_power_cost(g.exercise,g.height-before_entry))
		g.consume(dt,w,.8*g.set_plan.entry_cost(g.exercise,actual_entry,natural_entry))
		return
	var tired := 0.0
	for i in range(6):
		tired = maxf(tired, float(g.fatigue[i]) * float(w[i]))
	var ring_drift:float=0.034*State.Rings.instability(g.exercise,float(g.mastery[g.exercise]),float(g.mastery[State.Rings.base_exercise(g.exercise)])) if g.exercise==33 else 0.0
	g.form -= dt * (0.035 + ring_drift + tired * 0.0025 + maxf(0.0, 1.0 - ratio) * 0.12) * (1.0 - 0.20 * g.skill_ratio())
	if tap and g.control_attempt(w, g.form > 0.65 and g.form <= 0.95):
		g.form = minf(1.0, g.form + 0.12)
		g.consume(0.18, w, 1.0)
	g.consume(dt, w, 0.73 * (1.0 + g.mass / 65.0), not g.hold_broken and g.form >= 0.90)
	if g.form < 0.90:
		if not g.hold_broken:
			g.message = "Форма нарушена — рекорд остановлен."
		g.hold_broken = true
	if not g.hold_broken:
		g.hold_time += dt
		g.record_clean_hold(dt)
		g.credit_hold()
		g.best_hold = maxf(g.best_hold, g.hold_time)
		g.update_record(g.best_hold)
		g.message = "Держи кольца у корпуса. Shift — баланс." if g.exercise==33 else "Держи вертикаль. Shift — баланс." if g.exercise == 16 else "Держи горизонталь. Корректируй до нарушения формы."
	if g.form < 0.58 or ratio < 0.43:
		g.fail("Удержание сорвано: мышцы устали.")

static func fail(g: State, reason: String) -> void:
	if is_instance_valid(g.npc_crowd):
		g.npc_crowd.submit_duel_player(g.exercise,g.mass,g.grip,g.reps,g.best_hold)
	g.message = reason + " Заверши подход или отдохни."
	g.failed = true

static func hang_step(g: State, dt: float, effort: bool) -> void:
	var w := g.weights()
	# Dead hang is primarily a grip-endurance exercise, not a biceps hold.
	# Shoulder/back support still has a small cost.
	g.consume(dt, w, 0.16 if effort else 0.10, true)
	g.hold_time += dt
	g.record_clean_hold(dt)
	g.credit_hold()
	g.best_hold = maxf(g.best_hold, g.hold_time)
	g.update_record(g.best_hold)
	g.message = "Держишь вис. E — слезть."

static func trick_duration(g: State) -> float:
	return 0.94 if g.exercise == 7 else 1.18

static func trick_step(g: State, dt: float, effort: bool, tap: bool) -> void:
	var w := g.weights()
	if g.trick_phase == 2:
		g.message = "Трюк выполнен! Заверши подход или слезь."
		return
	if g.trick_phase == 0:
		if effort:
			var tired:=g.local_power_fatigue(w)
			var natural_drive:=State.WorkoutPerformance.power_factor(g.explosive_power,tired)*State.Burst.windup_multiplier(g.explosive_power,tired)
			var power_drive:=natural_drive*g.set_plan.explosive_speed(g.exercise)
			var was_charging := g.trick_power < 1.0
			g.trick_power = minf(1.0, g.trick_power + dt * 0.55 * power_drive)
			# Holding a fully charged swing still tires the athlete, but adds no explosive work.
			g.power_work(dt, g.capacity(w) / maxf(g.demand(), 1.0), power_drive, was_charging,natural_drive)
			g.height = absf(sin(g.trick_power * PI * 2.0)) * 0.7
			g.sway = sin(g.trick_power * PI * 2.0)
			g.consume(dt, w, 0.85, was_charging)
			g.message = "Shift — отпусти перекладину!" if g.trick_power >= 0.72 else "Набери раскачку…"
		if tap:
			var ratio := g.capacity(w) / g.demand()
			g.trick_phase = 1
			g.trick_time = 0.0
			if g.trick_power < 0.72:
				g.die("Рано отпустил перекладину: нужен разгон 72%.")
			elif ratio < 0.92:
				g.die("Не хватило силы мышц для трюка. Проверь готовность.")
			elif State.WorkoutPerformance.power_factor(g.explosive_power, g.local_power_fatigue(w)) < (0.82 if g.exercise == 7 else 1.02):
				g.die("Не хватило взрывной силы. Отдохни или тренируй быстрые повторы.")
			else:
				g.message = "Поймай перекладину вторым Shift!"
		return
	g.trick_time += dt
	g.pending_mastery_seconds += maxf(dt, 0.0)
	var p := g.trick_time / g.trick_duration()
	if tap:
		if p >= 0.79 and p <= 1.04 and g.capacity(w) / g.demand() >= 0.80 and State.WorkoutPerformance.grip_ratio(g.grip_strength, minf(100.0, g.grip_fatigue + 5.0), (g.body_mass() + g.mass) * 1.38) >= 1.0:
			g.trick_phase = 2
			g.grip_fatigue = minf(100.0, g.grip_fatigue + 5.0)
			g.height = 0.0
			g.sway = 0.0
			g.reps += 1
			g.record_clean_rep()
			g.credit_mastery()
			g.credit_work(3.2)
			g.update_record(float(g.reps))
			g.athlete.rotation.y = PI if g.exercise == 7 else 0.0
			g.message = "Чистый захват!"
		else:
			if p < 0.79:
				g.die("Слишком рано нажал Shift для захвата.")
			elif p > 1.04:
				g.die("Опоздал с захватом перекладины.")
			elif g.capacity(w)/g.demand() < 0.80:
				g.die("Не хватило силы при захвате.")
			else:
				g.die("Хват слишком слабый для приземления на перекладину.")
	elif p > 1.04:
		g.die("Не поймал перекладину.")
	elif p > 0.79:
		g.message = "СЕЙЧАС! Shift — захват."

static func die(g: State, reason: String) -> void:
	if is_instance_valid(g.npc_crowd):
		g.npc_crowd.player_event("fall",g.athlete.position)
	if is_instance_valid(g.courtyard_audio):
		g.courtyard_audio.play_at("landing", g.athlete.position + Vector3(0,0.1,0), -3.0)
	g.death_origin = g.athlete.position
	g.death_time = 2.2
	g.deaths += 1
	g.failed = true
	g.message = reason
	g.finish_set()
	g.message = reason
	g.mounted = false
	g.station = -1
	g.station_id = -1
	g.update_racks()
	g.save_game()
	g.refresh_hud()

static func death_step(g: State, dt: float) -> void:
	g.death_time = maxf(0.0, g.death_time - dt)
	var elapsed := 2.2 - g.death_time
	var fall := clampf(elapsed / 0.72, 0.0, 1.0)
	g.athlete.physical_fall_pose(fall,g.growth,dt)
	g.athlete.position = g.death_origin+Vector3(0,0,0.90*smoothstep(0.0,1.0,fall)).rotated(Vector3.UP,g.athlete.rotation.y)
	g.athlete.position.y = lerpf(maxf(0.0,g.death_origin.y),0.0,smoothstep(0.0,0.65,fall))
	g.yard.target = g.athlete.position + Vector3(0,0.8,0)
	if g.death_time <= 0.0:
		g.athlete.rotation = Vector3.ZERO
		g.athlete.position = Vector3(0,0,3.8)
		g.athlete.walk(0.0,0.0,g.growth)
		g.resting = false
		g.toast = "Респавн. Прогресс и усталость сохранены."
		g.toast_time = 3.0
		g.message = g.toast
		g.save_game()
	g.refresh_hud()

static func slip_step(g: State, dt: float) -> void:
	g.slip_time = maxf(0.0, g.slip_time - dt)
	var p := smoothstep(0.0, 1.0, 1.0 - g.slip_time / 0.60)
	g.athlete.rotation = Vector3.ZERO
	g.athlete.position = g.slip_origin + Vector3(0, 0, p * 0.72)
	g.athlete.slip_pose(p,g.growth)
	g.yard.target = g.athlete.position + Vector3(0, 1.2, 0)
	g.message = g.toast
	g.refresh_hud()
