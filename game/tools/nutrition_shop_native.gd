extends SceneTree
## Actual game HUD before and after the editorial change; no fabricated state.
const Game=preload("res://game.gd")
const Slots=preload("res://save_slots.gd")
const Map=preload("res://district_map.gd")
var game:Node
var checks:=0;var bad:=0;var states:Array=[];var captures:Array=[]
var side:=OS.get_environment("FOOD_SIDE")
var output:=OS.get_environment("FOOD_OUT")
var native:=OS.get_environment("FOOD_NATIVE")=="1"
var native_size:=Vector2i(int(OS.get_environment("FOOD_WIDTH")),int(OS.get_environment("FOOD_HEIGHT")))
var ledger:Array=[]
func _initialize():call_deferred("go")
func ck(x:bool,m:String):
 checks+=1
 if not x:bad+=1;printerr("FAIL ",m)
func frames(n:=8):
 for i in n:await process_frame
func spin(n:=8):await frames(n)
func key(k:Key,on:bool):
 var e:=InputEventKey.new();e.physical_keycode=k;e.keycode=k;e.pressed=on;Input.parse_input_event(e);Input.flush_buffered_events()
func tap(k:Key):key(k,true);key(k,false)
func step(n:int):
 for i in n:game._physics_process(1./60.)
func click(c:Control):
 var p:=c.get_parent()
 while p!=null:
  if p is ScrollContainer:p.ensure_control_visible(c)
  p=p.get_parent()
 await frames();var pos:=c.get_global_rect().get_center();var m:=InputEventMouseMotion.new();m.position=pos;m.global_position=pos;root.push_input(m,true);await frames(1)
 var hovered:=root.gui_get_hovered_control();ck(hovered==c or (hovered!=null and c.is_ancestor_of(hovered)),"real mouse reached "+str(c.name))
 for on in [true,false]:
  var x:=InputEventMouseButton.new();x.button_index=MOUSE_BUTTON_LEFT;x.position=pos;x.global_position=pos;x.pressed=on;x.button_mask=MOUSE_BUTTON_MASK_LEFT if on else 0;root.push_input(x,true)
 await frames()
func capture(page:String):
 if not native:return
 await spin(12);root.grab_focus();await spin(4);RenderingServer.force_draw(true,1./60.);await spin(3);RenderingServer.force_draw(true,1./60.)
 var client:=Rect2i(DisplayServer.window_get_position(),DisplayServer.window_get_size())
 var si:=DisplayServer.window_get_current_screen();var screen:=Rect2i(DisplayServer.screen_get_position(si),DisplayServer.screen_get_size(si))
 ck(screen.encloses(client) and DisplayServer.window_is_focused(),"actual focused client in Windows screen")
 var im:=root.get_texture().get_image();var source:="exact root framebuffer"
 if im==null or im.is_empty() or im.get_size()!=client.size:im=DisplayServer.screen_get_image_rect(client);source="actual focused Windows client pixels"
 if im==null or im.is_empty() or im.get_size()!=client.size:ck(false,"exact actual raster unavailable");return
 var low:=1.;var high:=0.
 for x in range(3,im.get_width(),19):
  for y in range(3,im.get_height(),19):
   var lum:=im.get_pixel(x,y).get_luminance();low=minf(low,lum);high=maxf(high,lum)
 ck(high-low>.3,"nonblank original raster")
 var name:="%s-%s-%dx%d.png"%[side,page,client.size.x,client.size.y];var path:=output.path_join(name)
 ck(im.save_png(path)==OK,"unaltered native raster "+name)
 captures.append({"page":page,"file":name,"source":source,"width":im.get_width(),"height":im.get_height(),"window":[client.size.x,client.size.y],"sha256":FileAccess.get_sha256(path),"renderer":RenderingServer.get_current_rendering_method(),"driver":RenderingServer.get_current_rendering_driver_name(),"adapter":RenderingServer.get_video_adapter_name(),"os":OS.get_name()})
 print("NATIVE FOOD ORIGINAL ",name," ",source)
func go():
 if side not in ["before","after"] or output.is_empty() or not OS.get_user_data_dir().contains("dvor-editorial-food-qa"):quit(2);return
 if native and (OS.get_name()!="Windows" or OS.get_environment("GITHUB_ACTIONS")!="true" or DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus" or RenderingServer.get_current_rendering_driver_name()!="d3d12"):quit(3);return
 root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS;root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP;root.content_scale_size=Vector2i(1920,1080);root.content_scale_factor=.85;root.size=Vector2i(1280,720)
 if native:
  if native_size not in [Vector2i(800,600),Vector2i(960,540)]:quit(4);return
  root.mode=Window.MODE_WINDOWED;root.borderless=true;await frames(3);root.size=native_size;root.position=DisplayServer.screen_get_position(DisplayServer.window_get_current_screen());root.grab_focus();await frames();ck(root.size==native_size,"actual requested client size")
 seed(42872);game=Game.new();var d:="user://editorial-food-%d"%Time.get_ticks_usec();game.save_store=Slots.new(d,d+"/legacy.json");game.slot_index=1;root.add_child(game);await frames();game.set_process(false);game.set_physics_process(false);game.npc_crowd.set_process(false)

 var actual_size:=native_size if native else Vector2i(int(OS.get_environment("FOOD_WIDTH")),int(OS.get_environment("FOOD_HEIGHT")))
 if not native:root.size=actual_size
 game.hud_text_index=2;game.apply_hud_text_scale();game.refresh_hud();await frames()
 await open_shop("grocery");var sh:Control=game.campus_shop
 await measure("start");await capture("start")
 if side=="after":
  var old:Dictionary=game.economy.snapshot();var prior:Dictionary=game.nutrition_status()
  await click(sh.food_guide_button);ck(sh.food_guide.visible and not sh.market_body.visible,"real guide replaces catalogue")
  ck(sh.food_guide.scroll_vertical==0 and sh.food_guidance.get_visible_line_count()==sh.food_guidance.get_line_count(),"guide readable, starts at top")
  ck(sh.food_guidance.text.contains("1,5–3") and not sh.food_guidance.text.contains("Сушка") if not prior.has("fat_mode") else sh.food_guidance.text.contains("Сушка"),"only verified rules advertised")
  await capture("guide")
  await click(sh.food_rules_jump);ck(sh.food_guide.get_global_rect().grow(2.).intersects(sh.food_guidance.get_global_rect()) and sh.food_guide.scroll_vertical>0,"real rules jump reaches explanation")
  await capture("rules")
  await click(sh.food_compare_jump);ck(sh.food_guide.scroll_vertical==0,"real comparison jump returns paid cards")
  await click(sh.food_guide_button);ck(sh.market_body.visible and game.economy.snapshot()==old and game.nutrition_status()==prior,"guide browsing never mutates wallet or fuel")
 await click(sh.buttons.snack);ck(game.economy.balance==188 and game.economy.stock_count("snack")==1 and game.nutrition.kcal==2400,"real snack purchase, not auto consumption")
 await click(sh.buttons.meal);ck(game.economy.balance==170 and game.economy.stock_count("meal")==1 and game.nutrition.kcal==2400,"real meal purchase, not auto consumption")
 await measure("purchased");await capture("purchased")
 var saved:Dictionary=game.save_store.read_slot(1);ck(int(saved.economy.balance)==170 and int(saved.economy.stock.snack)==1 and int(saved.economy.stock.meal)==1,"actual persisted wallet and stock")
 await click(sh.close_button);game.toggle_bag();await frames()
 await click(game.bag_items.snack);await click(game.bag_items.meal);ck(game.nutrition.kcal==3900 and game.economy.stock_count("meal")==0 and game.economy.stock_count("snack")==0,"actual backpack food consumption, no charge")
 game.toggle_bag();await frames();await open_shop("sports");await click(sh.chips[1]);await click(sh.buttons.protein);ck(game.economy.balance==125 and game.economy.stock_count("protein")==1,"real existing protein sale")
 await click(sh.close_button);game.toggle_bag();await frames();await click(game.bag_items.protein);game.toggle_bag();await frames()
 ck(game.nutrition.boost_id=="protein" and game.nutrition.remaining==16,"actual active game boost")
 var saved_fed:Dictionary=game.save_store.read_slot(1);ck(int(saved_fed.economy.balance)==125 and int(saved_fed.economy.stock.snack)==0 and int(saved_fed.economy.stock.meal)==0 and int(saved_fed.economy.stock.protein)==0 and float(saved_fed.nutrition.kcal)==3900 and int(saved_fed.nutrition.remaining)==16,"actual persisted consumption and boost")
 await open_shop("grocery");await measure("fed");await capture("fed");await click(sh.close_button)
 ledger.append({"wallet":game.economy.balance,"stock":game.economy.stock.duplicate(),"nutrition":game.nutrition.status(),"transactions":game.economy.transactions.size(),"mass":game.body_mass()})
 var f:=FileAccess.open(output.path_join(side+"-input.json"),FileAccess.WRITE);f.store_string(JSON.stringify({"side":side,"checks":checks,"bad":bad,"images":captures,"states":states,"ledger":ledger,"engine":Engine.get_version_info().string},"\t"));f.close()
 game.queue_free();await frames();print("EDITORIAL FOOD INPUT ",side," ",checks," checks, ",bad," failures");quit(1 if bad else 0)

func open_shop(place:String):
 game.walk_pos=Map.SHOP_POINTS[place];game.athlete.position=game.walk_pos;game.refresh_hud();key(KEY_E,true);step(1);key(KEY_E,false);await frames()
 ck(game.campus_shop.visible and game.campus_shop.store==place,"physical E enters real "+place+" shop")
func measure(stage:String):
 var sh:Control=game.campus_shop;sh.scroll.scroll_vertical=0;sh.close_button.grab_focus();await frames()
 var px:=root.get_stretch_transform().get_scale().y;var bounds:Rect2=sh.shop_frame.get_global_rect();var view:Rect2=sh.scroll.get_global_rect()
 ck(Rect2(Vector2.ZERO,root.get_visible_rect().size).grow(2.).encloses(bounds),"shop inside actual viewport "+str(bounds))
 ck(bounds.grow(2.).encloses(sh.wallet.get_global_rect()) and bounds.grow(2.).encloses(sh.close_button.get_global_rect()),"wallet and close visible")
 ck(sh.scroll.size.y*px>=130,"usable product viewport "+str(sh.scroll.size.y*px))
 if side=="before":ck(view.grow(2.).encloses(sh.buttons.drink.get_global_rect()),"baseline first purchase visible")
 if side=="after":
  ck(bounds.grow(2.).encloses(sh.food_summary.get_global_rect()) and not sh.food_summary.get_global_rect().grow(-1.).intersects(view.grow(-1.)),"actual summary separate from catalogue")
  for l:Label in [sh.energy,sh.food_mode,sh.food_boost]:
   ck(l.is_visible_in_tree() and bounds.grow(2.).encloses(l.get_global_rect()) and l.get_visible_line_count()==l.get_line_count() and l.get_theme_font_size("font_size")*px>=16.,"visible, legible actual metric "+l.text+" rect "+str(l.get_global_rect()))
  for id in sh.food_comparison:
   var l:Label=sh.food_comparison[id];var r:Rect2=sh.product_rows[id].get_global_rect()
   ck(l.get_visible_line_count()==l.get_line_count() and r.grow(2.).encloses(l.get_global_rect()) and l.get_theme_font_size("font_size")*px>=14.,"actual product comparison "+id+" "+l.text)
   ck(r.position.x>=view.position.x-2. and r.end.x<=view.end.x+2.,"card fits horizontally "+id)
  var visible_buys:=0;var visible_cards:=0
  for id in sh.food_order():
   var b:Button=sh.buttons[id];var r:Rect2=sh.product_rows[id].get_global_rect()
   var stock:Label=sh.stocks[id];var stock_width:=stock.get_theme_font("font").get_string_size(stock.text,HORIZONTAL_ALIGNMENT_LEFT,-1,stock.get_theme_font_size("font_size")).x
   ck(stock.text=="%d шт."%game.economy.stock_count(id) and stock.size.x+1.>=stock_width and r.grow(2.).encloses(stock.get_global_rect()),"visible measured actual stock "+id+" "+stock.text+" "+str(stock.get_global_rect()))
   var fully:=view.grow(2.).encloses(b.get_global_rect());visible_buys+=int(fully);visible_cards+=int(view.grow(2.).encloses(r))
   var text_width:=b.get_theme_font("font").get_string_size(b.text,HORIZONTAL_ALIGNMENT_LEFT,-1,b.get_theme_font_size("font_size")).x+b.get_theme_stylebox("normal").get_minimum_size().x
   ck(b.size.x+1.>=text_width and b.get_theme_font_size("font_size")*px>=17.,"actual readable action label "+id)
   print("FOOD CARD ",stage," ",id," card_px ",r.size*px," action ",b.get_global_rect()," view ",view," fully ",fully)
  ck(sh.product_rows.snack.get_index()<sh.product_rows.drink.get_index() and sh.product_rows.meal.get_index()<sh.product_rows.drink.get_index(),"paid options prioritized")
  ck(view.grow(2.).encloses(sh.buttons.snack.get_global_rect()) and view.grow(2.).encloses(sh.buttons.meal.get_global_rect()),"both important paid actions visible at start and after purchase")
  if root.size.x>=960 or visible_cards==4:ck(visible_buys==4 and visible_cards==4,"all four complete cards and actions fully visible including receipt")
  else:
   ck(sh.food_scroll_button.is_visible_in_tree() and bounds.grow(2.).encloses(sh.food_scroll_button.get_global_rect()),"explicit pinned alternate-row action if compact scroll needed")
   await click(sh.food_scroll_button);ck(view.grow(2.).encloses(sh.buttons.drink.get_global_rect()) and view.grow(2.).encloses(sh.buttons.stew.get_global_rect()),"actual click reveals all alternate purchases")
   await click(sh.food_scroll_button);ck(sh.scroll.scroll_vertical==0,"actual click returns paid products")
  if stage=="purchased":ck(sh.note.is_visible_in_tree() and sh.note.text.contains("Обед") and bounds.grow(2.).encloses(sh.note.get_global_rect()) and sh.note.get_visible_line_count()==sh.note.get_line_count(),"real purchase receipt preserved inside window")
  ck(sh.food_comparison.snack.text.contains("42") and sh.food_comparison.meal.text.contains("56"),"nominal calorie value from true catalogue")
  ck(sh.food_boost.text.contains("16") if stage=="fed" else sh.food_boost.text=="Нет","exact current effect")
 states.append({"stage":stage,"wallet":game.economy.balance,"stock":game.economy.stock.duplicate(),"nutrition":game.nutrition.status(),"mass":game.body_mass()})
 print("FOOD LAYOUT ",stage," ",root.size," ",view.size*px," ",states[-1])
