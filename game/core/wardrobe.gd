extends RefCounted
## Wardrobe UI, physique preview and appearance customization.

const State = preload("res://core/session_state.gd")
const Density = preload("res://ui/wardrobe_density.gd")

static func toggle_physique_studio(g: State) -> void:
	if is_instance_valid(g.physique_studio) and g.physique_studio.visible:
		g.physique_studio.close_studio()
		return
	if not g.session_ready or g.mounted or g.death_time>0.0 or g.slip_time>0.0 or g.watch_id>=0 or g.modal_ui_open():
		return
	if not is_instance_valid(g.physique_studio):
		g.physique_studio=State.PhysiqueStudio.new()
		g.hud_root.add_child(g.physique_studio)
		g.physique_studio.visibility_changed.connect(g.sync_hud_visibility)
	g.physique_studio.open_studio(g)
	g.sync_hud_visibility()

static func toggle_model_preview(g: State) -> void:
	if not g.wardrobe_open and not g.mounted and g.death_time <= 0.0 and g.slip_time <= 0.0:
		g.preview_stage = (g.preview_stage + 2) % (State.PREVIEW_MASS.size()+1) - 1
		if g.preview_stage >= 0:
			g.athlete.rotation.y = g.yard.yaw + PI
		else:
			g.athlete.anatomical_model.set_physique(g.physique,g.growth)
		g.refresh_hud()

static func locker_near(g: State) -> bool:
	return is_instance_valid(g.yard) and is_instance_valid(g.athlete) and g.athlete.position.distance_to(g.yard.locker_position+Vector3(0,0,-0.65)) < 1.05

static func build_wardrobe(g: State, root: Control) -> void:
	var wardrobe_shell := g.panel(root,Vector4(0,0,0,1),Vector4(16,16,522,-16))
	g.wardrobe_panel = wardrobe_shell.get_parent() as Control
	wardrobe_shell.name="WardrobeContent"
	wardrobe_shell.accessibility_name="Шкафчик и примерка"
	var heading:=g.label(wardrobe_shell,"Шкафчик",30)
	heading.set_meta("wardrobe_heading",true)
	g.wardrobe_wallet=g.label(wardrobe_shell,"",20)
	g.wardrobe_wallet.set_meta("wardrobe_accent",true)
	wardrobe_shell.add_child(HSeparator.new())
	var menu := g.hud_scroll(wardrobe_shell)
	menu.name="WardrobeFields"
	Density.section(g,menu,"01 / ВНЕШНОСТЬ")
	g.hair_select = OptionButton.new()
	for title in State.HeadAccessories.STYLE_NAMES:
		g.hair_select.add_item(str(title))
	g.hair_select.item_selected.connect(g.select_hairstyle)
	g.wardrobe_title=Density.field(g,menu,"Причёска",g.hair_select)
	g.face_select=OptionButton.new()
	for name in State.HeadAccessories.FACE_NAMES:g.face_select.add_item(name)
	g.face_select.item_selected.connect(func(value:int):preview_look(g,value,g.preview_beard))
	Density.field(g,menu,"Лицо",g.face_select)
	g.beard_select=OptionButton.new()
	for name in State.HeadAccessories.BEARD_NAMES:g.beard_select.add_item(name)
	g.beard_select.item_selected.connect(func(value:int):preview_look(g,g.preview_face,value))
	Density.field(g,menu,"Борода и усы",g.beard_select)
	g.tone_select=OptionButton.new()
	for name in State.Physique.TONE_NAMES:g.tone_select.add_item(name)
	g.tone_select.item_selected.connect(g.preview_skin_tone)
	Density.field(g,menu,"Тон кожи",g.tone_select)
	menu.add_child(HSeparator.new())
	Density.section(g,menu,"02 / ОДЕЖДА И АКСЕССУАРЫ")
	for i in range(4):
		var choice := OptionButton.new()
		choice.item_selected.connect(g.select_outfit_item.bind(i))
		Density.field(g,menu,str(State.Cosmetics.CATEGORIES[i]),choice)
		g.outfit_selects.append(choice)
	g.label(menu,"D7: длинные штаны пока облегающего кроя, свободный крой в доработке.",15).set_meta("wardrobe_hint",true)
	g.label(menu,"Примерка бесплатна. Платные вещи покупаются в спорттоварах, награды выдаются за рекорды.",17).set_meta("wardrobe_hint",true)
	g.label(menu,"ПКМ — поворот · Колесо вне панели — зум",17).set_meta("wardrobe_hint",true)
	wardrobe_shell.add_child(HSeparator.new())
	var camera_button:=g.hud_action(wardrobe_shell,"Камера: лицо / полный рост",g.toggle_wardrobe_camera)
	camera_button.name="WardrobeCamera"
	camera_button.tooltip_text="ПКМ — поворот · Колесо вне панели — зум"
	g.outfit_note=g.label(wardrobe_shell,"",18)
	g.outfit_note.set_meta("wardrobe_hint",true)
	var actions:=g.hud_action_row(wardrobe_shell)
	actions.name="WardrobeActions"
	g.wardrobe_save=g.hud_action(actions,"Сохранить образ",g.close_wardrobe.bind(true),true)
	var cancel:=g.hud_action(actions,"Отмена [Esc]",g.close_wardrobe.bind(false))
	cancel.name="WardrobeCancel"
	State.UI.enable_menu_focus(g.wardrobe_panel)
	g.wardrobe_panel.hide()
	State.UI.attach(g.wardrobe_panel,g.hair_select)
	Density.fit(g)

static func refresh_outfit_options(g: State) -> void:
	var done := State.Progression.completed(g.records)
	for category in range(4):
		var choice := g.outfit_selects[category]
		choice.clear()
		for item in range(State.Cosmetics.item_count(category)):
			var allowed := State.Cosmetics.available(category,item,done)
			var title := str(State.Cosmetics.ITEMS[category][item])
			var price := g.economy.item_price(category,item)
			if not allowed:
				title = "🔒 " + title + " · " + State.Cosmetics.condition(category,item)
			elif price>0:
				title += " · %d ₽" % price
			choice.add_item(title,item)
			choice.set_item_disabled(item,not allowed)
			choice.get_popup().set_item_tooltip(item,title)
		choice.select(int(g.outfit_preview[category]))
		Density.selected_tooltip(choice)

static func select_outfit_item(g: State, item: int, category: int) -> void:
	if not g.wardrobe_open or not State.Cosmetics.available(category,item,State.Progression.completed(g.records)):
		return
	g.outfit_preview[category] = item
	g.athlete.anatomical_model.set_outfit(g.outfit_preview)
	var price:=g.economy.item_price(category,item)
	g.outfit_note.text = str(State.Cosmetics.ITEMS[category][item]) + " · " + (str(price)+" ₽ в спорттоварах" if price>0 else State.Cosmetics.condition(category,item))
	Density.selected_tooltip(g.outfit_selects[category])
	g.refresh_wardrobe_wallet()

static func refresh_wardrobe_wallet(g: State) -> void:
	var cost:=g.economy.outfit_cost(g.outfit_preview)
	g.wardrobe_wallet.text="Баланс: %d ₽" % g.economy.balance
	if cost>0:
		g.wardrobe_wallet.text+=" · В спорттоварах: %d ₽" % cost
		if cost>g.economy.balance:g.wardrobe_wallet.text+=" · Не хватает %d ₽" % (cost-g.economy.balance)
	g.wardrobe_save.text="Не куплено" if cost>0 else "Сохранить образ"
	g.wardrobe_save.tooltip_text="Сначала купи платные вещи в спорттоварах" if cost>0 else "Сохранить текущий образ бесплатно"
	g.wardrobe_save.disabled=cost>0
	Density.focus_order(g)

static func toggle_wardrobe_camera(g: State) -> void:
	if not g.wardrobe_open:
		return
	var face := g.yard.target.y < g.athlete.position.y + 1.4
	g.yard.target = g.athlete.position + (Vector3(0,float(g.height_cm)*.0094,-0.05) if face else Vector3(0,0.92,0))
	g.yard.zoom = 0.80 if face else 2.85

static func open_wardrobe(g: State) -> void:
	if g.modal_ui_open() or g.mounted or g.watch_id>=0 or g.death_time>0.0 or g.slip_time>0.0 or not g.locker_near():
		return
	if not g.athlete.anatomical_model.loaded:
		g.message = "Модель персонажа не загружена."
		return
	g.recover_locker_overlap()
	g.wardrobe_open = true
	g.net_walk_speed=0.0
	g.walk_angular_velocity=0.0
	g.resting = false
	g.wardrobe_selection = g.hairstyle
	g.preview_face=g.player_face
	g.preview_beard=g.player_beard
	g.face_select.select(g.preview_face)
	g.beard_select.select(g.preview_beard)
	g.outfit_preview = g.outfit.duplicate()
	g.physique_preview=g.physique.duplicate(true)
	g.tone_select.select(int(g.physique.tone))
	g.refresh_outfit_options()
	g.outfit_note.text = "Примерка бесплатна · Покупки в спорттоварах."
	g.refresh_wardrobe_wallet()
	g.preview_stage = -1
	g.wardrobe_yaw = g.yard.yaw
	g.wardrobe_zoom = g.yard.zoom
	g.wardrobe_rotation = g.athlete.rotation.y
	g.athlete.rotation = Vector3.ZERO
	g.yard.locker_base_horizontal_offset=g.yard.camera.h_offset
	g.yard.locker_view = true
	g.yard.yaw = PI
	g.yard.zoom = 2.85
	g.yard.target = g.athlete.position+Vector3(0,0.92,0)
	g.yard.focus = g.yard.target
	g.athlete.walk(0.0,0.0,g.growth)
	g.select_hairstyle(g.hairstyle)
	Density.fit(g)
	g.refresh_hud()

static func preview_skin_tone(g: State, value: int) -> void:
	if not g.wardrobe_open:
		return
	g.physique_preview.tone=clampi(value,0,7)
	Density.selected_tooltip(g.tone_select)
	g.athlete.anatomical_model.set_physique(g.physique_preview,g.growth)

static func select_hairstyle(g: State, value: int) -> void:
	if not g.wardrobe_open:
		return
	g.wardrobe_selection = clampi(value,0,State.HeadAccessories.STYLE_NAMES.size()-1)
	g.athlete.anatomical_model.set_hairstyle(g.wardrobe_selection)
	g.wardrobe_title.text = "Причёска"
	g.hair_select.select(g.wardrobe_selection)
	Density.selected_tooltip(g.hair_select)

static func preview_look(g:State,face:int,beard:int)->void:
	if not g.wardrobe_open:return
	g.preview_face=State.HeadAccessories.choice(face,State.HeadAccessories.FACE_NAMES.size())
	g.preview_beard=State.HeadAccessories.choice(beard,State.HeadAccessories.BEARD_NAMES.size())
	g.athlete.anatomical_model.set_player_look(g.preview_face,g.preview_beard)
	g.face_select.select(g.preview_face)
	g.beard_select.select(g.preview_beard)
	Density.selected_tooltip(g.face_select)
	Density.selected_tooltip(g.beard_select)

static func close_wardrobe(g: State, apply: bool) -> void:
	if not g.wardrobe_open:
		return
	if apply:
		var selected := State.Cosmetics.unlocked_outfit(g.outfit_preview,g.records)
		var cost := g.economy.outfit_cost(selected)
		var old_wallet := g.economy.snapshot()
		if cost>0:
			g.outfit_note.text="Этот предмет продаётся в спорттоварах."
			return
		var previous_style: int = g.hairstyle
		var previous_face:int=g.player_face
		var previous_beard:int=g.player_beard
		var previous_outfit := g.outfit.duplicate()
		var previous_physique:=g.physique.duplicate(true)
		g.physique=State.Physique.clean(g.physique_preview,g.growth)
		g.hairstyle = g.wardrobe_selection
		g.player_face=g.preview_face
		g.player_beard=g.preview_beard
		g.outfit = selected
		if not g.save_game():
			g.economy.restore(old_wallet,g.records,previous_outfit,g.total_training)
			g.refresh_wardrobe_wallet()
			g.hairstyle = previous_style
			g.player_face=previous_face
			g.player_beard=previous_beard
			g.outfit = previous_outfit
			g.physique=previous_physique
			g.outfit_note.text = "Ошибка сохранения. Повтори попытку."
			return
		g.toast = "Образ сохранён · −%d ₽" % cost if cost>0 else "Образ сохранён."
	else:
		g.toast = "Примерка отменена."
	g.athlete.anatomical_model.set_hairstyle(g.hairstyle)
	g.athlete.anatomical_model.set_player_look(g.player_face,g.player_beard)
	g.athlete.anatomical_model.set_outfit(g.outfit)
	g.athlete.anatomical_model.set_physique(g.physique,g.growth)
	g.wardrobe_open = false
	g.wardrobe_panel.hide()
	g.recover_locker_overlap()
	g.net_walk_speed=0.0
	g.walk_angular_velocity=0.0
	g.yard.locker_view = false
	g.yard.locker_screen_shift=0.0
	g.yard.camera.h_offset=g.yard.locker_base_horizontal_offset
	g.yard.yaw = g.wardrobe_yaw
	g.yard.zoom = g.wardrobe_zoom
	g.athlete.rotation.y = g.wardrobe_rotation
	g.yard.target = g.athlete.position+Vector3(0,1.14,0)
	g.toast_time = 2.4
	g.message = g.toast
	g.refresh_hud()
