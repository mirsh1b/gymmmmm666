extends Control
## Courtside board. Membership, eligibility, scoring, rewards and the event
## clock belong to Game; browsing pages never starts, records or pays an attempt.
const Club=preload("res://club_ui.gd")
const UI=preload("res://ui_motion.gd")
const Premium=preload("res://ui/entrance/premium_ui.gd")
static var board_icons:Dictionary={}
const SeriesRules=preload("res://sport_series_rules.gd")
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
var series_layout:=false
var compact_series:=false
var mast:HBoxContainer
var clock_row:HBoxContainer
var clock_frame:PanelContainer

func setup(owner_game:Node,parent:Control)->void:
	game=owner_game;parent.add_child(self);set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter=Control.MOUSE_FILTER_STOP
	var shade:=ColorRect.new();shade.color=Color("#101917dc");shade.mouse_filter=Control.MOUSE_FILTER_IGNORE;add_child(shade);shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frame=PanelContainer.new();add_child(frame);frame.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	body=VBoxContainer.new();frame.add_child(body);body.add_theme_constant_override("separation",8)
	body.accessibility_name="Соревнования"
	mast=HBoxContainer.new();body.add_child(mast);mast.add_theme_constant_override("separation",6)
	mark(mast,"trophy",Club.TICKET,28.)
	title=caption(mast,"Турниры двора",28,Club.PAPER);title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	status=caption(body,"",17,Club.WATER)
	clock_frame=PanelContainer.new();body.add_child(clock_frame);clock_frame.mouse_filter=Control.MOUSE_FILTER_IGNORE
	clock_row=HBoxContainer.new();clock_frame.add_child(clock_row);mark(clock_row,"clock",Club.TICKET,16.)
	timing=caption(clock_row,"",16,Club.PAPER);timing.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var nav:=HBoxContainer.new();body.add_child(nav)
	for i in range(PAGES.size()):
		var b:=action(nav,PAGES[i],select_page.bind(i));b.icon=board_icon(["trophy","podium","history"][i]);tabs.append(b)
	scroll=ScrollContainer.new();scroll.follow_focus=true;scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL;body.add_child(scroll)
	sheet=VBoxContainer.new();sheet.size_flags_horizontal=Control.SIZE_EXPAND_FILL;scroll.add_child(sheet)
	details=GridContainer.new();sheet.add_child(details)
	for idx in 3:
		var tile:=PanelContainer.new();tile.add_theme_stylebox_override("panel",Club.plate(Club.PANEL,Club.LINE,10));details.add_child(tile)
		tile.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var stack:=VBoxContainer.new();tile.add_child(stack);stack.add_theme_constant_override("separation",3)
		var line:=HBoxContainer.new();stack.add_child(line)
		var emblem:=mark(line,["shield","strength","trophy"][idx],tier_tone(idx),17.)
		var name_label:=caption(line,"",20,Club.PAPER);name_label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var plan_frame:=PanelContainer.new();plan_frame.mouse_filter=Control.MOUSE_FILTER_IGNORE;stack.add_child(plan_frame);plan_frame.hide()
		var card:=caption(plan_frame,"",16,Club.WATER);card.hide()
		var req:=caption(stack,"",16,Club.MUTED)
		var prize_frame:=PanelContainer.new();prize_frame.mouse_filter=Control.MOUSE_FILTER_IGNORE;stack.add_child(prize_frame);prize_frame.size_flags_vertical=Control.SIZE_EXPAND_FILL
		var prize_row:=HBoxContainer.new();prize_frame.add_child(prize_row);var prize_mark:=mark(prize_row,"medal",Club.TICKET,14.)
		var prize:=caption(prize_row,"",16,Club.TICKET);prize.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var b:=action(stack,"Записаться",register_tier.bind(idx));b.theme_type_variation=&"DvorPrimary"
		tiers.append({"root":tile,"display":name_label,"action":b,"requirement":req,"plan":card,"plan_frame":plan_frame,"prize":prize,"prize_frame":prize_frame,"prize_mark":prize_mark,"emblem":emblem,"id":-1})
	result_box=VBoxContainer.new();sheet.add_child(result_box)
	var result_head:=HBoxContainer.new();result_box.add_child(result_head);mark(result_head,"podium",Club.TICKET,20.)
	result_title=caption(result_head,"",20,Club.PAPER);result_title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	result_rows=VBoxContainer.new();result_box.add_child(result_rows)
	notice=caption(body,"",16,Club.TICKET)
	var bottom:=HBoxContainer.new();body.add_child(bottom)
	rules_toggle=action(bottom,"Правила",toggle_rules);rules_toggle.size_flags_horizontal=Control.SIZE_SHRINK_BEGIN;rules_toggle.icon=board_icon("info")
	close_button=action(bottom,"Вернуться во двор   [E / Esc]",close);close_button.icon=board_icon("exit")
	resized.connect(fit);get_viewport().size_changed.connect(fit,CONNECT_DEFERRED)
	hide();set_process(false);UI.attach(self,close_button)

# Original line symbols use the same SVG stroke weight as the shared club UI;
# no stock art, fabricated medals or result values. Tier marks denote divisions.
static func board_icon(key:String)->Texture2D:
	if board_icons.has(key):return board_icons[key]
	var path:=""
	match key:
		"trophy":path='<path d="M8 4h8v6a4 4 0 0 1-8 0V4zm-4 2h4v4H6a2 2 0 0 1-2-2V6zm12 0h4v2a2 2 0 0 1-2 2h-2m-4 4v5m-4 1h8"/>'
		"clock":path='<circle cx="12" cy="13" r="8"/><path d="M12 9v4l3 2M9 2h6m-3 0v3M19 6l2-2"/>'
		"shield":path='<path d="M12 3 4 6v5c0 5 3 8 8 10 5-2 8-5 8-10V6l-8-3zM8 12l3 3 5-6"/>'
		"podium":path='<path d="M3 11h6v10H3zm6-6h6v16H9zm6 9h6v7h-6zM12 2h.1"/>'
		"history":path='<path d="M4 8a9 9 0 1 1-1 7M4 3v5h5m3 0v5l4 2"/>'
		"medal":path='<path d="M8 3h8l-1 6m-6 0L8 3"/><circle cx="12" cy="15" r="6"/><path d="m12 12 1 2 2 .3-1.6 1.5.4 2-1.8-1-1.8 1 .4-2L9 14.3l2-.3z"/>'
		_:return Premium.icon(key)
	var svg:='<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64" viewBox="0 0 24 24"><g fill="none" stroke="white" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round">'+path+'</g></svg>'
	var img:=Image.new();if img.load_svg_from_string(svg)!=OK:return null
	var texture:=ImageTexture.create_from_image(img);board_icons[key]=texture;return texture

static func tier_tone(index:int)->Color:
	return [Club.WATER,Color("#a8b8ba"),Club.TICKET][clampi(index,0,2)]

func mark(parent:Control,key:String,tone:Color,points:float)->TextureRect:
	var icon:=TextureRect.new();parent.add_child(icon);icon.texture=board_icon(key);icon.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;icon.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter=Control.MOUSE_FILTER_IGNORE;icon.self_modulate=tone;icon.size_flags_vertical=Control.SIZE_SHRINK_CENTER;icon.set_meta("board_symbol",points)
	icon.custom_minimum_size=Vector2.ONE*roundi(points*density);return icon

func slim_plate(bg:Color,edge:Color)->StyleBoxFlat:
	# No vertical padding in existing measured card slots.
	var skin:=Premium.plate(bg,edge,density,0.,6.);return skin

func caption(parent:Control,words:String,points:int,color:Color)->Label:
	var t:=Label.new();t.text=words;t.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;t.mouse_filter=Control.MOUSE_FILTER_IGNORE;t.add_theme_color_override("font_color",color);parent.add_child(t)
	t.set_meta("board_font",points);t.add_theme_font_size_override("font_size",roundi(points*density*float(game.PCSettings.HUD_TEXT[game.hud_text_index])));return t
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
	var height:float=(700.0+120.0*(preference-1.0)) if series_layout else (468.0+250.0*(preference-1.0) if details.columns==3 else 670.0)
	narrow_rules=size.y*px<555.0
	compact_series=series_layout and narrow_rules and preference>=1.25
	status.visible=not (compact_series and str(state.get("phase",""))=="registration")
	if narrow_rules:height=850.0
	var h:=minf(height*density,maxf(1.0,size.y-2.0*margin))
	frame.offset_left=-w*.5;frame.offset_right=w*.5;frame.offset_top=-h*.5;frame.offset_bottom=h*.5
	frame.add_theme_stylebox_override("panel",Premium.plate(Club.BOARD,Club.LINE,density,8.,12.,true))
	body.add_theme_constant_override("separation",roundi(4*density));details.add_theme_constant_override("h_separation",roundi(6*density));details.add_theme_constant_override("v_separation",roundi(4*density))
	mast.add_theme_constant_override("separation",roundi(6*density));clock_row.add_theme_constant_override("separation",roundi(5*density));clock_frame.add_theme_stylebox_override("panel",slim_plate(Club.INK,Club.LINE))
	for i in tiers.size():
		var info:Dictionary=tiers[i];var tone:=tier_tone(i)
		var skin:=Premium.plate(Club.PANEL.lerp(tone,.025),Club.LINE.lerp(tone,.38),density,6.,10.);skin.border_width_top=maxi(1,roundi(2.*density));info.root.add_theme_stylebox_override("panel",skin)
		info.requirement.visible=not compact_series;info.display.add_theme_color_override("font_color",tone)
		info.plan_frame.add_theme_stylebox_override("panel",slim_plate(Club.INK,Club.LINE));info.prize_frame.add_theme_stylebox_override("panel",slim_plate(Club.PANEL.lightened(.025),Color(0,0,0,0)))
		(info.emblem.get_parent() as HBoxContainer).add_theme_constant_override("separation",roundi(4*density));(info.prize_mark.get_parent() as HBoxContainer).add_theme_constant_override("separation",roundi(4*density))
		info.emblem.visible=not compact_series;info.prize_mark.visible=not compact_series
	for t in frame.find_children("*","Control",true,false):
		if t.has_meta("board_font"):t.add_theme_font_size_override("font_size",roundi(float(t.get_meta("board_font"))*density*preference))
		if t.has_meta("board_symbol"):t.custom_minimum_size=Vector2.ONE*roundi(float(t.get_meta("board_symbol"))*density)
		if t is Button:
			t.custom_minimum_size.y=42*density
			if t.icon!=null:t.add_theme_constant_override("icon_max_width",roundi(14*density));t.add_theme_constant_override("h_separation",roundi(5*density))
	update_rules()

func open_at_counter()->bool:
	if visible or not is_instance_valid(game) or not game.has_method("competition_status"):return false
	var snapshot:Variant=game.competition_status()
	if not snapshot is Dictionary or not bool(snapshot.get("entry",false)):return false
	series_layout=bool(snapshot.get("series",false));state={};feedback="";page=0;rules_expanded=false;show();set_process(true);fit();refresh()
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
	if compact_series and phase=="registration":timing.text="Регистрация · старт через "+remaining
	if bool(fresh.get("series",false)) and phase=="registration":
		timing.text+="   ·   Макс. повт. / удерж.   ·   ≥ допуск"
		timing.tooltip_text="Три разных раунда: максимум повторов или длительности удержания. ≥ обозначает личный рекорд для допуска. "+timing.text
		timing.accessibility_name=timing.tooltip_text
	elif bool(fresh.get("series",false)) and phase=="live":
		timing.text=("До конца раунда: " if int(fresh.get("station",-1))>=0 else "До назначения снаряда: ")+remaining+" · Новая регистрация после серии"
		timing.tooltip_text=timing.text;timing.accessibility_name=timing.text
	else:timing.tooltip_text=timing.text;timing.accessibility_name=timing.text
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
	status.visible=not (compact_series and phase=="registration")
	title.text="Турнир · "+discipline if not discipline.is_empty() else "Турниры двора"
	var event_name:=str(state.get("exercise_name",""))
	var weight:=float(state.get("kg",0))
	status.text="%s   /   %s%s"%[phases.get(phase,"Ожидание"),event_name,("   ·   %.1f кг"%weight) if weight>0.0 else ""]
	if bool(state.get("series",false)) and int(state.get("registered",-1))>=0:status.text="%s · Раунд %d/3 · %s%s"%[phases.get(phase,"Ожидание"),mini(3,int(state.get("round",1))),event_name,(" · %.1f кг"%weight) if weight>0. else ""]
	if not str(state.get("station_name","")).is_empty() and (not bool(state.get("series",false)) or int(state.get("station",-1))>=0):status.text+="   ·   "+str(state.station_name)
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
		var plan:Array=t.get("plan",[])
		var lines:PackedStringArray=[]
		for k in range(plan.size()):
			var spec:Dictionary=plan[k]
			var load:float=float(spec.get("kg",0.))
			var target:int=int(spec.get("required",0))
			var rule:String=("≥%d %s"%[target,spec.units]) if target>0 else str(spec.units)
			var exercise:int=int(spec.exercise)
			var short:String={2:"Выход силой",3:"Уголок",6:"Жим",21:"Передний вис: тяга"}.get(exercise,str(spec.name))
			lines.append("%d. %s%s · %s"%[k+1,short,(" %d кг"%int(load)) if load>0 else "",rule])
		row.plan.text="\n".join(lines);row.plan.visible=not plan.is_empty();row.plan_frame.visible=row.plan.visible
		var full:PackedStringArray=[]
		for spec in plan:full.append(SeriesRules.caption(spec)+(" · допуск %d %s"%[int(spec.required),spec.units] if int(spec.required)>0 else ""))
		row.plan.tooltip_text="\n".join(full);row.plan.accessibility_name=row.plan.tooltip_text
		if not plan.is_empty():
			row.requirement.text="Допуск открыт" if eligible else "Нужны рекорды"
			row.requirement.visible=not compact_series
			row.action.tooltip_text=SeriesRules.requirement(plan)
		var prizes:=PackedStringArray()
		for place in range(t.get("rewards",[]).size()):prizes.append("%d-е: %d ₽"%[place+1,int(t.rewards[place])])
		row.prize.text="Призы: "+"   /   ".join(prizes) if not prizes.is_empty() else "Без денежного приза"
		if not plan.is_empty() and not prizes.is_empty():
			row.prize.tooltip_text=row.prize.text;row.prize.accessibility_name=row.prize.text
			var compact:PackedStringArray=[]
			for amount in t.rewards:compact.append(str(int(amount)))
			row.prize.text="1–3: "+" / ".join(compact)+" ₽"
		row.action.text="Вы записаны" if registered==id else ("Записаться" if phase=="registration" and registered<0 and eligible else ("Нужны рекорды" if compact_series and phase=="registration" and registered<0 and not eligible else "Недоступно"))
		row.action.disabled=phase!="registration" or registered>=0 or not eligible
		row.action.accessibility_name=row.action.text+" · "+row.display.text+" · "+row.requirement.text
	if page==0:
		notice.text=feedback if not feedback.is_empty() else str(state.get("notice",""))
		if notice.text.is_empty() and bool(state.get("attempt_available",false)):notice.text="Попытка доступна у указанного снаряда."
	else:
		var chosen:Dictionary=state if page==1 else state.get("last",{})
		result_title.text="Результаты турнира" if page==1 else ("Последний турнир · "+str(chosen.get("discipline","")) if not chosen.is_empty() else "Прошлого результата пока нет")
		render_standings(chosen.get("standings",[]),str(chosen.get("units","")))
		if chosen.get("rounds",[]) is Array:
			for k in range(chosen.get("rounds",[]).size()):
				if not chosen.rounds[k] is Dictionary:continue
				var current_round:Dictionary=chosen.rounds[k]
				caption(result_rows,"Раунд %d. %s"%[k+1,SeriesRules.caption(current_round)],16,Club.WATER)
				append_standings(current_round.get("standings",[]),str(current_round.get("units","")))
		if page==1 and bool(chosen.get("series",false)) and phase=="live":
			caption(result_rows,"Текущий раунд · "+str(chosen.get("exercise_name","")),16,Club.WATER)
			append_standings(chosen.get("round_standings",[]),str(chosen.get("round_units","")))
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
	append_standings(rows,units)

func append_standings(rows:Array,units:String)->void:
	if rows.is_empty():
		caption(result_rows,"Здесь появятся зачтённые результаты.",16,Club.MUTED);return
	for raw in rows:
		if not raw is Dictionary:continue
		var row:=HBoxContainer.new();result_rows.add_child(row)
		var color:=Club.TICKET if bool(raw.get("player",false)) else Club.PAPER
		var place:=int(raw.get("place",0));var p:=caption(row,"%02d"%place if place>0 else "—",17,color)
		p.custom_minimum_size.x=43*density;p.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		var rank_plate:=Panel.new();p.add_child(rank_plate);rank_plate.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);rank_plate.show_behind_parent=true;rank_plate.mouse_filter=Control.MOUSE_FILTER_IGNORE
		rank_plate.add_theme_stylebox_override("panel",slim_plate(Club.INK,Club.TICKET if bool(raw.get("player",false)) else Club.LINE))
		var n:=caption(row,str(raw.get("name","Спортсмен")),18,color);n.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var value:=caption(row,score_text(float(raw.get("score",0)),units),17,color);value.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT;value.autowrap_mode=TextServer.AUTOWRAP_OFF
