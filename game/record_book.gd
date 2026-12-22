extends Control
const ClubUI=preload("res://club_ui.gd")
const UI=preload("res://ui_motion.gd")
const Physique=preload("res://anatomical_physique.gd")
const Balance = preload("res://training_balance.gd")
# A read-only view over the existing record dictionary. No separate save.
const NewTraining=preload("res://free_weights.gd")
const EXERCISES = ["Подтягивания", "Отжимания", "Выход на две силой", "Уголок в висе", "Передний вис", "Брусья", "Жим лёжа", "180°", "360°", "Вис", "Вис в группировке", "Продв. группировка", "Вис: одна нога", "Вис: ноги врозь", "Горизонт в группировке", "Горизонт", "Стойка на руках", "Выход через одну", "Выход с раскачкой", "Выход на одной руке", "Флажок", "Подтягивания в переднем висе","Приседания со штангой"]+NewTraining.NAMES
const GRIPS = ["Обычный хват", "Широкий хват", "Обратный хват"]
const Progress = preload("res://progression.gd")
const Catalog = preload("res://cosmetic_catalog.gd")
const OVERVIEW = 0
const RECORDS = 1
const ACHIEVEMENTS = 2
const HISTORY = 3
const RANKING = 4
const PAGE_SIZE = 12
const TAB_NAMES = ["Обзор","Рекорды","Достижения","История","Рейтинг"]
const MAIN_EXERCISES = [0,1,5,6,2,4,9,3,16,22]
const GROUP_NAMES = ["Основные","Тяга","Жим","Статика","Трюки","Все"]
const BOARD_LIMIT = 5
const BODY_MASS_RANK = -100
const EX_GROUPS = [[0,2,9,17,18,19,21],[1,5,6],[3,4,10,11,12,13,14,15,16,20],[7,8]]
const MUTED = "#c2cecc"
const GOLD = "#ffc276"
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

static func record_rows(records: Dictionary) -> Array:
	var unique := {}
	for key in records:
		var pieces := str(key).split(":")
		if pieces.size() < 2 or pieces.size() > 3 or not pieces[0].is_valid_int() or not pieces[1].is_valid_int():
			continue
		var ex := int(pieces[0])
		var half_kg := int(pieces[1])
		if ex < 0 or ex >= EXERCISES.size() or half_kg < 0:
			continue
		if float(half_kg) / 2.0 > Balance.max_weight(ex) or (ex in [6,22] and half_kg < 40):
			continue
		if pieces.size() == 3 and ex != 0:
			continue
		var grip_id := 0
		if ex == 0 and pieces.size() >= 3:
			if not pieces[2].is_valid_int():
				continue
			grip_id = int(pieces[2])
			if grip_id < 0 or grip_id >= GRIPS.size():
				continue
		var raw = records[key]
		if not (raw is float or raw is int):
			continue
		var value := float(raw)
		if not is_finite(value) or value <= 0.0:
			continue
		var normalized := "%d:%d:%d" % [ex, half_kg, grip_id]
		if not unique.has(normalized) or float(unique[normalized]["value"]) < value:
			unique[normalized] = {"ex": ex, "kg": float(half_kg) / 2.0, "grip": grip_id, "value": value}
	var result: Array = unique.values()
	result.sort_custom(func(a, b):
		if a["ex"] != b["ex"]:
			return a["ex"] < b["ex"]
		if a["grip"] != b["grip"]:
			return a["grip"] < b["grip"]
		return a["kg"] < b["kg"])
	return result

static func clean_details(raw: Variant) -> Dictionary:
	var result: Dictionary = {}
	if not raw is Dictionary:
		return result
	for key in raw:
		if not str(key).is_valid_int() or int(key)<0 or int(key)>=Balance.EXERCISE_COUNT or not raw[key] is Dictionary:
			continue
		var d: Dictionary = {}
		for field in ["reps","volume","relative","fastest","fastest_kg","hold","sets","quality","streak","best_streak","attempts"]:
			var v: Variant = raw[key].get(field)
			if (v is int or v is float) and is_finite(float(v)) and float(v)>=0.0 and float(v)<=1e9:
				d[field] = clampf(float(v),0.0,1.0) if field=="quality" else float(v)
		result[str(int(key))] = d
	return result

static func rank_records(people: Array, ex: int, kg: float, grip_id: int, by_weight: bool = false) -> Array:
	var ranked: Array = []
	for person in people:
		if not person is Dictionary or not person.get("records") is Dictionary:
			continue
		var best: float = -1.0
		for row in record_rows(person["records"]):
			if int(row["ex"])!=ex or int(row["grip"])!=grip_id:
				continue
			if by_weight:
				best = maxf(best,float(row["kg"]))
			elif is_equal_approx(float(row["kg"]),kg):
				best = maxf(best,float(row["value"]))
		if best>=0.0:
			ranked.append({"name":str(person.get("name","Спортсмен")),"value":best})
	ranked.sort_custom(func(a,b):
		if is_equal_approx(float(a["value"]),float(b["value"])):
			return str(a["name"])<str(b["name"])
		return float(a["value"])>float(b["value"]))
	return ranked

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

func text_label(parent: Node, value: String, size: int = 16, color: String = "#eef5fa") -> Label:
	var item := Label.new()
	item.text = value
	item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	item.add_theme_font_size_override("font_size",maxi(size,17))
	item.add_theme_color_override("font_color",Color(color))
	item.mouse_filter=Control.MOUSE_FILTER_IGNORE
	parent.add_child(item)
	return item

# Single-line cells must report an intrinsic width to HBoxContainer.
# Flexible names can shrink, values cannot collapse into letter columns.
func table_cell(parent: Node,value: String,font_size: int=16,width: float=0.0,expand: bool=false,color: String="#eef5fa") -> Label:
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
	line.custom_minimum_size.y=48
	line.add_theme_constant_override("separation",16)
	parent.add_child(line)
	return line

func action(parent: Node,title: String,callback: Callable,primary: bool=false) -> Button:
	var btn:=Button.new()
	btn.text=title
	btn.custom_minimum_size.y=44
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

func card(parent: Node,bg: String="#233337") -> VBoxContainer:
	var panel:=PanelContainer.new()
	panel.add_theme_stylebox_override("panel",style(bg,"#485d61",8,14))
	panel.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	parent.add_child(panel)
	return stack(panel)

func choice(parent: Node,items: Array,callback: Callable) -> OptionButton:
	var option:=OptionButton.new()
	option.fit_to_longest_item=false
	option.custom_minimum_size=Vector2(215,44)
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

func _ready() -> void:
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
	shell.add_theme_stylebox_override("panel",ClubUI.plate(ClubUI.BOARD,ClubUI.LINE,18,true))
	var content:=stack(shell,8)
	var top:=HBoxContainer.new()
	content.add_child(top)
	var heading:=stack(top,2)
	ClubUI.folio(heading,"02","ЛИЧНОЕ ДЕЛО")
	var book_title:=text_label(heading,"Дневник спортсмена",32)
	book_title.autowrap_mode=TextServer.AUTOWRAP_OFF
	book_title.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	var close:=action(top,"Закрыть  [J / Esc]",hide)
	close.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	var compact_names:Array=[]
	for title in TAB_NAMES:compact_names.append("Раздел: "+str(title))
	jump_to_page=choice(content,compact_names,select_page)
	jump_to_page.name="CompactPagePicker"
	jump_to_page.tooltip_text="Раздел дневника"
	jump_to_page.hide()
	open_spread=BoxContainer.new()
	open_spread.size_flags_vertical=Control.SIZE_EXPAND_FILL
	open_spread.add_theme_constant_override("separation",16)
	content.add_child(open_spread)
	index_rail=BoxContainer.new()
	index_rail.add_theme_constant_override("separation",6)
	open_spread.add_child(index_rail)
	for i in range(TAB_NAMES.size()):
		var btn:=action(index_rail,TAB_NAMES[i],select_page.bind(i))
		btn.custom_minimum_size.y=44
		btn.add_theme_font_size_override("font_size",19)
		tabs.append(btn)
	var leaf:=PanelContainer.new()
	leaf.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	leaf.size_flags_vertical=Control.SIZE_EXPAND_FILL
	leaf.add_theme_stylebox_override("panel",ClubUI.plate(ClubUI.INK,ClubUI.LINE,12))
	open_spread.add_child(leaf)
	var sheet:=stack(leaf,8)
	sheet.size_flags_vertical=Control.SIZE_EXPAND_FILL
	var page_heading:=VBoxContainer.new()
	sheet.add_child(page_heading)
	page_title=text_label(page_heading,"",23,GOLD)
	page_title.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	summary=text_label(page_heading,"",13,MUTED)
	summary.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	summary.custom_minimum_size.y=summary.get_theme_font("font").get_height(summary.get_theme_font_size("font_size"))
	summary.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	summary.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT
	summary.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	toolbar=HFlowContainer.new()
	toolbar.add_theme_constant_override("h_separation",8)
	toolbar.add_theme_constant_override("v_separation",6)
	sheet.add_child(toolbar)
	category=choice(toolbar,GROUP_NAMES,change_category)
	search=LineEdit.new()
	search.placeholder_text="Поиск упражнения…"
	search.clear_button_enabled=true
	search.custom_minimum_size=Vector2(250,44)
	search.add_theme_font_size_override("font_size",19)
	search.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	search.text_changed.connect(change_search)
	toolbar.add_child(search)
	goal_status=choice(toolbar,["Ближайшие цели","Выполненные","Все достижения"],change_status)
	filter=choice(toolbar,["Все упражнения"]+EXERCISES,func(_i: int): history_offset=0; ranking_offset=0; rebuild_loads())
	rank_exercise=choice(toolbar,[],func(_i: int): rebuild_loads())
	for ex in MAIN_EXERCISES:
		rank_exercise.add_item(EXERCISES[ex],ex)
	rank_exercise.add_item("Масса тела",BODY_MASS_RANK)
	rank_exercise.select(0)
	metric=choice(toolbar,["Повторы / секунды","Максимальный вес"],func(_i: int): ranking_offset=0; rebuild_loads())
	load_filter=choice(toolbar,[],func(_i: int): ranking_offset=0; render_rows())
	history_metric=choice(toolbar,["История рекордов","Масса тела","Сила мышц","Выносливость мышц","Сила хвата","Взрывная сила","Мастерство"],func(_i: int): history_offset=0; rebuild_loads())
	scroll=ScrollContainer.new()
	scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus=true
	sheet.add_child(scroll)
	list=stack(scroll,6)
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
		n.add_theme_font_size_override("font_size",roundi(int(n.get_meta("journal_font"))*f))
	if not n.has_meta("journal_min"):n.set_meta("journal_min",n.custom_minimum_size)
	n.custom_minimum_size=(Vector2(n.get_meta("journal_min"))*f).round()
	if n is BoxContainer:
		if not n.has_meta("journal_gap"):n.set_meta("journal_gap",n.get_theme_constant("separation"))
		n.add_theme_constant_override("separation",roundi(int(n.get_meta("journal_gap"))*f))
	for child in n.get_children():
		if child is Control:fit_metrics(child)

func resize_shell() -> void:
	if not is_inside_tree() or not is_instance_valid(shell):return
	var axes:=get_viewport().get_stretch_transform().get_scale()
	var px:=maxf(.25,minf(axes.x,axes.y))
	var new_scale:=clampf(.90/px,1.0,3.6)
	var changed:=not is_equal_approx(readable_scale,new_scale)
	readable_scale=new_scale
	var gap:=clampf(minf(size.x,size.y)*px*.02,6.0,24.0)/px
	var w:=minf(1500.0*new_scale,maxf(1.0,size.x-2.0*gap))
	var h:=minf(980.0*new_scale,maxf(1.0,size.y-2.0*gap))
	physical_width=w*px
	if is_instance_valid(index_rail):
		var wide:=physical_width>=1080
		var compact:=physical_width<830
		if changed:fit_metrics(shell)
		# The compact selector has all five pages; do not let an oversized
		# row of five tabs squeeze out the whole ranking/filter area.
		index_rail.visible=not compact
		jump_to_page.visible=compact
		if is_instance_valid(page_title):page_title.visible=not compact
		if jump_to_page.selected!=page:jump_to_page.select(page)
		open_spread.vertical=not wide
		index_rail.vertical=wide
		index_rail.custom_minimum_size.x=168*new_scale if wide else 0
		for tab in tabs:
			tab.alignment=HORIZONTAL_ALIGNMENT_LEFT if wide else HORIZONTAL_ALIGNMENT_CENTER
			tab.size_flags_horizontal=Control.SIZE_FILL if wide else Control.SIZE_EXPAND_FILL
		if is_instance_valid(overview_columns):overview_columns.vertical=physical_width<900
		if is_instance_valid(helper_line):helper_line.visible=size.y*px>=540
	shell.offset_left=-w*.5
	shell.offset_right=w*.5
	shell.offset_top=-h*.5
	shell.offset_bottom=h*.5

static func goal_rows(records: Dictionary) -> Array:
	var done: Dictionary=Progress.completed(records)
	var nodes: Dictionary={}
	for group in range(Progress.PATHS.size()):
		for node in Progress.PATHS[group][1]:
			var ready: bool=true
			for dep in node[5]:
				if not bool(done.get(dep,false)):
					ready=false
			nodes[node[0]]={"id":str(node[0]),"title":str(node[1]),"ex":int(node[2]),"kg":float(node[3]),"target":float(node[4]),"deps":node[5],"group":group,"done":bool(done.get(node[0],false)),"ready":ready,"best":Progress.best(records,int(node[2]),float(node[3]))}
	var result: Array=[]
	for id in Progress.PRIORITY:
		if nodes.has(id):
			result.append(nodes[id])
	return result

static func next_goals(all_goals: Array,limit: int=3) -> Array:
	var candidates: Array=[]
	for i in range(all_goals.size()):
		var entry: Dictionary=all_goals[i]
		if not entry.done and entry.ready:
			candidates.append({"entry":entry,"priority":i,"fraction":float(entry.best)/maxf(float(entry.target),0.001)})
	candidates.sort_custom(func(a,b):
		if is_equal_approx(float(a.fraction),float(b.fraction)):
			return int(a.priority)<int(b.priority)
		return float(a.fraction)>float(b.fraction))
	var result: Array=[]
	for candidate in candidates.slice(0,maxi(0,limit)):
		result.append(candidate.entry)
	return result

# Best displayed record is meaningful, not the greatest numerical value
# across incomparable weights. Bench shows heaviest clean set; bodyweight
# movements show reps/time with their actual load.
static func featured_row(exercise_rows: Array,ex: int) -> Dictionary:
	if exercise_rows.is_empty():
		return {}
	var best: Dictionary=exercise_rows[0]
	for row in exercise_rows:
		var prefer: bool=false
		if ex==6:
			prefer=float(row.kg)>float(best.kg) or (float(row.kg)==float(best.kg) and float(row.value)>float(best.value))
		elif float(row.kg)==0.0 and float(best.kg)>0.0:
			prefer=true
		elif (float(row.kg)==0.0)==(float(best.kg)==0.0):
			prefer=float(row.value)>float(best.value) or (float(row.value)==float(best.value) and float(row.kg)>float(best.kg))
		if prefer:
			best=row
	return best

func open_book(records: Dictionary,advanced: Dictionary={},people: Array=[],samples: Array=[],events: Array=[],profile: Dictionary={},initial_page: int=OVERVIEW) -> void:
	history=clean_history(samples,false)
	history_records=clean_history(events,true)
	rows=record_rows(records)
	by_ex.clear()
	for row in rows:
		var ex: int=int(row.ex)
		if not by_ex.has(ex):
			by_ex[ex]=[]
		by_ex[ex].append(row)
	details=clean_details(advanced)
	competitors=people
	compact_board=compact_rankings(people)
	goals=goal_rows(records)
	goal_titles.clear()
	completed_count=0
	for entry in goals:
		goal_titles[entry.id]=entry.title
		if entry.done:
			completed_count+=1
	var regions:Variant=profile.get("region_development",[])
	body_regions=regions.duplicate() if regions is Array and regions.size()==Physique.REGION_NAMES.size() else []
	show_regions=false
	body_kg=float(profile.get("mass",float(history[-1][1]) if not history.is_empty() else 0.0))
	stature=int(profile.get("height",0))
	training_seconds=float(profile.get("training",float(history[-1][0]) if not history.is_empty() else 0.0))
	record_group=0
	achievement_group=0
	status_filter=0
	detail_ex=-1
	expanded_goals.clear()
	search_query=""
	search.text=""
	filter.select(0)
	rank_exercise.select(0)
	history_metric.select(0)
	metric.select(0)
	load_options.clear()
	select_page(initial_page)
	show()
	UI.focus_if_open(self,jump_to_page if jump_to_page.visible else tabs[page])

func focus_search() -> void:
	if page!=RECORDS or detail_ex>=0:
		select_page(RECORDS)
	if search.is_visible_in_tree():
		search.grab_focus()

func select_page(value: int) -> void:
	var prior_page: int=page
	page=clampi(value,OVERVIEW,RANKING)
	jump_to_page.select(page)
	if page==HISTORY and prior_page!=HISTORY:
		filter.select(0)
	detail_ex=-1
	page_offset=0
	history_offset=0
	ranking_offset=0
	for i in range(tabs.size()):
		var active: bool=i==page
		tabs[i].theme_type_variation=&"DvorPrimary" if active else &""
	category.clear()
	var categories: Array=["Все","Тяга","Жим","Статика и трюки"] if page==ACHIEVEMENTS else GROUP_NAMES
	for title in categories:
		category.add_item(title)
	category.select(achievement_group if page==ACHIEVEMENTS else record_group)
	goal_status.select(status_filter)
	rebuild_loads()

func change_category(value: int) -> void:
	if page==ACHIEVEMENTS:
		achievement_group=value
	else:
		record_group=value
	page_offset=0
	render_rows()

func change_status(value: int) -> void:
	status_filter=value
	page_offset=0
	render_rows()

func change_search(value: String) -> void:
	search_query=value.strip_edges().to_lower()
	page_offset=0
	render_rows(false)

# Keep the leaderboard deliberately small: the original curated exercises,
# plus the separate body-mass ranking. Added-weight sets stay in the record
# book but do not create extra leaderboard categories.
static func compact_rankings(people: Array) -> Dictionary:
	var board: Dictionary={}
	var athletes: Array=[]
	for person in people:
		if not person is Dictionary:
			continue
		var athlete_name: String=str(person.get("name","Спортсмен"))
		var human: bool=bool(person.get("human",athlete_name=="Ты" or athlete_name.begins_with("Друг") or athlete_name.begins_with("Хозяин")))
		var raw_mass: Variant=person.get("mass",0.0)
		if raw_mass is int or raw_mass is float:
			var body_weight: float=float(raw_mass)
			if is_finite(body_weight) and body_weight>=35.0 and body_weight<=Balance.MAX_BODY_MASS:
				if not board.has(BODY_MASS_RANK):
					board[BODY_MASS_RANK]=[]
				board[BODY_MASS_RANK].append({"name":athlete_name,"value":body_weight,"human":human,"has_record":true})
		var best: Dictionary={}
		var records: Variant=person.get("records",{})
		if records is Dictionary:
			for row in record_rows(records):
				var ex: int=int(row["ex"])
				if ex not in MAIN_EXERCISES:
					continue
				if ex!=6 and (float(row["kg"])!=0.0 or int(row["grip"])!=0):
					continue
				var value: float=float(row["kg"]) if ex==6 else float(row["value"])
				if not best.has(ex) or value>float(best[ex]):
					best[ex]=value
		athletes.append({"name":athlete_name,"human":human,"best":best})
	for ex in MAIN_EXERCISES:
		board[ex]=[]
		for athlete in athletes:
			var best: Dictionary=athlete["best"]
			if best.has(ex):
				board[ex].append({"name":athlete["name"],"value":float(best[ex]),"human":athlete["human"],"has_record":true})
			elif athlete["human"]:
				board[ex].append({"name":athlete["name"],"value":-1.0,"human":true,"has_record":false})
	for ex in board:
		board[ex].sort_custom(func(a,b):
			var a_record: bool=bool(a.get("has_record",true))
			var b_record: bool=bool(b.get("has_record",true))
			if a_record!=b_record:
				return a_record
			if not a_record:
				return str(a["name"])<str(b["name"])
			if not is_equal_approx(float(a["value"]),float(b["value"])):
				return float(a["value"])>float(b["value"])
			return str(a["name"])<str(b["name"]))
	return board

func set_competitors(people: Array) -> void:
	competitors=people
	var updated: Dictionary=compact_rankings(people)
	if compact_board==updated:
		return
	compact_board=updated
	if visible and page==RANKING:
		rebuild_loads(false)

func rebuild_loads(reset_scroll: bool=true) -> void:
	var board: bool=page==RANKING
	category.visible=page==ACHIEVEMENTS or (page==RECORDS and detail_ex<0)
	search.visible=page==RECORDS and detail_ex<0
	goal_status.visible=page==ACHIEVEMENTS
	history_metric.visible=page==HISTORY
	filter.visible=page==HISTORY and history_metric.selected in [0,6]
	rank_exercise.visible=board
	metric.hide()
	load_filter.hide()
	toolbar.visible=page!=OVERVIEW and not (page==RECORDS and detail_ex>=0)
	if board:
		load_options.clear()
		load_filter.clear()
	render_rows(reset_scroll)

func render_rows(reset_scroll: bool=true) -> void:
	overview_columns=null
	var old_scroll: int=scroll.scroll_vertical
	for child in list.get_children():
		list.remove_child(child)
		child.queue_free()
	page_title.text=TAB_NAMES[page]
	match page:
		OVERVIEW: render_overview()
		RECORDS: render_records()
		ACHIEVEMENTS: render_achievements()
		HISTORY: render_history()
		RANKING: render_board()
	fit_metrics(list)
	if reset_scroll:
		scroll.scroll_vertical=0
		scroll.set_deferred("scroll_vertical",0)
	else:
		scroll.set_deferred("scroll_vertical",old_scroll)
	UI.wire_feedback(self)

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

func render_overview() -> void:
	summary.text="Тренировки и личный прогресс"
	var stats:=HBoxContainer.new()
	stats.add_theme_constant_override("separation",8)
	list.add_child(stats)
	stat(stats,"МАССА ТЕЛА","%.1f кг"%body_kg if body_kg>0.0 else "—","Рост: %d см"%stature if stature>0 else "")
	stat(stats,"ТРЕНИРОВКИ","%.1f ч"%(training_seconds/3600.0) if training_seconds>=3600.0 else "%.0f мин"%(training_seconds/60.0))
	stat(stats,"ДОСТИЖЕНИЯ","%d / %d"%[completed_count,goals.size()])
	var cols:=BoxContainer.new()
	overview_columns=cols;cols.vertical=physical_width<900
	cols.add_theme_constant_override("separation",12)
	list.add_child(cols)
	var left:=stack(cols,8)
	var right:=stack(cols,8)
	text_label(left,"Ближайшие цели",22)
	var upcoming: Array=next_goals(goals,3)
	for entry in upcoming:
		goal_card(left,entry,false)
	if upcoming.is_empty():
		text_label(left,"Все доступные цели выполнены.",16,MUTED)
	action(left,"Все достижения",select_page.bind(ACHIEVEMENTS))
	text_label(right,"Личные рекорды",22)
	var count: int=0
	for ex in MAIN_EXERCISES:
		if by_ex.has(ex) and count<3:
			record_line(right,ex,featured_row(by_ex[ex],ex))
			count+=1
	if count==0:
		var intro:=card(right)
		text_label(intro,"Пока нет рекордов",21)
		text_label(intro,"Заверши подход. Здесь появятся лучшие результаты по упражнениям.",18,MUTED)
	action(right,"Все рекорды",select_page.bind(RECORDS))
	if not body_regions.is_empty():
		var inspect:=action(right,"Скрыть развитие мышц" if show_regions else "Развитие мышц · 8 групп",toggle_regions)
		inspect.name="RegionDetail"
		if show_regions:
			var details_box:=card(right)
			for i in range(Physique.REGION_NAMES.size()):
				var row:=HBoxContainer.new();details_box.add_child(row)
				table_cell(row,Physique.REGION_NAMES[i],17,0,true)
				table_cell(row,"%.1f%%"%(100.0*float(body_regions[i])/Balance.MAX_GROWTH),17,100)
	if not history_records.is_empty():
		var last: Array=history_records[-1]
		var ex: int=int(last[1])
		text_label(list,"Последний рекорд · "+EXERCISES[ex]+" — "+value_caption(ex,float(last[4])),15,GOLD)

func toggle_regions()->void:
	show_regions=not show_regions
	render_rows(false)
	var toggle:=list.find_child("RegionDetail",true,false) as Button
	if is_instance_valid(toggle):toggle.grab_focus()

func record_line(parent: Node,ex: int,best: Dictionary) -> void:
	# The entire row is a real focusable button, not only a tiny arrow.
	var btn:=action(parent,"",open_exercise.bind(ex))
	btn.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	btn.custom_minimum_size.y=69
	btn.tooltip_text=EXERCISES[ex]+" · открыть подробности"
	btn.add_theme_stylebox_override("normal",style("#233337","#485d61",7,8))
	var line:=HBoxContainer.new()
	line.mouse_filter=Control.MOUSE_FILTER_IGNORE
	btn.add_child(line)
	line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	line.offset_left=12
	line.offset_right=-12
	line.offset_top=5
	line.offset_bottom=-5
	var left:=stack(line,0)
	left.mouse_filter=Control.MOUSE_FILTER_IGNORE
	left.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	var title:=text_label(left,EXERCISES[ex],19)
	title.autowrap_mode=TextServer.AUTOWRAP_OFF
	title.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	var subtitle: Label
	if not best.is_empty():
		subtitle=text_label(left,value_caption(ex,float(best.value)) if ex==6 else load_caption(ex,float(best.kg),int(best.grip)),12,MUTED)
	else:
		subtitle=text_label(left,"Подробная статистика",12,MUTED)
	subtitle.autowrap_mode=TextServer.AUTOWRAP_OFF
	subtitle.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	var value: String="—"
	if not best.is_empty():
		value="%.1f кг"%float(best.kg) if ex==6 else value_caption(ex,float(best.value))
	table_cell(line,value,22,125.0)
	var arrow:=text_label(line,"›",24,MUTED)
	arrow.autowrap_mode=TextServer.AUTOWRAP_OFF
	arrow.custom_minimum_size.x=18
	arrow.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	arrow.vertical_alignment=VERTICAL_ALIGNMENT_CENTER

func open_exercise(ex: int) -> void:
	if page!=RECORDS:
		select_page(RECORDS)
	detail_ex=ex
	page_offset=0
	rebuild_loads()

func render_records() -> void:
	if detail_ex>=0:
		render_exercise()
		return
	summary.text="Лучший результат на упражнение"
	var visible_ex: Array=[]
	for ex in range(EXERCISES.size()):
		if not by_ex.has(ex):
			continue
		if record_group==0 and search_query.is_empty() and ex not in MAIN_EXERCISES:
			continue
		if record_group>0 and record_group<=EX_GROUPS.size() and ex not in EX_GROUPS[record_group-1]:
			continue
		if not search_query.is_empty() and not EXERCISES[ex].to_lower().contains(search_query):
			continue
		visible_ex.append(ex)
	if visible_ex.is_empty():
		empty_state("Пока нет результатов" if by_ex.is_empty() else "Нет результатов в этой категории","Выбери «Все» или выполни чистый подход.")
		return
	for ex in visible_ex:
		record_line(list,ex,featured_row(by_ex.get(ex,[]),ex))

func render_exercise() -> void:
	var ex: int=detail_ex
	page_title.text=EXERCISES[ex]
	summary.text="Личный рекорд"
	action(list,"‹ Все упражнения",select_page.bind(RECORDS))
	var exercise_rows: Array=by_ex.get(ex,[])
	var best: Dictionary=featured_row(exercise_rows,ex)
	if best.is_empty():
		empty_state("Пока нет рекорда","Выполни чистый подход.")
		return
	var headline:=HBoxContainer.new()
	list.add_child(headline)
	var best_value: String="%.1f кг"%float(best.kg) if ex==6 else value_caption(ex,float(best.value))
	stat(headline,"ЛУЧШИЙ РЕЗУЛЬТАТ",best_value,value_caption(ex,float(best.value)) if ex==6 else load_caption(ex,float(best.kg),int(best.grip)))
	if exercise_rows.size()<=1:
		return
	section("Результаты по весам и хватам")
	var table:=card(list)
	var begin: int=clampi(page_offset,0,maxi(0,exercise_rows.size()-1))
	for row in exercise_rows.slice(begin,begin+PAGE_SIZE):
		var line:=table_row(table)
		table_cell(line,load_caption(ex,float(row.kg),int(row.grip)),15,0.0,true)
		table_cell(line,value_caption(ex,float(row.value)),17,156.0)
		if row!=exercise_rows[mini(begin+PAGE_SIZE,exercise_rows.size())-1]:
			table.add_child(HSeparator.new())
	pager(exercise_rows.size(),begin,func(value: int): page_offset=value; render_rows())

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
	progress.add_theme_stylebox_override("background",style("#314655","#314655",4,0))
	progress.add_theme_stylebox_override("fill",style(GOLD if done else "#7ecaff",GOLD if done else "#7ecaff",4,0))
	parent.add_child(progress)

func reward_names(id: String) -> Array:
	var result: Array=[]
	for group in range(Catalog.REQUIREMENTS.size()):
		for item in range(Catalog.REQUIREMENTS[group].size()):
			if str(Catalog.REQUIREMENTS[group][item])==id:
				result.append(Catalog.ITEMS[group][item])
	return result

func toggle_goal(id: String) -> void:
	expanded_goals[id]=not bool(expanded_goals.get(id,false))
	render_rows(false)

func goal_card(parent: Node,entry: Dictionary,expandable: bool=true) -> void:
	var v:=card(parent)
	var line:=HBoxContainer.new()
	v.add_child(line)
	var left:=stack(line,2)
	text_label(left,("✓  " if entry.done else "")+str(entry.title),20,GOLD if entry.done else "#eef5fa")
	var unit: String="с" if int(entry.ex) in Balance.STATICS or int(entry.ex)==9 else "повт."
	var current: float=minf(float(entry.best),float(entry.target))
	var progress_text: String=("%.1f / %.1f с"%[current,float(entry.target)]) if unit=="с" else ("%d / %d повт."%[int(current),int(entry.target)])
	text_label(left,progress_text,12,MUTED)
	if expandable:
		action(line,"−" if bool(expanded_goals.get(entry.id,false)) else "+",toggle_goal.bind(str(entry.id))).custom_minimum_size.x=36
	progress_bar(v,current,float(entry.target),bool(entry.done))
	if expandable and bool(expanded_goals.get(entry.id,false)):
		var preparation: PackedStringArray=[]
		for dep in entry.deps:
			preparation.append(str(goal_titles.get(dep,dep)))
		if not preparation.is_empty():
			text_label(v,"Подготовка: "+", ".join(preparation),13,MUTED)
		var rewards: Array=reward_names(entry.id)
		if not rewards.is_empty():
			text_label(v,"Награда: "+", ".join(PackedStringArray(rewards)),13,GOLD if entry.done else MUTED)
		text_label(v,"Выполнено" if entry.done else ("Можно выполнить сейчас" if entry.ready else "Подготовка рекомендуется, но не обязательна"),13,MUTED)

func render_achievements() -> void:
	summary.text="%d из %d выполнено · цели засчитываются автоматически"%[completed_count,goals.size()]
	var stats:=HBoxContainer.new()
	list.add_child(stats)
	for group in range(Progress.PATHS.size()):
		var count: int=0
		for entry in goals:
			if int(entry.group)==group and entry.done:
				count+=1
		var v:=card(stats)
		text_label(v,str(Progress.PATHS[group][0]),14,MUTED)
		text_label(v,"%d / %d"%[count,Progress.PATHS[group][1].size()],20)
		progress_bar(v,float(count),float(Progress.PATHS[group][1].size()))
	var visible_goals: Array=[]
	var ordered: Array=next_goals(goals,goals.size()) if status_filter==0 else goals
	for entry in ordered:
		if achievement_group>0 and int(entry.group)!=achievement_group-1:
			continue
		if status_filter==0 and (entry.done or not entry.ready):
			continue
		if status_filter==1 and not entry.done:
			continue
		visible_goals.append(entry)
	if visible_goals.is_empty():
		empty_state("Здесь пока пусто","Выбери другую категорию или посмотри все достижения.")
		return
	var start: int=clampi(page_offset,0,maxi(0,visible_goals.size()-1))
	for entry in visible_goals.slice(start,start+PAGE_SIZE):
		goal_card(list,entry)
	pager(visible_goals.size(),start,func(value: int): page_offset=value; render_rows())

func detail_card(title: String,description: String) -> void:
	var v:=card(list)
	var line:=table_row(v)
	table_cell(line,title,16,0.0,true)
	table_cell(line,description,15,230.0,false,MUTED)

func render_board() -> void:
	var ex: int=rank_exercise.get_selected_id()
	var body_mass_board: bool=ex==BODY_MASS_RANK
	var ranked: Array=compact_board.get(ex,[])
	var result_count: int=0
	for row in ranked:
		if bool(row.get("has_record",true)):
			result_count+=1
	summary.text="Топ-%d · %d участников"%[BOARD_LIMIT,result_count]
	var rule: String="Масса тела · текущий вес профиля" if body_mass_board else ("Максимальный вес штанги" if ex==6 else "Свой вес · обычный хват")
	text_label(list,rule,14,MUTED)
	if ranked.is_empty():
		empty_state("Пока нет результатов","Здесь появятся рекорды игроков и NPC.")
		return
	var table:=card(list)
	var header:=table_row(table)
	header.custom_minimum_size.y=30
	var place_header:=table_cell(header,"№",13,48.0,false,MUTED)
	place_header.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	table_cell(header,"Спортсмен",13,0.0,true,MUTED)
	table_cell(header,"Результат",13,156.0,false,MUTED)
	table.add_child(HSeparator.new())
	var actual_index: int=0
	var place: int=0
	var last: float=-1.0
	var displayed: int=0
	for i in range(ranked.size()):
		var row: Dictionary=ranked[i]
		var has_record: bool=bool(row.get("has_record",true))
		var value: float=float(row.get("value",-1.0))
		var athlete_name: String=str(row.get("name","Спортсмен"))
		var mine: bool=athlete_name=="Ты"
		var pinned: bool=bool(row.get("human",mine))
		if has_record:
			actual_index+=1
			if actual_index==1 or not is_equal_approx(last,value):
				place=actual_index
			last=value
			if actual_index>BOARD_LIMIT and not pinned:
				continue
		elif not pinned:
			continue
		if displayed>0:
			table.add_child(HSeparator.new())
		displayed+=1
		var line:=table_row(table)
		line.name="RankingRow%d"%i
		var rank_text: String="%02d"%place if has_record else "—"
		var rank:=table_cell(line,rank_text,15,48.0,false,MUTED)
		rank.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		table_cell(line,athlete_name,19,0.0,true,GOLD if mine else ("#92d3ff" if pinned else "#eef5fa"))
		var result_text: String="Нет рекорда"
		if has_record:
			result_text="%.1f кг"%value if body_mass_board or ex==6 else value_caption(ex,value)
		var result:=table_cell(line,result_text,20,156.0)
		result.name="RankingValue"

# Compact numeric rows prevent unbounded save growth and reject malformed history.
static func clean_history(raw: Variant, events: bool) -> Array:
	var result: Array = []
	if not raw is Array:
		return result
	var limit: int = 300 if events else 180
	var width: int = 5 if events else 16+Balance.EXERCISE_COUNT
	for item in raw.slice(maxi(0,raw.size()-limit)):
		if not item is Array:
			continue
		if not events and item.size() in [38,39] and item.size()<width:
			item=item.duplicate()
			while item.size()<width:item.append(0.0)
		if item.size()!=width:
			continue
		var valid: bool = true
		for value in item:
			if not (value is int or value is float) or not is_finite(float(value)) or float(value)<0.0 or float(value)>1e9:
				valid=false
				break
		if not valid:
			continue
		if events and (int(item[1])<0 or int(item[1])>=Balance.EXERCISE_COUNT or float(item[2])>Balance.max_weight(int(item[1])) or int(item[3])>2):
			continue
		result.append(item.duplicate())
	result.sort_custom(func(a,b): return float(a[0])<float(b[0]))
	return result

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
			draw_line(Vector2(area.position.x,y),Vector2(area.end.x,y),Color("#485d61"),1.0)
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

func render_history() -> void:
	var metric_id: int = 6 if history_metric.selected==0 else history_metric.selected-1
	var ex: int = filter.selected-1
	summary.text="История тренировок · время в минутах"
	if metric_id==6:
		summary.text="Последние личные рекорды · сначала новые"
		var recent: Array = history_records.duplicate()
		recent.reverse()
		var count: int = 0
		for row in recent:
			var id: int = int(row[1])
			if ex>=0 and ex!=id:
				continue
			var unit: String = "%.1f с" % float(row[4]) if id==9 or id in Balance.STATICS else "%d повт." % roundi(float(row[4]))
			var variant:String=" · "+load_caption(id,float(row[2]),int(row[3]))
			if count>=history_offset and count<history_offset+PAGE_SIZE:
				detail_card(EXERCISES[id]+variant,"%.1f мин · %s" % [float(row[0])/60.0,unit])
			count+=1
		pager(count,history_offset,func(value: int): history_offset=value; render_rows())
		if count==0:
			text_label(list,"Новых рекордов пока нет.",18,MUTED)
		return
	if history.is_empty():
		text_label(list,"История начнёт собираться после тренировки.",18,MUTED)
		return
	var columns: Array = []
	var labels: Array = []
	match metric_id:
		0: columns=[1]; labels=["Масса тела, кг"]
		1: columns=[4,5,6,7,8,9]; labels=["Спина","Грудь","Плечи","Сгибатели","Трицепсы","Кор"]
		2: columns=[10,11,12,13,14,15]; labels=["Спина","Грудь","Плечи","Сгибатели","Трицепсы","Кор"]
		3: columns=[2]; labels=["Хват"]
		4: columns=[3]; labels=["Взрывная сила"]
		5:
			if ex<0:
				text_label(list,"Выбери упражнение, чтобы увидеть его мастерство.",18,MUTED)
				return
			columns=[16+ex]
			labels=[EXERCISES[ex]+" · мастерство %"]
	var plot := HistoryPlot.new()
	for column in columns:
		var line: Array = []
		for row in history:
			line.append(Vector2(float(row[0]),float(row[column])))
		plot.series.append(line)
	list.add_child(plot)
	for i in range(columns.size()):
		var first: float = float(history[0][columns[i]])
		var latest: float = float(history[-1][columns[i]])
		var label_item := text_label(list,"%s: %.2f → %.2f (%+.2f)" % [str(labels[i]),first,latest,latest-first],14)
		label_item.modulate=plot.colors[i%plot.colors.size()]
	if history.size()==1:
		text_label(list,"Пока одна точка. Продолжай тренировку, чтобы увидеть изменения.",17,MUTED)
