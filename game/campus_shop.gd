extends Control
# One private player wallet. This view cannot spend unless the athlete is at its counter.
const Map=preload("res://district_map.gd")
const Wallet=preload("res://economy.gd")
const Gear=preload("res://cosmetic_catalog.gd")
const Club=preload("res://club_ui.gd")
const Motion=preload("res://ui_motion.gd")
const Nutrition=preload("res://sport_nutrition.gd")
# The nutrition catalogue is authoritative for food and finite training
# effects. These two stationary-recovery items retain their original effects.
const RECOVERY={
	"drink":["Вода","−25 усталости хвата и взрывной силы."],
	"massage":["Талон на массаж","−60 усталости мышц, хвата и взрывной силы."]
}
var game: Node
var store:=""
var heading: Label
var wallet: Label
var energy:Label
var note: Label
var close_button: Button
var buttons: Dictionary={}
var product_rows:Dictionary={}
var product_copy:Dictionary={}
var shelf_filter:HFlowContainer
var tabs:Array[Button]=[]
var product_icons:Dictionary={}
var purchase_list:VBoxContainer
var shop_frame:PanelContainer
var shell:VBoxContainer
var density:=0.0
var shelf:=0
const SECTIONS:={"sports":["Все","Расходники","Экипировка"],"grocery":["Все","Еда","Напитки"]}

static func catalog(id: String) -> Array:
	if id not in ["grocery","sports"]:return []
	var items:Array=["drink"] if id=="grocery" else ["massage"]
	for key in Nutrition.ITEMS:
		if Nutrition.ITEMS[key].shop==id:items.append(key)
	if id=="sports":
		for key in Wallet.PRICES:
			var pair:=str(key).split(":")
			if Gear.REQUIREMENTS[int(pair[0])][int(pair[1])]=="":items.append(key)
	return items

static func item_title(item: String) -> String:
	if Nutrition.ITEMS.has(item):return str(Nutrition.ITEMS[item].name)
	if RECOVERY.has(item):return str(RECOVERY[item][0])
	var parts:=item.split(":")
	return "%s · %s"%[Gear.CATEGORIES[int(parts[0])],Gear.ITEMS[int(parts[0])][int(parts[1])]]

static func item_description(item:String)->String:
	if Nutrition.ITEMS.has(item):return str(Nutrition.ITEMS[item].description)
	if RECOVERY.has(item):return str(RECOVERY[item][1])
	return "После покупки можно надеть в шкафчике."

static func energy_text(data:Dictionary)->String:
	if not data.has("kcal") or not data.has("max_kcal"):return ""
	var text:="Запас: %d / %d игровых ккал"%[floori(float(data.kcal)),roundi(float(data.max_kcal))]
	var buff:=str(data.get("boost_id",""))
	if Nutrition.ITEMS.has(buff) and int(data.get("remaining",0))>0:
		text+="   ·   "+item_title(buff)+": ещё %d чистых единиц"%int(data.remaining)
	return text

func setup(owner_game: Node, parent: Control) -> void:
	game=owner_game
	parent.add_child(self)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter=Control.MOUSE_FILTER_STOP
	var backdrop:=ColorRect.new()
	backdrop.color=Color(0.03,0.07,0.08,0.64)
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shell=game.panel(self,Vector4(.5,.5,.5,.5),Vector4.ZERO)
	shop_frame=shell.get_parent() as PanelContainer
	shell.add_theme_constant_override("separation",10)
	Club.folio(shell,"04","МАГАЗИНЫ РАЙОНА")
	var header:=HBoxContainer.new();shell.add_child(header)
	heading=game.label(header,"",29);heading.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	wallet=game.label(header,"",18);wallet.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	# In a horizontal container a wrapping label reports almost no intrinsic
	# width. Reserve the complete price line so the catalogue is not squeezed
	# below a wallet that has stacked one letter per row.
	wallet.autowrap_mode=TextServer.AUTOWRAP_OFF
	wallet.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	wallet.add_theme_color_override("font_color",Club.TICKET)
	energy=game.label(shell,"",16);energy.add_theme_color_override("font_color",Club.WATER)
	shelf_filter=HFlowContainer.new()
	shell.add_child(shelf_filter)
	shelf_filter.add_theme_constant_override("h_separation",6)
	var group:=ButtonGroup.new()
	for i in 3:
		var tab:Button=game.hud_action(shelf_filter,SECTIONS.sports[i],select_shelf.bind(i))
		tab.toggle_mode=true;tab.button_group=group;tab.focus_mode=Control.FOCUS_ALL
		tabs.append(tab)
	purchase_list=game.hud_scroll(shell)
	purchase_list.add_theme_constant_override("separation",8)
	for key in catalog("grocery")+catalog("sports"):
		var id:=str(key)
		var tile:=PanelContainer.new()
		tile.add_theme_stylebox_override("panel",Club.plate(Club.PANEL,Club.LINE,10));purchase_list.add_child(tile)
		var row:=HBoxContainer.new();row.add_theme_constant_override("separation",12);tile.add_child(row)
		var icon:=preload("res://shop_item_picture.gd").new()
		icon.item=id;icon.tooltip_text=item_title(id);row.add_child(icon);product_icons[id]=icon
		var copy:=VBoxContainer.new();copy.size_flags_horizontal=Control.SIZE_EXPAND_FILL;row.add_child(copy)
		var title:Label=game.label(copy,item_title(id),20);title.add_theme_color_override("font_color",Club.PAPER)
		var info:Label=game.label(copy,"",16);info.add_theme_color_override("font_color",Club.MUTED)
		var b:Button=game.hud_action(row,"",buy.bind(id),true)
		b.size_flags_horizontal=Control.SIZE_SHRINK_END;b.size_flags_vertical=Control.SIZE_SHRINK_CENTER
		b.custom_minimum_size=Vector2(152,42);b.focus_mode=Control.FOCUS_ALL;b.accessibility_name=item_title(id)
		product_rows[id]=tile;product_copy[id]=info;buttons[id]=b
	note=game.label(shell,"",16);note.add_theme_color_override("font_color",Club.WATER)
	close_button=game.hud_action(shell,"Выйти из магазина  [E / Esc]",close)
	close_button.focus_mode=Control.FOCUS_ALL
	get_viewport().size_changed.connect(fit_store,CONNECT_DEFERRED)
	resized.connect(fit_store)
	hide();Motion.attach(self,close_button)

func select_shelf(index:int)->void:
	shelf=clampi(index,0,2)
	for i in tabs.size():
		tabs[i].set_pressed_no_signal(i==shelf)
		tabs[i].theme_type_variation=&"DvorSelection" if i==shelf else &""
	if is_instance_valid(purchase_list):(purchase_list.get_parent() as ScrollContainer).scroll_vertical=0
	if visible:refresh()

func fit_store()->void:
	if not is_inside_tree() or not is_instance_valid(shop_frame) or not is_instance_valid(close_button):return
	var px:=maxf(.25,get_viewport().get_stretch_transform().get_scale().y)
	var f:=clampf(.90/px,1.0,3.6)
	var margin:=clampf(size.y*px*.026,6,20)/px
	var w:=minf(880*f,size.x-margin*2.0)
	var h:=minf((630.0 if store=="sports" else 490.0)*f,size.y-margin*2.0)
	shop_frame.offset_left=-w*.5;shop_frame.offset_right=w*.5;shop_frame.offset_top=-h*.5;shop_frame.offset_bottom=h*.5
	if is_equal_approx(density,f):return
	density=f
	Motion.scale_text(shop_frame,f)
	shop_frame.add_theme_stylebox_override("panel",Club.plate(Club.BOARD,Club.LINE,roundi(16*f),true))
	shell.add_theme_constant_override("separation",roundi(9*f))
	purchase_list.add_theme_constant_override("separation",roundi(7*f))
	for id in buttons:
		buttons[id].custom_minimum_size=Vector2(152,42)*f
		product_rows[id].add_theme_stylebox_override("panel",Club.plate(Club.PANEL,Club.LINE,roundi(10*f)))
	for tab in tabs:tab.custom_minimum_size.y=40*f
	for icon in product_icons.values():icon.custom_minimum_size=Vector2(62,60)*f
	close_button.custom_minimum_size.y=44*f

func nearby() -> String:
	if not is_instance_valid(game) or not is_instance_valid(game.athlete): return ""
	return Map.shop_at(game.athlete.position)

func enter() -> bool:
	var place:=nearby()
	if place.is_empty() or visible or not game.session_ready or game.returning_to_menu or game.modal_ui_open() or game.mounted or game.dismounting or game.watch_id>=0 or game.death_time>0.0 or game.slip_time>0.0 or game.collision_fall_time>=0.0 or game.npc_crowd.duel_active():return false
	store=place
	for i in tabs.size():
		tabs[i].text=SECTIONS[store][i]
		tabs[i].accessibility_name="Раздел: "+tabs[i].text
	select_shelf(0)
	(purchase_list.get_parent() as ScrollContainer).scroll_vertical=0
	note.text="Покупки сохраняются в рюкзаке." if store=="grocery" else "Экипировку можно надеть в шкафчике. Расходники попадут в рюкзак."
	game.net_walk_speed=0.0
	game.resting=false
	show()
	fit_store();refresh()
	game.sync_hud_visibility()
	return true

func close() -> void:
	if not visible:return
	store=""
	hide()
	game.sync_menu_keys()
	game.refresh_hud()

func refresh() -> void:
	heading.text="Продуктовый" if store=="grocery" else "Спорттовары"
	wallet.text="Кошелёк: %d ₽"%game.economy.balance
	energy.text=energy_text(game.nutrition_status());energy.visible=not energy.text.is_empty()
	var shown:=catalog(store)
	for id in buttons:
		var b:Button=buttons[id]
		var stock:bool=Wallet.STOCK_IDS.has(id)
		var branch:int=(2 if id=="drink" else 1) if store=="grocery" else (1 if stock else 2)
		var available:bool=id in shown and (shelf==0 or shelf==branch)
		b.visible=available;product_rows[id].visible=available
		if not available:continue
		var owned: bool=not stock and game.economy.owned.has(id)
		var price:int=Wallet.stock_price(id) if stock else int(Wallet.PRICES[id])
		var claimed_stew:bool=id=="stew" and game.economy.stew_claimed
		var full: bool=stock and game.economy.stock_count(id)>=Wallet.STOCK_LIMIT
		var low:bool=game.economy.balance<price
		var description:=item_description(id)
		if stock:description+="  ·  В рюкзаке: %d"%game.economy.stock_count(id)
		if low and not owned and not full:description+="  ·  Не хватает %d ₽."%(price-game.economy.balance)
		product_copy[id].text=description
		b.text="В шкафчике" if owned else ("Рюкзак полон" if full else "Купить · %d ₽"%price)
		if id=="stew":b.text="Уже получено" if claimed_stew else "Получить бесплатно"
		b.accessibility_name="%s. %s"%[item_title(id),b.text]
		b.tooltip_text=description
		b.disabled=owned or full or low or claimed_stew

func buy(id: String) -> void:
	if not visible or store!=nearby() or id not in catalog(store) or game.returning_to_menu or game.mounted or game.death_time>0.0 or game.slip_time>0.0 or game.collision_fall_time>=0.0 or game.npc_crowd.duel_active():return
	var before:Dictionary=game.economy.snapshot()
	var success:bool
	if Wallet.STOCK_IDS.has(id):
		success=game.economy.purchase_stock(id,item_title(id))
	elif not game.economy.owned.has(id):
		var pair:=id.split(":")
		var selection:=[0,0,0,0]
		selection[int(pair[0])]=int(pair[1])
		success=game.economy.purchase_outfit(selection,game.records)
	if not success:return
	if game.save_game():
		note.text="В рюкзаке: "+item_title(id) if Wallet.STOCK_IDS.has(id) else "Добавлено в шкафчик: "+item_title(id)
	else:
		game.economy.restore(before,game.records,game.outfit,game.total_training)
		note.text="Не удалось сохранить. Деньги не списаны."
	refresh()

static func show_spark(actor: Node3D) -> void:
	var star:=Label3D.new()
	star.text="✦"
	star.modulate=Color("#ffe3a2")
	star.outline_modulate=Color("#734828")
	star.position=Vector3(0,2.25,0)
	star.billboard=BaseMaterial3D.BILLBOARD_ENABLED
	star.font_size=42
	star.outline_size=5
	star.name="CampusSpark"
	actor.add_child(star)
	var tween:=star.create_tween()
	tween.tween_interval(29.0)
	tween.tween_property(star,"modulate:a",0.0,1.0)
	tween.tween_callback(star.queue_free)
