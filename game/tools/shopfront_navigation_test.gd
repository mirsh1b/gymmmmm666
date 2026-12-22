extends SceneTree
# Concrete UI coverage: materials and funds come from the normal fresh-slot
# catalogue. The full economy transaction/rollback suite remains separate.
const Game=preload("res://game.gd")
const Slots=preload("res://save_slots.gd")
const Map=preload("res://district_map.gd")
var checks:=0
var bad:=0
func check(ok:bool,what:String)->void:
	checks+=1
	if not ok:bad+=1;push_error(what)
func step(n:int=3)->void:
	for tick in n:await process_frame
func _initialize()->void:call_deferred("run")
func run()->void:
	var g:=Game.new();var d:="user://shop_front_%d"%Time.get_ticks_usec()
	g.save_store=Slots.new(d,d.path_join("unused.json"));g.slot_index=1;root.add_child(g);await step()
	g.set_physics_process(false)
	var shop:=g.campus_shop
	check(not g.bag_summary.visible,"World HUD has no persistent hunger meter")
	g.athlete.position=Map.SHOP_POINTS["grocery"];check(shop.enter(),"Enter real grocery")
	for dim in [Vector2i(800,600),Vector2i(1280,720),Vector2i(1920,1080)]:
		root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS;root.content_scale_size=Vector2i(1920,1080);root.content_scale_factor=.85;root.size=dim
		await step(5)
		var pixels:=root.get_stretch_transform().get_scale().y
		check(shop.wallet.get_line_count()==1 and shop.wallet.size.y*pixels<65,"Wallet uses a single horizontal line at "+str(dim))
		var scroll:ScrollContainer=shop.purchase_list.get_parent()
		check(scroll.size.y*pixels>150 and scroll.get_global_rect().grow(1).encloses(shop.buttons.drink.get_global_rect()),"First product and price are actually inside the usable shelf at "+str(dim))
		check(shop.shop_frame.size.x*pixels>=570,"Readable shelf width in "+str(dim))
		check(shop.close_button.size.y*pixels>=34 and shop.shop_frame.get_global_rect().grow(1).encloses(shop.close_button.get_global_rect()),"Readable close action in "+str(dim))
	check(shop.energy.text.contains("2400 / 6000") and shop.product_copy.snack.text.contains("500"),"Actual reserve and food effect shown at counter")
	check(shop.buttons.snack.text.contains("12") and not shop.buttons.protein.visible,"Snack has its exact catalogue price and right store")
	shop.buttons.snack.pressed.emit();shop.close();g.refresh_hud()
	check(not g.bag_summary.visible and not g.recovery_actions.visible,"Buying does not turn the HUD into a hunger display")
	g.toggle_bag();check(g.bag_summary.visible and g.bag_items.snack.visible,"Owned snack accessible on request")
	g.bag_items.snack.pressed.emit();check(g.bag_summary.text.contains("2900 / 6000") and not g.bag_items.snack.visible,"Using owned food updates actual reserve, no phantom stock")
	g.toggle_bag();g.athlete.position=Map.SHOP_POINTS["sports"];check(shop.enter(),"Enter real sports shop")
	var wallet:=g.economy.balance;shop.select_shelf(2)
	check(shop.buttons["1:1"].visible and not shop.buttons.spark.visible and g.economy.balance==wallet,"Browsing equipment doesn't spend")
	shop.select_shelf(1)
	check(shop.buttons.protein.visible and not shop.buttons["1:1"].visible and shop.product_copy.protein.text.contains("16") and shop.product_copy.spark.text.contains("24"),"Supply filter shows meaningful real effect durations")
	shop.buttons.protein.pressed.emit();shop.close();g.toggle_bag()
	g.bag_items.protein.pressed.emit();check(g.bag_summary.text.contains("16") and g.nutrition_status().boost_id=="protein","Backpack reflects actual active boost")
	g.toggle_bag();check(not g.bag_summary.visible,"Effect isn't pinned on the world HUD")
	g.queue_free();await create_timer(.2).timeout;print("Shopfront and backpack: ",checks," checks, ",bad," failures");quit(int(bad>0))
