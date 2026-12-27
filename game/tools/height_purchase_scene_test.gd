extends SceneTree
# Original Main menu / old career -> real world E -> actual shop button -> Tab -> reopen.
const Start=preload("res://startup.gd")
const Slots=preload("res://save_slots.gd")
const Map=preload("res://district_map.gd")
const P=preload("res://anatomical_physique.gd")
const C=preload("res://career_composition.gd")
const D=preload("res://body_dynamics.gd")
const Genetics=preload("res://genetics.gd")
const H=preload("res://core/height_purchase.gd")
var checks:=0
var bad:=0
func _initialize()->void:call_deferred("run")
func ck(ok:bool,what:String)->void:
	checks+=1
	if not ok:bad+=1;printerr("FAIL "+what)
func frames(n:=4):
	for i in range(n):await process_frame
func key(k:Key,on:bool):
	var e:=InputEventKey.new();e.physical_keycode=k;e.keycode=k;e.pressed=on;Input.parse_input_event(e);Input.flush_buffered_events()
func tap(k:Key):key(k,true);key(k,false)
func e_route(g:Node,p:Vector3)->void:
	g.walk_pos=p;g.athlete.position=p;g.refresh_hud();key(KEY_E,true);g._physics_process(1./60.);key(KEY_E,false);g._physics_process(1./60.)
func near(a:float,b:float)->bool:return absf(a-b)<0.0000001
func same_tissue(a:Dictionary,b:Dictionary)->bool:
	return near(a.total_kg,b.total_kg) and near(a.muscle_kg,b.muscle_kg) and near(a.fat_kg,b.fat_kg) and near(a.other_kg,b.other_kg) and near(a.fat_percent,b.fat_percent) and a.regions==b.regions
func run():
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS;root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP;root.content_scale_size=Vector2i(1920,1080);root.content_scale_factor=.85;root.size=Vector2i(1280,720)
	var dir:="user://height_scene_%d_%d"%[OS.get_process_id(),Time.get_ticks_usec()]
	var app:=Start.new();app.store=Slots.new(dir,dir.path_join("never_used.json"))
	var shape:=[1.,1.,1.,1.,1.,1.];var p:=P.clean({"fat":17.,"tone":3},shape)
	var previous:={"version":11,"nickname":"Атлет 191","height_cm":191,"strength":[77.,81.,90.,87.,79.,102.],"endurance":[61.,45.,75.,49.,51.,65.],"growth":shape,"physique":p,"economy":{"balance":499,"stock":{"drink":2,"meal":1},"owned":{"1:1":true}}}
	ck(app.store.write_slot(0,previous)==OK,"fixture writes genuine prior format")
	root.add_child(app);await frames();await app.start_slot(0);var g=app.game
	if not is_instance_valid(g) or not g.session_ready:ck(false,"real old career loaded");quit(1);return
	g.set_process(false);g.set_physics_process(false)
	var sh=g.campus_shop;var body=g.athlete.anatomical_model;var before:=C.stats(g.composition_v1,g.height_cm,g.growth,g.physique);var stock:Dictionary=g.economy.stock.duplicate();var owned:Dictionary=g.economy.owned.duplicate();var s:Array=g.strength.duplicate();var en:Array=g.endurance.duplicate();var segments:=D.segment_masses(g.growth);var fuel:Dictionary=g.nutrition.status()
	ck(g.height_cm==191 and g.athlete.height_cm==191 and body.loaded and body.physique==p and g.economy.balance==499,"old191 visible real loaded body/money, no roll")
	ck(g.composition_v1.frame_cm==191 and not app.store.read_slot(0).has("composition_v1"),"migration does not rewrite slot during opening")
	tap(KEY_TAB);await frames();ck(g.status_board.visible and g.status_board.summary.text.contains("191 см") and g.status_board.summary.text.contains("100.0 кг"),"actual Tab displays old height and weight");var old_regions:Array=[]
	for i in g.status_board.muscle_values:old_regions.append(i.text)
	tap(KEY_ESCAPE);ck(not g.status_board.visible,"Tab closes")
	e_route(g,Map.SHOP_POINTS.grocery);await frames()
	ck(sh.visible and sh.store=="grocery" and not sh.buttons.height_service.visible,"not sold by grocery counter")
	sh.buy("height_service");ck(g.height_cm==191 and g.economy.balance==499,"wrong store guard");e_route(g,Map.SHOP_POINTS.grocery);await frames()
	e_route(g,Map.SHOP_POINTS.sports);await frames(8)
	ck(sh.visible and sh.store=="sports" and sh.buttons.height_service.visible and sh.buttons.height_service.disabled,"real E opens service, 499 cannot buy")
	sh.buy("height_service");ck(g.height_cm==191 and g.economy.balance==499,"direct disabled purchase guard")
	sh.select_shelf(2);await frames();ck(not sh.buttons.height_service.visible,"service not classified as owned equipment")
	sh.select_shelf(1);await frames();ck(not sh.buttons.height_service.visible,"service not classified as stocked consumable")
	sh.select_shelf(0);await frames()
	# Actual tournament prizes fund the purchase, not console currency.
	var prize:int=g.economy.award_competition(1,2,1,5.0)
	ck(prize==165 and g.economy.balance==664 and g.economy.award_competition(1,2,1,5.0)==0,"actual one-time sporting funding")
	sh.refresh();await frames();ck(not sh.buttons.height_service.disabled,"purchase enabled at 664")
	for size:Vector2i in [Vector2i(800,600),Vector2i(1280,720),Vector2i(1920,1080)]:
		root.size=size;await frames(5)
		for idx in [1,0,2]:
			g.hud_text_index=idx;g.apply_hud_text_scale();sh.fit_store();sh.refresh();await frames(5)
			var b:Button=sh.buttons.height_service;var tile:Control=sh.product_rows.height_service
			tile.grab_focus();await frames(6)
			var f:Font=b.get_theme_font("font");var fs:=b.get_theme_font_size("font_size");var width:=f.get_string_size(b.text,HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x
			var st:=b.get_theme_stylebox("normal");var room:=b.size.x-st.get_content_margin(SIDE_LEFT)-st.get_content_margin(SIDE_RIGHT)
			var px:=root.get_stretch_transform().get_scale().y
			ck(tile.has_focus() and sh.focus_note.text.contains("Масса") and sh.scroll.get_global_rect().grow(2).encloses(tile.get_global_rect()),"service keyboard inspect reachable "+str(size)+str(idx)+" focus="+str(tile.has_focus())+" note="+sh.focus_note.text+" scroll="+str(sh.scroll.get_global_rect())+" tile="+str(tile.get_global_rect()))
			ck(fs*px>=14.2 and width<=room+1. and b.text.contains("500"),"actual CTA readable "+str(size)+str(idx))
			var status:Label=sh.stocks.height_service;var status_width:=status.get_theme_font("font").get_string_size(status.text,HORIZONTAL_ALIGNMENT_LEFT,-1,status.get_theme_font_size("font_size")).x
			ck(status.text.contains("191") and status.text.contains("192") and status_width<=status.size.x+1.,"actual current/next stature readable "+str(size)+str(idx))
	var invalid:int=g.slot_index;g.slot_index=-1
	sh.buttons.height_service.pressed.emit();g.slot_index=invalid;await frames()
	ck(g.height_cm==191 and g.athlete.height_cm==191 and g.economy.balance==664 and sh.note.text.contains("не списаны"),"failed actual button save rolls back")
	sh.refresh();sh.buttons.height_service.grab_focus();await frames();key(KEY_ENTER,true);await frames(2);key(KEY_ENTER,false);await frames()
	g.athlete.walk(0.,0.,g.growth)
	var after:=C.stats(g.composition_v1,g.height_cm,g.growth,g.physique)
	ck(g.height_cm==192 and g.athlete.height_cm==192 and body.loaded and near(body.stature,Genetics.body_scale(192)) and body.physique==p and body.last_growth==shape,"actual rig/model updates stature and retains trained morphology")
	ck(same_tissue(before,after) and g.body_mass()==before.total_kg and D.segment_masses(g.growth)==segments and g.growth==shape and g.physique==p and g.strength==s and g.endurance==en,"controller/body composition/strength unchanged")
	ck(g.economy.balance==164 and g.economy.stock==stock and g.economy.owned==owned and g.nutrition.status()==fuel and sh.buttons.height_service.disabled,"exact debit, no other item or kcal, next purchase unaffordable")
	var saved:Dictionary=app.store.read_slot(0)
	ck(int(saved.height_cm)==192 and int(saved.composition_v1.frame_cm)==191 and int(saved.economy.balance)==164,"same durable receipt and height")
	sh.buy("height_service");ck(g.height_cm==192 and g.economy.balance==164,"duplicate button cannot spend")
	e_route(g,Map.SHOP_POINTS.sports);await frames();tap(KEY_TAB);await frames()
	ck(g.status_board.visible and g.status_board.summary.text.contains("192 см") and g.status_board.summary.text.contains("100.0 кг") and g.status_board.summary.text.contains("17.0%"),"real Tab shows changed height unchanged weight/fat")
	var now_regions:Array=[]
	for i in g.status_board.muscle_values:now_regions.append(i.text)
	ck(old_regions==now_regions,"all 8 displayed regional scores unchanged")
	g.status_board.tabs.get_child(1).pressed.emit();await frames();ck(g.status_board.body_details.is_visible_in_tree() and g.status_board.body_details.text.contains("Мышцы %.1f кг"%before.muscle_kg) and g.status_board.body_details.text.contains("жир %.1f кг"%before.fat_kg),"actual opened Tab strength page keeps both measured tissues");tap(KEY_ESCAPE)
	g.save_game();app.end_game();await frames(8);await app.start_slot(0);g=app.game;g.set_process(false);g.set_physics_process(false)
	ck(g.height_cm==192 and g.athlete.height_cm==192 and g.athlete.anatomical_model.physique==p and g.economy.balance==164 and g.economy.stock==stock and g.economy.owned==owned and same_tissue(before,C.stats(g.composition_v1,g.height_cm,g.growth,g.physique)),"reopened actual world, durable composition and funded purchase")
	tap(KEY_TAB);await frames();ck(g.status_board.visible and g.status_board.summary.text.contains("192 см"),"reopened Tab uses saved stature")
	# A historical 195 cm slot is still valid. The actual service button and
	# cap text remain unavailable even with enough funds.
	tap(KEY_ESCAPE);app.end_game();await frames(8)
	var cap:Dictionary=previous.duplicate(true);cap.height_cm=195;cap.economy.balance=500
	ck(app.store.write_slot(1,cap)==OK,"fixture historical maximum")
	await app.start_slot(1);g=app.game;g.set_process(false);g.set_physics_process(false);e_route(g,Map.SHOP_POINTS.sports);await frames(5);sh=g.campus_shop
	ck(sh.visible and sh.buttons.height_service.visible and sh.buttons.height_service.disabled and sh.buttons.height_service.text=="Предел" and sh.stocks.height_service.text.contains("195"),"visible maximum despite 500 available")
	sh.buy("height_service");ck(g.height_cm==195 and g.economy.balance==500,"actual maximum cannot be purchased")
	app.queue_free();await frames()
	for file in DirAccess.get_files_at(dir):DirAccess.remove_absolute(ProjectSettings.globalize_path(dir.path_join(file)))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(dir))
	print("HEIGHT LIVE: ",checks," checks, ",bad," failures; 191 -> 192; 664 -> 164; muscle ",before.muscle_kg," -> ",after.muscle_kg,"; fat ",before.fat_kg," -> ",after.fat_kg,"; controller ",before.total_kg," -> ",after.total_kg)
	quit(1 if bad else 0)
