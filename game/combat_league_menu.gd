extends Control
const UI=preload("res://ui_motion.gd")
const League = preload("res://combat_league.gd")
const Personalities = preload("res://combat_personalities.gd")
const Fighter = preload("res://combat_fighter.gd")
const ArenaRelations = preload("res://arena_relationships.gd")
const Train = preload("res://npc_training.gd")
var game: Node
var heading: Label
var tabs: TabContainer
var ranking: VBoxContainer
var bracket: VBoxContainer
var history: VBoxContainer
var rewards: VBoxContainer
var career: VBoxContainer
var selected := 0
var arena_signature := ""
var refresh_clock := 0.0

func make_label(parent: Node,value: String,size: int=15) -> Label:
	var l:=Label.new()
	l.text=value
	l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size",size)
	parent.add_child(l)
	return l

func make_button(parent: Node,value: String,callback: Callable) -> Button:
	var b:=Button.new()
	b.text=value
	b.custom_minimum_size.y=36
	b.pressed.connect(callback)
	parent.add_child(b)
	return b

func tab(title: String) -> VBoxContainer:
	var scroll:=ScrollContainer.new()
	scroll.follow_focus=true
	scroll.name=title
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	tabs.add_child(scroll)
	var col:=VBoxContainer.new()
	col.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation",7)
	scroll.add_child(col)
	return col

func setup(owner_game: Node) -> void:
	game=owner_game
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter=Control.MOUSE_FILTER_STOP
	var shade:=ColorRect.new()
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color=Color(0,0,0,0.78)
	shade.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var panel:=PanelContainer.new()
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.offset_left=24
	panel.offset_right=-24
	panel.offset_top=24
	panel.offset_bottom=-24
	var style:=StyleBoxFlat.new()
	style.bg_color=Color("#101010")
	style.border_color=Color("#515151")
	style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	style.content_margin_left=18
	style.content_margin_right=18
	style.content_margin_top=12
	style.content_margin_bottom=12
	panel.add_theme_stylebox_override("panel",style)
	var body:=VBoxContainer.new()
	body.add_theme_constant_override("separation",10)
	panel.add_child(body)
	var top:=HBoxContainer.new()
	body.add_child(top)
	var label:=make_label(top,"Арена · лига района",24)
	label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var close_button:=make_button(top,"Закрыть [U / Esc]",close)
	heading=make_label(body,"",14)
	tabs=TabContainer.new()
	tabs.size_flags_vertical=Control.SIZE_EXPAND_FILL
	body.add_child(tabs)
	ranking=tab("Рейтинг")
	bracket=tab("Турнир")
	history=tab("История")
	rewards=tab("Награды")
	career=tab("Мастерство")
	visibility_changed.connect(func(): set_process(is_visible_in_tree()))
	hide()
	set_process(false)
	UI.attach(self,close_button)

func clear(col: VBoxContainer) -> void:
	for child in col.get_children():
		col.remove_child(child)
		child.queue_free()

func close() -> void:
	hide()
	game.refresh_hud()

func open() -> void:
	show()
	rebuild()
	game.refresh_hud()

func start_ranked(id: int) -> void:
	close()
	if not game.combat.start(id,"ranked"):
		open()

func start_next() -> void:
	var id: int=game.fight_league.next_opponent()
	close()
	if not game.combat.start(id,"cup"):
		open()

func new_cup() -> void:
	if game.fight_league.start_cup(game.combat.roster()):
		game.save_game()
	rebuild()

func _process(dt: float) -> void:
	if not visible or not is_instance_valid(game) or not is_instance_valid(game.arena):
		return
	refresh_clock+=dt
	if refresh_clock<0.7:
		return
	refresh_clock=0.0
	var public_history: Array=game.npc_crowd.profiles[0].get("arena_history",[]) if not game.npc_crowd.profiles.is_empty() else []
	var sig:=str([game.arena.slots[0].get("ids",[]),game.arena.slots[1].get("ids",[]),game.fight_league.tournament,game.arena.upcoming_pair(game.combat.roster()),game.combat.roster().map(func(p): return ArenaRelations.elo(p)),public_history.size(),public_history.back() if not public_history.is_empty() else {}])
	if sig!=arena_signature:
		arena_signature=sig
		rebuild()

func rebuild() -> void:
	var l: League=game.fight_league
	var roster: Array=game.combat.roster()
	heading.text="%s  ·  ELO %d  ·  %d побед / %d поражений / %d ничьих  ·  Кубки: %d  ·  Ринги %d/2" % [l.title(),l.rating,l.wins,l.losses,l.draws,l.cups,game.arena.occupied()]
	for col in [ranking,bracket,history,rewards,career]:
		clear(col)
	make_label(ranking,"Рейтинг 30 NPC меняется после их очных рейтинговых боёв. В таблице также учитывается твоя личная история встреч. Спарринги — без ELO.",13)
	var upcoming: Array=game.arena.upcoming_pair(roster)
	if upcoming.size()==2:
		make_label(ranking,"Записаны на арену: "+" — ".join(upcoming),14)
	var own:=Fighter.new()
	own.configure({"strength":game.strength,"endurance":game.endurance,"fatigue":game.fatigue,"power":game.explosive_power,"power_fatigue":game.power_fatigue,"mass":game.body_mass(),"combat_skill":l.skill_for(-1)})
	make_label(ranking,"Твоя форма: "+fighter_text(own),14)
	var ids: Array=range(roster.size())
	ids.append(-1)
	ids.sort_custom(func(a,b):
		var ra:int=l.rating if a==-1 else l.rival_rating(int(a),roster)
		var rb:int=l.rating if b==-1 else l.rival_rating(int(b),roster)
		return a<b if ra==rb else ra>rb)
	for i in range(ids.size()):
		var id:=int(ids[i])
		var row:=HBoxContainer.new()
		ranking.add_child(row)
		var name:=make_label(row,"%02d  ·  %s  ·  %d%s" % [i+1,League.names(roster,id),l.rating if id==-1 else l.rival_rating(id,roster),"" if id==-1 else "  /  "+Personalities.title(roster[id],id)],15)
		name.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		if id>=0:
			var rival:=Fighter.new()
			var stats: Dictionary=roster[id].duplicate(true)
			stats.mass=Train.mass(stats)
			stats.combat_skill=ArenaRelations.merged(stats,l.skill_for(id))
			rival.configure(stats)
			name.text+="\n"+fighter_text(rival)+" · Рейтинг NPC: %d / %d П–П" % [int(roster[id].get("arena_ranked_wins",0)),int(roster[id].get("arena_ranked_losses",0))]
			var challenge:=make_button(row,"Вызов",start_ranked.bind(id))
			challenge.custom_minimum_size.x=124
			challenge.size_flags_vertical=Control.SIZE_SHRINK_CENTER
			challenge.disabled=game.arena.npc_slot(id)>=0 or game.arena.free_slot()<0
	make_label(bracket,"8 участников · 3 победы до кубка. Ничья — повтор. Остальные пары проходят на двух настоящих рингах, следи за ними на арене.",14)
	if l.active_cup():
		make_label(bracket,l.stage_name().to_upper(),20)
		for i in range(0,l.tournament.ids.size(),2):
			make_label(bracket,League.names(roster,int(l.tournament.ids[i]))+"  —  "+League.names(roster,int(l.tournament.ids[i+1])),17)
		if l.waiting_for_pairs():
			make_label(bracket,"Осталось боёв NPC: %d. Следующий раунд откроется после них." % l.live_pairs().size(),16)
		else:
			var next_bout:=make_button(bracket,"Следующий бой",start_next)
			next_bout.disabled=game.arena.free_slot()<0 or game.arena.npc_slot(l.next_opponent())>=0
	else:
		if not l.tournament.is_empty():
			make_label(bracket,"КУБОК ЗАВОЁВАН" if l.tournament.status=="champion" else "Турнир завершён · вылет",20)
		var enroll:=make_button(bracket,"Начать турнир",new_cup)
		enroll.disabled=roster.size()!=League.COUNT
	if not l.tournament.is_empty():
		for entry in l.tournament.log:
			make_label(bracket,str(entry),13)
	make_label(history,"ОБЩАЯ ИСТОРИЯ АРЕНЫ · последние 160 боёв района",16)
	var public_history: Array=game.npc_crowd.profiles[0].get("arena_history",[]) if not game.npc_crowd.profiles.is_empty() else []
	if public_history.is_empty():
		make_label(history,"Публичные бои появятся после первых поединков NPC.",13)
	for i in range(public_history.size()-1,-1,-1):
		var h: Dictionary=public_history[i]
		var a_id:=int(h.get("a",-1))
		var b_id:=int(h.get("b",-1))
		var winner_id:=int(h.get("winner",-1))
		var mode_name: String="Рейтинг" if str(h.get("mode",""))=="ranked" else "Спарринг"
		var hits: Array=h.get("hits",[0,0])
		var line: String="%s · %s — %s\nПобедитель: %s · %s · %d с · попадания %d:%d" % [mode_name,League.names(roster,a_id),League.names(roster,b_id),League.names(roster,winner_id),str(h.get("time","")),int(h.get("seconds",0)),int(hits[0]) if hits.size()>0 else 0,int(hits[1]) if hits.size()>1 else 0]
		make_label(history,line,13)
	make_label(history,"ТВОИ ЛИЧНЫЕ БОИ · последние %d" % League.MAX_HISTORY,16)
	if l.history.is_empty():
		make_label(history,"Пока нет боёв.")
	for i in range(l.history.size()-1,-1,-1):
		var h: Dictionary=l.history[i]
		var outcome: String={"win":"Победа","loss":"Поражение","draw":"Ничья"}[h.outcome]
		var method: String={"ko":"KO","points":"очки","forfeit":"выход"}.get(h.method,h.method)
		var mode: String={"practice":"Спарринг","ranked":"Рейтинг","cup":"Турнир"}[h.mode]
		var entry: String="%s  ·  %s  ·  %s (%s)  ·  %+d ELO\n%s  ·  попадания %d:%d  ·  %d с" % [mode,h.name,outcome,method,int(h.delta),h.time,int(h.hits),int(h.against),int(h.seconds)]
		if h.get("details") is Dictionary:
			var info: Dictionary=h.details
			var attempts: float=float(info.get("attempts",0.0))
			var accuracy: String="—" if attempts<=0.0 else "%.0f%%" % (100.0*float(info.get("clean",0.0))/attempts)
			entry+="\nТочность: %s · блоки: %d · урон: %.1f / %.1f · расход SP: %.1f" % [accuracy,int(info.get("blocks",0)),float(info.get("damage",0.0)),float(info.get("received",0.0)),float(info.get("spent",0.0))]
			var gains: Array=League.clean_skill(info.get("gains",[]))
			entry+="\nОпыт: атака +%.1f · защита +%.1f · темп +%.1f" % gains
		make_label(history,entry,14)
	make_label(rewards,"Текущий титул: "+l.title(),20)
	make_label(rewards,"Кубки: %d  ·  Финалы: %d  ·  Лучший рейтинг: %d  ·  Серия: %d  ·  KO: %d" % [l.cups,l.finals,l.peak,l.best_streak,l.kos],14)
	for award in League.AWARDS:
		make_label(rewards,("✓ " if award[0] in l.awards else "○ ")+str(award[1])+"  —  "+str(award[2]),16)

	make_label(career,"БОЕВОЕ МАСТЕРСТВО",20)
	make_label(career,"Мастерство развивается за настоящие попадания, успешную защиту и активные завершённые поединки. У NPC, с которыми ты сражаешься, опыт тоже сохраняется. Пустое ожидание, добивание и выход из боя очков не дают.",14)
	var labels: Array=["Атака · скорость до +10%","Защита · эффективность блока до +15%","Темп · расход энергии до −10%, восстановление до +10%"]
	for i in range(3):
		make_label(career,"%s · %.1f / 100" % [labels[i],float(l.skills[i])],16)
		var bar:=ProgressBar.new()
		bar.max_value=100.0
		bar.value=float(l.skills[i])
		bar.show_percentage=false
		bar.custom_minimum_size.y=12
		career.add_child(bar)
	make_label(career,"ТЕКУЩАЯ ФОРМА",18)
	make_label(career,fighter_text(own),16)
	make_label(career,"Усталость после боя переносится на тренировки. Перед следующим поединком восстановись на лавке или просто отдохни.",14)
	UI.wire_feedback(self)

func fighter_text(fighter: Fighter) -> String:
	return "HP %.0f · SP %.0f/%.0f · удар %.1f / %.1f · темп %.0f%%" % [fighter.max_health,fighter.stamina,fighter.max_stamina,fighter.attack_damage(Fighter.QUICK),fighter.attack_damage(Fighter.HEAVY),fighter.speed_scale*100.0]
