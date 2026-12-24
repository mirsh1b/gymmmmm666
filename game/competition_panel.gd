extends Control
## Courtside board. Membership, eligibility, scoring, rewards and the event
## clock belong to Game; browsing pages never starts, records or pays an attempt.
const Club=preload("res://club_ui.gd")
const UI=preload("res://ui_motion.gd")
const PAGES=["Участие","Таблица","Прошлый турнир"]
var game:Node
var frame:PanelContainer
var body:VBoxContainer
var title:Label
var status:Label
var timing:Label
var tabs:Array[Button]=[]
var scroll:ScrollContainer
var sheet:VBoxContainer
var rules_toggle:Button
var rules_expanded:=false
var narrow_rules:=false
var notice:Label
var close_button:Button
var tiers:Array[Dictionary]=[]
var details:GridContainer
var result_box:VBoxContainer
var result_title:Label
var result_rows:VBoxContainer
var feedback:=""
var state:Dictionary={}
var page:=0
var timer:=0.0
var density:=1.0

func setup(owner_game:Node,parent:Control)->void:
	game=owner_game;parent.add_child(self);set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter=Control.MOUSE_FILTER_STOP
	var shade:=ColorRect.new();shade.color=Color("#081117ca");shade.mouse_filter=Control.MOUSE_FILTER_IGNORE;add_child(shade);shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frame=PanelContainer.new();add_child(frame);frame.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	body=VBoxContainer.new();frame.add_child(body);body.add_theme_constant_override("separation",8)
	body.accessibility_name="Соревнования"
	title=caption(body,"Турниры двора",28,Club.PAPER)
	status=caption(body,"",17,Club.WATER)
	timing=caption(body,"",16,Club.MUTED)
	var nav:=HBoxContainer.new();body.add_child(nav)
	for i in range(PAGES.size()):
		var b:=action(nav,PAGES[i],select_page.bind(i));tabs.append(b)
	scroll=ScrollContainer.new();scroll.follow_focus=true;scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL;body.add_child(scroll)
	sheet=VBoxContainer.new();sheet.size_flags_horizontal=Control.SIZE_EXPAND_FILL;scroll.add_child(sheet)
	details=GridContainer.new();sheet.add_child(details)
	for idx in 3:
		var tile:=PanelContainer.new();tile.add_theme_stylebox_override("panel",Club.plate(Club.PANEL,Club.LINE,10));details.add_child(tile)
		tile.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var stack:=VBoxContainer.new();tile.add_child(stack);stack.add_theme_constant_override("separation",3)
		var line:=HBoxContainer.new();stack.add_child(line)
		var name_label:=caption(line,"",20,Club.PAPER);name_label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var req:=caption(stack,"",16,Club.MUTED);var prize:=caption(stack,"",16,Club.TICKET)
		prize.size_flags_vertical=Control.SIZE_EXPAND_FILL
		var b:=action(stack,"Записаться",register_tier.bind(idx));b.theme_type_variation=&"DvorPrimary"
		tiers.append({"root":tile,"display":name_label,"action":b,"requirement":req,"prize":prize,"id":-1})
	result_box=VBoxContainer.new();sheet.add_child(result_box)
	result_title=caption(result_box,"",20,Club.PAPER)
	result_rows=VBoxContainer.new();result_box.add_child(result_rows)
	notice=caption(body,"",16,Club.TICKET)
	var bottom:=HBoxContainer.new();body.add_child(bottom)
	rules_toggle=action(bottom,"Правила",toggle_rules);rules_toggle.size_flags_horizontal=Control.SIZE_SHRINK_BEGIN
	close_button=action(bottom,"Вернуться во двор   [E / Esc]",close)
	resized.connect(fit);get_viewport().size_changed.connect(fit,CONNECT_DEFERRED)
	hide();set_process(false);UI.attach(self,close_button)

func caption(parent:Control,words:String,points:int,color:Color)->Label:
	var t:=Label.new();t.text=words;t.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;t.mouse_filter=Control.MOUSE_FILTER_IGNORE;t.add_theme_color_override("font_color",color);parent.add_child(t)
	t.set_meta("board_font",points);t.add_theme_font_size_override("font_size",roundi(points*density));return t
func action(parent:Control,words:String,callback:Callable)->Button:
	var b:=Button.new();b.text=words;b.focus_mode=Control.FOCUS_ALL;b.custom_minimum_size.y=42*density;b.size_flags_horizontal=Control.SIZE_EXPAND_FILL;b.pressed.connect(callback);b.set_meta("board_font",17);parent.add_child(b);return b
func fit()->void:
	if not is_inside_tree() or not is_instance_valid(close_button):return
	var px:=maxf(.25,get_viewport().get_stretch_transform().get_scale().y)
	density=clampf(.9/px,1.0,3.6)
	var margin:=clampf(size.y*px*.024,6.0,20.0)/px
	var preference:=float(game.PCSettings.HUD_TEXT[game.hud_text_index])
	var w:=minf((1050.0+100.0*(preference-1.0))*density,maxf(1.0,size.x-2.0*margin))
	details.columns=3 if w*px>=640 else 1
	var height:=468.0+250.0*(preference-1.0) if details.columns==3 else 670.0
	narrow_rules=size.y*px<555.0
	if narrow_rules:height=850.0
	var h:=minf(height*density,maxf(1.0,size.y-2.0*margin))
	frame.offset_left=-w*.5;frame.offset_right=w*.5;frame.offset_top=-h*.5;frame.offset_bottom=h*.5
	frame.add_theme_stylebox_override("panel",Club.plate(Club.BOARD,Club.LINE,roundi(8*density),true))
	body.add_theme_constant_override("separation",roundi(4*density));details.add_theme_constant_override("h_separation",roundi(6*density));details.add_theme_constant_override("v_separation",roundi(4*density))
	for info in tiers:info.root.add_theme_stylebox_override("panel",Club.plate(Club.PANEL,Club.LINE,roundi(6*density)))
	for t in frame.find_children("*","Control",true,false):
		if t.has_meta("board_font"):t.add_theme_font_size_override("font_size",roundi(float(t.get_meta("board_font"))*density*float(game.PCSettings.HUD_TEXT[game.hud_text_index])))
		if t is Button:t.custom_minimum_size.y=42*density
	update_rules()

func open_at_counter()->bool:
	if visible or not is_instance_valid(game) or not game.has_method("competition_status"):return false
	var snapshot:Variant=game.competition_status()
	if not snapshot is Dictionary or not bool(snapshot.get("entry",false)):return false
	state={};feedback="";page=0;rules_expanded=false;show();set_process(true);fit();refresh()
	scroll.scroll_vertical=0
	if game.has_method("sync_hud_visibility"):game.sync_hud_visibility()
	return true
func close()->void:
	if not visible:return
	hide();set_process(false);state={};feedback=""
	if is_instance_valid(game) and game.has_method("sync_menu_keys"):game.sync_menu_keys()
	if is_instance_valid(game) and game.has_method("refresh_hud"):game.refresh_hud()
func _input(e:InputEvent)->void:
	if not is_visible_in_tree():return
	if (e is InputEventJoypadButton and e.is_action_pressed("ui_cancel")) or (e is InputEventKey and e.pressed and not e.echo and e.physical_keycode in [KEY_ESCAPE,KEY_E]):
		close();get_viewport().set_input_as_handled()
func _process(dt:float)->void:
	timer+=dt
	if timer>=.3:timer=0.0;refresh()

func select_page(index:int)->void:
	page=clampi(index,0,2);scroll.scroll_vertical=0;present()
func register_tier(index:int)->void:
	if index<0 or index>=tiers.size() or not is_instance_valid(game) or not visible:return
	refresh()
	if not visible or tiers[index].action.disabled or not tiers[index].root.visible or not game.has_method("register_competition"):return
	feedback="" if bool(game.register_competition(int(tiers[index].id))) else "Не удалось записаться. Проверь допуск и время регистрации."
	refresh();present()
func refresh()->void:
	if not visible or not is_instance_valid(game) or not game.has_method("competition_status"):return
	var raw:Variant=game.competition_status()
	if not raw is Dictionary or not bool(raw.get("entry",false)):close();return
	var fresh:Dictionary=raw.duplicate(true)
	var phase:=str(fresh.get("phase",""))
	var remaining:=time_text(float(fresh.get("seconds_left",0)))
	var next:=time_text(float(fresh.get("next_in",0)))
	timing.text=("До старта: "+remaining) if phase=="registration" else (("До закрытия: "+remaining+"   ·   ") if phase=="live" else "")+"Следующий турнир: "+next
	fresh.erase("seconds_left");fresh.erase("next_in")
	if fresh==state:return
	state=fresh;present()
static func time_text(seconds:float)->String:
	var n:=maxi(0,ceili(seconds))
	return "%d:%02d:%02d"%[floori(n/3600.0),floori(n%3600/60.0),n%60] if n>=3600 else "%02d:%02d"%[floori(n/60.0),n%60]
static func score_text(score:float,units:String)->String:
	return "%.1f с"%score if units=="с" else ("%d %s"%[roundi(score),units] if not units.is_empty() else ("%.1f"%score).trim_suffix(".0"))

func present()->void:
	if not is_instance_valid(notice):return
	var phase:=str(state.get("phase",""));var discipline:=str(state.get("discipline",""))
	var phases:={"registration":"Регистрация","live":"Турнир идёт","complete":"Турнир окончен","missed":"Старт пропущен"}
	title.text="Турнир · "+discipline if not discipline.is_empty() else "Турниры двора"
	var event_name:=str(state.get("exercise_name",""))
	var weight:=float(state.get("kg",0))
	status.text="%s   /   %s%s"%[phases.get(phase,"Ожидание"),event_name,("   ·   %.1f кг"%weight) if weight>0.0 else ""]
	if not str(state.get("station_name","")).is_empty():status.text+="   ·   "+str(state.station_name)
	for i in range(tabs.size()):tabs[i].theme_type_variation=&"DvorPrimary" if i==page else &""
	details.visible=page==0;result_box.visible=page!=0
	var registered:=int(state.get("registered",-1));var available:Array=state.get("tiers",[])
	for i in 3:
		var row:Dictionary=tiers[i];row.root.visible=i<available.size()
		if not row.root.visible:continue
		var t:Dictionary=available[i];var id:=int(t.get("id",i));row.id=id
		row.display.text=str(t.get("name","Категория"))
		var eligible:=bool(t.get("eligible",false))
		row.requirement.text=("Допуск: " if eligible else "Условие: ")+str(t.get("requirement",""))
		var prizes:=PackedStringArray()
		for place in range(t.get("rewards",[]).size()):prizes.append("%d-е: %d ₽"%[place+1,int(t.rewards[place])])
		row.prize.text="Призы: "+"   /   ".join(prizes) if not prizes.is_empty() else "Без денежного приза"
		row.action.text="Вы записаны" if registered==id else ("Записаться" if phase=="registration" and registered<0 and eligible else "Недоступно")
		row.action.disabled=phase!="registration" or registered>=0 or not eligible
	if page==0:
		notice.text=feedback if not feedback.is_empty() else str(state.get("notice",""))
		if notice.text.is_empty() and bool(state.get("attempt_available",false)):notice.text="Попытка доступна у указанного снаряда."
	else:
		var chosen:Dictionary=state if page==1 else state.get("last",{})
		result_title.text="Результаты турнира" if page==1 else ("Последний турнир · "+str(chosen.get("discipline","")) if not chosen.is_empty() else "Прошлого результата пока нет")
		render_standings(chosen.get("standings",[]),str(chosen.get("units","")))
		var award:=int(chosen.get("paid",0))
		var final_score:=not chosen.is_empty() and (page==2 or phase in ["complete","missed"])
		if final_score:
			var place:=int(chosen.get("place",0))
			var result:=("%d-е место"%place) if place>0 else ""
			if result.is_empty():
				for standing in chosen.get("standings",[]):
					if standing is Dictionary and bool(standing.get("player",false)) and int(standing.get("place",0))>0:
						result="%d-е место"%int(standing.place);break
			notice.text=(result if not result.is_empty() else "Нет зачтённого результата")+"   ·   "+("Приз: %d ₽"%award if award>0 else "Без денежного приза")
		else:notice.text=str(chosen.get("notice",""))
	update_rules()

func toggle_rules()->void:
	rules_expanded=not rules_expanded;update_rules()

func update_rules()->void:
	var optional:=narrow_rules and page==0 and feedback.is_empty() and not notice.text.is_empty()
	rules_toggle.visible=optional
	rules_toggle.text="Скрыть правила" if rules_expanded else "Правила"
	notice.visible=not notice.text.is_empty() and (not optional or rules_expanded)
func render_standings(rows:Array,units:String)->void:
	for child in result_rows.get_children():result_rows.remove_child(child);child.queue_free()
	if rows.is_empty():
		caption(result_rows,"Здесь появятся зачтённые результаты.",16,Club.MUTED);return
	for raw in rows:
		if not raw is Dictionary:continue
		var row:=HBoxContainer.new();result_rows.add_child(row)
		var color:=Club.TICKET if bool(raw.get("player",false)) else Club.PAPER
		var place:=int(raw.get("place",0));var p:=caption(row,"%02d"%place if place>0 else "—",17,color)
		p.custom_minimum_size.x=43*density
		var n:=caption(row,str(raw.get("name","Спортсмен")),18,color);n.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var value:=caption(row,score_text(float(raw.get("score",0)),units),17,color);value.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT;value.autowrap_mode=TextServer.AUTOWRAP_OFF
