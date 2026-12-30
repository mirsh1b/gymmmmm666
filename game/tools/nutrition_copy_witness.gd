extends SceneTree
## Verify UI copy against unchanged actual prices, real clean units, and
## actual storefront/backpack controls in one isolated test career.
const N=preload("res://sport_nutrition.gd")
const G=preload("res://game.gd")
const Slots=preload("res://save_slots.gd")
const Shop=preload("res://campus_shop.gd")
const Wallet=preload("res://economy.gd")
const District=preload("res://district_map.gd")
const DT=1./60.
var checks:=0
var bad:=0
func _initialize()->void:call_deferred("go")
func ck(ok:bool,msg:String)->void:
	checks+=1
	if not ok:bad+=1;printerr("FAIL ",msg)
func spin(n:=6)->void:
	for i in n:await process_frame
func real_rep(g:G,goal:int)->bool:
	for tick in range(3600):
		if g.failed:return false
		if g.reps>=goal:return true
		g.control_cooldown=maxf(0.,g.control_cooldown-DT);g.decay_training_dose(DT)
		var effort:=not g.reached_top
		if g.uses_grip() and not g.grip_step(DT,effort or (g.height>0. and not g.reached_top)):return false
		g.dynamic_step(DT,effort,g.sway>=.34 and g.control_cooldown<=0.)
	return false
func training_contract(boost:String,fuel:float)->void:
	var g:=G.new();var d:="user://nutrition-copy-reps-%d-%s-%.2f"%[Time.get_ticks_usec(),boost,fuel]
	g.save_store=Slots.new(d,d+"/legacy.json");g.slot_index=0;g.nickname="Оплата QA"
	g.height_cm=167;g.growth.fill(.25);g.physique=G.Physique.clean({},g.growth)
	g.strength.fill(70.);g.endurance.fill(90.);g.grip_strength=145.;g.grip_endurance=100.
	g.nutrition.restore({"kcal":fuel});ck(g.nutrition.consume(boost),"actual boost begins without free stats")
	var initial_growth:=g.growth.duplicate();var initial_physique:=g.physique.duplicate(true);var initial_strength:=g.strength.duplicate()
	var remaining:=g.nutrition.remaining;var initial_cash:=g.economy.balance
	g.exercise=0;g.mass=0.;g.reset_set();g.active=true
	ck(real_rep(g,2),"two actual controller clean reps: "+boost+" fuel="+str(fuel))
	ck(g.nutrition.remaining==remaining-2,"every actual clean rep consumes one boosted unit even if fuel insufficient")
	var paid_regions:=G.Physique.region_doses(g.earned_growth,g.earned_visual_grip,g.exercise,g.grip)
	g.finish_set()
	if fuel<1.5:
		ck(g.growth==initial_growth and g.physique==initial_physique and paid_regions.all(func(x):return float(x)==0.),"unfunded units award no composition despite boost")
	else:ck(g.growth!=initial_growth and paid_regions.any(func(x):return float(x)>0.),"funded boosted clean units earn actual growth")
	ck(g.strength!=initial_strength and g.economy.balance==initial_cash,"strength survives empty reserve; no cash or repeated charge")
	ck(g.nutrition.kcal<fuel if fuel>0. else g.nutrition.kcal==0.,"actual energy charged only up to reserve")
	var durable:Dictionary=g.save_store.read_slot(0)
	var saved_kcal:float=float(durable.get("nutrition",{}).get("kcal",-1.))
	var delta:=absf(saved_kcal-g.nutrition.kcal)
	# The existing serialization contract allows JSON decimal rounding,
	# never a difference in the integer remaining boost units.
	ck(int(durable.get("nutrition",{}).get("remaining",-1))==remaining-2 and delta<1.e-8,"live saved boost count and JSON reserve match, delta="+str(delta))
	print("NUTRITION SAVE ",boost," fuel=",fuel," remaining=",remaining-2," kcal delta=",delta)
	g.free()
func pure_contract()->void:
	ck(Wallet.stock_price("stew")==0 and Wallet.stock_price("snack")==12 and Wallet.stock_price("meal")==18 and Wallet.stock_price("protein")==45 and Wallet.stock_price("spark")==160,"actual existing store prices unchanged")
	ck(N.START_KCAL==2400. and N.MAX_KCAL==6000.,"existing starter/cap unchanged")
	for id in ["protein","spark"]:
		var item:Dictionary=N.ITEMS[id]
		ck(Shop.item_description(id).contains("только") and Shop.item_description(id).contains("без ккал"),"description truth, not unconditional muscle growth")
		ck(Shop.brief(id).begins_with("Сила +"),"visible shelf card says strength rather than unconditional muscle growth")
		for f in [0.,1.0,1.99,2.0,9.0]:
			var n:=N.new();n.restore({"kcal":f});n.consume(id);var start:=n.remaining
			var result:=n.pay_work(1.)
			ck(bool(result.composition_paid)==(f>=2.) and is_equal_approx(float(result.growth),float(item.growth)*N.growth_rate(f) if f>=2. else 0.),"actual fully funded boundary")
			ck(is_equal_approx(float(result.strength),float(item.strength)) and is_equal_approx(float(result.power),float(item.power)) and n.remaining==start-1,"actual boost consumption and strength/power independent of funding")
			var after:=n.status();n.pay_work(0.);ck(n.status()==after,"no unit/no consumption")
			ck(Shop.energy_text(after).contains(str(n.remaining)+" ед."),"truthful remaining count in visible readout")
			if n.kcal<1.5:ck(Shop.energy_text(after).contains("Мышцы: пауза") and Shop.energy_guidance(after).contains("сила и техника"),"depleted explanation")
		for f in [0.,1.,1000.]:training_contract(id,f)
	ck(Shop.fuel_state(1.499)==2 and Shop.fuel_state(1.5)==1 and Shop.fuel_state(2.999)==1 and Shop.fuel_state(3.)==0,"read-only status thresholds do not mislabel partial fuel")
func physical_e(g:G,on:bool)->void:
	var e:=InputEventKey.new();e.physical_keycode=KEY_E;e.keycode=KEY_E;e.pressed=on
	Input.parse_input_event(e);Input.flush_buffered_events();g._physics_process(DT)
func inside(c:Control,container:Control,tag:String)->void:
	ck(container.get_global_rect().grow(2.).encloses(c.get_global_rect()),"actual UI geometry "+tag)
func field(g:G)->void:
	var strip:Control=g.hud_tools.get_meta("editorial_vitals");var labels:Array=strip.get_meta("readouts");var energy:Label=labels[1]
	ck(str(energy.text).begins_with("%d ккал"%roundi(g.nutrition.kcal)) and energy.accessibility_name.to_lower().contains("усилители расходуются"),"actual field readout accessible fuel truth")
	if g.nutrition.kcal<1.5:ck(energy.text.contains("МЫШЦЫ: ПАУЗА"),"visible field depleted state")
	elif g.nutrition.kcal<3.:ck(energy.text.contains("МАЛО"),"visible field low state")
	else:ck(energy.text=="%d ккал"%roundi(g.nutrition.kcal),"unchanged field readout while adequately fueled")
	var width:=energy.get_theme_font("font").get_string_size(energy.text,HORIZONTAL_ALIGNMENT_LEFT,-1,energy.get_theme_font_size("font_size")).x
	ck(width<=energy.size.x+1.,"actual low-fuel text fits HUD cell")
	inside(strip,g.hud_tools,"vitals")
func go()->void:
	if not OS.get_user_data_dir().contains("dvor-nutrition-copy-qa"):quit(2);return
	pure_contract()
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS;root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP;root.content_scale_size=Vector2i(1920,1080);root.content_scale_factor=.85;root.size=Vector2i(800,600)
	seed(42872)
	var g:=G.new();var d:="user://nutrition-copy-ui-%d"%Time.get_ticks_usec();g.save_store=Slots.new(d,d+"/legacy.json");g.slot_index=1;root.add_child(g);await spin(12)
	if not g.session_ready:ck(false,"actual game loaded");quit(1);return
	g.set_process(false);g.set_physics_process(false);g.npc_crowd.set_process(false)
	ck(g.economy.balance==200 and g.nutrition.kcal==2400.,"fresh actual career cash and reserve")
	g.nutrition.kcal=0.0;g.hud_text_index=2;g.apply_hud_text_scale();g.refresh_hud();await spin()
	field(g)
	g.walk_pos=District.SHOP_POINTS.sports;g.athlete.position=g.walk_pos;g.refresh_hud();g.last_e=false;physical_e(g,true);physical_e(g,false);await spin()
	var shop:Shop=g.campus_shop
	ck(shop.visible and shop.store=="sports","physical E opens real sports counter")
	var initial:=g.economy.snapshot();var energy_before:=g.nutrition.status()
	for id in ["protein","spark"]:
		var b:Button=shop.buttons[id];b.grab_focus();shop.inspect(id);await spin()
		ck(b.text.contains(str(Wallet.stock_price(id))+" ₽") and not b.disabled,"actual affordable initial price and action")
		ck(b.tooltip_text.contains("Сначала еда") and shop.focus_note.text.contains("Сначала еда") and shop.focus_note.tooltip_text.contains("без ккал"),"live shop warns about wasting boost if muscle goal at zero fuel")
		ck(shop.energy.text.contains("0 / 6000 ккал") and shop.energy.tooltip_text.contains("Рост мышц приостановлен"),"actual zero reserve and consequence")
		inside(shop.focus_note,shop.shop_frame,"shop explanation");inside(shop.close_button,shop.shop_frame,"close button")
	ck(g.economy.snapshot()==initial and g.nutrition.status()==energy_before,"inspecting advice cannot buy or use any item")
	shop.buttons.spark.pressed.emit();await spin()
	ck(g.economy.balance==40 and g.economy.stock_count("spark")==1 and shop.buttons.protein.disabled and shop.stocks.protein.tooltip_text.contains("5 ₽"),"actual 160-ruble purchase leaves 40; truthful protein shortfall")
	shop.close();await spin();g.toggle_bag();await spin()
	ck(g.bag_open and g.bag_items.spark.visible and g.bag_items.spark.tooltip_text.contains("Сначала еда"),"actual bag consumable tooltip repeats caveat")
	ck(g.bag_summary.text.contains("Мышцы: пауза") and g.bag_summary.tooltip_text.contains("Усилители расходуются и без ккал"),"visible bag and accessible empty readout")
	var strength:=g.strength.duplicate();g.bag_items.spark.pressed.emit();await spin()
	ck(g.economy.balance==40 and g.economy.stock_count("spark")==0 and g.nutrition.remaining==24 and g.strength==strength,"actual manual use, not auto-purchase or free muscle")
	for size in [Vector2i(800,600),Vector2i(1280,720),Vector2i(1920,1080)]:
		root.size=size;await spin()
		for pref in [0,2]:
			g.hud_text_index=pref;g.apply_hud_text_scale()
			for fuel in [0.,1.49,1.5,2.99,3.0,2400.]:
				g.nutrition.kcal=fuel;g.refresh_hud();await spin(2);field(g)
				ck(g.bag_summary.text.contains("24 ед."),"actual active count remains visible in bag")
				inside(g.bag_summary,g.bottom_panel,"bag reserve and boost")
	ck(g.economy.balance==40 and g.nutrition.remaining==24,"UI/resizing never consumes money, food or boost units")
	g.queue_free();await spin();print("NUTRITION COPY RESULT ",checks," checks, ",bad," failures");quit(1 if bad else 0)
