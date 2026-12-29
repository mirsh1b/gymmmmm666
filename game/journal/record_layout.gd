extends Control
## Shared journal controls, responsive shell and presentation state.
const Data = preload("res://journal/record_data.gd")
const ClubUI=preload("res://club_ui.gd")
const UI=preload("res://ui_motion.gd")
const Physique=preload("res://anatomical_physique.gd")
const Balance = Data.Balance
# A read-only view over the existing record dictionary. No separate save.
const NewTraining = Data.NewTraining
const EXERCISES = Data.EXERCISES
const GRIPS = Data.GRIPS
const Progress = Data.Progress
const Catalog = preload("res://cosmetic_catalog.gd")
const OVERVIEW = 0
const RECORDS = 1
const ACHIEVEMENTS = 2
const HISTORY = 3
const RANKING = 4
const PROGRAM = 5
const PAGE_SIZE = 12
const TAB_NAMES = ["Обзор","Рекорды","Достижения","История","Рейтинг","Программа"]
const MAIN_EXERCISES = Data.MAIN_EXERCISES
const GROUP_NAMES = ["Основные","Тяга","Жим","Статика","Трюки","Зал","Кольца","Все"]
const BOARD_LIMIT = 5
const BODY_MASS_RANK = Data.BODY_MASS_RANK
const EX_GROUPS = [[0,2,9,17,18,19,21],[1,5,6],[3,4,10,11,12,13,14,15,16,20],[7,8],[22,23,24,25,26,27],[28,29,30,31,32,33]]
# Journal-specific finish: quiet graphite stock, ivory type and bronze metadata.
const PAPER = "#f4eddf"
const MUTED = "#c2b9a9"
const GOLD = "#d9b677"
const BOARD = "#1c1d20"
const INK = "#151619"
const CARD = "#252629"
const LINE = "#4e4a43"
const FONT_BODY=preload("res://ui/editorial/fonts/Inter-Regular.ttf")
const FONT_BOLD=preload("res://ui/editorial/fonts/Inter-Bold.ttf")
var rows: Array = []
var by_ex: Dictionary = {}
var history: Array = []
var history_records: Array = []
var details: Dictionary = {}
var competitors: Array = []
var compact_board: Dictionary = {}
var style_cache: Dictionary = {}
var goals: Array = []
var goal_titles: Dictionary = {}
var completed_count: int = 0
var body_kg: float = 0.0
var body_regions:Array=[]
var show_regions:=false
var stature: int = 0
var training_seconds: float = 0.0
var page: int = OVERVIEW
var tabs: Array[Button] = []
var open_spread: BoxContainer
var index_rail: BoxContainer
var jump_to_page:OptionButton
var overview_columns:BoxContainer
var helper_line:Label
var readable_scale:=1.0
var text_preference:=1.0
func readable(factor:float)->void:
	if is_equal_approx(factor,text_preference):return
	text_preference=factor;readable_scale=-1.0
	resize_shell()
var physical_width:=1280.0
var page_title: Label
var summary: Label
var shell: PanelContainer
var list: VBoxContainer
var scroll: ScrollContainer
var toolbar: HFlowContainer
var search: LineEdit
var category: OptionButton
var goal_status: OptionButton
var history_metric: OptionButton
var filter: OptionButton
var rank_exercise: OptionButton
var metric: OptionButton
var load_filter: OptionButton
var load_options: Array = []
var detail_ex: int = -1
var expanded_goals: Dictionary = {}
var record_group: int = 0
var achievement_group: int = 0
var status_filter: int = 0
var page_offset: int = 0
var history_offset: int = 0
var ranking_offset: int = 0
var search_query: String = ""


func style(bg: String, edge: String, radius: int = 8, padding: int = 12) -> StyleBoxFlat:
	var key: String="%s:%s:%d:%d"%[bg,edge,radius,padding]
	if style_cache.has(key):
		return style_cache[key]
	var box := StyleBoxFlat.new()
	box.bg_color = Color(bg)
	box.border_color = Color(edge)
	box.set_border_width_all(1)
	box.set_corner_radius_all(radius)
	box.content_margin_left = padding
	box.content_margin_right = padding
	box.content_margin_top = padding
	box.content_margin_bottom = padding
	style_cache[key]=box
	return box

func text_label(parent: Node, value: String, size: int = 16, color: String = PAPER) -> Label:
	var item := Label.new()
	item.text = value
	item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	item.add_theme_font_override("font",FONT_BODY)
	item.add_theme_font_size_override("font_size",maxi(size,17))
	item.add_theme_color_override("font_color",Color(color))
	item.mouse_filter=Control.MOUSE_FILTER_IGNORE
	parent.add_child(item)
	return item

# Single-line cells must report an intrinsic width to HBoxContainer.
# Flexible names can shrink, values cannot collapse into letter columns.
func table_cell(parent: Node,value: String,font_size: int=16,width: float=0.0,expand: bool=false,color: String=PAPER) -> Label:
	var item:=text_label(parent,value,font_size,color)
	item.autowrap_mode=TextServer.AUTOWRAP_OFF
	item.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	item.custom_minimum_size.x=width
	if expand:
		item.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		item.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
		item.tooltip_text=value
		item.mouse_filter=Control.MOUSE_FILTER_PASS
	else:
		item.size_flags_horizontal=Control.SIZE_FILL
		item.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	return item

func table_row(parent: Node) -> HBoxContainer:
	var line:=HBoxContainer.new()
	line.custom_minimum_size.y=42
	line.add_theme_constant_override("separation",12)
	parent.add_child(line)
	return line

func action(parent: Node,title: String,callback: Callable,primary: bool=false) -> Button:
	var btn:=Button.new()
	btn.text=title
	btn.custom_minimum_size.y=40
	btn.add_theme_font_size_override("font_size",19)
	if primary:
		btn.theme_type_variation=&"DvorPrimary"
	btn.pressed.connect(callback)
	parent.add_child(btn)
	return btn

func stack(parent: Node,spacing: int=6) -> VBoxContainer:
	var v:=VBoxContainer.new()
	v.add_theme_constant_override("separation",spacing)
	v.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	parent.add_child(v)
	return v

func card(parent: Node,bg: String=CARD) -> VBoxContainer:
	var panel:=PanelContainer.new()
	panel.add_theme_stylebox_override("panel",style(bg,LINE,5,10))
	panel.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	parent.add_child(panel)
	return stack(panel)

func choice(parent: Node,items: Array,callback: Callable) -> OptionButton:
	var option:=OptionButton.new()
	option.fit_to_longest_item=false
	option.custom_minimum_size=Vector2(215,40)
	option.add_theme_font_size_override("font_size",19)
	option.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	for title in items:
		option.add_item(str(title))
	option.item_selected.connect(callback)
	parent.add_child(option)
	return option

func section(title: String,subtitle: String="") -> void:
	text_label(list,title,20)
	if not subtitle.is_empty():
		text_label(list,subtitle,13,MUTED)

func empty_state(title: String,description: String) -> void:
	var v:=card(list)
	text_label(v,title,20)
	text_label(v,description,15,MUTED)

func build_layout(on_page: Callable, on_category: Callable, on_search: Callable, on_status: Callable, on_rebuild: Callable, on_render: Callable) -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter=Control.MOUSE_FILTER_STOP
	var shade:=ColorRect.new()
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color=Color(0,0,0,0.82)
	shade.mouse_filter=Control.MOUSE_FILTER_IGNORE
	shell=PanelContainer.new()
	add_child(shell)
	shell.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shell.anchor_left=0.5
	shell.anchor_right=0.5
	shell.anchor_top=0.5
	shell.anchor_bottom=0.5
	resize_shell()
	resized.connect(resize_shell)
	get_viewport().size_changed.connect(resize_shell,CONNECT_DEFERRED)
	shell.add_theme_stylebox_override("panel",ClubUI.plate(Color(BOARD),Color(LINE),14,true))
	var content:=stack(shell,6)
	var top:=HBoxContainer.new()
	content.add_child(top)
	var heading:=stack(top,2)
	heading.accessibility_name="Дневник спортсмена"
	var book_title:=text_label(heading,"Дневник спортсмена",29)
	book_title.add_theme_font_override("font",FONT_BOLD)
	book_title.autowrap_mode=TextServer.AUTOWRAP_OFF
	book_title.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	var close:=action(top,"Закрыть  [J / Esc]",hide)
	close.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	var compact_names:Array=[]
	for title in TAB_NAMES:compact_names.append("Раздел: "+str(title))
	jump_to_page=choice(content,compact_names,on_page)
	jump_to_page.name="CompactPagePicker"
	jump_to_page.tooltip_text="Раздел дневника"
	jump_to_page.hide()
	open_spread=BoxContainer.new()
	open_spread.size_flags_vertical=Control.SIZE_EXPAND_FILL
	open_spread.add_theme_constant_override("separation",12)
	content.add_child(open_spread)
	index_rail=BoxContainer.new()
	index_rail.add_theme_constant_override("separation",6)
	open_spread.add_child(index_rail)
	for i in range(TAB_NAMES.size()):
		var btn:=action(index_rail,TAB_NAMES[i],on_page.bind(i))
		btn.custom_minimum_size.y=40
		btn.add_theme_font_size_override("font_size",19)
		tabs.append(btn)
	var leaf:=PanelContainer.new()
	leaf.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	leaf.size_flags_vertical=Control.SIZE_EXPAND_FILL
	leaf.add_theme_stylebox_override("panel",ClubUI.plate(Color(INK),Color(LINE),10))
	open_spread.add_child(leaf)
	var sheet:=stack(leaf,6)
	sheet.size_flags_vertical=Control.SIZE_EXPAND_FILL
	var page_heading:=VBoxContainer.new()
	sheet.add_child(page_heading)
	page_title=text_label(page_heading,"",22,GOLD)
	page_title.add_theme_font_override("font",FONT_BOLD)
	page_title.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	summary=text_label(page_heading,"",13,MUTED)
	summary.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	summary.custom_minimum_size.y=summary.get_theme_font("font").get_height(summary.get_theme_font_size("font_size"))
	summary.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	summary.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT
	summary.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	toolbar=HFlowContainer.new()
	toolbar.add_theme_constant_override("h_separation",8)
	toolbar.add_theme_constant_override("v_separation",5)
	sheet.add_child(toolbar)
	category=choice(toolbar,GROUP_NAMES,on_category)
	search=LineEdit.new()
	search.placeholder_text="Поиск упражнения…"
	search.clear_button_enabled=true
	search.custom_minimum_size=Vector2(250,40)
	search.add_theme_font_size_override("font_size",19)
	search.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	search.text_changed.connect(on_search)
	toolbar.add_child(search)
	goal_status=choice(toolbar,["Ближайшие цели","Выполненные","Все достижения"],on_status)
	filter=choice(toolbar,["Все упражнения"]+EXERCISES,func(_i: int): history_offset=0; ranking_offset=0; on_rebuild.call())
	rank_exercise=choice(toolbar,[],func(_i: int): on_rebuild.call())
	for ex in MAIN_EXERCISES:
		rank_exercise.add_item(EXERCISES[ex],ex)
	rank_exercise.add_item("Масса тела",BODY_MASS_RANK)
	rank_exercise.select(0)
	metric=choice(toolbar,["Повторы / секунды","Максимальный вес"],func(_i: int): ranking_offset=0; on_rebuild.call())
	load_filter=choice(toolbar,[],func(_i: int): ranking_offset=0; on_render.call())
	history_metric=choice(toolbar,["История рекордов","Масса тела","Сила мышц","Выносливость мышц","Сила хвата","Взрывная сила","Мастерство"],func(_i: int): history_offset=0; on_rebuild.call())
	scroll=ScrollContainer.new()
	scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus=true
	sheet.add_child(scroll)
	list=stack(scroll,4)
	helper_line=text_label(content,"Tab — навигация   ·   Ctrl+F — поиск   ·   Esc — закрыть",17,MUTED)
	readable_scale=-1.0
	resize_shell()
	hide()
	UI.attach(self)

# Fit actual window pixels. A fixed 1920-wide logical canvas can be only
# 800 physical pixels; multiplying control.scale would blur small glyphs.
func fit_metrics(n:Control)->void:
	var f:=readable_scale
	if n is Label or n is BaseButton or n is LineEdit:
		if not n.has_meta("journal_font"):n.set_meta("journal_font",n.get_theme_font_size("font_size"))
		n.add_theme_font_size_override("font_size",roundi(int(n.get_meta("journal_font"))*f*text_preference))
	# The program editor and compact section selector must keep the actual
	# popup text readable too (PopupMenu is not a Control in this tree).
	if n is OptionButton and (n.name==&"CompactPagePicker" or n.has_meta("weekly_choice")):
		var popup:PopupMenu=n.get_popup()
		popup.add_theme_font_override("font",n.get_theme_font("font"))
		popup.add_theme_font_size_override("font_size",n.get_theme_font_size("font_size"))
		popup.add_theme_constant_override("v_separation",roundi(6.*f))
	if not n.has_meta("journal_min"):n.set_meta("journal_min",n.custom_minimum_size)
	n.custom_minimum_size=(Vector2(n.get_meta("journal_min"))*f).round()
	if n is BoxContainer:
		if not n.has_meta("journal_gap"):n.set_meta("journal_gap",n.get_theme_constant("separation"))
		n.add_theme_constant_override("separation",roundi(int(n.get_meta("journal_gap"))*f))
	for child in n.get_children():
		if child is Control:fit_metrics(child)
	if n is Button and bool(n.get_meta("journal_record_row",false)):
		fit_record_row(n)

func record_row_style(b:Button)->void:
	b.add_theme_stylebox_override("normal",style(CARD,LINE,5,0))
	b.add_theme_stylebox_override("hover",style("#32312f",GOLD,5,0))
	b.add_theme_stylebox_override("pressed",style("#3b3429",GOLD,5,0))
	b.add_theme_stylebox_override("disabled",style(BOARD,LINE,5,0))
	if not style_cache.has("record_focus"):
		var focus:=style("#00000000",PAPER,5,0).duplicate() as StyleBoxFlat
		focus.draw_center=false;focus.set_border_width_all(2);style_cache["record_focus"]=focus
	b.add_theme_stylebox_override("focus",style_cache["record_focus"])

func label_width(l:Label)->float:
	return l.get_theme_font("font").get_string_size(l.text,HORIZONTAL_ALIGNMENT_LEFT,-1,l.get_theme_font_size("font_size")).x

func label_height(l:Label)->float:
	return l.get_theme_font("font").get_height(l.get_theme_font_size("font_size"))

# The row itself owns focus and click; the four labels remain silent to input.
# Measure real font heights instead of squeezing larger text into a fixed card.
# An overview column can be narrow even when the entire journal is wide.
func fit_record_row(b:Button)->void:
	if not is_instance_valid(b) or not b.is_inside_tree():return
	var body:=b.get_node_or_null("RecordBody") as HBoxContainer
	if body==null:return
	var desc:=body.get_node("RecordDescription") as BoxContainer
	var title:=desc.get_node("RecordTitle") as Label
	var load:=desc.get_node("RecordLoad") as Label
	var value:=body.get_node("RecordValue") as Label
	var arrow:=body.get_node("RecordArrow") as Label
	var f:=maxf(1.,readable_scale)
	var pad_x:=8.*f;var pad_y:=3.*f;var gap:=7.*f
	body.offset_left=pad_x;body.offset_right=-pad_x;body.offset_top=pad_y;body.offset_bottom=-pad_y
	body.add_theme_constant_override("separation",roundi(gap))
	value.custom_minimum_size.x=maxf(114.*f*text_preference,label_width(value)+4.*f)
	arrow.custom_minimum_size.x=18.*f
	var available:=maxf(1.,b.size.x-2.*pad_x-2.*gap-value.custom_minimum_size.x-arrow.custom_minimum_size.x)
	var variant_col:=maxf(240.*f*text_preference,label_width(load)+4.*f)
	var wide:=physical_width>=830. and available>=(variant_col+180.*f*text_preference+gap)
	desc.vertical=not wide
	desc.add_theme_constant_override("separation",roundi(gap if wide else f))
	load.custom_minimum_size.x=variant_col if wide else 0.
	load.size_flags_horizontal=Control.SIZE_FILL if wide else Control.SIZE_EXPAND_FILL
	load.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT
	title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	title.autowrap_mode=TextServer.AUTOWRAP_OFF
	title.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	var text_height:=maxf(label_height(title),label_height(load))
	if not wide:
		# Retain a fully readable name when the narrow name column is too short.
		var title_h:=label_height(title)
		if label_width(title)>available and available>80.*f:
			title.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
			title.text_overrun_behavior=TextServer.OVERRUN_NO_TRIMMING
			title_h=title.get_theme_font("font").get_multiline_string_size(title.text,HORIZONTAL_ALIGNMENT_LEFT,available,title.get_theme_font_size("font_size")).y
		text_height=title_h+label_height(load)+f
	var h:=ceilf(maxf(38.*f,maxf(text_height,maxf(label_height(value),label_height(arrow)))+2.*pad_y+2.*f))
	if not is_equal_approx(b.custom_minimum_size.y,h):b.custom_minimum_size.y=h

func resize_shell() -> void:
	if not is_inside_tree() or not is_instance_valid(shell):return
	var axes:=get_viewport().get_stretch_transform().get_scale()
	var px:=maxf(.25,minf(axes.x,axes.y))
	var new_scale:=clampf(.90/px,1.0,3.6)
	var changed:=not is_equal_approx(readable_scale,new_scale)
	readable_scale=new_scale
	var gap:=clampf(minf(size.x,size.y)*px*.02,6.0,24.0)/px
	var w:=minf(1240.0*new_scale,maxf(1.0,size.x-2.0*gap))
	var h:=minf(725.0*new_scale,maxf(1.0,size.y-2.0*gap))
	physical_width=w*px
	if is_instance_valid(index_rail):
		var wide:=physical_width>=1080
		var compact:=physical_width<830
		if changed:fit_metrics(shell)
		# The compact selector includes every page; do not let an oversized
		# rail of tabs squeeze out the whole ranking/filter area.
		index_rail.visible=not compact
		jump_to_page.visible=compact
		if is_instance_valid(page_title):page_title.visible=not compact
		if jump_to_page.selected!=page:jump_to_page.select(page)
		open_spread.vertical=not wide
		index_rail.vertical=wide
		index_rail.custom_minimum_size.x=145*new_scale if wide else 0
		for tab in tabs:
			tab.alignment=HORIZONTAL_ALIGNMENT_LEFT if wide else HORIZONTAL_ALIGNMENT_CENTER
			tab.size_flags_horizontal=Control.SIZE_FILL if wide else Control.SIZE_EXPAND_FILL
		if is_instance_valid(overview_columns):overview_columns.vertical=physical_width<900
		if is_instance_valid(helper_line):helper_line.visible=size.y*px>=540
	shell.offset_left=-w*.5
	shell.offset_right=w*.5
	shell.offset_top=-h*.5
	shell.offset_bottom=h*.5

func value_caption(ex: int,value: float) -> String:
	return "%.1f с"%value if ex in Balance.STATICS or ex==9 else "%d повт."%roundi(value)

func load_caption(ex: int,kg: float,grip_id: int,include_grip: bool=true) -> String:
	var title:String
	if NewTraining.is_dumbbell(ex):title="%.1f кг за гантель"%kg
	elif ex==6:title="%.1f кг"%kg
	elif ex in [22,NewTraining.SCOTT]:title="Штанга %.1f кг"%kg
	else:title="Свой вес" if kg==0.0 else "+%.1f кг"%kg
	if ex==0 and include_grip:
		title+=" · "+GRIPS[grip_id]
	return title

func stat(parent: Node,title: String,value: String,subtitle: String="") -> void:
	var v:=card(parent)
	text_label(v,title,13,MUTED)
	text_label(v,value,32)
	if not subtitle.is_empty():
		text_label(v,subtitle,12,MUTED)

func pager(total: int,offset: int,callback: Callable) -> void:
	if total<=PAGE_SIZE:
		return
	var nav:=HBoxContainer.new()
	list.add_child(nav)
	var prev:=action(nav,"‹ Назад",callback.bind(maxi(0,offset-PAGE_SIZE)))
	prev.disabled=offset==0
	var caption:=table_cell(nav,"%d–%d из %d"%[offset+1,mini(total,offset+PAGE_SIZE),total],14,96.0,true,MUTED)
	caption.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	var next:=action(nav,"Далее ›",callback.bind(mini(total-1,offset+PAGE_SIZE)))
	next.disabled=offset+PAGE_SIZE>=total

func progress_bar(parent: Node,value: float,target: float,done: bool=false) -> void:
	var progress:=ProgressBar.new()
	progress.custom_minimum_size.y=9
	progress.max_value=maxf(1.0,target)
	progress.value=clampf(value,0.0,progress.max_value)
	progress.show_percentage=false
	progress.add_theme_stylebox_override("background",style("#3a3937","#3a3937",4,0))
	progress.add_theme_stylebox_override("fill",style(GOLD if done else "#9eb6a7",GOLD if done else "#9eb6a7",4,0))
	parent.add_child(progress)

func reward_names(id: String) -> Array:
	var result: Array=[]
	for group in range(Catalog.REQUIREMENTS.size()):
		for item in range(Catalog.REQUIREMENTS[group].size()):
			if str(Catalog.REQUIREMENTS[group][item])==id:
				result.append(Catalog.ITEMS[group][item])
	return result

func detail_card(title: String,description: String) -> void:
	var v:=card(list)
	var line:=table_row(v)
	table_cell(line,title,16,0.0,true)
	table_cell(line,description,15,230.0,false,MUTED)

class HistoryPlot extends Control:
	var series: Array = []
	var names: Array = []
	var colors: Array[Color] = [Color("#e7e7e7"),Color("#e3bd6d"),Color("#8ec9a3"),Color("#83b8e4"),Color("#d49fc9"),Color("#a9a9a9")]
	func _ready() -> void:
		custom_minimum_size.y=230.0
		size_flags_horizontal=Control.SIZE_EXPAND_FILL
	func _draw() -> void:
		if series.is_empty():
			return
		var min_x: float = INF
		var max_x: float = -INF
		var min_y: float = INF
		var max_y: float = -INF
		for line in series:
			for pt in line:
				min_x=minf(min_x,pt.x)
				max_x=maxf(max_x,pt.x)
				min_y=minf(min_y,pt.y)
				max_y=maxf(max_y,pt.y)
		if not is_finite(min_x):
			return
		if max_y-min_y<0.01:
			max_y=min_y+1.0
		max_x=maxf(max_x,min_x+1.0)
		var area := Rect2(Vector2(62,12),Vector2(maxf(size.x-86,30),maxf(size.y-45,30)))
		var font: Font = ThemeDB.fallback_font
		for i in range(5):
			var y: float = area.position.y+area.size.y*float(i)/4.0
			draw_line(Vector2(area.position.x,y),Vector2(area.end.x,y),Color(LINE),1.0)
			draw_string(font,Vector2(4,y+4),"%.1f" % lerpf(max_y,min_y,float(i)/4.0),HORIZONTAL_ALIGNMENT_LEFT,-1,15,Color(MUTED))
		draw_string(font,Vector2(area.position.x,area.end.y+21),"%.1f мин" % (min_x/60.0),HORIZONTAL_ALIGNMENT_LEFT,-1,12)
		draw_string(font,Vector2(maxf(area.end.x-90,area.position.x),area.end.y+21),"%.1f мин" % (max_x/60.0),HORIZONTAL_ALIGNMENT_LEFT,-1,12)
		for j in range(series.size()):
			var coords := PackedVector2Array()
			for pt in series[j]:
				coords.append(Vector2(area.position.x+(pt.x-min_x)/(max_x-min_x)*area.size.x,area.end.y-(pt.y-min_y)/(max_y-min_y)*area.size.y))
			if coords.size()>1:
				draw_polyline(coords,colors[j%colors.size()],2.0,true)
			if not coords.is_empty():
				draw_circle(coords[-1],3.5,colors[j%colors.size()])
