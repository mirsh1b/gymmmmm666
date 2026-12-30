extends "res://journal/record_layout.gd"
## Public record-book entry point: navigation, filters and page rendering.
const PracticeCircuitView=preload("res://ui/practice_circuit_view.gd")
const WeeklyProgramView=preload("res://ui/weekly_program_view.gd")
const ClubStandards=preload("res://core/club_standards.gd")
var club:Dictionary={}
var practice_circuit:RefCounted
var circuit_choice:=0
# Only an unsaved UI draft/selection. Actual plan, progress and durability
# are owned by PracticeCircuit. No plan is granted merely by opening J.
var weekly_preset_choice:=0
var weekly_day_choice:=0
var weekly_draft:Array=[]
var weekly_editor:Dictionary={}
var weekly_edit_index:=-1
var weekly_confirm:=""
var weekly_show_previous:=false
var weekly_show_next:=false
var weekly_recovery:Dictionary={}
var weekly_auto_menu:=false
var weekly_auto_stamp:=""
var weekly_auto_poll:=0.0

func _ready() -> void:
	build_layout(select_page, change_category, change_search, change_status, rebuild_loads, render_rows)

func _process(delta:float)->void:
	if not weekly_auto_menu or page!=PROGRAM or not visible:return
	weekly_auto_poll+=delta
	if weekly_auto_poll<.2:return
	weekly_auto_poll=0.
	WeeklyProgramView.refresh_auto(self)

# Keep data queries callable from the historical script resource.
static func record_rows(records: Dictionary) -> Array:
	return Data.record_rows(records)

static func clean_details(raw: Variant) -> Dictionary:
	return Data.clean_details(raw)

static func rank_records(people: Array, ex: int, kg: float, grip_id: int, by_weight: bool = false) -> Array:
	return Data.rank_records(people, ex, kg, grip_id, by_weight)

static func goal_rows(records: Dictionary) -> Array:
	return Data.goal_rows(records)

static func next_goals(all_goals: Array,limit: int=3) -> Array:
	return Data.next_goals(all_goals, limit)

static func featured_row(exercise_rows: Array,ex: int) -> Dictionary:
	return Data.featured_row(exercise_rows, ex)

static func compact_rankings(people: Array) -> Dictionary:
	return Data.compact_rankings(people)

static func clean_history(raw: Variant, events: bool) -> Array:
	return Data.clean_history(raw, events)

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
	club=ClubStandards.describe(records)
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
	weekly_recovery=WeeklyProgramView.recovery_snapshot(profile)
	# Closing J cannot silently commit a custom draft. Reopen from the same
	# canonical current selection/marks, not from stale widget state.
	weekly_draft=[];weekly_editor={};weekly_edit_index=-1
	weekly_confirm="";weekly_show_previous=false;weekly_show_next=false
	weekly_auto_menu=false;weekly_auto_stamp="";weekly_auto_poll=0.
	weekly_day_choice=clampi(int(practice_circuit.weekly_view().get("session",0)),0,2) if WeeklyProgramView.available(self) else 0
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
	page=clampi(value,OVERVIEW,PROGRAM)
	if prior_page==PROGRAM and page!=PROGRAM:weekly_confirm="";weekly_auto_menu=false;weekly_auto_stamp=""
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
	var categories: Array=["Все","Тяга","Жим","Статика и трюки","Зал","Кольца"] if page==ACHIEVEMENTS else GROUP_NAMES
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
	toolbar.visible=page!=OVERVIEW and page!=PROGRAM and not (page==RECORDS and detail_ex>=0)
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
		PROGRAM: WeeklyProgramView.render(self,list)
	fit_metrics(list)
	if reset_scroll:
		scroll.scroll_vertical=0
		scroll.set_deferred("scroll_vertical",0)
	else:
		scroll.set_deferred("scroll_vertical",old_scroll)
	UI.wire_feedback(self)

func render_overview() -> void:
	if club.is_empty():summary.text="Тренировки и личный прогресс"
	elif str(club.next).is_empty():summary.text="Высшая клубная ступень · "+str(club.title)
	else:summary.text="Ступень «%s»: %d/%d направлений. Следующий подход: %s"%[club.next,club.have,club.need,club.practice.label]
	var stats:=HBoxContainer.new()
	stats.add_theme_constant_override("separation",8)
	list.add_child(stats)
	stat(stats,"МАССА ТЕЛА","%.1f кг"%body_kg if body_kg>0.0 else "—","Рост: %d см"%stature if stature>0 else "")
	stat(stats,"ТРЕНИРОВКИ","%.1f ч"%(training_seconds/3600.0) if training_seconds>=3600.0 else "%.0f мин"%(training_seconds/60.0))
	stat(stats,"ДОСТИЖЕНИЯ","%d / %d"%[completed_count,goals.size()],"Клуб: "+str(club.title) if not club.is_empty() else "")
	if WeeklyProgramView.available(self):
		var plan:Dictionary=practice_circuit.weekly_view()
		var caption:="Личная программа · 3 тренировки"
		if str(plan.get("phase","none"))!="none":caption="Личная программа · %d/%d подходов"%[int(plan.done_sets),int(plan.total_sets)]
		var program_link:=action(list,caption,select_page.bind(PROGRAM),true)
		program_link.name="ProgramOverview";program_link.accessibility_name="Открыть личную программу тренировок"
		if WeeklyProgramView.auto_available(self):
			var auto_link:Button=action(list,"Автотренировка",WeeklyProgramView.open_auto.bind(self))
			auto_link.name="AutoOverview";auto_link.accessibility_name="Открыть отдельный экран автоматической тренировки"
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
	if is_instance_valid(practice_circuit):
		if WeeklyProgramView.available(self) and str(practice_circuit.weekly_view().get("phase","none"))!="none":
			var p:=card(list)
			text_label(p,"Личный круг",22)
			text_label(p,"Пока выбрана личная программа, новый быстрый круг недоступен. Его можно начать после отмены программы.",17,MUTED)
			var link:=action(p,"Открыть программу",select_page.bind(PROGRAM))
			link.name="ProgramFromQuick";link.accessibility_name="Перейти к личной программе"
		else:PracticeCircuitView.render(self,list,practice_circuit)

func toggle_regions()->void:
	show_regions=not show_regions
	render_rows(false)
	var toggle:=list.find_child("RegionDetail",true,false) as Button
	if is_instance_valid(toggle):toggle.grab_focus()

func record_line(parent: Node,ex: int,best: Dictionary) -> void:
	# One real review action per exercise, with full spoken name and value.
	var value_text: String="—"
	var load_text: String="Подробная статистика"
	if not best.is_empty():
		value_text="%.1f кг"%float(best.kg) if ex==6 else value_caption(ex,float(best.value))
		load_text=value_caption(ex,float(best.value)) if ex==6 else load_caption(ex,float(best.kg),int(best.grip))
	var btn:=action(parent,"",open_exercise.bind(ex))
	btn.set_meta("journal_record_row",true)
	btn.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	btn.custom_minimum_size.y=46
	btn.tooltip_text=EXERCISES[ex]+" · открыть подробности\n"+load_text+" · "+value_text
	btn.accessibility_name=EXERCISES[ex]+", "+load_text+", "+value_text+", открыть подробности"
	record_row_style(btn)
	var line:=HBoxContainer.new()
	line.name="RecordBody";line.mouse_filter=Control.MOUSE_FILTER_IGNORE
	btn.add_child(line);line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var desc:=BoxContainer.new()
	desc.name="RecordDescription";desc.vertical=true;desc.mouse_filter=Control.MOUSE_FILTER_IGNORE
	desc.size_flags_horizontal=Control.SIZE_EXPAND_FILL;desc.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	line.add_child(desc)
	var title:=text_label(desc,EXERCISES[ex],19)
	title.name="RecordTitle";title.add_theme_font_override("font",FONT_BOLD)
	title.autowrap_mode=TextServer.AUTOWRAP_OFF;title.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	title.vertical_alignment=VERTICAL_ALIGNMENT_CENTER;title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var load:=text_label(desc,load_text,17,MUTED)
	load.name="RecordLoad";load.autowrap_mode=TextServer.AUTOWRAP_OFF
	load.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS;load.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	var value:=table_cell(line,value_text,22,114.0,false,GOLD)
	value.name="RecordValue";value.add_theme_font_override("font",FONT_BOLD)
	var arrow:=text_label(line,"›",22,GOLD)
	arrow.name="RecordArrow";arrow.autowrap_mode=TextServer.AUTOWRAP_OFF;arrow.custom_minimum_size.x=18
	arrow.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;arrow.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	btn.resized.connect(fit_record_row.bind(btn),CONNECT_DEFERRED)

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

func toggle_goal(id: String) -> void:
	expanded_goals[id]=not bool(expanded_goals.get(id,false))
	render_rows(false)

func goal_card(parent: Node,entry: Dictionary,expandable: bool=true) -> void:
	var v:=card(parent)
	var line:=HBoxContainer.new()
	v.add_child(line)
	var left:=stack(line,2)
	text_label(left,("✓  " if entry.done else "")+str(entry.title),20,GOLD if entry.done else PAPER)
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
	var stats:=GridContainer.new()
	stats.name="AchievementBranches"
	stats.columns=2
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
	if achievement_group==0 and status_filter==0 and not club.is_empty():
		if str(club.next).is_empty():
			text_label(list,"Клубная ступень: "+str(club.title)+" · все направления закрыты.",14,MUTED)
		else:
			text_label(list,"Клубная ступень «%s»: %d/%d направлений. Выбери один вариант в направлении и выполни за один подход. Без кг указан свой вес; для штанги и гантелей можно взять больше. Ступени не дают денег.\n%s"%[club.next,club.have,club.need,"\n".join(club.lines)],14,MUTED)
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
		table_cell(line,athlete_name,19,0.0,true,GOLD if mine else ("#92d3ff" if pinned else PAPER))
		var result_text: String="Нет рекорда"
		if has_record:
			result_text="%.1f кг"%value if body_mass_board or ex==6 else value_caption(ex,value)
		var result:=table_cell(line,result_text,20,156.0)
		result.name="RankingValue"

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
