extends Control
# One private player wallet. This view cannot spend unless the athlete is at its counter.
const Map=preload("res://district_map.gd")
const Wallet=preload("res://economy.gd")
const Gear=preload("res://cosmetic_catalog.gd")
const Club=preload("res://club_ui.gd")
const Premium=preload("res://ui/entrance/premium_ui.gd")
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

static func energy_text(data:Dictionary)->String:
	if not data.has("kcal") or not data.has("max_kcal"):return ""
	var text:="Запас: %d / %d игровых ккал"%[floori(float(data.kcal)),roundi(float(data.max_kcal))]
	var buff:=str(data.get("boost_id",""))
	if Nutrition.ITEMS.has(buff) and int(data.get("remaining",0))>0:
		text+="   ·   "+item_title(buff)+": ещё %d чистых единиц"%int(data.remaining)
	return text

# Responsive trading counter. All displayed quantities originate in the catalogue or wallet.
const ART=preload("res://assets/market/counter-goods.svg")
const ART_IDS=["drink","stew","snack","meal","massage","protein","spark","0:1","0:2","0:4","0:5","1:1","1:4","1:5","2:1","2:5","2:8","3:1","3:4","3:5","3:7","3:8",HEIGHT_SERVICE]
const BACK:=Club.INK
const TILE:=Club.PANEL
const LINE:=Club.LINE
const WHITE:=Club.PAPER
const SUB:=Club.MUTED
const GREEN:=Club.WATER
const AMBER:=Club.TICKET
var icons:Dictionary={}
var titles:Dictionary={}
var stocks:Dictionary={}
var shelf_filter:HBoxContainer
var chips:Array[Button]=[]
var counter:Label
var focus_note:Label
var imprint:Label
var search_box:LineEdit
var scroll:ScrollContainer
var purchase_list:GridContainer
var bar:HBoxContainer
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

func plate(bg:Color,edge:Color,pad:float,u:float,radius:int=7)->StyleBoxFlat:
	var st:=StyleBoxFlat.new();st.bg_color=bg;st.border_color=edge
	st.set_border_width_all(maxi(1,roundi(u)));st.set_corner_radius_all(roundi(radius*u))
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
		if slot=="focus":st.draw_center=false;st.border_color=Color("#f5dca9");st.set_border_width_all(maxi(2,roundi(2*u)))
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
	return "+%d%% · %d единиц"%[roundi((float(item.growth)-1.0)*100),int(item.units)]

func setup(owner_game:Node,parent:Control)->void:
	game=owner_game;parent.add_child(self);set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);mouse_filter=Control.MOUSE_FILTER_STOP
	var veil:=ColorRect.new();veil.color=Color(.035,.065,.052,.78);add_child(veil);veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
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
	close_button=action(premium_header,"Выйти",close,14);close_button.tooltip_text="Выйти из магазина [E / Esc]";close_button.size_flags_vertical=Control.SIZE_SHRINK_CENTER;close_button.icon=Premium.icon("exit");close_button.set_meta("market_button_symbol",16.)
	var rule:=ColorRect.new();rule.name="Rule";shell.add_child(rule);rule.mouse_filter=Control.MOUSE_FILTER_IGNORE
	bar=HBoxContainer.new();shell.add_child(bar)
	filter_panel=PanelContainer.new();bar.add_child(filter_panel);shelf_filter=HBoxContainer.new();filter_panel.add_child(shelf_filter)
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
	scroll=ScrollContainer.new();shell.add_child(scroll);scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED;scroll.follow_focus=true;scroll.accessibility_name="Каталог товаров"
	purchase_list=GridContainer.new();scroll.add_child(purchase_list);purchase_list.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	for key in catalog("grocery")+catalog("sports"):
		var id:=str(key);var tile:=PanelContainer.new();purchase_list.add_child(tile);tile.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		tile.focus_mode=Control.FOCUS_ALL;tile.accessibility_name=item_title(id);tile.focus_entered.connect(inspect.bind(id))
		var stack:=VBoxContainer.new();tile.add_child(stack)
		var upper:=HBoxContainer.new();stack.add_child(upper);upper.size_flags_vertical=Control.SIZE_EXPAND_FILL
		var art_frame:=PanelContainer.new();art_frame.size_flags_vertical=Control.SIZE_SHRINK_CENTER;art_frame.mouse_filter=Control.MOUSE_FILTER_IGNORE;upper.add_child(art_frame);art_frames[id]=art_frame
		var im:=TextureRect.new();art_frame.add_child(im);im.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;im.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		var at:=ART_IDS.find(id)
		if at>=0:
			var tex:=AtlasTexture.new();tex.atlas=ART;tex.region=Rect2((at%8)*80,floori(at/8.0)*80,80,80);tex.filter_clip=true;im.texture=tex
		im.mouse_filter=Control.MOUSE_FILTER_IGNORE;icons[id]=im
		var labels:=VBoxContainer.new();upper.add_child(labels);labels.size_flags_horizontal=Control.SIZE_EXPAND_FILL;labels.size_flags_vertical=Control.SIZE_SHRINK_CENTER;labels.add_theme_constant_override("separation",0)
		var title:=copy(labels,card_title(id),17,WHITE,false);title.max_lines_visible=2;title.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS;title.tooltip_text=item_title(id);titles[id]=title
		var info:=copy(labels,brief(id),14,SUB);product_copy[id]=info
		var lower:=HBoxContainer.new();stack.add_child(lower)
		var status:=copy(lower,"",13,SUB);status.size_flags_horizontal=Control.SIZE_EXPAND_FILL;status.vertical_alignment=VERTICAL_ALIGNMENT_CENTER;stocks[id]=status
		status.resized.connect(fit_shortfall_text_by_id.bind(status.get_instance_id()),CONNECT_DEFERRED)
		var b:=action(lower,"",buy.bind(id),15);b.focus_entered.connect(inspect.bind(id));tile.mouse_entered.connect(inspect.bind(id));b.mouse_entered.connect(inspect.bind(id));b.accessibility_name=item_title(id)
		product_rows[id]=tile;buttons[id]=b
	no_results=copy(shell,"Нет совпадений. Измените запрос или раздел.",16,SUB);no_results.hide()
	footer_panel=PanelContainer.new();shell.add_child(footer_panel)
	var foot:=VBoxContainer.new();footer_panel.add_child(foot);foot.add_theme_constant_override("separation",0)
	inspector_row=HBoxContainer.new();foot.add_child(inspector_row);inspector_icon=symbol(inspector_row,"info",AMBER,16.)
	focus_note=copy(inspector_row,"",14,WHITE,false);focus_note.size_flags_horizontal=Control.SIZE_EXPAND_FILL;note=copy(foot,"",13,SUB,false)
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
	if store!="sports":return GREEN
	return AMBER if not id.contains(":") else [Color("#8cafa5"),Color("#9fbea9"),Color("#bea98a"),Color("#9da4bd")][int(id.get_slice(":",0))]

func tile_skin(id:String,selected:bool)->StyleBoxFlat:
	var pigment:=tile_pigment(id)
	var tint:=TILE.lerp(pigment,.12 if selected else .02)
	var st:=plate(tint,pigment if selected else LINE.lerp(pigment,.17),6,density,10)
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
	var txt:=item_title(id)+" · "+item_description(id)
	if id.contains(":"):txt=kind(id)+" · "+card_title(id)+". "+item_description(id)
	focus_note.text=txt;focus_note.tooltip_text=txt;focus_note.accessibility_name=txt
	focus_note.visible=true;inspector_icon.visible=true

func select_shelf(index:int)->void:
	shelf=clampi(index,0,2);unmark()
	if is_instance_valid(scroll):scroll.scroll_vertical=0
	if visible:refresh()

func fit_store()->void:
	if not is_inside_tree() or not is_instance_valid(footer_panel):return
	var px:=maxf(.25,get_viewport().get_stretch_transform().get_scale().y)
	var u:=1.0/px;var pref:=float(game.PCSettings.HUD_TEXT[game.hud_text_index])
	var vp:=size*px;var w:=minf(vp.x-18.0,1480 if store=="sports" else 1150)
	var cols:=clampi(floori((w-26.0)/(218.0+62.0*(pref-1.0))),1,5 if store=="sports" else 4)
	if w<820 and (pref>=1.25 or store=="grocery"):cols=2
	var rows:=ceili(float(catalog("sports").size())/cols)
	var sports_h:=minf(800.0,202.0+rows*(102.0+82.0*(pref-1.0))+(16.0 if pref>=1.15 else 0.0))
	var h:=minf(vp.y-16.0,sports_h if store=="sports" else (332.0+90.0*(pref-1.0) if cols>=4 else 430.0+100.0*(pref-1.0)))
	shop_frame.offset_left=-w*u*.5;shop_frame.offset_right=w*u*.5;shop_frame.offset_top=-h*u*.5;shop_frame.offset_bottom=h*u*.5
	var key:="%s/%s/%s/%s/%s/%s"%[store,px,pref,cols,w,vp.y]
	if theme_key==key:return
	theme_key=key;density=u;accent=AMBER if store=="sports" else GREEN
	slim=vp.y<540 and store=="sports"
	if slim and energy_row.get_parent()!=mast:energy_row.reparent(mast,false);mast.move_child(energy_row,0)
	elif not slim and energy_row.get_parent()!=shell:energy_row.reparent(shell,false);shell.move_child(energy_row,3)
	imprint.visible=not slim
	purchase_list.columns=cols
	shop_frame.add_theme_stylebox_override("panel",plate(BACK,LINE,10,u,13));shell.add_theme_constant_override("separation",roundi(5*u))
	premium_header.add_theme_constant_override("separation",roundi(10*u));wallet_panel.add_theme_stylebox_override("panel",plate(Club.BOARD,accent.lerp(LINE,.48),5,u,9));wallet_icon.self_modulate=accent;wallet_caption.add_theme_color_override("font_color",SUB)
	filter_panel.add_theme_stylebox_override("panel",plate(Club.BOARD,LINE,2,u,9));search_row.add_theme_constant_override("separation",roundi(4*u));count_panel.add_theme_stylebox_override("panel",plate(Club.BOARD,LINE,4,u,7))
	energy_row.add_theme_constant_override("separation",roundi(5*u));energy_meter.custom_minimum_size=Vector2(100*u,6*u);energy_meter.visible=not slim and vp.x>=960.;energy_icon.self_modulate=GREEN;inspector_icon.self_modulate=accent
	var rule:=shell.get_node("Rule") as ColorRect;rule.color=accent;rule.custom_minimum_size.y=maxf(1,2*u)
	wallet.add_theme_color_override("font_color",WHITE);imprint.add_theme_color_override("font_color",accent);footer_panel.add_theme_stylebox_override("panel",plate(Club.BOARD,LINE,5,u,9))
	inspector_row.add_theme_constant_override("separation",roundi(6*u))
	var room:=w-22-20 - (cols-1)*7
	var cell_w:=floorf(room/cols)*u
	for id in buttons:
		var tile:PanelContainer=product_rows[id];tile.custom_minimum_size=Vector2(cell_w,clampf(84+45*(pref-1),84,103)*u)
		tile.add_theme_stylebox_override("panel",tile_skin(id,false));var stack:VBoxContainer=tile.get_child(0)
		stack.add_theme_constant_override("separation",roundi(4*u))
		stack.get_child(0).add_theme_constant_override("separation",roundi(6*u))
		icons[id].custom_minimum_size=Vector2.ONE*roundi((44.0+14.0*(pref-1.0)+(3.0 if cell_w/u>=250. and vp.y>=550. else 0.))*u)
		var pigment:=tile_pigment(id);art_frames[id].add_theme_stylebox_override("panel",plate(BACK.lerp(pigment,.065),LINE.lerp(pigment,.24),0,u,8));product_copy[id].add_theme_color_override("font_color",pigment)
		buttons[id].custom_minimum_size.y=30*u*pref;coat(buttons[id],AMBER,BACK,u,true)
	for it in shop_frame.find_children("*","Control",true,false):
		if it.has_meta("market_points"):it.add_theme_font_size_override("font_size",maxi(10,roundi(float(it.get_meta("market_points"))*pref*u)))
		if it.has_meta("market_symbol"):it.custom_minimum_size=Vector2.ONE*roundi(float(it.get_meta("market_symbol"))*u*minf(1.12,pref))
		if it is Button and it.has_meta("market_button_symbol"):
			it.add_theme_constant_override("icon_max_width",roundi(float(it.get_meta("market_button_symbol"))*u));it.add_theme_constant_override("h_separation",roundi(5*u));it.expand_icon=false
	coat(close_button,TILE,WHITE,u);close_button.custom_minimum_size=Vector2(70*u,36*u*pref)
	purchase_list.add_theme_constant_override("h_separation",roundi(7*u));purchase_list.add_theme_constant_override("v_separation",roundi(7*u))
	search_box.custom_minimum_size.x=96*u
	wallet.custom_minimum_size.x=92*u*pref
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
	b.icon=Premium.icon("basket") if id!=HEIGHT_SERVICE and not b.disabled and available>=icon_width+5.*u+52.*u else null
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
		bag.autowrap_mode=TextServer.AUTOWRAP_OFF;bag.clip_text=true;bag.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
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
	store=place;shelf=0;search_box.text="";inspect_id="";shelf_filter.visible=store=="sports"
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
	note.visible=not note.text.is_empty();note.add_theme_color_override("font_color",Club.WATER if not note.text.begins_with("Не удалось") else Color("#f2a59a"))
	heading.text="Спорттовары" if sports else "Продуктовый"
	imprint.text="ДВОР   /   ЭКИПИРОВКА" if sports else "ДВОР   /   ПРОДУКТЫ"
	wallet.text="%d ₽"%game.economy.balance;wallet.tooltip_text="Кошелёк: %d ₽"%game.economy.balance;wallet.accessibility_name=wallet.tooltip_text
	var nutrition:Dictionary=game.nutrition_status();energy.text=energy_text(nutrition);energy.visible=not energy.text.is_empty();energy_row.visible=energy.visible;energy.tooltip_text=energy.text;energy.accessibility_name=energy.text
	energy_meter.max_value=maxf(1.0,float(nutrition.get("max_kcal",1.0)));energy_meter.value=float(nutrition.get("kcal",0.0));energy_meter.tooltip_text=energy.text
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
		b.tooltip_text=item_title(id)+". "+item_description(id)+". "+status_text
		b.accessibility_name=item_title(id)+". "+brief(id)+". "+status_text+". "+b.text
		b.disabled=not HeightPurchase.available(game) if service else (owned or full or low or claimed)
		bag.add_theme_color_override("font_color",AMBER if shortfall else SUB);fit_buy_icon(id)
		bag.tooltip_text=("В рюкзаке: %d шт."%qty if stock and not low and not full else status_text)
	no_results.visible=count==0;scroll.visible=count>0
	counter.text="%d / %d"%[count,shown.size()]
	navigation_style()
	if not product_rows.has(inspect_id) or not product_rows[inspect_id].visible:inspect_id=""
	if not inspect_id.is_empty():inspect(inspect_id)
	else:
		focus_note.text="Выберите товар, чтобы прочитать описание.";focus_note.tooltip_text=focus_note.text;focus_note.accessibility_name=focus_note.text
		focus_note.visible=count>0;inspector_icon.visible=count>0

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
