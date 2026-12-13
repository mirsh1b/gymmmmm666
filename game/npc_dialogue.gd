extends Control
const UI=preload("res://ui_motion.gd")
# Stateful conversation presentation; the NPC world authority manages the lease.
const Conversation = preload("res://npc_conversation_bank.gd")
const Train = preload("res://npc_training.gd")
const Origins = preload("res://npc_origins.gd")
const FightPersonalities = preload("res://combat_personalities.gd")
const Book = preload("res://record_book.gd")
const Balance = preload("res://training_balance.gd")
const Progression = preload("res://progression.gd")
const MUSCLES = ["Спина","Грудь","Плечи","Сгибатели рук","Трицепсы","Кор"]
const TOPICS = [
	["records","Какие у тебя рекорды?"],
	["compare","Сравним наши результаты"],
	["training","Что сегодня качаешь?"],
	["stats","Как твои успехи?"],
	["goal","Какая у тебя следующая цель?"],
	["personality","Расскажи о себе"],
	["nickname","Откуда у тебя такая кликуха?"],
	["fight_style","Какой у тебя стиль боя?"],
	["relationship","Как мы с тобой ладим?"],
	["neighbors","Кого ты знаешь в районе?"],
	["together","Потренируемся вместе?"],
	["advice","Дай совет по тренировкам"],
	["chat","Как дела?"]
]
const ADVICE = [
	"Я пока учусь. Сначала чистые повторения со своим весом, потом уже добавляй нагрузку. Если хват заканчивается, лучше отдохнуть.",
	"Для выходов и трюков нужны тяга, хват и взрывная сила. Начинай с контролируемых подтягиваний и виса. В переднем висе переходи к сложной позиции только после уверенного удержания простой.",
	"Перед тяжёлым жимом восстанови грудь и трицепсы. Чередуй лёгкие и тяжёлые подходы, а новый вес проверяй небольшими шагами. На пределе скорость подъёма падает.",
	"Мне важнее чистый объём работы, чем любой ценой большой вес. Следи за усталостью отдельных мышц и чередуй тягу с жимом.",
	"Не зацикливайся на одном движении. Тяга, жим, хват и статика развивают разные качества. Смотри на подсказки готовности и не забывай отдыхать."
]
const SPECIALTIES = [[1,9,0,5,10],[0,2,7,8,4,10,11,12,13,17,18,19],[6,5,1],[1,5,0,6,14,15],[0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19]]
signal duel_requested(id: int,ex: int,kg: float)
signal shared_requested(id: int,ex: int,kg: float)
signal watch_requested(id: int)
signal gang_requested(id: int,kind: String)
signal gang_treasury_requested(id: int,action: String)
signal contract_requested(id: int)
signal contract_cancel_requested(id: int)
signal dialogue_closed(id: int)
signal spoken(id: int,line: String)
var waiting := false
var choices_panel: VBoxContainer
var shortcuts: HFlowContainer
var availability: Label
var transcript: Label
var exchanges: Array=[]
var bench_input: SpinBox
var target_id := -1
var source: Callable
var player_records: Dictionary = {}
var heading: Label
var subtitle: Label
var response: Label
var scroll: ScrollContainer
var action_scroll: ScrollContainer
var dialogue_shell: PanelContainer
var current_topic := "hello"
var chat_index := 0

func make_label(parent: Node,value: String,size: int,color: Color=Color.WHITE) -> Label:
	var item := Label.new()
	item.text=value
	item.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	item.add_theme_font_size_override("font_size",size)
	item.add_theme_color_override("font_color",color)
	parent.add_child(item)
	return item

func make_button(parent: Node,value: String,callback: Callable) -> Button:
	var item := Button.new()
	item.text=value
	item.custom_minimum_size.y=43
	item.add_theme_font_size_override("font_size",19)
	item.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	item.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	item.focus_mode=Control.FOCUS_ALL
	item.tooltip_text=value
	item.pressed.connect(callback)
	parent.add_child(item)
	return item

# Jump within the same list. No topic, trade or competition is activated
# until its original button is pressed, even when navigating by keyboard.
func action_group(short_title: String, title: String) -> void:
	var target:=make_label(choices_panel,title,17,Color("#baf36a"))
	var jump:=make_button(shortcuts,short_title,focus_group.bind(target))
	jump.add_theme_font_size_override("font_size",17)
	jump.text_overrun_behavior=TextServer.OVERRUN_NO_TRIMMING
	jump.custom_minimum_size.y=38

func focus_group(target: Label) -> void:
	if waiting or not is_visible_in_tree():
		return
	var first:=choices_panel.get_child(target.get_index()+1) as Button
	if first!=null and not first.disabled:
		first.grab_focus()
	action_scroll.scroll_vertical=roundi(target.position.y)

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter=Control.MOUSE_FILTER_STOP
	var shade := ColorRect.new()
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color=Color(0,0,0,0.20)
	shade.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var shell := PanelContainer.new()
	dialogue_shell = shell
	add_child(shell)
	shell.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shell.anchor_left=0.06
	shell.anchor_right=0.94
	shell.anchor_top=0.41
	shell.anchor_bottom=0.98
	shell.offset_left=0
	shell.offset_right=0
	shell.offset_top=0
	shell.offset_bottom=0
	var style := StyleBoxFlat.new()
	style.bg_color=Color("#101b24")
	style.border_color=Color("#405360")
	style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	style.content_margin_left=22
	style.content_margin_right=22
	style.content_margin_top=16
	style.content_margin_bottom=16
	shell.add_theme_stylebox_override("panel",style)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation",10)
	shell.add_child(body)
	var header := HBoxContainer.new()
	body.add_child(header)
	var identity := VBoxContainer.new()
	identity.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	header.add_child(identity)
	make_label(identity,"РАЗГОВОР ЛИЦОМ К ЛИЦУ",17,Color("#baf36a"))
	heading=make_label(identity,"Спортсмен",30)
	subtitle=make_label(identity,"",18,Color("#bdd0da"))
	var close := make_button(header,"Пока [G / Esc]",close_dialogue)
	close.size_flags_horizontal=Control.SIZE_SHRINK_END
	close.custom_minimum_size.x=183
	close.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	body.add_child(HSeparator.new())
	var columns := HBoxContainer.new()
	columns.size_flags_vertical=Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation",18)
	body.add_child(columns)
	var reply := VBoxContainer.new()
	reply.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	reply.size_flags_stretch_ratio=1.25
	columns.add_child(reply)
	make_label(reply,"ДИАЛОГ",17,Color("#baf36a"))
	scroll=ScrollContainer.new()
	scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	reply.add_child(scroll)
	var conversation:=VBoxContainer.new()
	conversation.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	scroll.add_child(conversation)
	transcript=make_label(conversation,"",18,Color("#adc3d0"))
	transcript.hide()
	response=make_label(conversation,"",22,Color("#edf3f7"))
	response.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	columns.add_child(VSeparator.new())
	var actions := VBoxContainer.new()
	actions.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	columns.add_child(actions)
	shortcuts=HFlowContainer.new()
	actions.add_child(shortcuts)
	action_scroll=ScrollContainer.new()
	action_scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
	action_scroll.follow_focus=true
	action_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	actions.add_child(action_scroll)
	var choices := VBoxContainer.new()
	choices_panel=choices
	choices.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	choices.add_theme_constant_override("separation",6)
	action_scroll.add_child(choices)
	action_group("Темы","ТЕМЫ РАЗГОВОРА")
	for topic in TOPICS:
		make_button(choices,str(topic[1]),ask.bind(str(topic[0])))
	choices.add_child(HSeparator.new())
	action_group("Поручения","ПОРУЧЕНИЯ")
	make_button(choices,"Попросить спортивное поручение",func(): contract_requested.emit(target_id))
	make_button(choices,"Отказаться от поручения",func(): contract_cancel_requested.emit(target_id))
	choices.add_child(HSeparator.new())
	action_group("Район","БАНДЫ / РАЙОН")
	make_button(choices,"Банды, ранги и территории",ask.bind("gangs"))
	for item in [["gang_join","Вступить в банду"],["gang_leave","Покинуть банду"],["gang_lead","Претендовать на лидерство"],["gang_train","Собрать командную тренировку"],["gang_contest","Назначить территориальную встречу"]]:
		make_button(choices,str(item[1]),emit_gang.bind(str(item[0])))
	make_label(choices,"ОБЩАЯ КАЗНА",17,Color("#baf36a"))
	make_button(choices,"Посмотреть баланс и операции",func(): gang_treasury_requested.emit(target_id,"view"))
	make_button(choices,"Поддержка следующего боя · 80 ₽",func(): gang_treasury_requested.emit(target_id,"support"))
	choices.add_child(HSeparator.new())
	action_group("Вместе","СОВМЕСТНАЯ ТРЕНИРОВКА")
	make_button(choices,"Смотреть тренировку [V]",func(): watch_requested.emit(target_id))
	make_button(choices,"Совместный подход · подтягивания",func(): shared_requested.emit(target_id,0,0.0))
	make_button(choices,"Совместный подход · передний вис",func(): shared_requested.emit(target_id,4,0.0))
	choices.add_child(HSeparator.new())
	action_group("Дуэли","СОРЕВНОВАНИЯ")
	make_button(choices,"Подтягивания",func(): duel_requested.emit(target_id,0,0.0))
	make_button(choices,"Передний вис",func(): duel_requested.emit(target_id,4,0.0))
	var bench_row := HBoxContainer.new()
	choices.add_child(bench_row)
	var bench_caption := make_label(bench_row,"Вес жима, кг",19)
	bench_caption.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	bench_caption.autowrap_mode=TextServer.AUTOWRAP_OFF
	bench_caption.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	bench_input=SpinBox.new()
	bench_input.min_value=20.0
	bench_input.max_value=300.0
	bench_input.step=2.5
	bench_input.value=50.0
	bench_input.custom_minimum_size.x=96.0
	bench_row.add_child(bench_input)
	make_button(choices,"Жим на повторы",func(): duel_requested.emit(target_id,6,bench_input.value))
	make_button(choices,"Совместный подход · жим",func(): shared_requested.emit(target_id,6,bench_input.value))
	body.add_child(HSeparator.new())
	availability=make_label(body,"",17,Color("#adc3d0"))
	hide()
	UI.attach(self,close)

func emit_gang(kind: String) -> void:
	gang_requested.emit(target_id,kind)

func open_for(id: int,provider: Callable,own_records: Dictionary,awaiting: bool=false) -> void:
	target_id=id
	source=provider
	player_records=own_records
	chat_index=0
	exchanges.clear()
	transcript.text=""
	transcript.hide()
	action_scroll.scroll_vertical=0
	waiting=awaiting
	choices_panel.visible=not waiting
	shortcuts.visible=not waiting
	availability.text="Ждём собеседника. Остальные жители продолжают свои дела." if waiting else "Собеседник остановился. Остальные жители продолжают свои дела."
	show()
	if waiting:
		var data: Dictionary=source.call()
		heading.text=str(data.get("profile",{}).get("name","Спортсмен"))
		subtitle.text="Ожидает начала разговора"
		response.text="Сейчас закончу подход и подойду…"
	else:
		ask("hello")

func confirm_ready() -> void:
	if not waiting or not visible:
		return
	waiting=false
	choices_panel.show()
	shortcuts.show()
	availability.text="Собеседник остановился. Остальные жители продолжают свои дела."
	ask("hello")

func close_dialogue() -> void:
	var old_id:=target_id
	target_id=-1
	waiting=false
	if old_id>=0:
		dialogue_closed.emit(old_id)
	source=Callable()
	player_records={}
	hide()

func ask(topic: String) -> void:
	if waiting:
		return
	if not source.is_valid():
		close_dialogue()
		return
	var data: Dictionary=source.call()
	if data.is_empty():
		close_dialogue()
		return
	var p: Dictionary=data.profile
	var state: Array=data.state
	var role := clampi(int(p.get("style",0)),0,Train.STYLES.size()-1)
	heading.text=Origins.display_name(p)
	subtitle.text=str(p.get("role",Train.STYLES[role]))+" · "+activity(state)
	if topic!="hello" and not response.text.is_empty():
		exchanges.append(str(p.name)+": "+response.text.left(300))
		var question:=topic
		for item in TOPICS:
			if item[0]==topic:
				question=str(item[1])
				break
		exchanges.append("Ты: "+question)
		while exchanges.size()>10:
			exchanges.pop_front()
		transcript.text="\n\n".join(exchanges)
		transcript.show()
	current_topic=topic
	response.text=answer(p,state,player_records,topic,chat_index)
	var social=preload("res://npc_social.gd")
	if topic=="hello" and float(data.get("relation",{}).get("meetings",0))>1.0:
		response.text="Снова привет! "+response.text
	elif topic=="goal":
		response.text="Моя цель: "+str(data.get("goal",social.goal_text(p)))+". Тренируюсь под неё, когда хватает сил."
	elif topic=="personality":
		var bio: String = Origins.biography(p)
		response.text=bio if not bio.is_empty() else str(p.get("personality",social.CHARACTERS[role]))+". "+str(social.HABITS[role])+"."
		if not Origins.nickname(p).is_empty():
			response.text+="\n\n"+Origins.nickname_story(p)
	elif topic=="fight_style":
		response.text="Мой стиль — «"+FightPersonalities.title(p,target_id)+"».\n"+FightPersonalities.description(p,target_id)
	elif topic=="relationship":
		var rel: Dictionary=data.get("relation",{})
		response.text="Доверие: %d/100 · Уважение: %d/100 · Соперничество: %d/100\nВстреч: %d · Совместных подходов: %d\nТвои победы: %d · Поражения: %d · Ничьи: %d" % [int(rel.get("trust",0)),int(rel.get("respect",0)),int(rel.get("rivalry",0)),int(rel.get("meetings",0)),int(rel.get("shared",0)),int(rel.get("wins",0)),int(rel.get("losses",0)),int(rel.get("draws",0))]
	elif topic=="gangs":
		response.text=str(data.get("gang_status","Нет данных района."))
	elif topic=="neighbors":
		var contacts: Array=data.get("contacts",[])
		var names:=PackedStringArray()
		for j in range(mini(4,contacts.size())):
			var rivalry: Dictionary=contacts[j].get("arena",{})
			var extra: String="" if rivalry.is_empty() else " · бои %d:%d · соперничество %.0f/100"%[int(rivalry.get("wins",0)),int(rivalry.get("losses",0)),float(rivalry.get("rivalry",0.0))]
			if int(rivalry.get("arguments",0))>0:
				extra+=" · ссор: %d · обида %.0f/100"%[int(rivalry.arguments),float(rivalry.get("grudge",0.0))]
			names.append("%s (%d встреч)%s"%[str(contacts[j].name),int(contacts[j].meetings),extra])
		response.text="Пока ещё мало с кем познакомился." if names.is_empty() else "Чаще всего общаюсь с этими ребятами:\n"+"\n".join(names)+"."
	elif topic=="together":
		response.text="Давай по очереди сделаем подход без победителя. Я попробую 5 повторений или 6 секунд виса. Выбери совместный подход справа."
	var activity_data: Dictionary=data.get("social",{})
	if topic=="training" and str(activity_data.get("social_kind",""))=="player_chat":
		response.text="Пока разговариваем, я отдохну. Моя цель — "+str(data.get("goal",social.goal_text(p)))+". Потом продолжу тренироваться."
	elif topic=="training" and str(activity_data.get("phase","")) in ["social","social_walk"]:
		response.text="Сейчас: "+social.activity_label(str(activity_data.get("social_kind",""))).to_lower()+". Потом продолжу свои подходы. Моя цель — "+str(data.get("goal",social.goal_text(p)))+". "
	if str(activity_data.get("social_kind",""))=="player_chat":
		subtitle.text=str(p.get("role",Train.STYLES[role]))+" · Разговаривает с тобой"
	elif str(activity_data.get("phase","")) in ["social","social_walk"]:
		subtitle.text=str(p.get("role",Train.STYLES[role]))+" · "+social.activity_label(str(activity_data.get("social_kind","")))
	if topic=="chat":
		chat_index+=1
	var short_line:=response.text.split("\n",false,1)[0].left(160) if not response.text.is_empty() else ""
	if not short_line.is_empty():
		spoken.emit(target_id,short_line)
	if transcript.visible:
		call_deferred("scroll_to_latest")
	else:
		scroll.scroll_vertical=0

func scroll_to_latest() -> void:
	if visible:
		scroll.scroll_vertical=int(scroll.get_v_scroll_bar().max_value)

static func weight_text(row: Dictionary) -> String:
	var kg := float(row.kg)
	var ex := int(row.ex)
	var detail := "%.1f кг" % kg if ex==6 else ("свой вес" if kg==0.0 else "+%.1f кг" % kg)
	if ex==0:
		detail+=" · "+str(Book.GRIPS[int(row.grip)])
	return detail

static func result_text(ex: int,value: float) -> String:
	return "%.1f с" % (floorf(value*10.0)/10.0) if Train.is_hold(ex) else "%d повт." % floori(value)

static func activity(state: Array) -> String:
	if state.size()!=19:
		return "отдых"
	if int(state[11])==1:
		return "восстанавливается после неудачи"
	if int(state[4])==1:
		var ex := clampi(int(state[5]),0,Book.EXERCISES.size()-1)
		return str(Book.EXERCISES[ex])+" · "+weight_text({"ex":ex,"kg":float(state[9]),"grip":int(state[10])})
	return "идёт к снаряду" if float(state[16])>0.1 else "отдыхает"

static func key(row: Dictionary) -> String:
	return "%d:%d:%d" % [int(row.ex),roundi(float(row.kg)*2.0),int(row.grip)]

static func record_answer(p: Dictionary) -> String:
	var rows := Book.record_rows(p.get("records",{}))
	if rows.is_empty():
		return "Пока нет записанных рекордов. Только начинаю собирать результаты!"
	var lines := PackedStringArray(["Мои основные рекорды:",""])
	for ex in Book.MAIN_EXERCISES:
		var variants: Array=[]
		for row in rows:
			if int(row.ex)==ex:
				variants.append(row)
		if variants.is_empty():
			continue
		var best: Dictionary=Book.featured_row(variants,ex)
		lines.append("%s · %s — %s" % [Book.EXERCISES[ex],weight_text(best),result_text(ex,float(best.value))])
	if lines.size()==2:
		return "Пока нет рекордов в основных упражнениях."
	return "\n".join(lines)

static func compare_answer(p: Dictionary,own: Dictionary) -> String:
	var other := Book.record_rows(p.get("records",{}))
	var yours := {}
	for row in Book.record_rows(own):
		yours[key(row)]=row
	var lines := PackedStringArray()
	var wins := 0
	var losses := 0
	var ties := 0
	for row in other:
		var id := key(row)
		if not yours.has(id):
			continue
		var ex := int(row.ex)
		var a := float(row.value)
		var b := float(yours[id].value)
		if absf(a-b)<(0.1 if Train.is_hold(ex) else 0.5):
			ties+=1
		elif a>b:
			wins+=1
		else:
			losses+=1
		if lines.size()<5:
			lines.append("%s · %s\nЯ: %s  /  Ты: %s" % [Book.EXERCISES[ex],weight_text(row),result_text(ex,a),result_text(ex,b)])
	if lines.is_empty():
		return "Пока у нас нет общих результатов с одинаковым весом и хватом. Запишем свои рекорды и сравним позже!"
	return "Мои победы: %d · твои: %d · ничьи: %d\nОдинаковые веса и хваты · до 5 примеров.\n\n%s" % [wins,losses,ties,"\n\n".join(lines)]

static func stats_answer(p: Dictionary) -> String:
	var lines := PackedStringArray(["Рост: %d см · Вес тела: %.1f кг" % [int(p.get("height_cm",178)),Train.mass(p)],"Чистые подходы: %d · тренировочное время: %.1f мин" % [int(p.get("sets",0)),float(p.get("training",0.0))/60.0],"Неудачные подходы: %d · падения: %d" % [int(p.get("failures",0)),int(p.get("deaths",0))],"Хват: %.1f · выносливость хвата: %.1f · взрывная сила: %.1f" % [float(p.grip),float(p.grip_endurance),float(p.power)],"","Мышцы — сила / выносливость / рост / усталость"])
	for i in range(6):
		lines.append("%s: %.0f / %.0f / %.1f%% / %.0f%%" % [MUSCLES[i],float(p.strength[i]),float(p.endurance[i]),float(p.growth[i])*62.5,float(p.fatigue[i])])
	var mastery: Array=p.get("mastery",[])
	var best := -1
	var amount := 0.0
	for i in range(mini(mastery.size(),Book.EXERCISES.size())):
		if float(mastery[i])>amount:
			best=i
			amount=float(mastery[i])
	if best>=0:
		lines.append("\nЛучше всего освоено: %s (%.0f%%)" % [Book.EXERCISES[best],amount])
	var experience: String = Origins.experience_text(p)
	if not experience.is_empty():
		lines.append("\n"+experience+" · прошлый опыт не входит в текущие рекорды.")
	return "\n".join(lines)

static func next_goal(p: Dictionary) -> String:
	var role := clampi(int(p.get("style",0)),0,SPECIALTIES.size()-1)
	var records: Dictionary=p.get("records",{})
	var done := Progression.completed(records)
	for id in Progression.PRIORITY:
		for path in Progression.PATHS:
			for node in path[1]:
				if node[0]!=id or bool(done.get(id,false)) or int(node[2]) not in SPECIALTIES[role]:
					continue
				var ready := true
				for dep in node[5]:
					if not bool(done.get(dep,false)):
						ready=false
				if ready:
					var ex := int(node[2])
					return "Хочу выполнить: %s. Сейчас мой лучший подход на этом весе или выше — %s." % [str(node[1]),result_text(ex,Progression.best(records,ex,float(node[3])))]
	return "Следующая цель — "+Progression.recommended(records)+"."

static func answer(p: Dictionary,state: Array,own: Dictionary,topic: String,chat_turn: int=0) -> String:
	var role := clampi(int(p.get("style",0)),0,Train.STYLES.size()-1)
	match topic:
		"records": return record_answer(p)
		"compare": return compare_answer(p,own)
		"stats": return stats_answer(p)
		"goal": return next_goal(p)
		"personality": return Origins.biography(p)
		"nickname": return Origins.nickname_story(p)
		"advice":
			var personal: String = Origins.advice(p)
			return personal if not personal.is_empty() else str(ADVICE[role])
		"training":
			if state.size()==19 and int(state[4])==1 and int(state[11])==0:
				var ex := clampi(int(state[5]),0,Book.EXERCISES.size()-1)
				var value := float(state[18]) if Train.is_hold(ex) else float(state[17])
				return "Сейчас делаю: %s. Уже %s. Смотрю на запас сил, а не только на число повторений." % [activity(state),result_text(ex,value)]
			if state.size()==19 and int(state[11])==1:
				return "Неудачный подход. Сначала восстановлюсь, потом попробую снова."
			var habit: String = Origins.habit(p)
			if not habit.is_empty():
				return "Сейчас %s. %s" % [activity(state),habit]
			return "Сейчас %s. В моей программе в основном: %s." % [activity(state),["базовые движения","турник, статика и трюки","жим и силовые подходы","объёмные подходы на разные мышцы","разные упражнения, без перекоса"][role]]
		"chat":
			var tired := float(p.get("grip_fatigue",0.0))
			for f in p.fatigue:
				tired=maxf(tired,float(f))
			if tired>=55.0:
				return "Подзабился сегодня. Сейчас бы восстановиться, а потом продолжить."
			var personal: String = Origins.habit(p)
			if chat_turn%3==0 and not personal.is_empty():
				return personal
			return Conversation.player_reply(p,chat_turn)
		_:
			return "Привет! Я %s, %s. %s" % [Origins.display_name(p),str(p.get("role",Train.STYLES[role])).to_lower(),"Я сейчас в подходе, но можешь посмотреть мои результаты." if state.size()==19 and int(state[4])==1 else "Что хочешь узнать?"]
