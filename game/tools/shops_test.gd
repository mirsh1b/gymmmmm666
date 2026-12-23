extends SceneTree
# Main menu -> brand-new private career. No existing save or multiplayer service is used.
const Startup=preload("res://startup.gd")
const Slots=preload("res://save_slots.gd")
const Wallet=preload("res://economy.gd")
const Meals=preload("res://sport_nutrition.gd")
const District=preload("res://district_map.gd")
var checks:=0
var failures:=0
func expect(ok:bool,msg:String)->void:
	checks+=1
	if not ok:
		failures+=1
		push_error(msg)
func _initialize()->void:call_deferred("run")
func move_to(g:Node,p:Vector3)->void:
	g.walk_pos=p
	g.athlete.position=p
	g.refresh_hud()
func physical_e(g:Node,press:bool)->void:
	var e:=InputEventKey.new()
	e.physical_keycode=KEY_E
	e.keycode=KEY_E
	e.pressed=press
	Input.parse_input_event(e)
	Input.flush_buffered_events()
	g._physics_process(1.0/60.0)
func run()->void:
	var dir:="user://campus_shop_test_%d_%d"%[OS.get_process_id(),Time.get_ticks_usec()]
	var app:=Startup.new()
	app.store=Slots.new(dir,dir.path_join("legacy.json"))
	root.add_child(app)
	await process_frame
	await app.start_slot(0,"Тренер")
	var g=app.game
	if not is_instance_valid(g) or not g.session_ready:
		push_error("Fresh career never reached the yard")
		quit(1)
		return
	g.set_physics_process(false)
	g.set_process(false)
	var shop=g.campus_shop
	var initial:int=g.economy.balance
	expect(initial==Wallet.START_BALANCE and g.economy.stock_count("drink")==0,"Fresh real wallet and empty bag")
	expect(not shop.enter() and not shop.visible,"No storefront at spawn")
	# The starter budget cannot cover the whole trip. Use the actual, once-only sporting prize API.
	var prize:int=g.economy.award_competition(1,2,1,5.0)
	expect(prize==165 and g.economy.balance==initial+165,"Winning the advanced tournament funds shopping")
	expect(g.economy.award_competition(1,2,1,5.0)==0,"Winning receipt cannot be claimed twice")
	initial+=prize
	var groceries:=Wallet.stock_price("drink")+Wallet.stock_price("meal")+Wallet.stock_price("snack")
	var baseline=g.nutrition_status()
	expect(baseline.kcal==Meals.START_KCAL,"New career starts from the intended energy budget")
	for zone in ["grocery","sports"]:
		var door:Vector3=District.SHOP_DOORS[zone]
		move_to(g,door)
		expect(not shop.enter() and not g.counter_button.visible,"No through-wall/doorway transaction: "+zone)
		move_to(g,District.SHOP_POINTS[zone])
		expect(g.counter_button.visible and g.counter_button.text.ends_with("[E]"),"Counter has physical interaction prompt")
		physical_e(g,true)
		expect(shop.visible and shop.store==zone and g.modal_ui_open(),"E opens "+zone)
		physical_e(g,false)
		if not shop.visible:break
		if zone=="grocery":
			expect(shop.buttons.drink.visible and shop.buttons.meal.visible and shop.buttons.snack.visible and not shop.buttons.spark.visible and not shop.buttons.protein.visible,"Grocery contains only food")
			shop.buttons.stew.pressed.emit()
			shop.buy("stew")
			expect(g.economy.stock_count("stew")==1 and g.economy.stew_claimed and shop.buttons.stew.disabled and g.nutrition_status()==baseline,"One optional free starter portion, not automatically eaten")
			shop.buy("spark")
			expect(g.economy.balance==initial,"Wrong-shop purchase does not spend")
			shop.buttons.drink.pressed.emit()
			shop.buttons.meal.pressed.emit()
			shop.buttons.snack.pressed.emit()
			expect(g.nutrition_status()==baseline and g.economy.stock_count("snack")==1,"Buying food does not silently consume it")
			expect(g.economy.balance==initial-groceries and g.economy.stock_count("drink")==1 and g.economy.stock_count("meal")==1,"Visible product buttons debit once and fill bag")
			expect(app.store.read_slot(0).economy.stock.meal==1,"Receipt and stock written to fresh slot")
			var invalid:int=g.slot_index
			g.slot_index=-1
			shop.buttons.meal.pressed.emit()
			g.slot_index=invalid
			expect(g.economy.balance==initial-groceries and g.economy.stock_count("meal")==1,"Failed save rolls back both charge and stock")
			move_to(g,Vector3.ZERO)
			shop.buy("meal")
			expect(g.economy.balance==initial-groceries,"Stale open card has no authority away from counter")
			g._physics_process(1.0/60.0)
			expect(not shop.visible,"Walking out closes stale store")
		else:
			expect(shop.buttons.spark.visible and shop.buttons.protein.visible and shop.buttons["1:1"].visible and not shop.buttons.meal.visible and not shop.buttons.snack.visible,"Sports separates goods and game consumable")
			var prev:int=g.economy.balance
			var initial_strength=g.strength.duplicate()
			shop.buttons["1:1"].pressed.emit()
			shop.buy("1:1")
			expect(g.economy.balance==prev-Wallet.PRICES["1:1"] and g.economy.owned.has("1:1") and shop.buttons["1:1"].disabled,"One gear purchase; duplicate rejected")
			shop.buttons.spark.pressed.emit()
			shop.buttons.protein.pressed.emit()
			shop.buttons.massage.pressed.emit()
			expect(g.economy.stock_count("spark")==1 and g.economy.stock_count("massage")==1 and g.economy.stock_count("protein")==1 and g.economy.balance==prev-Wallet.PRICES["1:1"]-Wallet.stock_price("spark")-Wallet.stock_price("massage")-Wallet.stock_price("protein"),"Sports stock and old recovery price")
			var saved:int=g.economy.balance
			shop.buy("spark")
			expect(saved<Wallet.stock_price("spark") and g.economy.balance==saved and g.economy.stock_count("spark")==1,"A second expensive game item is unaffordable after other purchases")
			physical_e(g,true)
			expect(not shop.visible and not g.mounted,"E closes without mounting or reopening")
			physical_e(g,false)
			move_to(g,preload("res://station_layout.gd").FLOOR_POINTS[1])
			g.grip_fatigue=50.0
			g.power_fatigue=50.0
			g.buy_recovery("drink")
			expect(g.grip_fatigue==25.0 and g.power_fatigue==25.0 and g.economy.balance==saved and g.economy.stock_count("drink")==0,"Paid water has old effect and no second debit")
			g.buy_recovery("drink")
			expect(g.grip_fatigue==25.0,"Empty backpack cannot supply infinite recovery")
			g.toggle_bag()
			g.bag_items["snack"].pressed.emit()
			g.bag_items["meal"].pressed.emit()
			expect(g.nutrition_status().kcal==Meals.START_KCAL+1500 and g.economy.stock_count("snack")==0 and g.economy.stock_count("meal")==0,"Purchased food enters the 6000 kcal bank only when used via backpack")
			g.bag_items["stew"].pressed.emit()
			expect(g.nutrition_status().kcal==Meals.START_KCAL+2100 and g.nutrition_status().stew_kcal==600 and not g.economy.purchase_stock("stew","Повтор"),"Use adds 600 kcal; no repeat starter claims after eating")
			g.bag_items["spark"].pressed.emit()
			expect(g.nutrition_status().boost_id=="spark" and g.nutrition_status().remaining==24 and g.strength==initial_strength,"The active fictional boost claims 24 future clean units, not free stats")
			g.bag_items["protein"].pressed.emit()
			expect(g.economy.stock_count("protein")==1 and g.nutrition_status().boost_id=="spark","Second paid boost stays in inventory without stacking")
			expect(g.economy.balance==saved,"Backpack use never charges a second time")
			var before=g.nutrition_status()
			g.recover_step(20.0)
			expect(g.nutrition_status()==before,"Rest or time spent browsing cannot drain calories or consume a boost")
			g.toggle_bag()
			g.start_floor()
			expect(g.mounted and g.exercise==1,"Fresh athlete can still do a real floor workout after buying food")
			for frame in range(90):g._physics_process(1.0/60)
			g.effort_touch=true
			for frame in range(420):
				g._physics_process(1.0/60)
				if g.reached_top or g.failed:break
			g.effort_touch=false
			for frame in range(240):
				g._physics_process(1.0/60)
				if g.reps>0 or g.failed:break
			expect(g.reps==1 and g.nutrition_status().remaining==23 and g.nutrition_status().kcal<before.kcal,"Only the completed real rep spends energy and one boost charge")
			g.finish_set()
			expect(g.economy.balance==saved,"Ordinary on-screen training does not pay money")
			var persisted=app.store.read_slot(0).economy
			expect(int(persisted.balance)==saved and int(persisted.stock.get("spark",-1))==0 and bool(persisted.owned.get("1:1",false)),"Fresh slot persists owned gear, current balance and used stock")
	print("CAMPUS_SHOPS: %d checks, %d failures"%[checks,failures])
	app.queue_free()
	await process_frame
	quit(1 if failures else 0)
