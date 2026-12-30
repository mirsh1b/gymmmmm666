extends Control
# One private player wallet. This view cannot spend unless the athlete is at its counter.
const Map=preload("res://district_map.gd")
const Wallet=preload("res://economy.gd")
const Gear=preload("res://cosmetic_catalog.gd")
const Club=preload("res://club_ui.gd")
const Premium=preload("res://ui/entrance/premium_ui.gd")
const Editorial=preload("res://ui/editorial/editorial_ui.gd")
const Motion=preload("res://ui_motion.gd")
const Nutrition=preload("res://sport_nutrition.gd")
const HeightPurchase=preload("res://core/height_purchase.gd")
const Genetics=preload("res://genetics.gd")
const HEIGHT_SERVICE="height_service"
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
var shop_frame:PanelContainer
var shell:VBoxContainer
var density:=0.0
var shelf:=0
var category_names:=["Все","Расходники","Экипировка"]

static func catalog(id: String) -> Array:
	if id not in ["grocery","sports"]:return []
	var items:Array=["drink"] if id=="grocery" else ["massage"]
	for key in Nutrition.ITEMS:
		if Nutrition.ITEMS[key].shop==id:items.append(key)
	if id=="sports":
		items.push_front(HEIGHT_SERVICE)
		for key in Wallet.PRICES:
			var pair:=str(key).split(":")
			if Gear.REQUIREMENTS[int(pair[0])][int(pair[1])]=="":items.append(key)
	return items

static func item_title(item: String) -> String:
	if item==HEIGHT_SERVICE:return "Игровой рост +1 см"
	if Nutrition.ITEMS.has(item):return str(Nutrition.ITEMS[item].name)
	if RECOVERY.has(item):return str(RECOVERY[item][0])
	var parts:=item.split(":")
	return "%s · %s"%[Gear.CATEGORIES[int(parts[0])],Gear.ITEMS[int(parts[0])][int(parts[1])]]

static func item_description(item:String)->String:
	if item==HEIGHT_SERVICE:return "Один сантиметр роста в этой карьере. Масса, мышцы, жир и сила сохраняются. Максимум 195 см."
	if Nutrition.ITEMS.has(item):return str(Nutrition.ITEMS[item].description)
	if RECOVERY.has(item):return str(RECOVERY[item][1])
	return "После покупки можно надеть в шкафчике."

# Read-only explanation of the existing pay_work() thresholds. A boost is
# consumed by a clean unit even if that unit cannot pay its composition cost.
static func fuel_state(kcal:float)->int:
	return 2 if kcal<1.5 else (1 if kcal<3.0 else 0)

static func energy_guidance(data:Dictionary)->String:
	var fuel:=float(data.get("kcal",0.0))
	match fuel_state(fuel):
		2:return "Ккал не хватает даже на минимальную чистую единицу. Рост мышц приостановлен; сила и техника продолжают развиваться. Для роста мышц сначала еда. Усилители расходуются и без ккал."
		1:return "Ккал может не хватить на следующую чистую единицу (стоимость 1,5–3 ккал). Рост мышц начисляется только полностью покрытым калориями единицам. Усилители расходуются и без ккал."
	return "Рост мышц требует полной оплаты чистой единицы калориями (1,5–3 ккал). Сила и техника тренируются даже без ккал; усилители расходуются и без ккал."

static func item_context(item:String,data:Dictionary)->String:
	var text:=item_description(item)
	if item in ["protein","spark"] and fuel_state(float(data.get("kcal",0.0)))>0:
		text+=" Сначала еда, если цель — рост мышц." if fuel_state(float(data.get("kcal",0.0)))==2 else " Сейчас запас мал."
	return text

static func energy_text(data:Dictionary)->String:
	if not data.has("kcal") or not data.has("max_kcal"):return ""
	var fuel:=float(data.kcal)
	var number:="%d"%floori(fuel) if fuel>=3.0 or fuel==0.0 else ("<0,01" if fuel<.01 else "%.2f"%(floorf(fuel*100.)/100.))
	var text:="Запас: %s / %d ккал"%[number,roundi(float(data.max_kcal))]
	if fuel_state(fuel)==2:text+=" · Мышцы: пауза"
	elif fuel_state(fuel)==1:text+=" · Мало ккал"
	var buff:=str(data.get("boost_id",""))
	if Nutrition.ITEMS.has(buff) and int(data.get("remaining",0))>0:
		# Keep the remaining count visible at compact widths, including Spark.
		text+=" · "+card_title(buff)+": ещё %d ед."%int(data.remaining)
	return text

# Responsive trading counter. All displayed quantities originate in the catalogue or wallet.
const ART=preload("res://assets/editorial/market_goods.webp")
const ART_CELL=Vector2(192,216)
const ART_IDS=["drink","stew","snack","meal","massage","protein","spark","0:1","0:2","0:4","0:5","1:1","1:4","1:5","2:1","2:5","2:8","3:1","3:4","3:5","3:7","3:8",HEIGHT_SERVICE]
const BACK:=Editorial.INK
const TILE:=Editorial.PANEL
const LINE:=Editorial.LINE
const WHITE:=Editorial.PAPER
const SUB:=Editorial.MUTED
const GREEN:=Editorial.ACID
const AMBER:=Editorial.ACID
var icons:Dictionary={}
var titles:Dictionary={}
var stocks:Dictionary={}
var shelf_filter:BoxContainer
var chips:Array[Button]=[]
var counter:Label
var focus_note:Label
var imprint:Label
var search_box:LineEdit
var scroll:ScrollContainer
var purchase_list:GridContainer
var bar:BoxContainer
var no_results:Label
var theme_key:=""
var inspect_id:=""
var footer_panel:PanelContainer
var mast:VBoxContainer
var slim:=false
var accent:=GREEN
var premium_header:HBoxContainer
var wallet_panel:PanelContainer
var wallet_stack:VBoxContainer
var wallet_icon:TextureRect
var wallet_caption:Label
var energy_row:HBoxContainer
var energy_icon:TextureRect
var energy_meter:ProgressBar
var filter_panel:PanelContainer
var search_row:HBoxContainer
var search_icon:TextureRect
var count_panel:PanelContainer
var inspector_row:HBoxContainer
var inspector_icon:TextureRect
var art_frames:Dictionary={}
var market_body:HBoxContainer
var market_sidebar:VBoxContainer
var gallery_mode:=false
var gallery_requested:=true
var view_toggle:Button
var selected_art:TextureRect
var selected_title:Label
var inspection_column:VBoxContainer
var inspector_scroll:ScrollContainer
var product_upper:Dictionary={}
var product_lower:Dictionary={}
# Grocery decision dashboard. Every displayed numeric value comes from the
# authoritative catalogue, live nutrition status or private player wallet.
var food_summary:PanelContainer
var food_stats:HBoxContainer
var food_reserve:Label
var food_mode:Label
var food_boost:Label
var food_guide_button:Button
var food_guide_actions:HBoxContainer
var food_compare_jump:Button
var food_rules_jump:Button
var food_scroll_button:Button
var food_guide:ScrollContainer
var food_guide_stack:VBoxContainer
var food_guidance:Label
var food_comparison:Dictionary={}
var food_guide_open:=false
var food_guide_labels:Array[Label]=[]
var food_guide_cards:Array[PanelContainer]=[]
var food_guide_product_names:Dictionary={}
var food_guide_product_details:Dictionary={}

static func food_order()->Array:
	var ids:Array=["snack","meal","stew","drink"]
	for id in catalog("grocery"):
		if id not in ids:ids.append(id)
	return ids

static func food_value(id:String,data:Dictionary,full:=true)->String:
	if not Nutrition.ITEMS.has(id) or not Nutrition.ITEMS[id].has("kcal"):return "Хват и взрыв"
	var item:Dictionary=Nutrition.ITEMS[id]
	var price:int=Wallet.stock_price(id)
	var gain:=maxf(0.,minf(float(item.kcal),float(data.get("max_kcal",0.))-float(data.get("kcal",0.))))
	if price==0:return "Один раз за карьеру" if full else "1 раз в карьере"
	var tier:="Бюджет · " if id=="snack" else ("Качество · " if id=="meal" and data.has("quality_kcal") else "")
	var nominal:="%s%d ккал/₽"%[tier,roundi(float(item.kcal)/float(price))]
	return nominal+"\nВ запас +%d ккал"%floori(gain) if full else "%d ккал/₽"%roundi(float(item.kcal)/float(price))

func food_metric(parent:Control,caption:String)->Label:
	var col:=VBoxContainer.new();parent.add_child(col);col.size_flags_horizontal=Control.SIZE_EXPAND_FILL;col.add_theme_constant_override("separation",0)
	copy(col,caption,12,SUB,false)
	var value:=copy(col,"",17,WHITE,false);value.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	return value

func build_food_dashboard()->void:
	food_summary=PanelContainer.new();shell.add_child(food_summary)
	food_stats=HBoxContainer.new();food_summary.add_child(food_stats)
	food_reserve=food_metric(food_stats,"ЗАПАС ЭНЕРГИИ")
	food_mode=food_metric(food_stats,"СОСТОЯНИЕ")
	food_boost=food_metric(food_stats,"АКТИВНЫЙ ЭФФЕКТ")
	food_guide_button=action(food_stats,"План питания",toggle_food_guide,14)
	food_guide_button.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	food_guide_button.accessibility_name="Сравнение продуктов и правила игрового питания"
	food_guide_actions=HBoxContainer.new();shell.add_child(food_guide_actions)
	food_compare_jump=action(food_guide_actions,"Сравнить продукты",jump_food_guide.bind(false),14);food_rules_jump=action(food_guide_actions,"Правила питания",jump_food_guide.bind(true),14)
	for b in [food_compare_jump,food_rules_jump]:b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	food_guide=ScrollContainer.new();shell.add_child(food_guide);food_guide.size_flags_vertical=Control.SIZE_EXPAND_FILL
	food_guide.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED;food_guide.follow_focus=true
	food_guide_stack=VBoxContainer.new();food_guide.add_child(food_guide_stack);food_guide_stack.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var title:=copy(food_guide_stack,"Сравнение рациона",23,WHITE,false);food_guide_labels.append(title)
	for id in food_order():
		var card:=PanelContainer.new();food_guide_stack.add_child(card);food_guide_cards.append(card)
		var row:=HBoxContainer.new();card.add_child(row)
		var art:=TextureRect.new();row.add_child(art);art.texture=product_texture(id);art.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;art.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED;art.set_meta("market_symbol",74.)
		var words:=VBoxContainer.new();row.add_child(words);words.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var title_line:=copy(words,"",18,WHITE,false);food_guide_labels.append(title_line);food_guide_product_names[id]=title_line
		var label:=copy(words,"",15,SUB,false);food_guide_labels.append(label);food_guide_product_details[id]=label
	var rules_title:=copy(food_guide_stack,"Как работает питание",23,WHITE,false);food_guide_labels.append(rules_title)
	food_guidance=copy(food_guide_stack,"",15,WHITE,false);food_guide_labels.append(food_guidance)
	food_guide.hide();food_summary.hide();food_guide_actions.hide()

func jump_food_guide(rules:bool)->void:
	if not food_guide.visible:return
	food_guide.scroll_vertical=roundi(food_guidance.position.y) if rules else 0

func update_food_scroll()->void:
	if not is_instance_valid(food_scroll_button):return
	var bar:=scroll.get_v_scroll_bar()
	var overflow:=visible and store=="grocery" and not gallery_mode and not food_guide_open and bar.max_value-bar.page>2.
	food_scroll_button.visible=overflow
	food_scroll_button.text="Товары ↑" if scroll.scroll_vertical>=bar.max_value-bar.page-2. else "Товары ↓"
	food_scroll_button.tooltip_text="Показать предыдущий ряд" if food_scroll_button.text.ends_with("↑") else "Показать следующий ряд"

func advance_food_scroll()->void:
	var bar:=scroll.get_v_scroll_bar()
	scroll.scroll_vertical=0 if scroll.scroll_vertical>=bar.max_value-bar.page-2. else roundi(bar.max_value-bar.page)
	update_food_scroll()

func reveal_food_purchase(id:String)->void:
	if visible and store=="grocery" and not food_guide_open and product_rows.has(id):
		scroll.ensure_control_visible(product_rows[id]);update_food_scroll()

func toggle_food_guide()->void:
	food_guide_open=not food_guide_open;food_guide.scroll_vertical=0;refresh_food_dashboard(game.nutrition_status());food_guide_button.grab_focus()

func refresh_food_dashboard(data:Dictionary)->void:
	var grocery:=store=="grocery"
	food_summary.visible=grocery
	update_food_scroll.call_deferred()
	if grocery:
		if energy.get_parent()!=food_reserve.get_parent():energy.reparent(food_reserve.get_parent(),false)
		food_reserve.hide();energy.show();energy.set_meta("market_points",17);energy.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;energy.clip_text=false;energy.text_overrun_behavior=TextServer.OVERRUN_NO_TRIMMING
	else:
		if energy.get_parent()!=energy_row:energy.reparent(energy_row,false);energy_row.move_child(energy,1)
		energy.set_meta("market_points",14);energy.autowrap_mode=TextServer.AUTOWRAP_OFF;energy.clip_text=true;energy.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	food_guide.visible=grocery and food_guide_open
	food_guide_actions.visible=food_guide.visible
	market_body.visible=not food_guide.visible
	footer_panel.visible=not food_guide.visible
	if not grocery:
		energy.add_theme_font_size_override("font_size",maxi(10,roundi(14.*float(game.PCSettings.HUD_TEXT[game.hud_text_index])*density)))
		return
	energy_row.hide()
	var fuel:=float(data.get("kcal",0.));var cap:=float(data.get("max_kcal",0.))
	food_reserve.text="%s / %d ккал"%[str(floori(fuel)) if fuel>=3. or fuel==0. else ("<0,01" if fuel<.01 else "%.2f"%(floorf(fuel*100.)/100.)),roundi(cap)]
	energy.text=food_reserve.text
	energy.add_theme_font_size_override("font_size",maxi(10,roundi(17.*float(game.PCSettings.HUD_TEXT[game.hud_text_index])*density)))
	food_mode.text=str(data.get("fat_mode", "Пауза роста" if fuel<1.5 else ("Мало ккал" if fuel<3. else "Есть энергия")))
	var effect:=str(data.get("boost_id",""))
	food_boost.text="%s · %d ед."%[card_title(effect),int(data.remaining)] if Nutrition.ITEMS.has(effect) and int(data.get("remaining",0))>0 else "Нет"
	food_guide_button.text="К товарам" if food_guide_open else "План питания"
	food_guide_button.tooltip_text="Вернуться в каталог" if food_guide_open else "Сравнить продукты и понять действующие правила питания"
	var guidance:="Покупка пополняет рюкзак. Еда из рюкзака пополняет запас, до %d ккал. Не покупайте лишнее ради переполнения: остаток сверх лимита не добавится. Чистая тренировочная единица расходует 1,5–3 ккал. Без полной оплаты рост мышц приостанавливается, сила и техника продолжают развиваться."%roundi(cap)
	if data.has("fat_mode") and data.has("growth_rate"):
		guidance+="\nСушка — оплаченная тренировка при запасе 3–2399 ккал; баланс — 2400–3600; набор — выше 3600. Это игровые зоны, не рекомендации для реального питания. Сейчас: %s · базовый темп роста мышц: %d%% (без качества и усилителя). При пустом запасе сушка не начисляется."%[food_mode.text,roundi(100.*float(data.growth_rate))]
	if data.has("quality_kcal"):
		guidance+="\nКачественная еда: %d ккал в текущем запасе."%floori(float(data.quality_kcal))
	guidance+="\nСпортпит и «Искра» — только игровые временные эффекты; не складываются. Для роста мышц всё равно требуется энергия."
	food_guidance.text=guidance
	for id in catalog("grocery"):
		food_guide_product_names[id].text="%s  ·  %d ₽"%[item_title(id),Wallet.stock_price(id)]
		food_guide_product_details[id].text="%s\n%s"%[item_description(id),food_value(id,data)]
		food_comparison[id].text=food_value(id,data,gallery_mode)
		food_comparison[id].tooltip_text=food_value(id,data)
		if Nutrition.ITEMS.has(id) and Nutrition.ITEMS[id].has("kcal"):
			var nominal:int=int(Nutrition.ITEMS[id].kcal);var refill:=floori(maxf(0.,minf(float(nominal),cap-fuel)))
			product_copy[id].text=brief(id) if refill>=nominal else "+%d из %d ккал"%[refill,nominal]
			if not gallery_mode and refill>=nominal:
				product_copy[id].text="+%d ккал"%nominal+(" · бюджет" if id=="snack" else (" · качество" if id=="meal" and data.has("quality_kcal") else ""))
			product_copy[id].tooltip_text=item_description(id)+". Сейчас в запас +%d ккал"%refill
	for l in [food_reserve,food_mode,food_boost]:l.accessibility_name=l.text


static func product_texture(id:String)->Texture2D:
	var i:=ART_IDS.find(id)
	if i<0:return null
	var tex:=AtlasTexture.new();tex.atlas=ART
	tex.region=Rect2(Vector2(i%8,floori(i/8.0))*ART_CELL,ART_CELL);tex.filter_clip=true
	return tex

func plate(bg:Color,edge:Color,pad:float,u:float,radius:int=7)->StyleBoxFlat:
	var st:=StyleBoxFlat.new();st.bg_color=bg;st.border_color=edge
	st.set_border_width_all(maxi(1,roundi(u)));st.set_corner_radius_all(roundi(mini(radius,4)*u))
	for s in [SIDE_LEFT,SIDE_RIGHT,SIDE_TOP,SIDE_BOTTOM]:st.set_content_margin(s,pad*u)
	return st

func copy(parent:Control,value:String,points:int,tint:Color,nowrap:bool=true)->Label:
	var l:=Label.new();parent.add_child(l);l.text=value;l.add_theme_color_override("font_color",tint)
	l.set_meta("market_points",points)
	l.autowrap_mode=TextServer.AUTOWRAP_OFF if nowrap else TextServer.AUTOWRAP_WORD_SMART
	if nowrap:l.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS;l.clip_text=true
	l.mouse_filter=Control.MOUSE_FILTER_IGNORE
	return l

func action(parent:Control,value:String,handler:Callable,points:int)->Button:
	var b:=Button.new();parent.add_child(b);b.text=value;b.focus_mode=Control.FOCUS_ALL;b.set_meta("market_points",points)
	b.pressed.connect(handler)
	return b

func symbol(parent:Control,key:String,tint:Color,points:float=16.)->TextureRect:
	var icon:=TextureRect.new();parent.add_child(icon);icon.texture=Premium.icon(key)
	icon.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;icon.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED;icon.mouse_filter=Control.MOUSE_FILTER_IGNORE;icon.self_modulate=tint;icon.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	icon.set_meta("market_symbol",points);return icon

func coat(b:Button,bg:Color,fg:Color,u:float,subdued:bool=false)->void:
	for slot in ["normal","hover","pressed","disabled","focus"]:
		var st:=plate(bg,LINE,3,u,7)
		if slot=="hover":st.bg_color=bg.lightened(.12)
		if slot=="pressed":st.bg_color=bg.darkened(.13)
		if slot=="disabled":st.bg_color=TILE;st.border_color=LINE
		if slot=="focus":st.draw_center=false;st.border_color=Editorial.ACID;st.set_border_width_all(maxi(2,roundi(2*u)))
		st.content_margin_left=6*u;st.content_margin_right=6*u;b.add_theme_stylebox_override(slot,st)
	for name in ["font_color","font_hover_color","font_pressed_color","font_focus_color","icon_normal_color","icon_hover_color","icon_pressed_color","icon_focus_color"]:b.add_theme_color_override(name,fg)
	b.add_theme_color_override("font_disabled_color",SUB if subdued else WHITE);b.add_theme_color_override("icon_disabled_color",SUB)

static func card_title(id:String)->String:
	if id=="spark":return "Искра"
	if id=="massage":return "Массаж"
	if id=="0:4":return "Синие в полоску"
	if not id.contains(":"):return item_title(id)
	var pair:=id.split(":");return str(Gear.ITEMS[int(pair[0])][int(pair[1])])

static func kind(id:String)->String:
	if id==HEIGHT_SERVICE:return "Игровая услуга"
	if id.contains(":"):return ["Одежда","Кроссовки","Головной убор","Наушники"][int(id.get_slice(":",0))]
	if id=="spark":return "Игровой эффект"
	if id=="massage":return "Талон"
	if id=="protein":return "Спортпит"
	if id=="drink":return "Напиток"
	return "Еда"

static func brief(id:String)->String:
	if id==HEIGHT_SERVICE:return "Рост · до 195 см"
	if id.begins_with("0:"):return "Джоггеры" if int(id.get_slice(":",1)) in Gear.LONG_BOTTOMS else "Шорты"
	if id.contains(":"):return kind(id)
	if id=="drink":return "Утомление −%d"%int(Wallet.DRINK_POINTS)
	if id=="massage":return "Усталость −%d"%int(Wallet.RECOVERY_POINTS)
	var item:Dictionary=Nutrition.ITEMS[id]
	if item.has("kcal"):return "+%d игр. ккал"%int(item.kcal)
	return "Сила +%d%% · %d ед."%[roundi((float(item.strength)-1.0)*100),int(item.units)]

func setup(owner_game:Node,parent:Control)->void:
	game=owner_game;parent.add_child(self);set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);mouse_filter=Control.MOUSE_FILTER_STOP
	var veil:=ColorRect.new();veil.color=Color(.012,.012,.017,.93);add_child(veil);veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shell=game.panel(self,Vector4(.5,.5,.5,.5),Vector4.ZERO);shop_frame=shell.get_parent();shell.accessibility_name="Торговый прилавок"
	premium_header=HBoxContainer.new();shell.add_child(premium_header)
	mast=VBoxContainer.new();premium_header.add_child(mast);mast.size_flags_horizontal=Control.SIZE_EXPAND_FILL;mast.add_theme_constant_override("separation",0)
	imprint=copy(mast,"",12,GREEN);heading=copy(mast,"",28,WHITE)
	# A dedicated wallet capsule separates the real cash balance from the
	# editorial title. The value is still the existing wallet Label.
	wallet_panel=PanelContainer.new();wallet_panel.size_flags_vertical=Control.SIZE_SHRINK_CENTER;premium_header.add_child(wallet_panel)
	var wallet_row:=HBoxContainer.new();wallet_panel.add_child(wallet_row);wallet_icon=symbol(wallet_row,"wallet",AMBER,22.)
	wallet_stack=VBoxContainer.new();wallet_row.add_child(wallet_stack);wallet_stack.add_theme_constant_override("separation",0)
	wallet_caption=copy(wallet_stack,"КОШЕЛЁК",12,SUB)
	wallet=copy(wallet_stack,"",20,WHITE);wallet.clip_text=false;wallet.text_overrun_behavior=TextServer.OVERRUN_NO_TRIMMING;wallet.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	view_toggle=action(premium_header,"Компактно",toggle_gallery,14);view_toggle.tooltip_text="Переключить крупную витрину / компактный каталог";view_toggle.icon=Premium.icon("grid");view_toggle.set_meta("market_button_symbol",15.)
	close_button=action(premium_header,"Выйти",close,14);close_button.tooltip_text="Выйти из магазина [E / Esc]";close_button.size_flags_vertical=Control.SIZE_SHRINK_CENTER;close_button.icon=Premium.icon("exit");close_button.set_meta("market_button_symbol",16.)
	var rule:=ColorRect.new();rule.name="Rule";shell.add_child(rule);rule.mouse_filter=Control.MOUSE_FILTER_IGNORE
	bar=BoxContainer.new();bar.vertical=false;shell.add_child(bar)
	filter_panel=PanelContainer.new();bar.add_child(filter_panel);shelf_filter=BoxContainer.new();shelf_filter.vertical=false;filter_panel.add_child(shelf_filter)
	for i in category_names.size():
		var tab:=action(shelf_filter,category_names[i],select_shelf.bind(i),14);tab.toggle_mode=true;tab.icon=Premium.icon(["grid","bottle","shirt"][i]);tab.set_meta("market_button_symbol",14.);chips.append(tab)
	search_row=HBoxContainer.new();search_row.size_flags_horizontal=Control.SIZE_EXPAND_FILL;bar.add_child(search_row);search_icon=symbol(search_row,"search",SUB,16.)
	search_box=LineEdit.new();search_row.add_child(search_box);search_box.size_flags_horizontal=Control.SIZE_EXPAND_FILL;search_box.placeholder_text="Поиск товара";search_box.clear_button_enabled=true
	search_box.accessibility_name="Поиск по названию и категории";search_box.text_changed.connect(_search_changed);search_box.set_meta("market_points",15)
	count_panel=PanelContainer.new();bar.add_child(count_panel);count_panel.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	counter=copy(count_panel,"",14,SUB);counter.clip_text=false;counter.text_overrun_behavior=TextServer.OVERRUN_NO_TRIMMING;counter.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	energy_row=HBoxContainer.new();shell.add_child(energy_row);energy_icon=symbol(energy_row,"fuel",GREEN,16.)
	energy=copy(energy_row,"",14,SUB);energy.size_flags_horizontal=Control.SIZE_EXPAND_FILL;energy.tooltip_text="Запас энергии текущего спортсмена"
	energy_meter=ProgressBar.new();energy_meter.show_percentage=false;energy_meter.size_flags_vertical=Control.SIZE_SHRINK_CENTER;energy_meter.mouse_filter=Control.MOUSE_FILTER_IGNORE;energy_row.add_child(energy_meter)
	build_food_dashboard()
	market_body=HBoxContainer.new();market_body.size_flags_vertical=Control.SIZE_EXPAND_FILL;shell.add_child(market_body)
	market_sidebar=VBoxContainer.new();market_sidebar.hide();market_body.add_child(market_sidebar)
	scroll=ScrollContainer.new();market_body.add_child(scroll);scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL;scroll.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED;scroll.follow_focus=true;scroll.accessibility_name="Каталог товаров"
	purchase_list=GridContainer.new();scroll.add_child(purchase_list);purchase_list.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	for key in catalog("grocery")+catalog("sports"):
		var id:=str(key);var tile:=PanelContainer.new();purchase_list.add_child(tile);tile.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		tile.focus_mode=Control.FOCUS_ALL;tile.accessibility_name=item_title(id);tile.focus_entered.connect(inspect.bind(id))
		var stack:=BoxContainer.new();stack.vertical=true;tile.add_child(stack)
		var upper:=BoxContainer.new();upper.vertical=false;stack.add_child(upper);upper.size_flags_vertical=Control.SIZE_EXPAND_FILL;product_upper[id]=upper
		var art_frame:=PanelContainer.new();art_frame.size_flags_vertical=Control.SIZE_SHRINK_CENTER;art_frame.mouse_filter=Control.MOUSE_FILTER_IGNORE;upper.add_child(art_frame);art_frames[id]=art_frame
		var im:=TextureRect.new();art_frame.add_child(im);im.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;im.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		im.texture=product_texture(id)
		im.mouse_filter=Control.MOUSE_FILTER_IGNORE;icons[id]=im
		var labels:=VBoxContainer.new();upper.add_child(labels);labels.size_flags_horizontal=Control.SIZE_EXPAND_FILL;labels.size_flags_vertical=Control.SIZE_SHRINK_CENTER;labels.add_theme_constant_override("separation",0)
		var title:=copy(labels,card_title(id),17,WHITE,false);title.max_lines_visible=2;title.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS;title.tooltip_text=item_title(id);titles[id]=title
		var info:=copy(labels,brief(id),14,SUB);product_copy[id]=info
		if id in catalog("grocery"):
			var compare:=copy(labels,"",13,GREEN,false);food_comparison[id]=compare
			info.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;info.clip_text=false;info.text_overrun_behavior=TextServer.OVERRUN_NO_TRIMMING
		var lower:=BoxContainer.new();lower.vertical=false;stack.add_child(lower);product_lower[id]=lower
		var status:=copy(lower,"",13,SUB);status.size_flags_horizontal=Control.SIZE_EXPAND_FILL;status.vertical_alignment=VERTICAL_ALIGNMENT_CENTER;stocks[id]=status
		status.resized.connect(fit_shortfall_text_by_id.bind(status.get_instance_id()),CONNECT_DEFERRED)
		var b:=action(lower,"",buy.bind(id),15);b.focus_entered.connect(inspect.bind(id));tile.mouse_entered.connect(inspect.bind(id));b.mouse_entered.connect(inspect.bind(id));b.accessibility_name=item_title(id)
		product_rows[id]=tile;buttons[id]=b
	for id in food_order():purchase_list.move_child(product_rows[id],food_order().find(id))
	no_results=copy(shell,"Нет совпадений. Измените запрос или раздел.",16,SUB);no_results.hide()
	footer_panel=PanelContainer.new();shell.add_child(footer_panel)
	inspector_scroll=ScrollContainer.new();inspector_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED;inspector_scroll.follow_focus=true;footer_panel.add_child(inspector_scroll)
	inspection_column=VBoxContainer.new();inspection_column.size_flags_horizontal=Control.SIZE_EXPAND_FILL;inspector_scroll.add_child(inspection_column)
	var foot:=inspection_column;foot.add_theme_constant_override("separation",0)
	selected_art=TextureRect.new();selected_art.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;selected_art.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED;selected_art.mouse_filter=Control.MOUSE_FILTER_IGNORE;foot.add_child(selected_art);selected_art.hide()
	selected_title=copy(foot,"",23,WHITE,false);selected_title.hide()
	inspector_row=HBoxContainer.new();foot.add_child(inspector_row);inspector_icon=symbol(inspector_row,"info",AMBER,16.)
	focus_note=copy(inspector_row,"",14,WHITE,false);focus_note.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	food_scroll_button=action(inspector_row,"Товары ↓",advance_food_scroll,14);food_scroll_button.hide();food_scroll_button.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	scroll.get_v_scroll_bar().changed.connect(update_food_scroll,CONNECT_DEFERRED);scroll.get_v_scroll_bar().value_changed.connect(func(_value:float):update_food_scroll.call_deferred())
	note=copy(foot,"",13,SUB,false)
	inspection_column.reparent(footer_panel,false);inspector_scroll.hide()
	get_viewport().size_changed.connect(fit_store,CONNECT_DEFERRED);resized.connect(fit_store)
	hide();Motion.attach(self,close_button)

func _input(event:InputEvent)->void:
	# The world uses the physical E position to leave a counter. When editing,
	# keep this character (including Cyrillic У) inside the actual text field.
	if not visible or not is_instance_valid(search_box) or not search_box.has_focus():return
	if event is InputEventKey and event.pressed and event.physical_keycode==KEY_E and event.unicode>=32 and not event.ctrl_pressed and not event.alt_pressed and not event.meta_pressed:
		if search_box.has_selection():search_box.delete_text(search_box.get_selection_from_column(),search_box.get_selection_to_column())
		search_box.insert_text_at_caret(String.chr(event.unicode))
		search_box.text_changed.emit(search_box.text)
		get_viewport().set_input_as_handled()

func _search_changed(_value:String)->void:
	scroll.scroll_vertical=0;unmark()
	if visible:refresh()

func tile_pigment(id:String)->Color:
	return Editorial.ACID if id==HEIGHT_SERVICE else Editorial.MUTED

func tile_skin(id:String,selected:bool)->StyleBoxFlat:
	var pigment:=tile_pigment(id)
	var tint:=Color("#242528") if selected else TILE
	var st:=plate(tint,Editorial.ACID if selected else LINE,6,density,4)
	# Paint only inside the existing margins; the edge does not change item or buy-button geometry.
	st.border_width_left=maxi(2,roundi((3.0 if selected else 2.0)*density))
	if selected:st.set_border_width_all(maxi(2,roundi(2.0*density)));st.border_width_left=maxi(3,roundi(3.0*density))
	return st

func unmark()->void:
	if product_rows.has(inspect_id) and density>0:product_rows[inspect_id].add_theme_stylebox_override("panel",tile_skin(inspect_id,false))
	inspect_id=""

func inspect(id:String)->void:
	if inspect_id!=id:unmark()
	inspect_id=id
	if not product_rows.has(id) or not product_rows[id].visible:return
	if density>0:product_rows[id].add_theme_stylebox_override("panel",tile_skin(id,true))
	var txt:=item_title(id)+" · "+item_context(id,game.nutrition_status())
	if id.contains(":"):txt=kind(id)+" · "+card_title(id)+". "+item_description(id)
	focus_note.text=txt
	if store=="grocery" and not gallery_mode:focus_note.text=item_title(id)+" · "+product_copy[id].text
	focus_note.tooltip_text=txt;focus_note.accessibility_name=txt
	focus_note.visible=true;inspector_icon.visible=true
	if gallery_mode:
		selected_art.texture=product_texture(id);selected_art.show();selected_title.text=item_title(id);selected_title.show();inspector_scroll.scroll_vertical=0

func select_shelf(index:int)->void:
	shelf=clampi(index,0,2);unmark()
	if is_instance_valid(scroll):scroll.scroll_vertical=0
	if visible:refresh()

func toggle_gallery()->void:
	gallery_requested=not gallery_requested;theme_key="";scroll.scroll_vertical=0
	fit_store();refresh();view_toggle.grab_focus()

func arrange_view(use_gallery:bool,sports:bool,u:float,w:float,pref:float)->void:
	gallery_mode=use_gallery
	market_sidebar.visible=use_gallery and sports
	bar.vertical=use_gallery;shelf_filter.vertical=use_gallery
	if use_gallery:
		if bar.get_parent()!=market_sidebar:bar.reparent(market_sidebar,false)
		if footer_panel.get_parent()!=market_body:footer_panel.reparent(market_body,false)
		if inspection_column.get_parent()!=inspector_scroll:inspection_column.reparent(inspector_scroll,false)
		inspector_scroll.show();inspector_scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
		market_sidebar.custom_minimum_size.x=(156. if w<1200. else 180.)*u
		footer_panel.custom_minimum_size.x=(205. if w<1200. else 250.)*u;footer_panel.size_flags_vertical=Control.SIZE_EXPAND_FILL
		selected_art.custom_minimum_size.y=(125. if w<1200. else 168.)*u
		selected_art.visible=not inspect_id.is_empty();selected_title.visible=selected_art.visible
		for chip in chips:chip.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	else:
		if bar.get_parent()!=shell:bar.reparent(shell,false)
		shell.move_child(bar,2)
		if footer_panel.get_parent()!=shell:footer_panel.reparent(shell,false)
		if inspection_column.get_parent()!=footer_panel:inspection_column.reparent(footer_panel,false)
		inspector_scroll.hide();footer_panel.custom_minimum_size=Vector2.ZERO;footer_panel.size_flags_vertical=Control.SIZE_FILL
		selected_art.hide();selected_title.hide()
		for chip in chips:chip.size_flags_horizontal=Control.SIZE_SHRINK_BEGIN
	# The actual purchase receipt shares the compact footer row instead of
	# forcing the catalogue viewport one line shorter after every purchase.
	if not sports and not use_gallery:
		if note.get_parent()!=inspector_row:note.reparent(inspector_row,false)
		note.size_flags_horizontal=Control.SIZE_SHRINK_END;note.autowrap_mode=TextServer.AUTOWRAP_OFF;note.clip_text=false;note.text_overrun_behavior=TextServer.OVERRUN_NO_TRIMMING
	else:
		if note.get_parent()!=inspection_column:note.reparent(inspection_column,false)
		note.size_flags_horizontal=Control.SIZE_EXPAND_FILL;note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	for id in product_upper:
		var compact_food:bool=not sports and not use_gallery and id in food_comparison
		var stack:BoxContainer=product_rows[id].get_child(0);stack.vertical=not compact_food
		var upper:BoxContainer=product_upper[id];upper.vertical=use_gallery
		upper.size_flags_horizontal=Control.SIZE_EXPAND_FILL if compact_food else Control.SIZE_FILL
		var lower:BoxContainer=product_lower[id];lower.vertical=use_gallery or compact_food
		lower.size_flags_horizontal=Control.SIZE_SHRINK_END if compact_food else Control.SIZE_FILL
		lower.size_flags_vertical=Control.SIZE_SHRINK_CENTER if compact_food else Control.SIZE_FILL
		stocks[id].size_flags_horizontal=Control.SIZE_SHRINK_CENTER if compact_food else Control.SIZE_EXPAND_FILL
		stocks[id].set_meta("market_compact_food",compact_food)
		fit_shortfall_text(stocks[id])
		buttons[id].size_flags_horizontal=Control.SIZE_EXPAND_FILL if use_gallery or compact_food else Control.SIZE_SHRINK_BEGIN

func fit_store()->void:
	if not is_inside_tree() or not is_instance_valid(footer_panel):return
	var px:=maxf(.01,get_viewport().get_stretch_transform().get_scale().y)
	var u:=1.0/px;var pref:=float(game.PCSettings.HUD_TEXT[game.hud_text_index]);var vp:=size*px
	var sports:=store=="sports"
	var can_gallery:=vp.x>=1000. and vp.y>=540. and not store.is_empty()
	var use_gallery:=can_gallery and gallery_requested
	var w:=minf(vp.x-18.0,1480 if sports or use_gallery else 1150)
	var usable:=w-26.
	if use_gallery:usable-=((156. if w<1200. else 180.)+12. if sports else 0.)+(205. if w<1200. else 250.)+12.
	var cols:=clampi(floori(usable/(218.0+62.0*(pref-1.0))),1,5 if sports else 4)
	if use_gallery:cols=clampi(floori(usable/(176.0+52.0*(pref-1.0))),2,4 if sports else 4)
	elif not sports:cols=2
	elif w<820 and pref>=1.25:cols=2
	var rows:=ceili(float(catalog("sports").size())/cols)
	var sports_h:=minf(800.0,202.0+rows*(102.0+82.0*(pref-1.0))+(16.0 if pref>=1.15 else 0.0))
	var h:=minf(vp.y-16.0,vp.y-16.0 if use_gallery or not sports else sports_h)
	shop_frame.offset_left=-w*u*.5;shop_frame.offset_right=w*u*.5;shop_frame.offset_top=-h*u*.5;shop_frame.offset_bottom=h*u*.5
	var key:="%s/%s/%s/%s/%s/%s/%s"%[store,px,pref,cols,w,vp.y,use_gallery]
	if theme_key==key:return
	theme_key=key;density=u;accent=Editorial.ACID
	arrange_view(use_gallery,sports,u,w,pref)
	view_toggle.visible=can_gallery;view_toggle.text="Компактно" if use_gallery else "Витрина"
	slim=vp.y<540 and sports
	if slim and energy_row.get_parent()!=mast:energy_row.reparent(mast,false);mast.move_child(energy_row,0)
	elif not slim and energy_row.get_parent()!=shell:energy_row.reparent(shell,false)
	if not slim and energy_row.get_parent()==shell:shell.move_child(energy_row,2 if use_gallery else 3)
	imprint.visible=not slim;purchase_list.columns=cols
	# The grocery status row stays above the scroll viewport; the optional
	# guide replaces the product body without pushing it beyond the window.
	if not sports:
		shell.move_child(food_summary,2)
		food_summary.add_theme_stylebox_override("panel",plate(Editorial.CARD,LINE,6,u,4))
		food_stats.add_theme_constant_override("separation",roundi(9*u))
		food_guide_stack.add_theme_constant_override("separation",roundi(10*u))
		for card in food_guide_cards:
			card.add_theme_stylebox_override("panel",plate(Editorial.CARD,LINE,8,u,4));card.get_child(0).add_theme_constant_override("separation",roundi(10*u))
		food_guide_button.custom_minimum_size.y=34*u*pref;coat(food_guide_button,TILE,WHITE,u)
		food_scroll_button.custom_minimum_size.y=26*u*pref;coat(food_scroll_button,TILE,WHITE,u)
		for b in [food_compare_jump,food_rules_jump]:b.custom_minimum_size.y=30*u*pref;coat(b,TILE,WHITE,u)
		for label in food_guide_labels:label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	shop_frame.add_theme_stylebox_override("panel",plate(BACK,LINE,10,u,4));shell.add_theme_constant_override("separation",roundi(6*u))
	premium_header.add_theme_constant_override("separation",roundi(9*u));wallet_panel.add_theme_stylebox_override("panel",plate(Editorial.CARD,LINE,6,u,4));wallet_icon.self_modulate=accent;wallet_caption.add_theme_color_override("font_color",SUB)
	filter_panel.add_theme_stylebox_override("panel",plate(Editorial.CARD,LINE,3,u,4));search_row.add_theme_constant_override("separation",roundi(4*u));count_panel.add_theme_stylebox_override("panel",plate(Editorial.CARD,LINE,4,u,4))
	energy_row.add_theme_constant_override("separation",roundi(5*u));energy_meter.custom_minimum_size=Vector2(100*u,6*u);energy_meter.visible=not slim and vp.x>=960.;energy_icon.self_modulate=GREEN;inspector_icon.self_modulate=accent
	energy_meter.add_theme_stylebox_override("background",Editorial.plate(Editorial.LINE,Color(0,0,0,0),u,0.));energy_meter.add_theme_stylebox_override("fill",Editorial.plate(Editorial.ACID,Color(0,0,0,0),u,0.))
	var rule:=shell.get_node("Rule") as ColorRect;rule.color=accent;rule.custom_minimum_size.y=maxf(1,2*u)
	wallet.add_theme_color_override("font_color",WHITE);imprint.add_theme_color_override("font_color",accent);footer_panel.add_theme_stylebox_override("panel",plate(Editorial.CARD,LINE,6,u,4))
	inspector_row.add_theme_constant_override("separation",roundi(6*u));market_body.add_theme_constant_override("separation",roundi(10*u));bar.add_theme_constant_override("separation",roundi(7*u));inspection_column.add_theme_constant_override("separation",roundi(5*u))
	var cell_w:=floorf((usable-20.0-(cols-1)*7.)/cols)*u
	for id in buttons:
		var tile:PanelContainer=product_rows[id];tile.custom_minimum_size=Vector2(cell_w,(80. if not sports and not use_gallery and id in food_comparison else clampf(84+45*(pref-1),84,103))*u)
		tile.add_theme_stylebox_override("panel",tile_skin(id,false));var stack:BoxContainer=tile.get_child(0)
		stack.add_theme_constant_override("separation",roundi(4*u));stack.get_child(0).add_theme_constant_override("separation",roundi(6*u))
		var art_px:=clampf(cell_w/u*.62,102.,154.) if use_gallery else ((55.+8.*(pref-1.)) if id in food_comparison else (49.+14.*(pref-1.)))
		icons[id].custom_minimum_size=Vector2(0. if use_gallery else art_px,art_px)*u
		art_frames[id].size_flags_horizontal=Control.SIZE_EXPAND_FILL if use_gallery else Control.SIZE_SHRINK_CENTER
		art_frames[id].custom_minimum_size.y=art_px*u
		art_frames[id].add_theme_stylebox_override("panel",plate(Editorial.CARD,LINE,0,u,3));product_copy[id].add_theme_color_override("font_color",SUB)
		buttons[id].custom_minimum_size.y=30*u*pref;coat(buttons[id],AMBER,BACK,u,true)
	for it in shop_frame.find_children("*","Control",true,false):
		if it.has_meta("market_points"):
			it.add_theme_font_override("font",Editorial.FONT_DISPLAY if it==heading or it==wallet or it==selected_title or it in titles.values() else (Editorial.FONT_BOLD if it is Button else Editorial.FONT_BODY))
			it.add_theme_font_size_override("font_size",maxi(10,roundi(float(it.get_meta("market_points"))*pref*u)))
		if it.has_meta("market_symbol"):it.custom_minimum_size=Vector2.ONE*roundi(float(it.get_meta("market_symbol"))*u*minf(1.12,pref))
		if it is Button and it.has_meta("market_button_symbol"):
			it.add_theme_constant_override("icon_max_width",roundi(float(it.get_meta("market_button_symbol"))*u));it.add_theme_constant_override("h_separation",roundi(5*u));it.expand_icon=false
	coat(close_button,TILE,WHITE,u);close_button.custom_minimum_size=Vector2(70*u,36*u*pref)
	coat(view_toggle,TILE,WHITE,u);view_toggle.custom_minimum_size.y=36*u*pref
	purchase_list.add_theme_constant_override("h_separation",roundi(7*u));purchase_list.add_theme_constant_override("v_separation",roundi(7*u))
	search_box.custom_minimum_size.x=96*u;wallet.custom_minimum_size.x=92*u*pref
	shelf_filter.add_theme_constant_override("separation",roundi(3*u))
	for b in chips:b.custom_minimum_size.y=32*u*pref
	for id in stocks:fit_shortfall_text(stocks[id]);fit_buy_icon(id)
	navigation_style()

func fit_buy_icon(id:String)->void:
	if density<=0 or not buttons.has(id):return
	var b:Button=buttons[id];var tile:PanelContainer=product_rows[id];var u:=density
	var icon_width:=15.0*u;var text_width:=b.get_theme_font("font").get_string_size(b.text,HORIZONTAL_ALIGNMENT_LEFT,-1,b.get_theme_font_size("font_size")).x
	var available:=tile.custom_minimum_size.x-12.*u-b.get_theme_stylebox("normal").get_minimum_size().x-text_width
	# Unavailable items keep the full existing shortfall room. Only an
	# affordable action with sufficient real room receives the basket icon.
	b.icon=Premium.icon("basket") if id!=HEIGHT_SERVICE and not b.disabled and not (store=="grocery" and not gallery_mode and id!="drink") and available>=icon_width+5.*u+(0. if gallery_mode else 52.*u) else null
	b.add_theme_constant_override("icon_max_width",roundi(icon_width));b.add_theme_constant_override("h_separation",roundi(5.*u));b.expand_icon=false

# Keep the amount and the full explanatory tooltip/accessibility string. A
# compact, explicit "Ещё N ₽" is used only when the full status exceeds its
# actual label width. A narrow wrapped fallback keeps all digits readable.
func fit_shortfall_text_by_id(id:int)->void:
	if not is_instance_id_valid(id):return
	var bag:=instance_from_id(id) as Label
	if bag==null or bag.is_queued_for_deletion() or not bag.is_inside_tree():return
	fit_shortfall_text(bag)

func fit_shortfall_text(bag:Label)->void:
	if not is_instance_valid(bag):return
	var amount:=int(bag.get_meta("market_shortfall_amount",-1))
	if amount<0:
		var compact_food:bool=bool(bag.get_meta("market_compact_food",false))
		bag.autowrap_mode=TextServer.AUTOWRAP_OFF;bag.clip_text=not compact_food;bag.text_overrun_behavior=TextServer.OVERRUN_NO_TRIMMING if compact_food else TextServer.OVERRUN_TRIM_ELLIPSIS
		return
	var full:="Не хватает %d ₽"%amount
	var compact:="Ещё %d ₽"%amount
	var fs:=bag.get_theme_font_size("font_size")
	var font:=bag.get_theme_font("font")
	var available:=bag.size.x
	var full_w:=font.get_string_size(full,HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x
	var value:=full if full_w<=available else compact
	var wanted:=font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x
	var wrap:=wanted>available
	if bag.text!=value:bag.text=value
	bag.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART if wrap else TextServer.AUTOWRAP_OFF
	bag.clip_text=not wrap
	bag.text_overrun_behavior=TextServer.OVERRUN_NO_TRIMMING

func navigation_style()->void:
	for i in chips.size():
		chips[i].set_pressed_no_signal(i==shelf)
		coat(chips[i],accent if i==shelf else TILE,BACK if i==shelf else WHITE,maxf(density,1.0))

func nearby() -> String:
	if not is_instance_valid(game) or not is_instance_valid(game.athlete): return ""
	return Map.shop_at(game.athlete.position)

func enter() -> bool:
	var place:=nearby()
	if place.is_empty() or visible or not game.session_ready or game.returning_to_menu or game.modal_ui_open() or game.mounted or game.dismounting or game.watch_id>=0 or game.death_time>0.0 or game.slip_time>0.0 or game.collision_fall_time>=0.0 or game.npc_crowd.duel_active():return false
	store=place;shelf=0;search_box.text="";inspect_id="";food_guide_open=false;food_guide.scroll_vertical=0;shelf_filter.visible=store=="sports"
	(purchase_list.get_parent() as ScrollContainer).scroll_vertical=0
	note.text=""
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

func refresh()->void:
	var sports:=store=="sports"
	note.visible=not note.text.is_empty();note.add_theme_color_override("font_color",Editorial.PAPER if not note.text.begins_with("Не удалось") else Editorial.RED)
	heading.text="СПОРТМАГАЗИН" if sports else "ПРОДУКТОВЫЙ"
	imprint.text="ДВОР   /   ЭКИПИРОВКА" if sports else "ДВОР   /   ПРОДУКТЫ"
	wallet.text="%d ₽"%game.economy.balance;wallet.tooltip_text="Кошелёк: %d ₽"%game.economy.balance;wallet.accessibility_name=wallet.tooltip_text
	var nutrition:Dictionary=game.nutrition_status();energy.text=energy_text(nutrition);energy.visible=not energy.text.is_empty();energy_row.visible=energy.visible;energy.tooltip_text=energy.text+". "+energy_guidance(nutrition);energy.accessibility_name=energy.tooltip_text
	energy_meter.max_value=maxf(1.0,float(nutrition.get("max_kcal",1.0)));energy_meter.value=float(nutrition.get("kcal",0.0));energy_meter.tooltip_text=energy.tooltip_text
	bar.visible=sports;shelf_filter.visible=sports
	var shown:=catalog(store)
	var count:=0;var query:=search_box.text.strip_edges().to_lower()
	for id in buttons:
		var b:Button=buttons[id];var stock:=Wallet.STOCK_IDS.has(id);var service:bool=id==HEIGHT_SERVICE
		var available:bool=id in shown and (shelf==0 or (shelf==1 and stock) or (shelf==2 and not stock and not service))
		if available and sports and not query.is_empty():available=(item_title(id)+" "+kind(id)).to_lower().contains(query)
		product_rows[id].visible=available;b.visible=available
		if not available:continue
		count+=1
		var owned:bool=not stock and not service and game.economy.owned.has(id)
		var price:int=HeightPurchase.PRICE if service else (Wallet.stock_price(id) if stock else int(Wallet.PRICES[id]))
		var claimed:bool=id=="stew" and game.economy.stew_claimed
		var qty:int=game.economy.stock_count(id) if stock else 0
		var full:bool=stock and qty>=Wallet.STOCK_LIMIT;var low:bool=game.economy.balance<price
		var max_height:bool=service and game.height_cm>=Genetics.MAX_HEIGHT
		var bag:Label=stocks[id]
		var status_text:="%d шт."%qty if stock else ("%d → %d см"%[game.height_cm,game.height_cm+1] if service and not max_height else ("195 см · предел" if max_height else ""))
		var shortfall:=low and not owned and not full and not max_height
		if shortfall:status_text="Не хватает %d ₽"%(price-game.economy.balance)
		bag.set_meta("market_shortfall_amount",price-game.economy.balance if shortfall else -1)
		bag.text=("%d→%d"%[game.height_cm,game.height_cm+1] if not max_height else "%d см"%Genetics.MAX_HEIGHT) if service and not shortfall else status_text
		fit_shortfall_text(bag)
		b.text="Купить · %d ₽"%price
		if service:b.text="Предел" if max_height else "+1 см · %d ₽"%price
		elif owned:b.text="В шкафчике"
		elif full:b.text="Рюкзак полон"
		elif id=="stew":b.text="Получено" if claimed else "Забрать · 0 ₽"
		if not sports and not gallery_mode and not full and not claimed:
			b.text="Взять · 0 ₽" if id=="stew" else "Купить %d ₽"%price
		b.tooltip_text=item_title(id)+". "+item_context(id,nutrition)+". "+status_text
		b.accessibility_name=item_title(id)+". "+brief(id)+". "+status_text+". "+b.text
		if id in ["protein","spark"]:b.accessibility_name+=". "+item_context(id,nutrition)
		b.disabled=not HeightPurchase.available(game) if service else (owned or full or low or claimed)
		bag.add_theme_color_override("font_color",AMBER if shortfall else SUB);fit_buy_icon(id)
		bag.tooltip_text=("В рюкзаке: %d шт."%qty if stock and not low and not full else status_text)
	no_results.visible=count==0;scroll.visible=count>0
	counter.text="%d / %d"%[count,shown.size()]
	navigation_style()
	if not product_rows.has(inspect_id) or not product_rows[inspect_id].visible:inspect_id=""
	if inspect_id.is_empty() and (gallery_mode or not sports):
		if sports and product_rows["protein"].visible:inspect_id="protein"
		elif not sports and product_rows.has("meal") and product_rows["meal"].visible:inspect_id="meal"
		else:
			for id in shown:
				if product_rows[id].visible:inspect_id=id;break
	if not inspect_id.is_empty():inspect(inspect_id)
	else:
		selected_art.hide();selected_title.hide()
		focus_note.text="Выберите товар, чтобы прочитать описание.";focus_note.tooltip_text=focus_note.text;focus_note.accessibility_name=focus_note.text
		focus_note.visible=count>0;inspector_icon.visible=count>0
	refresh_food_dashboard(nutrition)

func buy(id: String) -> void:
	if not visible or store!=nearby() or id not in catalog(store) or game.returning_to_menu or game.mounted or game.death_time>0.0 or game.slip_time>0.0 or game.collision_fall_time>=0.0 or game.npc_crowd.duel_active():return
	if id==HEIGHT_SERVICE:
		if HeightPurchase.purchase(game):note.text=game.message
		elif HeightPurchase.at_counter(game) and game.height_cm>=Genetics.MAX_HEIGHT:note.text="Достигнут предел роста 195 см."
		elif HeightPurchase.at_counter(game) and game.economy.balance<HeightPurchase.PRICE:note.text="Не хватает %d ₽."%(HeightPurchase.PRICE-game.economy.balance)
		else:note.text="Рост не изменён. Деньги не списаны."
		refresh();return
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
	if store=="grocery":reveal_food_purchase.call_deferred(id)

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
