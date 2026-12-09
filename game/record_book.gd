extends Control
const UI=preload("res://ui_motion.gd")
const Balance = preload("res://training_balance.gd")
# A read-only view over the existing record dictionary. No separate save.
const EXERCISES = ["Подтягивания", "Отжимания", "Выход на две силой", "Уголок в висе", "Передний вис", "Брусья", "Жим лёжа", "180°", "360°", "Вис", "Вис в группировке", "Продв. группировка", "Вис: одна нога", "Вис: ноги врозь", "Горизонт в группировке", "Горизонт", "Стойка на руках", "Выход через одну", "Выход с раскачкой", "Выход на одной руке", "Флажок", "Подтягивания в переднем висе"]
const GRIPS = ["Обычный хват", "Широкий хват", "Обратный хват"]
const Progress = preload("res://progression.gd")
const Catalog = preload("res://cosmetic_catalog.gd")
const OVERVIEW = 0
const RECORDS = 1
const ACHIEVEMENTS = 2
const HISTORY = 3
const RANKING = 4
const STATISTICS = 5
const PAGE_SIZE = 12
const TAB_NAMES = ["Обзор","Рекорды","Достижения","История","Рейтинг","Статистика"]
const MUSCLES = ["Спина","Грудь","Плечи","Бицепс","Трицепс","Кор"]
const MAIN_EXERCISES = [0,1,5,6,2,4,9,3,16]
const GROUP_NAMES = ["Основные","Тяга","Жим","Статика","Трюки","Все"]
const BOARD_LIMIT = 5
const BODY_MASS_RANK = -100
const EX_GROUPS = [[0,2,9,17,18,19,21],[1,5,6],[3,4,10,11,12,13,14,15,16,20],[7,8]]
const MUTED = "#a3a3a3"
const GOLD = "#eeeeee"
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
var stature: int = 0
var training_seconds: float = 0.0
var athlete_profile: Dictionary = {}
var fight_profile: Dictionary = {}
var page: int = OVERVIEW
var tabs: Array[Button] = []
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
		if float(half_kg) / 2.0 > Balance.max_weight(ex) or (ex == 6 and half_kg < 40):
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

func text_label(parent: Node, value: String, size: int = 16, color: String = "#f4f4f4") -> Label:
	var item := Label.new()
	item.text = value
	item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	item.add_theme_font_size_override("font_size",size)
	item.add_theme_color_override("font_color",Color(color))
	item.mouse_filter=Control.MOUSE_FILTER_IGNORE
	parent.add_child(item)
	return item

# Single-line cells must report an intrinsic width to HBoxContainer.
# Flexible names can shrink, values cannot collapse into letter columns.
func table_cell(parent: Node,value: String,font_size: int=16,width: float=0.0,expand: bool=false,color: String="#f4f4f4") -> Label:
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
	line.add_theme_constant_override("separation",16)
	parent.add_child(line)
	return line

func action(parent: Node,title: String,callback: Callable,primary: bool=false) -> Button:
	var btn:=Button.new()
	btn.text=title
	btn.custom_minimum_size.y=36
	btn.add_theme_stylebox_override("normal",style("#eeeeee" if primary else "#202020","#eeeeee" if primary else "#373737",7,8))
	btn.add_theme_stylebox_override("hover",style("#dddddd" if primary else "#303030","#858585",7,8))
	btn.add_theme_stylebox_override("pressed",style("#bcbcbc","#bbbbbb",7,8))
	btn.add_theme_stylebox_override("focus",style("#24242400","#aaaaaa",7,8))
	btn.add_theme_color_override("font_color",Color("#111111" if primary else "#f0f0f0"))
	btn.add_theme_color_override("font_hover_color",Color("#111111" if primary else "#ffffff"))
	btn.add_theme_color_override("font_pressed_color",Color("#111111"))
	btn.add_theme_color_override("font_focus_color",Color("#111111" if primary else "#f0f0f0"))
	btn.pressed.connect(callback)
	parent.add_child(btn)
	return btn

func stack(parent: Node,spacing: int=6) -> VBoxContainer:
	var v:=VBoxContainer.new()
	v.add_theme_constant_override("separation",spacing)
	v.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	parent.add_child(v)
	return v

func card(parent: Node,bg: String="#181818") -> VBoxContainer:
	var panel:=PanelContainer.new()
	panel.add_theme_stylebox_override("panel",style(bg,"#2c2c2c",8,8))
	panel.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	parent.add_child(panel)
	return stack(panel)

func choice(parent: Node,items: Array,callback: Callable) -> OptionButton:
	var option:=OptionButton.new()
	option.fit_to_longest_item=false
	option.custom_minimum_size=Vector2(185,36)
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
	shell.add_theme_stylebox_override("panel",style("#101010","#303030",12,16))
	var content:=stack(shell,8)
	var top:=HBoxContainer.new()
	content.add_child(top)
	var heading:=stack(top,2)
	var book_title:=text_label(heading,"ДНЕВНИК СПОРТСМЕНА",25)
	book_title.autowrap_mode=TextServer.AUTOWRAP_OFF
	book_title.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	var close:=action(top,"Закрыть  [J / Esc]",hide)
	close.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	var nav:=HBoxContainer.new()
	nav.add_theme_constant_override("separation",5)
	content.add_child(nav)
	for i in range(TAB_NAMES.size()):
		var btn:=action(nav,TAB_NAMES[i],select_page.bind(i))
		btn.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size.y=38
		tabs.append(btn)
	var divider:=HSeparator.new()
	content.add_child(divider)
	var page_heading:=HBoxContainer.new()
	content.add_child(page_heading)
	page_title=text_label(page_heading,"",21)
	page_title.autowrap_mode=TextServer.AUTOWRAP_OFF
	summary=text_label(page_heading,"",13,MUTED)
	summary.autowrap_mode=TextServer.AUTOWRAP_OFF
	summary.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	summary.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	summary.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	summary.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	toolbar=HFlowContainer.new()
	toolbar.add_theme_constant_override("h_separation",8)
	toolbar.add_theme_constant_override("v_separation",6)
	content.add_child(toolbar)
	category=choice(toolbar,GROUP_NAMES,change_category)
	search=LineEdit.new()
	search.placeholder_text="Поиск упражнения…"
	search.clear_button_enabled=true
	search.custom_minimum_size=Vector2(190,36)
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
	content.add_child(scroll)
	list=stack(scroll,6)
	text_label(content,"Tab — навигация   ·   Ctrl+F — поиск   ·   Esc — закрыть",12,"#858585")
	hide()
	UI.attach(self)

func resize_shell() -> void:
	if not is_instance_valid(shell):
		return
	# Full HD is a roomy canvas, not a reason to stretch a five-row table
	# across the entire monitor. At small sizes keep the viewport margins.
	var w: float=minf(1360.0,maxf(0.0,size.x-68.0))
	var h: float=minf(920.0,maxf(0.0,size.y-44.0))
	shell.offset_left=-w*0.5
	shell.offset_right=w*0.5
	shell.offset_top=-h*0.5
	shell.offset_bottom=h*0.5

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
	athlete_profile=profile.duplicate(true)
	var raw_fight: Variant=profile.get("fight",{})
	fight_profile=raw_fight.duplicate(true) if raw_fight is Dictionary else {}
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
	UI.focus_if_open(self,tabs[page])

func focus_search() -> void:
	if page!=RECORDS or detail_ex>=0:
		select_page(RECORDS)
	if search.is_visible_in_tree():
		search.grab_focus()

func select_page(value: int) -> void:
	var prior_page: int=page
	page=clampi(value,OVERVIEW,STATISTICS)
	if page==HISTORY and prior_page!=HISTORY:
		filter.select(0)
	detail_ex=-1
	page_offset=0
	history_offset=0
	ranking_offset=0
	for i in range(tabs.size()):
		var active: bool=i==page
		tabs[i].add_theme_stylebox_override("normal",style("#eeeeee" if active else "#202020","#eeeeee" if active else "#303030",7,8))
		tabs[i].add_theme_stylebox_override("hover",style("#dddddd" if active else "#303030","#888888",7,8))
		tabs[i].add_theme_color_override("font_color",Color("#151515" if active else "#dddddd"))
		tabs[i].add_theme_color_override("font_hover_color",Color("#151515" if active else "#ffffff"))
		tabs[i].add_theme_color_override("font_focus_color",Color("#151515" if active else "#dddddd"))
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
	toolbar.visible=page!=OVERVIEW and page!=STATISTICS and not (page==RECORDS and detail_ex>=0)
	if board:
		load_options.clear()
		load_filter.clear()
	render_rows(reset_scroll)

func render_rows(reset_scroll: bool=true) -> void:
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
		STATISTICS: render_statistics()
	if reset_scroll:
		scroll.scroll_vertical=0
		scroll.set_deferred("scroll_vertical",0)
	else:
		scroll.set_deferred("scroll_vertical",old_scroll)
	UI.wire_feedback(self)

func value_caption(ex: int,value: float) -> String:
	return "%.1f с"%value if ex in Balance.STATICS or ex==9 else "%d повт."%roundi(value)

func load_caption(ex: int,kg: float,grip_id: int,include_grip: bool=true) -> String:
	var title: String="%.1f кг"%kg if ex==6 else ("Свой вес" if kg==0.0 else "+%.1f кг"%kg)
	if ex==0 and include_grip:
		title+=" · "+GRIPS[grip_id]
	return title

func stat(parent: Node,title: String,value: String,subtitle: String="",tooltip: String="") -> void:
	var v:=card(parent)
	if not tooltip.is_empty():
		v.tooltip_text=tooltip
	text_label(v,title,13,MUTED)
	text_label(v,value,26)
	if not subtitle.is_empty():
		text_label(v,subtitle,12,MUTED)

static func metric_number(data: Dictionary,key: String) -> float:
	var value: Variant=data.get(key,0.0)
	if (value is int or value is float) and is_finite(float(value)):
		return maxf(0.0,float(value))
	return 0.0

static func metric_array(raw: Variant,index: int,fallback: float=0.0) -> float:
	if raw is Array and index>=0 and index<raw.size():
		var value: Variant=raw[index]
		if (value is int or value is float) and is_finite(float(value)):
			return maxf(0.0,float(value))
	return fallback

static func combat_metrics(fight: Dictionary) -> Dictionary:
	var raw: Variant=fight.get("career_stats",{})
	var career: Dictionary=raw if raw is Dictionary else {}
	var bouts: float=metric_number(career,"bouts")
	var wins: float=metric_number(career,"wins")
	var losses: float=metric_number(career,"losses")
	var draws: float=metric_number(career,"draws")
	var damage: float=metric_number(career,"damage")
	var received: float=metric_number(career,"received")
	var attempts: float=metric_number(career,"attempts")
	var clean: float=metric_number(career,"clean")
	var blocks: float=metric_number(career,"blocks")
	var attempts_against: float=metric_number(career,"attempts_against")
	var spent: float=metric_number(career,"spent")
	var ko_wins: float=metric_number(career,"ko_wins")
	var ko_losses: float=metric_number(career,"ko_losses")
	var total: float=wins+losses+draws
	var ko_ratio: float=ko_wins/ko_losses if ko_losses>0.0 else (-1.0 if ko_wins>0.0 else 0.0)
	return {
		"bouts":bouts,"wins":wins,"losses":losses,"draws":draws,
		"damage":damage,"received":received,"attempts":attempts,"clean":clean,
		"blocks":blocks,"attempts_against":attempts_against,"spent":spent,
		"knockdowns":metric_number(career,"knockdowns"),
		"knockdowns_received":metric_number(career,"knockdowns_received"),
		"ko_wins":ko_wins,"ko_losses":ko_losses,"ko_ratio":ko_ratio,
		"dodges":metric_number(career,"dodges"),
		"ground_hits":metric_number(career,"ground_hits"),
		"seconds":metric_number(career,"seconds"),
		"adr":damage/bouts if bouts>0.0 else 0.0,
		"win_rate":wins/total*100.0 if total>0.0 else 0.0,
		"accuracy":clean/attempts*100.0 if attempts>0.0 else 0.0,
		"block_rate":blocks/attempts_against*100.0 if attempts_against>0.0 else 0.0,
		"energy_efficiency":damage/spent if spent>0.0 else 0.0,
		"avg_seconds":metric_number(career,"seconds")/bouts if bouts>0.0 else 0.0
	}

func metric_row() -> HBoxContainer:
	var row:=HBoxContainer.new()
	row.add_theme_constant_override("separation",8)
	row.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	list.add_child(row)
	return row

func render_statistics() -> void:
	var metrics: Dictionary=combat_metrics(fight_profile)
	var bouts: int=int(metrics.get("bouts",0.0))
	var wins: int=int(metrics.get("wins",0.0))
	var losses: int=int(metrics.get("losses",0.0))
	var draws: int=int(metrics.get("draws",0.0))
	summary.text="%d завершённых боёв · один раунд = 90 секунд" % bouts

	section("БОЕВАЯ КАРЬЕРА","Все завершённые спарринги и официальные поединки. Выходы из боя не входят в ADR и точность.")
	var row:=metric_row()
	stat(row,"БОИ",str(bouts),"%d побед · %d поражений · %d ничьих" % [wins,losses,draws])
	stat(row,"WIN RATE","%.1f%%" % float(metrics.win_rate) if bouts>0 else "—","Доля побед во всех завершённых боях","Победы / победы, поражения и ничьи.")
	stat(row,"ADR","%.1f" % float(metrics.adr) if bouts>0 else "—","Средний фактический урон за бой","ADR = нанесённый урон по HP / число завершённых боёв. В текущем режиме один бой — один раунд на 90 секунд.")
	var ko_wins: int=int(metrics.ko_wins)
	var ko_losses: int=int(metrics.ko_losses)
	var kd_ratio_text: String="∞" if float(metrics.ko_ratio)<0.0 else ("—" if ko_wins==0 and ko_losses==0 else "%.2f" % float(metrics.ko_ratio))
	stat(row,"K/D",kd_ratio_text,"KO %d / %d" % [ko_wins,ko_losses],"Победы нокаутом / поражения нокаутом. ∞ означает, что поражений нокаутом пока нет.")

	row=metric_row()
	stat(row,"УРОН НАНЕСЁН","%.0f" % float(metrics.damage),"Суммарный урон по соперникам")
	stat(row,"УРОН ПОЛУЧЕН","%.0f" % float(metrics.received),"Суммарная потеря HP")
	stat(row,"ТОЧНОСТЬ","%.1f%%" % float(metrics.accuracy) if float(metrics.attempts)>0.0 else "—","%.0f чистых попаданий / %.0f атак" % [float(metrics.clean),float(metrics.attempts)],"Чистые попадания / попытки быстрых и тяжёлых ударов. Добивания учитываются отдельно.")
	stat(row,"БЛОКИ","%.1f%%" % float(metrics.block_rate) if float(metrics.attempts_against)>0.0 else "—","%.0f успешных блоков" % float(metrics.blocks),"Успешные блоки / атаки соперника.")

	row=metric_row()
	stat(row,"KD","%.0f : %.0f" % [float(metrics.knockdowns),float(metrics.knockdowns_received)],"Нокдауны: нанесено / получено","Первое число — сколько раз ты отправил соперника на настил; второе — сколько раз уронили тебя.")
	stat(row,"УКЛОНЕНИЯ","%.0f" % float(metrics.dodges),"Использовано действий уклонения")
	stat(row,"УРОН / ЭНЕРГИЯ","%.2f" % float(metrics.energy_efficiency) if float(metrics.spent)>0.0 else "—","Урон на единицу потраченной выносливости")
	stat(row,"СРЕДНЯЯ ДЛИТЕЛЬНОСТЬ","%.1f с" % float(metrics.avg_seconds) if bouts>0 else "—","Время активного боя")

	section("ОФИЦИАЛЬНАЯ ЛИГА","Только рейтинговые бои и турнир влияют на ELO; обычный спарринг не меняет рейтинг.")
	row=metric_row()
	var elo: int=int(fight_profile.get("rating",1000))
	var peak_elo: int=int(fight_profile.get("peak",elo))
	var official_wins: int=int(fight_profile.get("wins",0))
	var official_losses: int=int(fight_profile.get("losses",0))
	var official_draws: int=int(fight_profile.get("draws",0))
	stat(row,"ELO",str(elo),"Пиковый рейтинг: %d" % peak_elo)
	stat(row,"РЕКОРД", "%d–%d–%d" % [official_wins,official_losses,official_draws],"Победы – поражения – ничьи")
	stat(row,"СЕРИЯ",str(int(fight_profile.get("streak",0))),"Лучшая: %d" % int(fight_profile.get("best_streak",0)))
	stat(row,"КУБКИ",str(int(fight_profile.get("cups",0))),"Финалы: %d" % int(fight_profile.get("finals",0)))

	section("БОЕВЫЕ НАВЫКИ","Опыт растёт за чистые попадания, успешные блоки и грамотное распределение сил.")
	var skill_row:=metric_row()
	var skill_names: Array=["АТАКА","ЗАЩИТА","РАСПРЕДЕЛЕНИЕ СИЛ"]
	var raw_skills: Variant=fight_profile.get("skills",[])
	for i in range(3):
		var skill_card:=card(skill_row)
		var skill_value: float=clampf(metric_array(raw_skills,i),0.0,100.0)
		text_label(skill_card,str(skill_names[i]),13,MUTED)
		text_label(skill_card,"%.0f / 100" % skill_value,22)
		progress_bar(skill_card,skill_value,100.0)

	section("ФИЗИЧЕСКАЯ ФОРМА","Текущие характеристики персонажа; усталость снижает боевую эффективность.")
	row=metric_row()
	stat(row,"МАССА ТЕЛА","%.1f кг" % body_kg if body_kg>0.0 else "—","Рост: %d см" % stature if stature>0 else "")
	stat(row,"ТРЕНИРОВКА","%.1f ч" % (training_seconds/3600.0),"Общее время занятий")
	stat(row,"ХВАТ","%.1f" % metric_number(athlete_profile,"grip"),"Выносливость %.1f · усталость %.0f%%" % [metric_number(athlete_profile,"grip_endurance"),metric_number(athlete_profile,"grip_fatigue")])
	stat(row,"ВЗРЫВНАЯ СИЛА","%.1f" % metric_number(athlete_profile,"power"),"Усталость %.0f%%" % metric_number(athlete_profile,"power_fatigue"))

	var raw_mastery: Variant=athlete_profile.get("mastery",[])
	var mastery_total: float=0.0
	var mastery_count: int=0
	var mastered_count: int=0
	if raw_mastery is Array:
		for value in raw_mastery:
			if (value is int or value is float) and is_finite(float(value)):
				var clean_value: float=clampf(float(value),0.0,100.0)
				mastery_total+=clean_value
				mastery_count+=1
				if clean_value>=99.9:
					mastered_count+=1
	row=metric_row()
	stat(row,"СРЕДНЕЕ МАСТЕРСТВО","%.1f%%" % (mastery_total/float(mastery_count)) if mastery_count>0 else "—","По всем упражнениям")
	stat(row,"УПРАЖНЕНИЙ НА 100%",str(mastered_count),"%d из %d упражнений" % [mastered_count,mastery_count])

	var muscle_table:=card(list)
	var muscle_header:=table_row(muscle_table)
	muscle_header.custom_minimum_size.y=30
	table_cell(muscle_header,"МЫШЕЧНАЯ ГРУППА",13,0.0,true,MUTED)
	table_cell(muscle_header,"СИЛА",13,105.0,false,MUTED)
	table_cell(muscle_header,"ВЫНОСЛИВОСТЬ",13,135.0,false,MUTED)
	table_cell(muscle_header,"УСТАЛОСТЬ",13,110.0,false,MUTED)
	var raw_strength: Variant=athlete_profile.get("strength",[])
	var raw_endurance: Variant=athlete_profile.get("endurance",[])
	var raw_fatigue: Variant=athlete_profile.get("fatigue",[])
	for i in range(MUSCLES.size()):
		var muscle_row:=table_row(muscle_table)
		table_cell(muscle_row,MUSCLES[i],15,0.0,true)
		table_cell(muscle_row,"%.1f" % metric_array(raw_strength,i),15,105.0)
		table_cell(muscle_row,"%.1f" % metric_array(raw_endurance,i),15,135.0)
		table_cell(muscle_row,"%.0f%%" % metric_array(raw_fatigue,i),15,110.0)

	section("ПОСЛЕДНИЕ БОИ","Последние сохранённые результаты с уроном, попаданиями и изменением рейтинга.")
	var raw_history: Variant=fight_profile.get("history",[])
	var recent: Array=raw_history.duplicate(true) if raw_history is Array else []
	recent.reverse()
	var shown: int=0
	for i in range(mini(6,recent.size())):
		var entry: Variant=recent[i]
		if not entry is Dictionary:
			continue
		var raw_details: Variant=entry.get("details",{})
		var bout_details: Dictionary=raw_details if raw_details is Dictionary else {}
		var mode: String=str(entry.get("mode","practice"))
		var mode_name: String="СПАРРИНГ"
		if mode=="ranked":
			mode_name="РЕЙТИНГ"
		elif mode=="cup":
			mode_name="КУБОК"
		var outcome: String=str(entry.get("outcome","draw"))
		var outcome_name: String="НИЧЬЯ"
		if outcome=="win":
			outcome_name="ПОБЕДА"
		elif outcome=="loss":
			outcome_name="ПОРАЖЕНИЕ"
		if str(entry.get("method",""))=="ko":
			outcome_name+=" · KO"
		var title_text: String="%s · %s · %s" % [str(entry.get("name","Соперник")),outcome_name,mode_name]
		var time_text: String=str(entry.get("time",""))
		if not time_text.is_empty():
			title_text+=" · "+time_text.left(16)
		var description: String="Урон %.0f · попадания %d / %d · KD %.0f · %d с" % [
			metric_number(bout_details,"damage"),
			int(entry.get("hits",0)),
			int(entry.get("against",0)),
			metric_number(bout_details,"knockdowns"),
			int(entry.get("seconds",0))
		]
		if mode!="practice":
			description+=" · ELO %+d" % int(entry.get("delta",0))
		var bout_card:=card(list)
		text_label(bout_card,title_text,15)
		text_label(bout_card,description,13,MUTED)
		shown+=1
	if shown==0:
		empty_state("История боёв пока пуста","Начни спарринг или рейтинговый бой — здесь появится подробная статистика.")

func render_overview() -> void:
	summary.text="Тренировки и личный прогресс"
	var stats:=HBoxContainer.new()
	stats.add_theme_constant_override("separation",8)
	list.add_child(stats)
	stat(stats,"МАССА ТЕЛА","%.1f кг"%body_kg if body_kg>0.0 else "—","Рост: %d см"%stature if stature>0 else "")
	stat(stats,"ТРЕНИРОВКИ","%.1f ч"%(training_seconds/3600.0) if training_seconds>=3600.0 else "%.0f мин"%(training_seconds/60.0))
	stat(stats,"ДОСТИЖЕНИЯ","%d / %d"%[completed_count,goals.size()])
	var cols:=HBoxContainer.new()
	cols.add_theme_constant_override("separation",12)
	list.add_child(cols)
	var left:=stack(cols,8)
	var right:=stack(cols,8)
	text_label(left,"Ближайшие цели",20)
	var upcoming: Array=next_goals(goals,3)
	for entry in upcoming:
		goal_card(left,entry,false)
	if upcoming.is_empty():
		text_label(left,"Все доступные цели выполнены.",16,MUTED)
	action(left,"Все достижения",select_page.bind(ACHIEVEMENTS))
	text_label(right,"Личные рекорды",20)
	var count: int=0
	for ex in MAIN_EXERCISES:
		if by_ex.has(ex) and count<3:
			record_line(right,ex,featured_row(by_ex[ex],ex))
			count+=1
	if count==0:
		text_label(right,"Здесь появятся твои первые рекорды.",16,MUTED)
	action(right,"Все рекорды",select_page.bind(RECORDS))
	if not history_records.is_empty():
		var last: Array=history_records[-1]
		var ex: int=int(last[1])
		text_label(list,"Последний рекорд · "+EXERCISES[ex]+" — "+value_caption(ex,float(last[4])),15,GOLD)

func record_line(parent: Node,ex: int,best: Dictionary) -> void:
	# The entire row is a real focusable button, not only a tiny arrow.
	var btn:=action(parent,"",open_exercise.bind(ex))
	btn.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	btn.custom_minimum_size.y=58
	btn.tooltip_text=EXERCISES[ex]+" · открыть подробности"
	btn.add_theme_stylebox_override("normal",style("#181818","#2c2c2c",7,8))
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
	var title:=text_label(left,EXERCISES[ex],17)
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
	progress.custom_minimum_size.y=5
	progress.max_value=maxf(1.0,target)
	progress.value=clampf(value,0.0,progress.max_value)
	progress.show_percentage=false
	progress.add_theme_stylebox_override("background",style("#303030","#303030",3,0))
	progress.add_theme_stylebox_override("fill",style(GOLD if done else "#d7d7d7",GOLD if done else "#d7d7d7",3,0))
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
	text_label(left,("✓  " if entry.done else "")+str(entry.title),17,GOLD if entry.done else "#f4f4f4")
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
		table_cell(line,athlete_name,17,0.0,true,"#ffffff" if mine else ("#e5e5e5" if pinned else "#dedede"))
		var result_text: String="Нет рекорда"
		if has_record:
			result_text="%.1f кг"%value if body_mass_board or ex==6 else value_caption(ex,value)
		var result:=table_cell(line,result_text,18,156.0)
		result.name="RankingValue"

# Compact numeric rows prevent unbounded save growth and reject malformed history.
static func clean_history(raw: Variant, events: bool) -> Array:
	var result: Array = []
	if not raw is Array:
		return result
	var limit: int = 300 if events else 180
	var width: int = 5 if events else 16+Balance.EXERCISE_COUNT
	for item in raw.slice(maxi(0,raw.size()-limit)):
		if not item is Array or item.size()!=width:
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
			draw_line(Vector2(area.position.x,y),Vector2(area.end.x,y),Color("#353535"),1.0)
			draw_string(font,Vector2(4,y+4),"%.1f" % lerpf(max_y,min_y,float(i)/4.0),HORIZONTAL_ALIGNMENT_LEFT,-1,12,Color("#bdbdbd"))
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
			var variant: String = " · %.1f кг" % float(row[2]) if float(row[2])>0.0 else " · свой вес"
			if id==0:
				variant+=" · "+GRIPS[int(row[3])]
			if count>=history_offset and count<history_offset+PAGE_SIZE:
				detail_card(EXERCISES[id]+variant,"%.1f мин · %s" % [float(row[0])/60.0,unit])
			count+=1
		pager(count,history_offset,func(value: int): history_offset=value; render_rows())
		if count==0:
			text_label(list,"Новых рекордов пока нет.",18,"#aaaaaa")
		return
	if history.is_empty():
		text_label(list,"История начнёт собираться после тренировки.",18,"#aaaaaa")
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
				text_label(list,"Выбери упражнение, чтобы увидеть его мастерство.",18,"#aaaaaa")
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
		text_label(list,"Пока одна точка. Продолжай тренировку, чтобы увидеть изменения.",14,"#aaaaaa")
