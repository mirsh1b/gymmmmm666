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
var controls: Label
var mode_title: Label
var player_stats: Label
var enemy_stats: Label
const HP_COLOR := Color("#baf36a")
const SP_COLOR := Color("#73c9ff")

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
	bg.bg_color = Color("#344757")
	var fill := StyleBoxFlat.new()
	fill.bg_color = color
	bg.set_corner_radius_all(3)
	fill.set_corner_radius_all(3)
	b.add_theme_stylebox_override("background",bg)
	b.add_theme_stylebox_override("fill",fill)
	parent.add_child(b)
	return b

# All overlays are passive: mouse buttons and camera input go to the game.
func card(parent: Control) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#0c1721f2")
	style.border_color = Color("#40576b")
	style.set_border_width_all(1)
	style.set_corner_radius_all(9)
	style.content_margin_left = 18
	style.content_margin_right = 18
	style.content_margin_top = 10
	style.content_margin_bottom = 10
	panel.add_theme_stylebox_override("panel",style)
	parent.add_child(panel)
	return panel

func column(parent: Control) -> VBoxContainer:
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation",5)
	parent.add_child(col)
	return col

func group(parent: Control, right: bool) -> void:
	var col := column(card(parent))
	var header := HBoxContainer.new()
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_theme_constant_override("separation",14)
	col.add_child(header)
	var name_label := make_label(header,"",22)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var stats := make_label(col,"",18)
	stats.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	stats.add_theme_color_override("font_color",Color("#dce8f4"))
	var hp := meter(col,HP_COLOR)
	var stamina := meter(col,SP_COLOR)
	if right:
		enemy_style = make_label(header,"",16)
		enemy_style.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		enemy_style.add_theme_color_override("font_color",Color("#a8c4dd"))
		enemy_name = name_label
		enemy_stats = stats
		enemy_health = hp
		enemy_stamina = stamina
	else:
		player_name = name_label
		player_name.text = "ТЫ"
		player_stats = stats
		player_health = hp
		player_stamina = stamina

func center_label(parent: Control, value: String, size: int, color: Color) -> Label:
	var item := make_label(parent,value,size)
	item.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	item.add_theme_color_override("font_color",color)
	return item

func _ready() -> void:
	layer = 12
	root = Control.new()
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := HBoxContainer.new()
	root.add_child(row)
	row.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	row.offset_left = 26
	row.offset_right = -26
	row.offset_top = 18
	row.add_theme_constant_override("separation",14)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	group(row,false)
	var center := card(row)
	center.size_flags_stretch_ratio = 1.20
	var middle := column(center)
	middle.add_theme_constant_override("separation",2)
	mode_title = center_label(middle,"ЛИЧНЫЙ СПАРРИНГ",17,HP_COLOR)
	verdict = center_label(middle,"",30,Color.WHITE)
	details = center_label(middle,"",19,Color("#dbeeff"))
	group(row,true)

	var footer := card(root)
	footer.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	footer.anchor_left = 0.06
	footer.anchor_right = 0.94
	footer.grow_vertical = Control.GROW_DIRECTION_BEGIN
	footer.offset_top = -18
	footer.offset_bottom = -18
	controls = center_label(footer,"WASD — движение  ·  ЛКМ — быстрый  ·  Q — сильный  ·  Shift — блок  ·  Space — уклонение  ·  C / F — добивание  ·  B — выход  ·  Esc — меню",17,Color("#dce8f4"))
	controls.text += "\nV — камера  ·  ПКМ — поворот  ·  Колесо — зум  ·  R — сброс  ·  M — звук  ·  F4 — кровь  ·  F5 — отдача"
	hide()

func apply_text_scale(factor: float) -> void:
	if is_instance_valid(root):
		UI.scale_text(root,factor)

func set_mode(mode: String, stage: String, title: String) -> void:
	mode_title.text = ("ТУРНИР · "+stage.to_upper()) if mode=="cup" else ("РЕЙТИНГ · "+title.to_upper()) if mode=="ranked" else "ЛИЧНЫЙ СПАРРИНГ"

func render(p, e, enemy: String, note: String, result: String, seconds: float, style_name: String = "") -> void:
	enemy_style.text = "СТИЛЬ · " + style_name.to_upper()
	player_stats.text = "HP  %d / %d     ·     SP  %d     ·     Баланс  %d%%" % [ceili(p.health),ceili(p.max_health),ceili(p.stamina),roundi(p.balance*100.0)]
	enemy_name.text = enemy
	enemy_stats.text = "HP  %d / %d     ·     SP  %d     ·     Баланс  %d%%" % [ceili(e.health),ceili(e.max_health),ceili(e.stamina),roundi(e.balance*100.0)]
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
