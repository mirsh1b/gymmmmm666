extends RefCounted
## Presentation of existing measurements. Does not advance or modify a set.
const State = preload("res://core/session_state.gd")
const HOLD_WARNING := 1.12  # Existing informational threshold; failure belongs to the engine at <1.0.
const GRIP_HELP := "Здесь сила оставшегося хвата сравнивается с нагрузкой прямо сейчас. Усталость кистей уже учтена. Это не время до срыва."
const FATIGUE_HELP := "Накопленная усталость: чем больше, тем меньше остаётся силы. Это не процент запаса над текущей нагрузкой."
const POWER_HELP := "Оставшийся взрывной ресурс, а не выбранное усилие или постоянная взрывная сила."

static func grip_words(ratio: float) -> String:
	if ratio < 1.0:
		return "Хват не держит · до нагрузки не хватает %d%%" % maxi(1, ceili((1.0-ratio)*100.0 - 0.00001))
	if ratio < HOLD_WARNING:
		var margin := mini(11, maxi(0, floori((ratio-1.0)*100.0 + 0.00001)))
		return "Хват на грани · выше нагрузки на %d%%" % margin if margin else "Хват на грани · запас меньше 1%"
	return "Хват держит · выше нагрузки на %d%%" % floori((ratio-1.0)*100.0 + 0.00001)

static func kg(value: float) -> String:
	return str(int(value)) if is_equal_approx(value,roundf(value)) else str(snappedf(value,0.01)).replace(".",",")

static func meters(g: State, compact: bool) -> void:
	var hands:=g.uses_grip()
	var spent:=g.grip_fatigue if hands else g.max_fatigue()
	g.fatigue_meter.value=clampf(spent,0.,100.)
	g.fatigue_title.text=("Усталость кистей · %d%%" if hands else "Усталость мышц · %d%%") % roundi(g.fatigue_meter.value)
	g.fatigue_title.tooltip_text=FATIGUE_HELP
	g.fatigue_meter.tooltip_text=FATIGUE_HELP
	g.reserve_meter.value=clampf(100.-g.power_fatigue,0.,100.)
	g.reserve_title.text="Взрывной запас · %d%%" % roundi(g.reserve_meter.value)
	g.reserve_title.tooltip_text=POWER_HELP
	g.reserve_meter.tooltip_text=POWER_HELP
	var details:=PackedStringArray()
	if g.last_ascent_time>0.: details.append("Подъём: %.2f с" % g.last_ascent_time)
	if not compact: details.append("Мастерство: %d%%" % roundi(float(g.mastery[g.exercise])))
	if hands:
		var ratio:=State.WorkoutPerformance.grip_ratio(g.grip_strength,g.grip_fatigue,g.grip_load())
		g.motion_label.text=grip_words(ratio)
		g.motion_label.tooltip_text=GRIP_HELP+("\n"+" · ".join(details) if not details.is_empty() else "")
		g.motion_label.add_theme_color_override("font_color",Color("#ffb8ad") if ratio<1.0 else (Color("#ffd693") if ratio<HOLD_WARNING else Color("#d0e9e4")))
	else:
		g.motion_label.text=" · ".join(details)
		g.motion_label.tooltip_text=g.motion_label.text
		g.motion_label.add_theme_color_override("font_color",Color("#bed0de"))
	g.motion_label.accessibility_name=g.motion_label.text
	g.motion_label.accessibility_description=g.motion_label.tooltip_text
	g.motion_label.visible=not g.motion_label.text.is_empty()

static func station_load(g: State, loaded: Array, selected: float, locked: bool) -> void:
	var next:=g.mass+2.0*selected
	g.bench_add.text="Надеть пару → %s кг" % kg(next) if not g.bench_add.disabled else ("После подхода" if locked else "Пара не помещается")
	g.bench_add.tooltip_text="Два диска по %s кг: +%s кг к штанге." % [kg(selected),kg(2.0*selected)]
	g.bench_remove.text="Снять пару → %s кг" % kg(g.mass-2.0*float(loaded.back())) if not loaded.is_empty() else "Снять пару"
	g.bench_remove.tooltip_text="Снимается крайняя пара; показан будущий полный вес штанги."

static func bench_goal(g: State) -> String:
	var limit:float=g.bench_limit()
	var cap:float=State.PlateLoad.MAX_TOTAL
	if limit >= cap:
		return "Потолок комплекта: %s кг\nРасчёт силы уже выше этого веса." % kg(cap) if limit>cap else "Потолок комплекта: %s кг" % kg(cap)
	return "Ориентир силы ≈ %d кг\nКомплект: %s–%s кг" % [roundi(limit),kg(State.PlateLoad.BAR),kg(cap)]
