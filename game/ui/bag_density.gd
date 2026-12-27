extends RefCounted
## Only the inventory presentation. Contents, purchases and consumption remain with the simulation.
const S=preload("res://core/session_state.gd")
const Premium=preload("res://ui/entrance/premium_ui.gd")
static var art_cache:Dictionary={}

static func product_art(id:String)->Texture2D:
	if art_cache.has(id):return art_cache[id]
	var i:=S.CampusShop.ART_IDS.find(id)
	if i<0:return null
	var tile:=AtlasTexture.new();tile.atlas=S.CampusShop.ART;tile.region=Rect2((i%8)*80,floori(i/8.0)*80,80,80);tile.filter_clip=true
	art_cache[id]=tile;return tile

# Decorate the existing authoritative label and use buttons in place. No
# inventory mirror, new purchase paths or stock bookkeeping is introduced.
static func decorate(g:S)->PanelContainer:
	if g.bag_summary.has_meta("premium_bag_head"):
		return g.bag_summary.get_meta("premium_bag_head") as PanelContainer
	var parent:=g.bag_summary.get_parent();var original_index:=g.bag_summary.get_index()
	var head:=PanelContainer.new();head.name="PremiumBagHead";head.mouse_filter=Control.MOUSE_FILTER_IGNORE;parent.add_child(head);parent.move_child(head,original_index)
	head.hide();var row:=HBoxContainer.new();head.add_child(row)
	var mark:=TextureRect.new();mark.name="BagMark";row.add_child(mark);mark.texture=Premium.icon("bag");mark.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;mark.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED;mark.mouse_filter=Control.MOUSE_FILTER_IGNORE;mark.self_modulate=S.ClubUI.TICKET;mark.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	var caption:=Label.new();caption.name="BagCount";row.add_child(caption);caption.add_theme_color_override("font_color",S.ClubUI.TICKET);caption.autowrap_mode=TextServer.AUTOWRAP_OFF;caption.mouse_filter=Control.MOUSE_FILTER_IGNORE
	g.bag_summary.reparent(row,false);g.bag_summary.size_flags_horizontal=Control.SIZE_EXPAND_FILL;g.bag_summary.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	var meter:=ProgressBar.new();meter.name="BagEnergy";row.add_child(meter);meter.show_percentage=false;meter.mouse_filter=Control.MOUSE_FILTER_IGNORE;meter.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	g.bag_summary.set_meta("premium_bag_head",head)
	for id in g.bag_items:
		var button:Button=g.bag_items[id];button.icon=product_art(id);button.expand_icon=false
	return head

static func coat_item(b:Button,u:float)->void:
	for state in ["normal","hover","pressed","disabled","focus"]:
		var fill:=S.ClubUI.PANEL if state=="disabled" else (S.ClubUI.TICKET if state=="normal" or state=="focus" else S.ClubUI.TICKET.lightened(.13))
		if state=="pressed":fill=S.ClubUI.TICKET.darkened(.1)
		var edge:=S.ClubUI.LINE if state=="disabled" else S.ClubUI.TICKET
		var skin:=Premium.plate(fill,edge,u,0.,7.);skin.content_margin_left=6*u;skin.content_margin_right=6*u;skin.content_margin_top=3*u;skin.content_margin_bottom=3*u
		if state=="focus":skin.draw_center=false;skin.border_color=Color("#f5dca9");skin.set_border_width_all(maxi(1,roundi(2*u)))
		b.add_theme_stylebox_override(state,skin)
	for k in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:b.add_theme_color_override(k,S.ClubUI.INK)
	for k in ["icon_normal_color","icon_hover_color","icon_pressed_color","icon_focus_color"]:b.add_theme_color_override(k,Color.WHITE)
	b.add_theme_color_override("font_disabled_color",S.ClubUI.MUTED);b.add_theme_color_override("icon_disabled_color",Color(1,1,1,.65))

# The open bag may use the clear horizontal field instead of stacking seven
# item actions into six tall rows. Restore the exact ordinary dock on close.
static func fit_inventory_width(g:S,inventory:bool,px:float)->float:
	var dock:=g.bottom_panel.get_parent() as Control
	if dock==null:return g.bag_button.get_parent().size.x
	if inventory:
		if not dock.has_meta("premium_bag_dock_original"):
			var original:=Vector2(dock.offset_left,dock.offset_right)
			if is_instance_valid(g.record_popup) and g.record_popup.has_meta("record_notice_original_layout"):
				var old:Dictionary=g.record_popup.get_meta("record_notice_original_layout");original=Vector2(float(old.left),float(old.right))
			dock.set_meta("premium_bag_dock_original",original)
		var original:Vector2=dock.get_meta("premium_bag_dock_original");var center:=g.hud_root.get_global_rect().get_center().x;var edge:=g.hud_root.get_global_rect();var limit:=minf(center-edge.position.x,edge.end.x-center)-12./px
		if is_instance_valid(g.contact_panel) and (g.contact_panel.visible or g.talk_button.visible or g.watch_button.visible):limit=minf(limit,center-g.contact_panel.get_global_rect().end.x-8./px)
		if is_instance_valid(g.right_panel) and (g.right_panel.visible or g.scale_active):limit=minf(limit,g.right_panel.get_global_rect().position.x-center-8./px)
		var half:=maxf(original.y,minf(limit,310./px))
		if not is_equal_approx(dock.offset_left,-half) or not is_equal_approx(dock.offset_right,half):dock.offset_left=-half;dock.offset_right=half
	elif dock.has_meta("premium_bag_dock_original"):
		var old:Vector2=dock.get_meta("premium_bag_dock_original");dock.offset_left=old.x;dock.offset_right=old.y;dock.remove_meta("premium_bag_dock_original")
	return dock.offset_right-dock.offset_left-g.bottom_panel.get_theme_stylebox("panel").get_minimum_size().x

static func presentation(g:S,head:PanelContainer,px:float,f:float,inventory:bool,nav:Control)->void:
	var span:=fit_inventory_width(g,inventory,px)
	head.visible=inventory
	if not inventory:
		for button in nav.get_children():
			if button is Button and button.has_meta("premium_bag_nav_original"):
				var old:Dictionary=button.get_meta("premium_bag_nav_original");button.icon=old.icon;button.expand_icon=old.expand
				for k in ["icon_max_width","h_separation"]:
					if old[k+"_override"]:button.add_theme_constant_override(k,old[k])
					else:button.remove_theme_constant_override(k)
				button.remove_meta("premium_bag_nav_original")
		return
	var row:=head.get_child(0) as HBoxContainer;var caption:=row.get_node("BagCount") as Label;var mark:=row.get_node("BagMark") as TextureRect;var meter:=row.get_node("BagEnergy") as ProgressBar
	var u:=1./px;var key:="%s/%s"%[px,f]
	if str(head.get_meta("premium_bag_density",""))!=key:
		head.set_meta("premium_bag_density",key);head.add_theme_stylebox_override("panel",Premium.plate(S.ClubUI.BOARD,S.ClubUI.LINE,u,4.,8.));row.add_theme_constant_override("separation",roundi(5*u))
		caption.add_theme_font_size_override("font_size",roundi(15*f));mark.custom_minimum_size=Vector2.ONE*roundi(20*u)
		meter.custom_minimum_size=Vector2(80*u,6*u);meter.add_theme_stylebox_override("background",Premium.plate(S.ClubUI.INK,S.ClubUI.LINE,u,0.,3.));meter.add_theme_stylebox_override("fill",Premium.plate(S.ClubUI.WATER,S.ClubUI.WATER,u,0.,3.))
		g.recovery_actions.add_theme_constant_override("h_separation",roundi(4*u));g.recovery_actions.add_theme_constant_override("v_separation",roundi(4*u))
		for button:Button in g.bag_items.values():
			coat_item(button,u);button.custom_minimum_size.y=30*u;button.add_theme_constant_override("h_separation",roundi(4*u));button.add_theme_constant_override("icon_max_width",roundi(19*u))
	var count:=0
	for id in g.bag_items:
		var amount:=g.economy.stock_count(id);count+=amount;var b:Button=g.bag_items[id]
		if amount>0:
			var full_title:=S.CampusShop.item_title(id);var shown:=full_title
			if span*px<650.:shown=str({"stew":"Бурда","massage":"Массаж","spark":"«Искра» (игра)"}.get(id,full_title))
			b.text="%s  ×%d"%[shown,amount]
			var action:="Сейчас недоступно: " if b.disabled else "Применить: "
			b.tooltip_text=action+full_title+" ×%d. "%amount+S.CampusShop.item_description(id);b.accessibility_name=b.tooltip_text
	caption.text="РЮКЗАК · %d"%count;caption.accessibility_name="Рюкзак: %d предметов"%count
	var data:Dictionary=g.nutrition_status();meter.max_value=maxf(1.0,float(data.get("max_kcal",1.0)));meter.value=float(data.get("kcal",0.0));meter.tooltip_text=g.bag_summary.text
	var full_summary:=g.bag_summary.text;g.bag_summary.tooltip_text=full_summary;g.bag_summary.accessibility_name=full_summary
	# The real reserve string is the priority. Only shorten words, never
	# values or active status; retain the unmodified explanation on hover.
	var reserve_font:=g.bag_summary.get_theme_font("font");var reserve_size:=g.bag_summary.get_theme_font_size("font_size")
	if reserve_font.get_string_size(full_summary,HORIZONTAL_ALIGNMENT_LEFT,-1,reserve_size).x>span-40*u:
		g.bag_summary.text=full_summary.replace(" игровых ккал"," игр. ккал").replace(" чистых единиц"," чистых ед.")
	var reserve:=reserve_font.get_string_size(g.bag_summary.text,HORIZONTAL_ALIGNMENT_LEFT,-1,reserve_size).x
	var tag:=caption.get_theme_font("font").get_string_size(caption.text,HORIZONTAL_ALIGNMENT_LEFT,-1,caption.get_theme_font_size("font_size")).x
	caption.visible=span>=reserve+tag+50*u;meter.visible=span>=reserve+(tag if caption.visible else 0)+145*u
	var keys:=["bag","journal","muscle","gear"];var required:=0.
	for button in nav.get_children():
		if button is Button:required+=button.get_theme_font("font").get_string_size(button.text,HORIZONTAL_ALIGNMENT_LEFT,-1,button.get_theme_font_size("font_size")).x+button.get_theme_stylebox("normal").get_minimum_size().x+23*u
	var all_symbols:=span>=required+10*u
	for i in mini(keys.size(),nav.get_child_count()):
		var b:=nav.get_child(i) as Button;if b==null:continue
		if not b.has_meta("premium_bag_nav_original"):
			b.set_meta("premium_bag_nav_original",{"icon":b.icon,"expand":b.expand_icon,"icon_max_width":b.get_theme_constant("icon_max_width"),"icon_max_width_override":b.has_theme_constant_override("icon_max_width"),"h_separation":b.get_theme_constant("h_separation"),"h_separation_override":b.has_theme_constant_override("h_separation")})
		var symbol:=Premium.icon(keys[i]) if all_symbols or i==0 else null
		if b.icon!=symbol:b.icon=symbol
		if b.get_theme_constant("icon_max_width")!=roundi(15*u):b.add_theme_constant_override("icon_max_width",roundi(15*u))
		if b.get_theme_constant("h_separation")!=roundi(4*u):b.add_theme_constant_override("h_separation",roundi(4*u))
		b.expand_icon=false

static func apply(g:S)->void:
	if not is_instance_valid(g.bag_summary) or not is_instance_valid(g.hud_root):return
	var px:=maxf(.25,g.get_viewport().get_stretch_transform().get_scale().y)
	var f:=maxf(1.0,.84/px)*float(S.PCSettings.HUD_TEXT[g.hud_text_index])
	var inventory:bool=g.bag_open and not g.mounted
	var head:=decorate(g)
	if g.bag_summary.get_theme_font_size("font_size")!=roundi(17*f):S.UI.scale_text(g.bag_summary,f)
	var nav:=g.bag_button.get_parent() as Control
	if nav!=null:
		if g.bag_button.get_theme_font_size("font_size")!=roundi(17*f):S.UI.scale_text(nav,f)
		for b in nav.get_children():
			if b is BaseButton:
				if not is_equal_approx(b.custom_minimum_size.y,29/px):b.custom_minimum_size.y=29/px
				if not b.has_meta("bag_original_focus"):b.set_meta("bag_original_focus",b.focus_mode)
				b.focus_mode=Control.FOCUS_ALL if inventory else int(b.get_meta("bag_original_focus"))
		nav.add_theme_constant_override("h_separation",roundi(3/px) if inventory else 8)
		if inventory:g.bag_button.text="Свернуть";g.bag_button.tooltip_text="Свернуть рюкзак"
		else:g.bag_button.tooltip_text="Открыть рюкзак"
	g.floor_button.get_parent().visible=not inventory
	var idle_hint:=g.message=="Выбери упражнение и начинай." or g.message.begins_with("WASD / левый стик")
	if inventory and idle_hint:g.status.hide();g.status.set_meta("bag_hid_idle",true)
	elif g.status.has_meta("bag_hid_idle"):g.status.remove_meta("bag_hid_idle");g.status.show()
	if inventory:
		if g.recovery_actions.get_child(0).get_theme_font_size("font_size")!=roundi(17*f):S.UI.scale_text(g.recovery_actions,f)

	if nav!=null:presentation(g,head,px,f,inventory,nav)
