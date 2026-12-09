extends CanvasLayer
const UI=preload("res://ui_motion.gd")
var root: Control
var player_name: Label
var enemy_name: Label
var enemy_style: Label
var player_health: ProgressBar
var player_stamina: ProgressBar
var enemy_health: ProgressBar
var enemy_stamina: ProgressBar
var verdict: Label
var details: Label
var live_stats: Label
var controls: Label
var mode_title: Label

func make_label(parent: Node, value: String, size: int) -> Label:
	var l := Label.new()
	l.text = value
	l.add_theme_font_size_override("font_size",size)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l

func meter(parent: Node, color: Color) -> ProgressBar:
	var b := ProgressBar.new()
	b.show_percentage = false
	b.custom_minimum_size = Vector2(0,8)
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color("#353535")
	var fill := StyleBoxFlat.new()
	fill.bg_color = color
	b.add_theme_stylebox_override("background",bg)
	b.add_theme_stylebox_override("fill",fill)
	parent.add_child(b)
	return b

func group(parent: Node, right: bool) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.custom_minimum_size.x = 350
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06,0.06,0.06,0.91)
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 10
	style.content_margin_bottom = 10
	style.set_corner_radius_all(5)
	panel.add_theme_stylebox_override("panel",style)
	parent.add_child(panel)
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation",5)
	panel.add_child(col)
	var name_label := make_label(col,"",17)
	name_label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	name_label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	var hp := meter(col,Color("#eeeeee"))
	var stamina := meter(col,Color("#9a9a9a"))
	if right:
		enemy_style = make_label(col,"",12)
		enemy_style.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		enemy_style.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		enemy_style.modulate = Color(0.72,0.72,0.72)
		enemy_name = name_label
		enemy_health = hp
		enemy_stamina = stamina
	else:
		player_name = name_label
		player_health = hp
		player_stamina = stamina
	return col

func _ready() -> void:
	layer = 12
	root = Control.new()
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := HBoxContainer.new()
	root.add_child(row)
	row.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	row.offset_left = 20
	row.offset_right = -20
	row.offset_top = 18
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	group(row,false)
	var middle := VBoxContainer.new()
	middle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	middle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(middle)
	mode_title = make_label(middle,"ЛИЧНЫЙ СПАРРИНГ",18)
	mode_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mode_title.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	verdict = make_label(middle,"",23)
	verdict.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	verdict.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	details = make_label(middle,"",14)
	details.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	live_stats = make_label(middle,"",13)
	live_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	live_stats.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	live_stats.modulate = Color(0.72,0.72,0.72)
	group(row,true)
	controls = make_label(root,"WASD — движение  ·  ЛКМ — быстрый  ·  Q — сильный  ·  Shift — блок  ·  Space — уклонение  ·  C / F — добивание  ·  B — выход  ·  Esc — меню",15)
	controls.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	controls.offset_top = -84
	controls.offset_bottom = -12
	controls.text += "\nV — камера  ·  ПКМ — поворот  ·  Колесо — зум  ·  R — сброс  ·  M — звук  ·  F4 — кровь  ·  F5 — отдача"
	controls.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	controls.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hide()

func apply_text_scale(factor: float) -> void:
	if is_instance_valid(root):
		UI.scale_text(root,factor)

func set_mode(mode: String, stage: String, title: String) -> void:
	mode_title.text = ("ТУРНИР · "+stage.to_upper()) if mode=="cup" else ("РЕЙТИНГ · "+title.to_upper()) if mode=="ranked" else "ЛИЧНЫЙ СПАРРИНГ"

func render(p, e, enemy: String, note: String, result: String, seconds: float, style_name: String = "") -> void:
	enemy_style.text = "СТИЛЬ · " + style_name.to_upper()
	player_name.text = "ТЫ · HP %d/%d · SP %d · Баланс %d%%" % [ceili(p.health),ceili(p.max_health),ceili(p.stamina),roundi(p.balance*100.0)]
	enemy_name.text = "%s · HP %d/%d · SP %d · Баланс %d%%" % [enemy,ceili(e.health),ceili(e.max_health),ceili(e.stamina),roundi(e.balance*100.0)]
	player_health.max_value = p.max_health
	player_health.value = p.health
	player_stamina.max_value = p.max_stamina
	player_stamina.value = p.stamina
	enemy_health.max_value = e.max_health
	enemy_health.value = e.health
	enemy_stamina.max_value = e.max_stamina
	enemy_stamina.value = e.stamina
	verdict.text = result if not result.is_empty() else "%02d:%02d" % [floori(seconds/60.0),int(seconds)%60]
	details.text = note
	var elapsed: float=clampf(90.0-seconds,0.0,90.0)
	var dealt: float=maxf(0.0,e.max_health-e.health)
	var taken: float=maxf(0.0,p.max_health-p.health)
	var adr_text: String="%.0f" % (dealt*90.0/maxf(elapsed,1.0)) if elapsed>=8.0 else "—"
	var accuracy_text: String="%.0f%%" % (100.0*float(p.clean_hits)/float(p.attacks_started)) if p.attacks_started>0 else "—"
	var block_text: String="%.0f%%" % (100.0*float(p.blocks)/float(e.attacks_started)) if e.attacks_started>0 else "—"
	live_stats.text="УРОН %.0f / %.0f · ADR %s · ТОЧНОСТЬ %s · KD %d:%d · БЛОК %s · УКЛОНЫ %d" % [dealt,taken,adr_text,accuracy_text,e.knockdowns,p.knockdowns,block_text,p.dodges_started]
