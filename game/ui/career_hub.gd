extends PanelContainer
## One desktop index over the actual career systems. Destinations either show live data or open its original editor.
const UI=preload("res://ui_motion.gd")
const District=preload("res://district_map.gd")
const Origins=preload("res://npc_origins.gd")
const PC=preload("res://pc_desktop.gd")
const Book=preload("res://record_book.gd")
const Catalog=preload("res://cosmetic_catalog.gd")
const PAGES=["Профиль","Характеристики","Состояние","Дневник","Графики","Рекорды","Питание","Инвентарь","Календарь","Задания","Турниры","Рейтинг","Знакомые","Карта","Настройки"]
var g:Node
var contents:VBoxContainer
var title:Label
var close:Button
var nav:OptionButton
var current:=""
class MapPlot extends Control:
	var position_xz:=Vector2.ZERO
	func _draw()->void:
		var ext:=Rect2(-37,-34,74,78);var ratio:=minf(size.x/ext.size.x,size.y/ext.size.y)
		var offset:Vector2=(size-ext.size*ratio)*.5-ext.position*ratio
		for key in District.FACILITIES:
			var zone:Rect2=District.FACILITIES[key];var rect:=Rect2(offset+zone.position*ratio,zone.size*ratio)
			draw_rect(rect,Color("#39434b"));draw_rect(rect,Color("#aab5bf"),false,1.)
			var names={"gym":"Зал","workout":"Двор","grocery":"Магазин","sports":"Спорт"}
			draw_string(ThemeDB.fallback_font,rect.position+Vector2(3,14),names.get(key,key),HORIZONTAL_ALIGNMENT_LEFT,-1,12)
		var at:=offset+position_xz*ratio;draw_circle(at,4.,Color("#efb264"))
		draw_string(ThemeDB.fallback_font,at+Vector2(7,4),"Ты",HORIZONTAL_ALIGNMENT_LEFT,-1,12)
func label(parent:Node,t:String,points:int=17)->Label:
	var l:=Label.new();l.text=t;l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;l.add_theme_font_size_override("font_size",points);parent.add_child(l);return l
func setup(game:Node)->void:
	g=game;name="CareerHub";set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);mouse_filter=Control.MOUSE_FILTER_STOP
	var margin:=MarginContainer.new();add_child(margin)
	for d in ["left","right","top","bottom"]:margin.add_theme_constant_override("margin_"+d,20)
	var page:=VBoxContainer.new();margin.add_child(page);page.add_theme_constant_override("separation",10)
	var header:=HBoxContainer.new();page.add_child(header)
	title=label(header,"Карьера",27);title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	close=Button.new();close.text="Закрыть · Esc";close.pressed.connect(dismiss);header.add_child(close)
	nav=OptionButton.new();nav.name="CareerSection";nav.size_flags_horizontal=Control.SIZE_EXPAND_FILL;page.add_child(nav)
	for id in PAGES:nav.add_item(id)
	nav.item_selected.connect(func(i:int):show_section(PAGES[i]))
	var scroll:=ScrollContainer.new();scroll.follow_focus=true;scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL;scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED;page.add_child(scroll)
	contents=VBoxContainer.new();contents.size_flags_horizontal=Control.SIZE_EXPAND_FILL;contents.add_theme_constant_override("separation",10);scroll.add_child(contents)
	hide();UI.attach(self,nav)
func present()->void:
	if not is_instance_valid(g) or g.mounted or g.modal_ui_open():return
	g.bag_open=false;g.refresh_bag();show_section("Профиль");nav.select(0);show();g.sync_hud_visibility()
func dismiss()->void:hide();g.sync_hud_visibility();g.sync_menu_keys()
func go(cb:Callable)->void:dismiss();cb.call()
func action(t:String,cb:Callable)->void:
	var button:=Button.new();button.text=t;button.pressed.connect(cb);contents.add_child(button)
func show_section(id:String)->void:
	current=id;title.text="Карьера  /  "+id
	for child in contents.get_children():contents.remove_child(child);child.queue_free()
	match id:
		"Профиль":
			label(contents,"%s · %d см · %.1f кг"%[g.nickname,g.height_cm,g.body_mass()],21)
			label(contents,"Тренировки: %.1f мин  ·  Кошелёк: %d ₽"%[g.total_training/60.,g.economy.balance])
			action("Открыть персонажа",func():go(g.open_character_menu))
		"Характеристики":
			for i in range(g.MUSCLES.size()):label(contents,"%s   ·   сила %.1f   ·   выносливость %.1f"%[g.MUSCLES[i],g.strength[i],g.endurance[i]])
		"Состояние":
			label(contents,"Усталость мышц · максимум %.0f%%"%g.max_fatigue())
			for i in range(g.MUSCLES.size()):label(contents,"%s   %.0f%%"%[g.MUSCLES[i],g.fatigue[i]])
		"Дневник","Графики","Рекорды","Рейтинг":
			var pages={"Дневник":Book.OVERVIEW,"Графики":Book.HISTORY,"Рекорды":Book.RECORDS,"Рейтинг":Book.RANKING}
			if id=="Графики":label(contents,"Замеров прогресса: %d"%g.progress_history.size())
			if id=="Рекорды":label(contents,"Сохранено результатов: %d"%g.records.size())
			action("Открыть: "+id,func():go(g.open_journal.bind(pages[id])))
		"Питание":
			var v:Dictionary=g.nutrition.status();label(contents,"Энергия: %.0f / %.0f ккал"%[v.kcal,v.max_kcal])
			if int(v.remaining)>0:label(contents,"Активный эффект: %s · осталось %d единиц работы"%[g.CampusShop.item_title(v.boost_id),v.remaining])
			action("Открыть рюкзак",func():go(g.toggle_bag))
		"Инвентарь":
			for key in g.economy.STOCK_IDS:label(contents,"%s  × %d"%[g.CampusShop.item_title(key),int(g.economy.stock.get(key,0))])
			action("Открыть рюкзак",func():go(g.toggle_bag))
		"Календарь","Турниры":
			var data:Dictionary=g.sport_meet.data()
			label(contents,"Турнир №%d  ·  %s"%[data.id,data.exercise_name],21)
			var phases={"registration":"Регистрация","live":"Идёт попытка","complete":"Завершён","missed":"Регистрация закрыта"}
			label(contents,"%s · следующая смена через %.0f игровых секунд"%[phases.get(data.phase,data.phase),data.next_in])
			label(contents,str(data.station_name));label(contents,str(data.notice))
			for row in data.tiers:label(contents,"%s  ·  %s"%[row.name,row.requirement])
		"Задания":
			label(contents,g.economy.contract_text())
			if g.has_method("open_quest_board"):action("Открыть спортивные задания",func():go(Callable(g,"open_quest_board")))
			action("Прогресс целей и достижения",func():go(g.open_journal.bind(Book.ACHIEVEMENTS)))
		"Знакомые":
			var rows:Array=g.npc_crowd.profiles if is_instance_valid(g.npc_crowd) and g.npc_crowd.authority else []
			if rows.is_empty() and is_instance_valid(g.online_connection):rows=g.online_connection.npc_profiles
			var role:String=str(g.online_connection.role) if is_instance_valid(g.online_connection) and g.online_connection.ready_online else "solo"
			var c:=0
			for p in rows:
				if not p is Dictionary:continue
				var rel:Dictionary=p.get("relations",{}).get(role,{})
				if int(rel.get("meetings",0))<=0 and int(rel.get("shared",0))<=0 and int(rel.get("wins",0))+int(rel.get("losses",0))<=0:continue
				c+=1;label(contents,Origins.display_name(p)+" · встреч: %d / доверие %.0f"%[int(rel.get("meetings",0)),float(rel.get("trust",0))])
			if c==0:label(contents,"Пока нет записанных знакомств. Заговори со спортсменом во дворе.")
		"Карта":
			label(contents,"Район: "+str(g.yard.park.zone_at(g.athlete.position)))
			var map:=MapPlot.new();map.position_xz=Vector2(g.athlete.position.x,g.athlete.position.z);map.custom_minimum_size=Vector2(280,285);contents.add_child(map)
		"Настройки":
			action("Открыть настройки игры",func():go(g.toggle_visual_settings))
	UI.scale_text(contents,float(PC.HUD_TEXT[g.hud_text_index]))
	preload("res://ui/accessibility.gd").apply_contrast(contents)
