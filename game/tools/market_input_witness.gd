extends SceneTree
# Real keyboard Tab, joypad D-pad and mouse-wheel events through the game viewport. No purchases.
const Start=preload("res://startup.gd")
const Slots=preload("res://save_slots.gd")
const Map=preload("res://district_map.gd")
var g:Node;var fail:=0
func _initialize()->void:call_deferred("go")
func settle(n:=4)->void:
	for i in n:await process_frame
func check(ok:bool,s:String)->void:
	if not ok:fail+=1;printerr("FAIL "+s)
func tab()->void:
	for p in [true,false]:
		var e:=InputEventKey.new();e.physical_keycode=KEY_TAB;e.keycode=KEY_TAB;e.pressed=p;Input.parse_input_event(e);Input.flush_buffered_events();await settle(1)
func down()->void:
	for p in [true,false]:
		var e:=InputEventJoypadButton.new();e.device=0;e.button_index=JOY_BUTTON_DPAD_DOWN;e.pressed=p;Input.parse_input_event(e);Input.flush_buffered_events();await settle(1)
func focused(n:Control)->String:
	var obj:=root.gui_get_focus_owner()
	if not is_instance_valid(obj):return "-"
	return str(n.get_path_to(obj)) if n.is_ancestor_of(obj) else "outside:"+str(obj.get_path())
func go()->void:
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS;root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP;root.content_scale_size=Vector2i(1920,1080);root.content_scale_factor=.85;root.size=Vector2i(800,600)
	seed(42872);var a:=Start.new();var d:="user://shop-controls-%d"%Time.get_ticks_usec();a.store=Slots.new(d,d+"/unused.json");root.add_child(a);await settle();await a.start_slot(0,"Мария");g=a.game
	g.set_process(false);g.set_physics_process(false);g.hud_text_index=2;g.apply_hud_text_scale();g.walk_pos=Map.SHOP_POINTS.sports;g.athlete.position=g.walk_pos
	check(g.campus_shop.enter(),"real sports shop");await settle(8);var s=g.campus_shop;var sc:ScrollContainer=s.purchase_list.get_parent();var original:int=g.economy.balance
	s.chips[0].grab_focus();var tabs:Array=[focused(s)]
	for i in 12:await tab();tabs.append(focused(s))
	var uniq:Dictionary={};for x in tabs:uniq[x]=1
	check(uniq.size()>=4 and not tabs.has("-"),"Tab reaches four different real shop controls")
	s.chips[0].grab_focus();var pad:Array=[focused(s)]
	for i in 6:await down();pad.append(focused(s))
	uniq.clear();for x in pad:uniq[x]=1
	check(uniq.size()>=3 and not pad.has("-"),"D-pad reaches at least three controls")
	sc.scroll_vertical=0;await settle();var pt:=sc.get_global_rect().get_center()
	var motion:=InputEventMouseMotion.new();motion.position=pt;motion.global_position=pt;root.push_input(motion,true)
	for j in 3:
		for p in [true,false]:
			var e:=InputEventMouseButton.new();e.position=pt;e.global_position=pt;e.button_index=MOUSE_BUTTON_WHEEL_DOWN;e.factor=1.;e.pressed=p;root.push_input(e,true)
		await settle(2)
	var wheel_amount:=sc.scroll_vertical
	check(wheel_amount>0,"wheel scrolls over real catalogue")
	s.search_box.grab_focus();await settle()
	var letter:=InputEventKey.new();letter.keycode=KEY_E;letter.physical_keycode=KEY_E;letter.unicode=1091;letter.pressed=true
	Input.parse_input_event(letter);Input.flush_buffered_events();await settle()
	check(s.visible and s.search_box.text=="у","physical E enters Cyrillic У instead of leaving")
	s.search_box.clear();s.select_shelf(0);s.close_button.grab_focus();await settle()
	var cancel:=InputEventJoypadButton.new();cancel.device=0;cancel.button_index=JOY_BUTTON_B;cancel.pressed=true;Input.parse_input_event(cancel);Input.flush_buffered_events();await settle()
	check(not s.visible,"controller B leaves actual counter")
	check(g.economy.balance==original,"navigation did not buy anything")
	print("SHOP INPUT actual Tab=",tabs," actual DPad=",pad," wheel_px=",wheel_amount," failures=",fail);s.close();a.queue_free();await settle();quit(1 if fail else 0)
