extends PanelContainer
## Read-only comparison: the displayed tenths, not hidden precision, determine rank.
## The eight original row nodes remain authoritative; only their display order changes.
const Art = preload("res://ui/editorial/editorial_ui.gd")

var headline := Label.new()
var detail := Label.new()
var high_headline := Label.new()
var high_detail := Label.new()
var anatomical := Button.new()
var lagging := Button.new()
var _line := HBoxContainer.new()
var _copy := VBoxContainer.new()
var _switch := HBoxContainer.new()
var _high_copy := VBoxContainer.new()
var _tile_pad := 3.0
var _has_range := false
var _rows: Array[Control] = []
var _names: Array[Label] = []
var _figures: Array[Label] = []
var _grid: GridContainer
var _scores: Array[int] = []
var _sorted := false
var _unit := 1.0
var _zoom := 1.0

func setup(grid: GridContainer, names: Array[Label], figures: Array[Label]) -> void:
	name = "MuscleComparison"
	_grid = grid
	_names = names
	_figures = figures
	_rows.assign(grid.get_children())
	mouse_filter = Control.MOUSE_FILTER_PASS
	accessibility_name = "Сравнение развития мышечных групп"
	add_child(_line)
	_line.add_child(_copy)
	_copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_copy.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_copy.add_child(headline)
	_copy.add_child(detail)
	headline.set_meta("editorial_display", true)
	headline.add_theme_color_override("font_color", Art.MUTED)
	detail.add_theme_color_override("font_color", Art.PAPER)
	_line.add_child(_high_copy)
	_high_copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_high_copy.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_high_copy.hide()
	_high_copy.add_child(high_headline)
	_high_copy.add_child(high_detail)
	high_headline.text = "НАИБОЛЬШЕЕ РАЗВИТИЕ"
	high_headline.set_meta("editorial_display", true)
	high_headline.add_theme_color_override("font_color", Art.MUTED)
	high_detail.add_theme_color_override("font_color", Art.PAPER)
	_line.add_child(_switch)
	_switch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var group := ButtonGroup.new()
	anatomical.text = "Анатомия"
	anatomical.tooltip_text = "Показать группы в обычном порядке"
	lagging.text = "Сначала отстающие"
	lagging.tooltip_text = "От меньшего процента развития к большему. При равенстве сохраняется анатомический порядок."
	for b: Button in [anatomical, lagging]:
		b.toggle_mode = true
		b.button_group = group
		b.focus_mode = Control.FOCUS_ALL
		b.accessibility_name = b.text
		b.accessibility_description = b.tooltip_text
		_switch.add_child(b)
	anatomical.pressed.connect(set_order.bind(false))
	lagging.pressed.connect(set_order.bind(true))
	resized.connect(_fit_high_mark)
	set_order(false)

func set_order(sorted_rows: bool) -> void:
	if _sorted == sorted_rows and anatomical.button_pressed == (not sorted_rows) and lagging.button_pressed == sorted_rows:
		return
	_sorted = sorted_rows
	anatomical.set_pressed_no_signal(not _sorted)
	lagging.set_pressed_no_signal(_sorted)
	_reorder()
	_fit_switch()

func fit(unit: float, zoom: float, roomy: bool) -> void:
	_unit = unit
	_zoom = zoom
	_tile_pad = 4.0 if roomy else 3.0
	var box := Art.plate(Color("#20231f"), Color("#41463d"), unit, 0.0, true)
	box.border_color = Color("#657054")
	box.content_margin_left = 12.0 * unit
	box.content_margin_right = 7.0 * unit
	box.content_margin_top = 4.0 * unit
	box.content_margin_bottom = 4.0 * unit
	add_theme_stylebox_override("panel", box)
	_line.add_theme_constant_override("separation", roundi(8.0 * unit))
	_switch.add_theme_constant_override("separation", roundi(3.0 * unit))
	_copy.add_theme_constant_override("separation", 0)
	Art.label(headline, 12.0, unit, zoom)
	Art.label(detail, 16.0, unit, zoom)
	_high_copy.add_theme_constant_override("separation", 0)
	Art.label(high_headline, 12.0, unit, zoom)
	Art.label(high_detail, 16.0, unit, zoom)
	_fit_switch()
	_fit_high_mark()
	_tint_minimum()

func _fit_switch() -> void:
	for b: Button in [anatomical, lagging]:
		var chosen := b.button_pressed
		Art.mark_button(b, "card")
		Art.fit_button(b, _unit, _zoom)
		b.custom_minimum_size.y = roundi(32.0 * _unit * _zoom)
		for state in ["normal", "hover", "pressed", "hover_pressed"]:
			var surface := Color("#3d4931") if chosen else Color("#232526")
			if state in ["hover", "hover_pressed"]: surface = surface.lightened(0.10)
			var box := Art.plate(surface, Art.ACID if chosen else Art.LINE, _unit, 0.0)
			box.content_margin_left = 9.0 * _unit
			box.content_margin_right = 9.0 * _unit
			box.content_margin_top = 3.0 * _unit
			box.content_margin_bottom = 3.0 * _unit
			b.add_theme_stylebox_override(state, box)
		for state in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
			b.add_theme_color_override(state, Art.ACID if chosen else Art.PAPER)

func refresh() -> void:
	var scores: Array[int] = []
	for label in _figures:
		scores.append(roundi(label.text.trim_suffix("%").to_float() * 10.0))
	if scores.is_empty() or scores == _scores: return
	_scores = scores
	var low: int = _scores.min()
	var high: int = _scores.max()
	var names: PackedStringArray = []
	var top: PackedStringArray = []
	_has_range = low != high
	for i in _scores.size():
		if _scores[i] == low: names.append(_names[i].text)
		if _scores[i] == high: top.append(_names[i].text)
	var pct := ("%.1f%%" % (low / 10.0)).replace(".", ",")
	if low == high:
		headline.text = "РАЗВИТИЕ МЫШЦ"
		detail.text = "Все группы · " + pct
	else:
		headline.text = "НАИМЕНЬШЕЕ РАЗВИТИЕ"
		detail.text = (names[0] if names.size() == 1 else "%d из %d групп" % [names.size(), _scores.size()]) + " · " + pct
	var high_pct := ("%.1f%%" % (high / 10.0)).replace(".", ",")
	high_detail.text = (top[0] if top.size() == 1 else "%d из %d групп" % [top.size(), _scores.size()]) + " · " + high_pct
	tooltip_text = "Минимум: %s (%s). Максимум: %s (%s). Сравнение по показанным процентам, а не по силе." % [", ".join(names), pct, ", ".join(top), high_pct]
	detail.tooltip_text = tooltip_text
	detail.mouse_filter = Control.MOUSE_FILTER_PASS
	high_detail.tooltip_text = tooltip_text
	high_detail.mouse_filter = Control.MOUSE_FILTER_PASS
	accessibility_description = tooltip_text
	_fit_high_mark()
	_tint_minimum()
	_reorder()

func _reorder() -> void:
	if not is_instance_valid(_grid): return
	var order := range(_rows.size())
	if _sorted and _scores.size() == _rows.size():
		order.sort_custom(func(a: int, b: int) -> bool:
			return a < b if _scores[a] == _scores[b] else _scores[a] < _scores[b])
	for n in order.size():
		var tile := _rows[int(order[n])]
		if tile.get_index() != n: _grid.move_child(tile, n)

func _text_width(label: Label) -> float:
	return ceilf(label.get_theme_font("font").get_string_size(label.text,HORIZONTAL_ALIGNMENT_LEFT,-1,label.get_theme_font_size("font_size")).x)

func _fit_high_mark() -> void:
	# Two readings only if both complete captions and action targets fit.
	# Equal displayed scores have one reading, not an arbitrary first/last group.
	if not _has_range:
		_high_copy.hide()
		return
	var small := maxf(_text_width(headline), _text_width(detail))
	var large := maxf(_text_width(high_headline), _text_width(high_detail))
	var required := small + large + _switch.get_combined_minimum_size().x + get_theme_stylebox("panel").get_minimum_size().x
	required += 2.0 * _line.get_theme_constant("separation") + 5.0 * _unit
	_high_copy.visible = size.x >= required

func _tint_minimum() -> void:
	var lowest := -1 if _scores.is_empty() else int(_scores.min())
	for i in _rows.size():
		var card := _rows[i] as PanelContainer
		var mark: bool = _has_range and _scores[i] == lowest
		var skin := Art.plate(Color("#242b20") if mark else Art.CARD, Color("#859544") if mark else Color("#3a3b3e"), _unit, _tile_pad, mark)
		card.add_theme_stylebox_override("panel", skin)
		card.accessibility_description = "Среди наименее развитых групп" if mark else ""
