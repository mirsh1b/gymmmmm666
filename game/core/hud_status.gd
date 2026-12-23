extends RefCounted
## Readiness estimates, journal controls and live HUD updates.

const State = preload("res://core/session_state.gd")

# Advisory targets include a small reserve for fatigue during the movement.
# They are not new unlocks, exact repetition predictions or a guarantee.
static func readiness_rows(g: State) -> Array:
	var result: Array = []
	var required: float = g.demand(0)
	var ratio: float = 1.10
	if g.exercise in State.Balance.STATICS:
		ratio = 1.15
	elif g.exercise in [7,8]:
		ratio = 1.15
	var w: Array = g.weights(0)
	var targets: Array = [0.0,0.0,0.0,0.0,0.0,0.0]
	if g.exercise==State.Balance.SQUAT:
		return [{"name":"Ноги + кор","now":g.squat_capacity(),"fresh":g.squat_capacity(true),"target":required*ratio,"tip":"Приседания с посильным весом"}]
	if g.exercise == 6:
		# Invert the actual bench_limit() formula for each limiting muscle.
		targets[1] = g.mass * 1.10 * 30.0 / 57.0
		targets[2] = g.mass * 1.10 * 28.0 / (57.0 * 1.40)
		targets[4] = g.mass * 1.10 * 28.0 / (57.0 * 1.08)
	else:
		for i in range(6):
			if float(w[i]) >= 0.48 and g.exercise != 9:
				targets[i] = required * float(w[i]) * ratio
		if State.Balance.has_transfer(g.exercise):
			var press: Array = g.weights(1)
			for i in range(6):
				if float(press[i]) >= 0.48:
					targets[i] = maxf(float(targets[i]), g.demand(1) * float(press[i]) * ratio)
	var names: Array = ["Спина", "Грудь", "Плечи", "Сгибатели рук", "Трицепсы", "Кор"]
	var practice: Array = ["Подтягивания или вис в группировке", "Отжимания или жим", "Стойка, отжимания или брусья", "Подтягивания обратным хватом", "Брусья или отжимания", "Уголок или вис в группировке"]
	var bench_tired: float = maxf(float(g.fatigue[1]),maxf(float(g.fatigue[4])*0.85,float(g.fatigue[2])*0.5))
	for i in range(6):
		if float(targets[i]) > 0.0:
			var tired: float = bench_tired if g.exercise == 6 else float(g.fatigue[i])
			var fresh: float = float(g.strength[i])
			result.append({"name":names[i],"now":fresh*(1.0-tired*0.0065),"fresh":fresh,"target":float(targets[i]),"tip":practice[i]})
	if g.uses_grip():
		var load: float = maxf(g.grip_load(),State.Balance.planned_grip_load(g.exercise,g.mass,g.body_mass(),g.grip))
		var tired: float = g.grip_fatigue
		if g.exercise in [7,8]:
			# Catch adds five fatigue points; both NPC and player planning use its load.
			tired = minf(100.0,tired+5.0)
		var fresh_grip: float = g.grip_strength * (0.9625 if g.exercise in [7,8] else 1.0)
		result.append({"name":"Хват","now":g.grip_strength*(1.0-tired*0.0075),"fresh":fresh_grip,"target":load*1.10,"tip":"Обычный вис и подтягивания"})
	if State.Balance.has_transfer(g.exercise):
		# Fatigue affects pulling speed, but resting cannot unlock this raw threshold.
		result.append({"name":"Взрывная сила","now":g.explosive_power,"fresh":g.explosive_power,
			"target":State.Balance.muscle_up_min_power(g.exercise),"tip":"Для выхода: взрывные подтягивания и дожим","threshold":true})
	elif g.exercise in [7,8]:
		var tip: String = "Взрывные подтягивания и быстрые отжимания"
		# Convert the same power_factor() used by trick_step into effective points.
		var minimum: float = 0.82 if g.exercise == 7 else 1.02
		var goal_power := State.WorkoutPerformance.BASE_POWER * pow(minimum * 1.10, 1.0 / State.WorkoutPerformance.POWER_EXPONENT)
		var effective: float = State.WorkoutPerformance.BASE_POWER * pow(State.WorkoutPerformance.power_factor(g.explosive_power, g.local_power_fatigue(w)), 1.0 / State.WorkoutPerformance.POWER_EXPONENT)
		var fresh_power: float = State.WorkoutPerformance.BASE_POWER * pow(State.WorkoutPerformance.power_factor(g.explosive_power, 0.0), 1.0 / State.WorkoutPerformance.POWER_EXPONENT)
		result.append({"name":"Взрывная сила","now":effective,"fresh":fresh_power,"target":goal_power,"tip":tip})
	return result

static func refresh_transfer_timing(g: State, effort: bool) -> void:
	var window := g.muscle_up_window()
	var required := State.Balance.muscle_up_min_power(g.exercise)
	var low_power := g.explosive_power < required
	var color := Color.WHITE
	var cue: String
	var progress := clampf(g.height / window.x * 100.0, 0.0, 100.0)
	if g.failed:
		cue = "Отказ · заверши подход"
		color = Color("#ffaaa1")
	elif g.transitioned or g.reached_top:
		cue = "Плавно опускайся" if g.reached_top or not effort else "Дожим · держи пробел"
		progress = g.height * 100.0
	elif low_power:
		cue = "Взрывная сила: %s из %s" % [State.power_text(g.explosive_power), State.power_text(required)]
		color = Color("#ffbd87")
	elif g.exercise in [18,31] and g.kip_charge < 1.0 and g.height <= 0.0:
		cue = "Раскачка: %d%% · держи пробел" % floori(g.kip_charge * 100.0)
		progress = g.kip_charge * 100.0
	elif g.active and not g.dismounting and g.mount_blend >= 1.0 and g.transfer_blocker(effort).is_empty():
		cue = "Отпусти Shift и нажми снова" if g.previous_control else "SHIFT — ПЕРЕХОД!"
		color = State.ClubUI.TICKET
	elif g.active and not effort and g.height > 0.0:
		cue = "Нет тяги · держи пробел"
	elif g.active and g.height > window.y:
		cue = "Окно перехода закрыто"
	elif g.active and g.height >= window.x and g.velocity < g.muscle_up_min_speed():
		cue = "Не хватает скорости тяги"
	else:
		cue = "Тяга: %d%% · переход %d–%d%%" % [floori(g.height * 100.0), roundi(window.x * 100.0), roundi(window.y * 100.0)]
	g.readiness_timing.text = cue
	g.readiness_timing.modulate = color
	g.readiness_timing_bar.visible = not g.failed and not low_power
	g.readiness_timing_bar.value = progress

static func refresh_readiness(g: State) -> void:
	g.readiness_panel.visible = g.mounted and g.death_time <= 0.0 and not g.wardrobe_open
	if not g.mounted and g.readiness_expanded:
		g.toggle_readiness_details()
	if not g.readiness_panel.visible:
		return
	var compact: bool=g.mounted and g.active
	var show_score := not (g.failed and State.Balance.has_transfer(g.exercise))
	g.readiness_title.visible = show_score
	g.readiness_summary.visible = show_score
	g.readiness_meter.visible = show_score
	var power_shortfall := State.Balance.has_transfer(g.exercise) and g.explosive_power < State.Balance.muscle_up_min_power(g.exercise)
	g.readiness_meter.theme_type_variation = &"DvorFatigue" if power_shortfall else &""
	g.readiness_tip.visible=not compact
	g.readiness_toggle.visible=not compact
	g.readiness_details.visible=g.readiness_expanded and not compact
	var rows: Array = g.readiness_rows()
	var score: float = 1.0
	var fresh_score: float = 1.0
	var weakest: Dictionary = {}
	var worst: float = 1.0
	for i in range(g.readiness_lines.size()):
		var line: Label = g.readiness_lines[i]
		line.visible = i < rows.size()
		if i >= rows.size():
			continue
		var row: Dictionary = rows[i]
		var current: float = float(row["now"])
		var fresh: float = float(row["fresh"])
		var target: float = maxf(float(row["target"]),0.01)
		score = minf(score,current/target)
		fresh_score = minf(fresh_score,fresh/target)
		if fresh/target < worst:
			worst = fresh/target
			weakest = row
		var extra: String = ""
		if fresh < target:
			extra = " · +%d" % ceili(target-fresh)
		elif current < target:
			extra = " · отдых"
		if compact:
			continue
		if row.get("threshold", false):
			line.text = "%s: %s / %s · порог" % [row.name, State.power_text(current), State.power_text(target)]
		else:
			line.text = "%s: %.1f / %.1f%s" % [str(row["name"]),current,target,extra]
		line.modulate = Color("#82d6a0") if current >= target else (Color("#f0cf88") if fresh >= target else Color("#ffaaa1"))
	g.readiness_meter.value = clampf(score*100.0,0.0,100.0)
	g.readiness_title.text = "ГОТОВНОСТЬ"
	g.readiness_summary.text = "%d%% сейчас"%floori(clampf(score,0.0,1.0)*100.0) if compact else "%d%% сейчас · %d%% после отдыха" % [floori(clampf(score,0.0,1.0)*100.0),floori(clampf(fresh_score,0.0,1.0)*100.0)]
	if not weakest.is_empty():
		g.readiness_tip.text = "Прокачать: %s. %s." % [str(weakest["name"]),str(weakest["tip"])]
	elif score < 1.0:
		g.readiness_tip.text = "Силы в запасе достаточно. Отдохни перед попыткой."
	else:
		g.readiness_tip.text = "Есть рекомендуемый запас. Следи за техникой и таймингом."
	if g.exercise == 9:
		g.readiness_tip.text += " Длительность виса зависит от выносливости хвата."
	g.readiness_timing.visible = g.exercise in [7,8,21] or g.exercise in State.Balance.STATICS or State.Balance.has_transfer(g.exercise)
	g.readiness_timing_bar.visible = g.readiness_timing.visible
	g.readiness_timing.modulate = Color.WHITE
	if g.exercise in [7,8]:
		if g.trick_phase == 0:
			g.readiness_timing.text = "Разгон: %d / 72%% · %s" % [floori(g.trick_power*100.0),"Shift — отпускание" if g.trick_power >= 0.72 else "держи пробел"]
			g.readiness_timing_bar.value = minf(100.0,g.trick_power/0.72*100.0)
		elif g.trick_phase == 1:
			var flight: float = g.trick_time/g.trick_duration()
			g.readiness_timing.text = "SHIFT — ЗАХВАТ!" if flight >= 0.79 and flight <= 1.04 else "Летим… готовь Shift"
			g.readiness_timing_bar.value = minf(100.0,flight/0.79*100.0)
		else:
			g.readiness_timing.text = "Трюк выполнен!"
			g.readiness_timing_bar.value = 100.0
	elif State.Balance.has_transfer(g.exercise):
		g.refresh_transfer_timing(Input.is_physical_key_pressed(KEY_SPACE) or g.effort_touch)
	elif g.exercise == 21:
		g.readiness_timing.text = "Горизонталь: %d%% · тяга %d%%" % [floori(g.form*100.0),floori(g.height*100.0)]
		g.readiness_timing_bar.value = g.form*100.0
	elif g.exercise in State.Balance.STATICS:
		g.readiness_timing.text = "Форма: %d%% · держи выше 90%%" % floori(clampf(g.form,0.0,1.0)*100.0)
		g.readiness_timing_bar.value = clampf(g.form*100.0,0.0,100.0)

static func modal_ui_open(g: State) -> bool:
	return (is_instance_valid(g.competition_panel) and g.competition_panel.visible) or (is_instance_valid(g.campus_shop) and g.campus_shop.visible) or (is_instance_valid(g.character_panel) and g.character_panel.visible) or g.pause_interface_active() or (is_instance_valid(g.physique_studio) and g.physique_studio.visible) or g.wardrobe_open or g.record_book.visible or g.visual_settings.visible or g.npc_dialogue.visible

# One visibility owner for the world HUD. Modal screens must never leak world
# controls or steal clicks from a dialogue, journal, or settings screen.
static func sync_hud_visibility(g: State) -> void:
	if not is_instance_valid(g.npc_dialogue) or not is_instance_valid(g.npc_crowd):
		return
	var modal := g.modal_ui_open()
	var alive := g.death_time <= 0.0
	g.hud_tools.visible = not modal and alive and g.watch_id < 0
	g.left_panel.visible = not modal and g.mounted and alive and not g.active
	g.right_panel.visible = not modal and g.scale_active and not g.mounted and alive and g.watch_id < 0
	g.bottom_panel.visible = not modal
	g.contact_panel.visible=not modal and not g.mounted and alive and (g.talk_button.visible or g.watch_button.visible)
	if g.contact_panel.visible:
		g.contact_title.text="НАБЛЮДЕНИЕ" if g.watch_id>=0 else g.contact_name
	g.readiness_panel.visible = not modal and g.mounted and alive
	g.duel_panel.visible = not modal and not g.npc_crowd.duel.is_empty()
	if is_instance_valid(g.invitation_panel) and not g.npc_invitation.offer.is_empty() and (modal or g.mounted or not alive or g.watch_id>=0):
		g.answer_player_invitation(false)
	g.record_popup.visible = not modal and g.record_popup_time > 0.0
	if modal or g.mounted or not alive:
		g.npc_info.hide()
	if is_instance_valid(g.yard):
		g.yard.camera_input_blocked=modal and not g.wardrobe_open
	if modal:
		g.set_plan.latched=false
		g.net_walk_speed=0.0
		g.effort_touch = false
		g.control_touch = false

static func yard_competitors(g: State) -> Array:
	var result: Array = [{"name":"Ты","records":g.records,"mass":g.body_mass(),"human":true}]
	var profiles: Array = []
	if is_instance_valid(g.npc_crowd):
		profiles = g.npc_crowd.profiles if g.npc_crowd.authority else []
	if is_instance_valid(g.online_connection) and g.online_connection.ready_online:
		if profiles.is_empty():
			profiles = g.online_connection.npc_profiles
		result.append_array(g.online_connection.record_board)
	for profile in profiles:
		if profile is Dictionary:
			var npc_records: Variant=profile.get("records",{})
			if not npc_records is Dictionary:
				npc_records={}
			var npc_growth: Variant=profile.get("growth",[])
			var npc_mass: float=State.EffortModel.career_mass(State.Balance.body_mass(npc_growth),float(profile.get("physique",{}).get("fat",14.))) if npc_growth is Array else 50.0
			result.append({"name":State.Origins.display_name(profile)+" · NPC","records":npc_records,"mass":npc_mass,"human":false})
	return result

static func refresh_yard_board(g: State) -> void:
	if is_instance_valid(g.record_book) and g.record_book.visible:
		g.record_book.set_competitors(g.yard_competitors())

static func journal_available(g: State) -> bool:
	return not g.wardrobe_open and not g.mounted and g.death_time<=0.0 and g.slip_time<=0.0 and not g.npc_dialogue.visible and not g.visual_settings.visible and g.watch_id<0

static func open_journal(g: State, page: int) -> void:
	var profile: Dictionary={
		"mass":g.body_mass(),
		"training":g.total_training,
		"region_development":State.Physique.region_values(State.Physique.clean(g.physique,g.growth)),
		"height":g.height_cm,
		"strength":g.strength.duplicate(),
		"endurance":g.endurance.duplicate(),
		"fatigue":g.fatigue.duplicate(),
		"grip":g.grip_strength,
		"grip_endurance":g.grip_endurance,
		"grip_fatigue":g.grip_fatigue,
		"power":g.explosive_power,
		"power_fatigue":g.power_fatigue,
		"mastery":g.mastery.duplicate(),
	}
	g.record_book.open_book(g.records,g.record_details,g.yard_competitors(),g.progress_history,g.record_history,profile,page)
	if is_instance_valid(g.online_connection) and g.online_connection.ready_online:
		g.online_connection.send({"type":"record_board"})

static func toggle_record_book(g: State) -> void:
	if not g.journal_available():
		return
	if g.record_book.visible:
		g.record_book.hide()
	else:
		g.open_journal(State.RecordBook.OVERVIEW)

static func toggle_tree(g: State) -> void:
	if not g.journal_available():
		return
	if g.record_book.visible:
		if g.record_book.page==State.RecordBook.ACHIEVEMENTS:
			g.record_book.hide()
		else:
			g.record_book.select_page(State.RecordBook.ACHIEVEMENTS)
	else:
		g.open_journal(State.RecordBook.ACHIEVEMENTS)

static func toggle_bag(g: State) -> void:
	if g.mounted or g.modal_ui_open():return
	g.bag_open=not g.bag_open;g.refresh_bag()

static func open_bag_from_pause(g: State) -> void:
	if not g.pause_panel.visible or g.pause_busy or not g.journal_available():return
	g.close_pause_menu();g.bag_open=true;g.refresh_bag()
	if is_instance_valid(g.bag_button):g.bag_button.grab_focus()

static func refresh_bag(g: State) -> void:
	if not is_instance_valid(g.bag_button):return
	var count:=0
	var usable:=0
	for id in g.bag_items:
		var amount:=g.economy.stock_count(id);count+=amount
		var b:Button=g.bag_items[id];b.visible=amount>0
		if amount<=0:continue
		b.text="%s  ×%d"%[State.CampusShop.item_title(id),amount];b.disabled=not g.can_buy_recovery(id)
		if not b.disabled:usable+=1
	g.bag_button.text="Свернуть рюкзак" if g.bag_open else ("Рюкзак · %d"%count if count>0 else "Рюкзак")
	g.bag_summary.visible=g.bag_open and not g.mounted
	g.recovery_actions.visible=g.bag_summary.visible and count>0
	if g.bag_summary.visible:
		g.bag_summary.text=State.CampusShop.energy_text(g.nutrition_status())
		if count==0:g.bag_summary.text+="   ·   Рюкзак пуст"
		elif usable==0:g.bag_summary.text+="   ·   Сейчас нечего применить"

static func refresh_hud(g: State) -> void:
	g.wardrobe_panel.visible=g.wardrobe_open
	if g.modal_ui_open():
		g.sync_hud_visibility()
		return
	var compact: bool=g.mounted and g.active
	if g.economy.expire_contract(g.total_training):
		g.save_game()
	if is_instance_valid(g.wallet_label):
		g.wallet_label.text="%d ₽" % g.economy.balance
		g.vitals_label.text="%.1f кг   ·   %d ккал" % [g.body_mass(), floori(g.nutrition.kcal)]
		g.stats_shortcut.visible=not g.mounted
		g.tools_disclosure.visible=not compact
		g.wallet_label.visible=not compact
		var history_text: String=g.economy.history_text()
		g.wallet_label.tooltip_text="Деньги зарабатываются призовыми местами на турнирах.\n"+history_text
		if is_instance_valid(g.wallet_history_label):
			g.wallet_history_label.text=history_text
			g.wallet_history_label.visible=not compact and not g.economy.transactions.is_empty()
	if is_instance_valid(g.contract_label):
		g.contract_label.text=g.economy.contract_text()
		g.contract_label.visible=not compact and not g.economy.contract.is_empty()
	g.refresh_bag()
	if is_instance_valid(g.counter_button) and is_instance_valid(g.campus_shop):
		var place:=g.campus_shop.nearby()
		g.counter_button.visible=not g.mounted and (not place.is_empty() or g.sport_meet.at_board()) and not g.npc_crowd.duel_active() and g.collision_fall_time<0.0
		g.counter_button.text="Соревнования [E]" if g.sport_meet.at_board() else ("Продуктовый [E]" if place=="grocery" else "Спорттовары [E]")
	var record := float(g.records.get(g.record_key(), 0.0))
	g.training_header.visible=g.mounted
	g.workout_wallet_row.visible=true
	if g.mounted:
		g.output_state.text="ОТКАЗ" if g.failed else ("ПОДХОД" if g.active else "ПОДГОТОВКА")
		g.movement_name.text=State.NAMES[g.exercise]
		var timed:=g.exercise in State.Balance.STATICS or g.exercise==9
		g.counter.text="%.1f с" % g.hold_time if timed else "%d повт." % g.reps
		# The comparison is the completed personal mark at the start of
		# this set; never display an empty career as a recorded zero.
		var reference:=g.set_record_before if g.active and g.set_record_before>=0.0 else record
		g.record_name.text=("%.1f с" % reference if timed else "%d повт." % roundi(reference)) if reference>0 else "Нет записи"
	g.status.text = g.message
	var talk_id := g.nearby_npc()
	g.talk_button.visible=talk_id>=0
	g.watch_button.visible=talk_id>=0 or g.watch_id>=0
	g.watch_button.text="Вернуться к себе [V]" if g.watch_id>=0 else "Смотреть тренировку [V]"
	if talk_id>=0:
		var roster: Array=g.npc_crowd.profiles
		if g.npc_crowd.online and not g.npc_crowd.authority and is_instance_valid(g.online_connection):
			roster=g.online_connection.npc_profiles
		if talk_id<roster.size() and roster[talk_id] is Dictionary:
			g.contact_name=State.Origins.display_name(roster[talk_id],talk_id)
		else:
			g.talk_button.visible=false
	g.recovery_label.text = ("Контроль: %.1f с до готовности" % g.control_cooldown if g.control_cooldown > 0.0 else "Контроль готов · гаси раскачку в нужный момент") if g.mounted else ("Усталость: %.0f%% · отдых ещё %.0f с" % [g.max_fatigue(), ceilf(g.max_fatigue() / State.REST_RECOVERY)] if g.resting else "Усталость: %.0f%% · пассивное восстановление" % g.max_fatigue())
	g.performance_label.text = "Хват: %.1f / выносливость %.1f\nВзрывная сила: %s" % [g.grip_strength, g.grip_endurance, State.power_text(g.explosive_power)]
	g.fatigue_strip.visible=g.mounted
	if g.mounted:
		var using_grip:=g.uses_grip()
		var fatigue_value:=g.grip_fatigue if using_grip else g.max_fatigue()
		g.fatigue_meter.value=fatigue_value
		g.fatigue_title.text=("Усталость хвата   %.0f%%" if using_grip else "Усталость   %.0f%%") % fatigue_value
		g.reserve_meter.value=100.0-g.power_fatigue
		g.reserve_title.text="Взрывной запас   %.0f%%" % (100.0-g.power_fatigue)
		var cues:=PackedStringArray()
		if using_grip:
			var ratio: float=State.WorkoutPerformance.grip_ratio(g.grip_strength,g.grip_fatigue,g.grip_load())
			var margin: String="Запас хвата: %.0f%%" % maxf(0.0,(ratio-1.0)*100.0)
			cues.append(margin+" · НА ПРЕДЕЛЕ!" if ratio<1.12 else margin)
		if g.last_ascent_time>0.0:
			cues.append("Подъём: %.2f с" % g.last_ascent_time)
		if not compact:
			cues.append("Мастерство: %d%%" % roundi(float(g.mastery[g.exercise])))
		g.motion_label.text="   /   ".join(cues)
		g.motion_label.visible=not cues.is_empty()
	else:
		g.motion_label.hide()
	g.rest_button.text = "Прервать отдых" if g.resting else "Отдых · бесплатно"
	g.hint.text = State.HINTS[g.exercise] if g.mounted else ""
	if g.mounted and g.exercise in [0,28,29] and "burst_active" in g:
		g.hint.text+=" Shift в начале тяги — взрывной подъём. Вернись в чистый вис."
	if is_instance_valid(g.set_plan_panel):
		g.set_plan_panel.refresh()
	g.hint.visible = g.mounted
	g.recovery_label.visible = g.mounted or g.resting or g.max_fatigue() >= 1.0
	if g.mounted and State.Balance.has_transfer(g.exercise):
		g.recovery_label.visible = false
		if g.failed:
			# fail() already explains why the attempt ended and how to recover.
			g.hint.hide()
		elif g.explosive_power < State.Balance.muscle_up_min_power(g.exercise):
			g.hint.text = "Для перехода тренируй взрывную силу быстрыми подтягиваниями."
		elif g.active:
			g.hint.text = "Дожми вверх и плавно опустись." if g.transitioned else "Держи пробел и следи за подсказкой справа."
	var hanging := g.mounted and g.exercise == 9
	var finish_primary := g.mounted and g.active and g.failed
	g.effort_button.theme_type_variation = &"" if finish_primary else &"DvorPrimary"
	g.finish_attempt.theme_type_variation = &"DvorPrimary" if finish_primary else &""
	g.effort_button.text = "Начать вис [Пробел]" if hanging and not g.active else "Усилие [Пробел]"
	if hanging:
		# A dead hang has no swing correction. Explain what actually starts the timer.
		g.recovery_label.visible = false
		if g.active:
			g.hint.text = "Пробел можно отпустить. Пока держишь его, мышцы устают быстрее."
		elif g.hang_wait_release:
			g.hint.text = "Отпусти пробел, затем нажми ещё раз для старта."
		else:
			g.hint.text = "До старта время не идёт, но хват устаёт. Чтобы слезть, нажми E."
	if g.mounted and g.set_plan.hold_goal>0 and State.SetPlan.timed(g):
		g.hint.text+="  Цель: %.1f / %d с."%[g.hold_time,g.set_plan.hold_goal]
		if g.set_plan.goal_reached(g.hold_time):
			g.hint.text+=" Достигнута: можно продолжить или завершить."
	g.hud_tools.visible = not g.modal_ui_open() and g.death_time <= 0.0 and g.watch_id < 0
	g.tools_disclosure.visible=not compact
	g.hud_visual_row.visible=not compact and g.tools_expanded
	g.goal.visible=g.mounted and not compact
	if g.goal.visible:
		g.goal.text = "Следующая цель: " + State.Progression.recommended(g.records) + "\nТренировка: %.1f мин" % (g.total_training / 60.0)
	g.body_label.text = ("ПРЕВЬЮ · %s\nТвой вес: %.1f кг" % [State.Composition.preview_name(g.preview_stage),g.body_mass()]) if g.preview_stage >= 0 else ("%d см  /  %.1f кг\nПадения: %d" % [g.height_cm,g.body_mass(), g.deaths])
	g.preview_button.text = "Следующая стадия [F2]" if g.preview_stage >= 0 else "Осмотр 50–130 кг [F2]"
	g.wardrobe_open_button.visible = not g.mounted and g.locker_near() and not g.wardrobe_open
	g.refresh_readiness()
	g.counter.visible = g.mounted
	g.effort_controls.visible = g.mounted and g.death_time <= 0.0
	g.active_set_actions.visible=compact and g.death_time<=0.0
	g.free_controls.visible = g.watch_id<0 and not g.mounted and g.death_time <= 0.0 and g.slip_time <= 0.0
	var bell:=State.FreeWeights.is_dumbbell(g.exercise)
	var scott:=State.FreeWeights.is_scott(g.exercise)
	var ring_belt:=g.exercise==29
	g.weight_row.visible=(g.exercise<7 and g.exercise!=6) or bell or ring_belt
	g.load_unit.visible=g.weight_row.visible
	g.load_unit.text="Вес одной гантели" if bell else ("Дополнительный вес на поясе" if ring_belt else "Рабочий вес")
	g.exercise_focus.text=State.Physique.training_focus(g.exercise,g.grip)
	g.bench_plate_panel.visible=g.mounted and (g.exercise in [6,State.Balance.SQUAT] or scott)
	if g.bench_plate_panel.visible:
		var options:Array=State.FreeWeights.SCOTT_VALUES if scott else State.PlateLoad.VALUES
		var loaded:Array=g.scott_stack if scott else (g.squat_stack if g.exercise==State.Balance.SQUAT else g.bench_stack)
		var bar_mass:=State.FreeWeights.SCOTT_BAR if scott else State.PlateLoad.BAR
		var capacity:=State.FreeWeights.SCOTT_PAIRS if scott else State.PlateLoad.MAX_PAIRS
		# The Scott selectors are the same manual pair actions, but cannot
		# offer plates supported only by the full-length bench-press bar.
		if g.exercise!=g.plate_menu_kind:
			g.plate_menu_kind=g.exercise
			var ix:=g.bench_plate_select.selected
			g.bench_plate_select.clear()
			for value in options:g.bench_plate_select.add_item("2 × %s кг"%str(value))
			g.bench_plate_select.select(clampi(ix,0,options.size()-1))
		g.bench_plate_summary.text="%s · %.1f кг · %d/%d пар\nГриф %d кг · %s"%["СКАМЬЯ СКОТТА" if scott else "ШТАНГА",g.mass,loaded.size(),capacity,roundi(bar_mass),State.PlateLoad.format_stack(loaded)]
		g.bench_clear.text="Снять все · гриф %d кг"%roundi(bar_mass)
		var locked:=g.active or g.failed or g.dismounting or str(g.npc_crowd.duel.get("phase",""))=="player"
		g.bench_plate_select.disabled=locked
		var choice:=float(options[clampi(g.bench_plate_select.selected,0,options.size()-1)])
		g.bench_add.disabled=locked or not (State.FreeWeights.can_add_scott(loaded,choice) if scott else State.PlateLoad.can_add(loaded,choice))
		g.bench_remove.disabled=locked or loaded.is_empty()
		g.bench_clear.disabled=g.bench_remove.disabled
	g.floor_button.visible = not g.mounted and g.death_time <= 0.0
	g.rest_button.visible = not g.mounted and g.death_time <= 0.0
	g.respawn_text.visible = g.death_time > 0.0
	g.respawn_text.text = "ТЫ УПАЛ · РЕСПАВН"
	g.grip_button.text = "Хват: " + State.GRIPS[g.grip]
	g.grip_button.visible = g.exercise == 0
	g.grip_button.disabled = g.exercise != 0 or str(g.npc_crowd.duel.get("phase",""))=="player"
	g.interact_button.text = "Слезть / встать [E]" if g.mounted else "Занять положение [E]"
	g.interact_button.disabled = not g.mounted and g.station_distance() > State.Stations.REACH
	g.station_button.visible = g.station_open_for_training and not g.mounted and not g.interact_button.disabled and not g.scale_active and not g.wardrobe_open_button.visible
	g.floor_button.theme_type_variation = &"" if g.station_button.visible or g.wardrobe_open_button.visible or g.counter_button.visible else &"DvorPrimary"
	g.weight_text.text = ("Жилет +%.1f кг" % g.mass if g.exercise == 1 else ("Пояс +%.1f кг" % g.mass if g.exercise == 5 else "%.1f кг" % g.mass)) if g.weight_available() else "Вес закрыт"
	var in_duel := str(g.npc_crowd.duel.get("phase",""))=="player"
	g.preparation_finish.disabled = not g.active and not in_duel
	g.minus.disabled = in_duel or (g.exercise==State.Balance.SQUAT and g.active) or (g.exercise >= 7 and g.exercise!=State.Balance.SQUAT) or not g.weight_available() or g.mass <= (20.0 if g.exercise in [6,State.Balance.SQUAT] else 0.0)
	g.plus.disabled = in_duel or (g.exercise==State.Balance.SQUAT and g.active) or (g.exercise >= 7 and g.exercise!=State.Balance.SQUAT) or not g.weight_available() or g.mass >= State.Balance.max_weight(g.exercise)
	if bell or ring_belt:
		g.weight_text.text=("%.1f кг" if bell else "+%.1f кг")%g.mass
		var frozen:=in_duel or g.active or g.failed or g.dismounting
		var minimum:=float(State.FreeWeights.DB_LOADS.front()) if bell else 2.5
		var maximum:=float(State.FreeWeights.DB_LOADS.back()) if bell else State.Balance.max_weight(g.exercise)
		g.minus.disabled=frozen or g.mass<=minimum;g.plus.disabled=frozen or g.mass>=maximum
	if g.exercise==State.Balance.SQUAT and g.goal.visible:
		g.goal.text="Присед · предел нагрузки ≈ %.0f кг" % maxf(0.0,g.squat_capacity(true)-g.body_mass()*0.25)
	if g.exercise == 6 and g.goal.visible:
		g.goal.text = "Максимум ≈ %.0f кг\nЦель: 200 кг · %.1f мин" % [g.bench_limit(), g.total_training / 60.0]
	g.front_select.disabled=in_duel
	g.muscle_up_select.disabled=in_duel
	g.front_select.visible = g.station == 0
	g.front_select.select(State.Balance.FRONT_VARIANTS.find(g.exercise) + 1)
	g.muscle_up_select.visible = g.station == 0
	g.muscle_up_select.select(State.Balance.MUSCLE_UPS.find(g.exercise) + 1)
	if g.mounted and not compact:
		var area_names:={0:"ТУРНИК",1:"ПОЛ",5:"БРУСЬЯ",6:"ЖИМ ЛЁЖА",22:"СТОЙКА",23:"СКАМЬЯ СКОТТА",24:"ГАНТЕЛИ",28:"КОЛЬЦА"}
		g.station_heading.text=str(area_names.get(g.station,"ПОДГОТОВКА"))+"   /   УПРАЖНЕНИЯ"
	var choices: Array=g.station_options() if g.mounted and not compact else []
	for i in range(State.Balance.EXERCISE_COUNT):
		g.exercise_buttons[i].visible = i in choices and i not in State.Balance.FRONT_VARIANTS and i not in State.Balance.MUSCLE_UPS
		g.exercise_buttons[i].disabled = i == g.exercise or in_duel
		if g.exercise_buttons[i].visible:
			g.exercise_buttons[i].theme_type_variation = &"DvorSelection" if i == g.exercise else &""
	if not g.modal_ui_open() and g.scale_active and not g.mounted and g.watch_id<0:
		g.refresh_scale_stats()
	g.sync_hud_visibility()

static func refresh_scale_stats(g: State) -> void:
	var c := State.Composition.describe(g.height_cm,g.growth,g.physique,float(g.local_pump.max()),State.Composition.conditioning(g.strength,g.endurance),true)
	if g.preview_stage < 0:
		g.body_label.text = "%d см · %.1f кг\nМышцы %.1f кг · жир %.1f кг (%.0f%%)\nИгровая форма %.0f%% · падения %d" % [g.height_cm,c.total_kg,c.muscle_kg,c.fat_kg,c.fat_percent,100.0*c.fitness,g.deaths]
		g.body_label.tooltip_text = "Игровые индексы\nРельеф %d%% · венозность %d%% · памп %d%%" % [roundi(100.0*c.definition),roundi(100.0*c.vascularity),roundi(100.0*c.pump)]
	else:
		g.body_label.tooltip_text = "Только осмотр: форма персонажа в карьере не меняется."
	for i in range(6):
		g.stats[i].text = "%s  %d / %d" % [State.MUSCLES[i],roundi(float(g.strength[i])),roundi(float(g.endurance[i]))]
		g.bars[i].value = float(g.fatigue[i])
		g.load_bars[i].value = float(g.last_load[i])
