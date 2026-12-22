extends RefCounted
## Compact world status, visibility, and career navigation. Does not own training state.
const Hub=preload("res://ui/career_hub.gd")
const Preview=preload("res://ui/motion_inspector.gd")
const Access=preload("res://ui/accessibility.gd")
const PC=preload("res://pc_desktop.gd")
const HUB=&"dvor_career_hub"
const STATUS=&"dvor_world_line"
const PREVIEW=&"dvor_motion_inspector"
static func hub(g:Node)->Hub:return g.get_meta(HUB,null) as Hub if g.has_meta(HUB) else null
static func is_open(g:Node)->bool:
	var h:=hub(g);return is_instance_valid(h) and h.visible
static func install(g:Node,root:Control,tool:Control,left:Control,navigation:Control)->void:
	var h:=Hub.new();root.add_child(h);h.setup(g);g.set_meta(HUB,h)
	g.hud_action(navigation,"Карьера [P]",h.present)
	var line:Label=g.label(tool,"",15);line.name="WorldStatus";line.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;tool.move_child(line,0);g.set_meta(STATUS,line)
	var preview:=Preview.new();left.add_child(preview);left.move_child(preview,mini(5,left.get_child_count()-1));preview.setup(g);g.set_meta(PREVIEW,preview)
	var details:Label=g.label(left,"",14);details.name="ExerciseDiagnostics";left.move_child(details,mini(6,left.get_child_count()-1));g.set_meta("dvor_exercise_diagnostics",details)
	Access.load_once()
	g.set_meta("dvor_hide_hud",bool(Access.values.get("hide_world_hud",0)))
static func input(g:Node,event:InputEvent)->bool:
	var h:=hub(g)
	if not is_instance_valid(h):return false
	if not (event is InputEventKey and event.pressed and not event.echo):return false
	if h.visible:
		if event.keycode==KEY_ESCAPE or event.physical_keycode==KEY_P:h.dismiss();return true
		return false # Let native keyboard navigation and focused controls work.
	if g.modal_ui_open():return false
	if event.physical_keycode==KEY_F8:
		var data:=PC.load_values();data.hide_world_hud=0 if g.get_meta("dvor_hide_hud",false) else 1
		g.set_meta("dvor_hide_hud",bool(data.hide_world_hud));Access.use_settings(data)
		if PC.save_values(data)!=OK:g.message="Настройка HUD применена на этот запуск, но не сохранена."
		g.refresh_hud();g.sync_hud_visibility();return true
	if event.physical_keycode==KEY_P and not g.mounted:
		h.present();return true
	return false
static func hide_requested(g:Node)->void:
	if not bool(g.get_meta("dvor_hide_hud",false)):return
	# These are world overlays, not the pause menu, journal, career hub or settings canvas.
	for ctl in [g.hud_tools,g.left_panel,g.right_panel,g.bottom_panel,g.readiness_panel,g.contact_panel,g.npc_info,g.duel_panel,g.record_popup]:
		if is_instance_valid(ctl):ctl.hide()
static func refresh(g:Node)->void:
	if not g.has_meta(STATUS):return
	var line:=g.get_meta(STATUS) as Label
	var w=g.yard.weather
	var hour:=int(floorf(w.hour));var minute:=int(floorf(fposmod(w.hour,1.)*60.))
	var part:="Ночь" if hour<5 or hour>=21 else ("Утро" if hour<10 else ("День" if hour<17 else "Вечер"))
	var kcal:float=g.nutrition.kcal;var energy:=roundi(100.*kcal/maxf(float(g.nutrition.MAX_KCAL),1.))
	var career_day:=1+floori(float(g.sport_meet.meet.clock)/1440.)
	line.text="День карьеры %d · %02d:%02d (%s)  /  Энергия %d%%  /  Запас мышц %d%%"%[career_day,hour,minute,part,energy,roundi(clampf(100.-g.max_fatigue(),0.,100.))]
	line.tooltip_text="День карьеры по сохранённому времени игры; часы показывают местное время двора."
	if g.mounted:
		var d:Dictionary=g.record_details.get(str(g.exercise),{})
		line.text+="  /  Подход %d"%(int(d.get("sets",0))+1)
	elif g.resting:line.text+="  /  Отдых"
	var preview=g.get_meta(PREVIEW);var desc:Label=g.get_meta("dvor_exercise_diagnostics")
	if g.mounted and not g.active:
		preview.set_process(preview.is_visible_in_tree() and not Access.reduced());preview.queue_redraw()
		var groups:Array=g.weights();var order:Array=range(groups.size())
		order.sort_custom(func(a,b):return float(groups[a])>float(groups[b]))
		var main:=PackedStringArray();var other:=PackedStringArray()
		for i in order:
			if float(groups[i])>=float(groups[order[0]])*.74:main.append(g.MUSCLES[i])
			elif float(groups[i])>=.18:other.append(g.MUSCLES[i])
		var ratio:float=g.capacity(groups)/maxf(1.,g.demand())
		var challenge:="Запас силы" if ratio>=1.20 else ("Рабочая нагрузка" if ratio>=.90 else "Тяжело для текущего состояния")
		desc.text="Основные: %s\nВторичные: %s\n%s  ·  Доп. вес %.1f кг"%[", ".join(main),", ".join(other) if not other.is_empty() else "—",challenge,g.mass]
		desc.tooltip_text="Оценка по текущему усилию и усталости, не обещание повтора."
	else:preview.set_process(false)
	hide_requested(g)
