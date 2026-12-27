extends SceneTree
const Start=preload("res://startup.gd")
const Slots=preload("res://save_slots.gd")
const Map=preload("res://district_map.gd")
const PC=preload("res://pc_desktop.gd")
var game:Node;var checks:=0;var bad:=0;var results:Array=[]
var side:=OS.get_environment("BAG_SIDE");var output:=OS.get_environment("BAG_OUT")
var native:=OS.get_environment("BAG_NATIVE")=="1";var captures:Array=[]
func _initialize():call_deferred("go")
func spin(n:=5):
 for i in n:await process_frame
func ck(ok:bool,msg:String):
 checks+=1;if not ok:bad+=1;printerr("FAIL ",msg)
func key(k:Key,on:bool):
 var e:=InputEventKey.new();e.physical_keycode=k;e.keycode=k;e.pressed=on;Input.parse_input_event(e);Input.flush_buffered_events()
func press(k:Key):
 key(k,true);await spin(1);key(k,false);await spin()
func pad(k:JoyButton):
 for down in [true,false]:
  var ev:=InputEventJoypadButton.new();ev.device=0;ev.button_index=k;ev.pressed=down;ev.pressure=1. if down else 0.;Input.parse_input_event(ev);Input.flush_buffered_events();await spin(1)
 await spin()
func click(c:Control):
 await spin();var pos:=c.get_global_rect().get_center();var m:=InputEventMouseMotion.new();m.position=pos;m.global_position=pos;root.push_input(m,true);await spin(2)
 var hovered:=root.gui_get_hovered_control();ck(hovered==c or (hovered!=null and c.is_ancestor_of(hovered)),"real hover "+str(c.name))
 for down in [true,false]:
  var e:=InputEventMouseButton.new();e.position=pos;e.global_position=pos;e.button_index=MOUSE_BUTTON_LEFT;e.pressed=down;e.button_mask=MOUSE_BUTTON_MASK_LEFT if down else 0;root.push_input(e,true)
 await spin()
func shop(zone:String,ids:Array):
 game.walk_pos=Map.SHOP_POINTS[zone];game.athlete.position=game.walk_pos;game.refresh_hud();key(KEY_E,true);game._physics_process(1./60.);key(KEY_E,false);await spin(8)
 var sh:Control=game.campus_shop;ck(sh.visible and sh.store==zone,"actual physical E counter "+zone)
 for id:String in ids:
  var b:Button=sh.buttons[id];var amount:int=game.economy.stock_count(id);var cash:int=game.economy.balance
  sh.scroll.ensure_control_visible(b);await spin();await click(b);ck(game.economy.stock_count(id)==amount+1 and game.economy.balance==cash-game.Economy.stock_price(id),"actual paid/free purchase "+id)
 await click(sh.close_button);ck(not sh.visible,"actual counter exit")
func fit_label(v:Label)->bool:
 var w:=v.get_theme_font("font").get_string_size(v.text,HORIZONTAL_ALIGNMENT_LEFT,-1,v.get_theme_font_size("font_size")).x
 return (v.autowrap_mode!=TextServer.AUTOWRAP_OFF and v.get_line_count()==v.get_visible_line_count()) or v.size.x+1>=w
func fit_button(v:Button)->bool:
 var w:=v.get_theme_font("font").get_string_size(v.text,HORIZONTAL_ALIGNMENT_LEFT,-1,v.get_theme_font_size("font_size")).x+v.get_theme_stylebox("normal").get_minimum_size().x
 if v.icon!=null:
  var mw:=v.get_theme_constant("icon_max_width");w+=minf(v.icon.get_width(),mw) if mw>0 else v.icon.get_width();w+=v.get_theme_constant("h_separation")
 return v.size.x+1>=w
func inspect_bag(mode:String):
 var px:=root.get_stretch_transform().get_scale().y;var outer:Rect2=game.bottom_panel.get_global_rect();var hud:Rect2=game.hud_root.get_global_rect();var summary:Label=game.bag_summary;var nav:Control=game.bag_button.get_parent();var found:=0;var icons:=0;var rows:Dictionary={};var total:=0;var typed:=999.;var min_button:=999.;var atlas_regions:Dictionary={};var nav_icons:=0
 ck(game.bag_open and summary.visible and fit_label(summary) and outer.grow(2).encloses(summary.get_global_rect()),"actual reserve/boost visible "+mode)
 ck(hud.grow(2).encloses(outer),"entire actual backpack stays within viewport "+mode+" "+str(root.size))
 for id in game.bag_items:
  var b:Button=game.bag_items[id];var n:int=game.economy.stock_count(id);total+=n
  ck(b.visible==(n>0),"only actual stock shown "+id)
  if n<=0:continue
  found+=1;rows[roundi(b.get_global_rect().position.y*px)]=true;typed=minf(typed,b.get_theme_font_size("font_size")*px);min_button=minf(min_button,b.size.y*px)
  ck(b.text.contains("×%d"%n) and b.disabled==not game.can_buy_recovery(id),"real quantity and availability "+id)
  ck(fit_button(b) and outer.grow(2).encloses(b.get_global_rect()) and not nav.get_global_rect().grow(-1).intersects(b.get_global_rect().grow(-1)),"visible full item target "+id+" "+mode)
  if b.icon!=null:
   icons+=1;var tex:=b.icon as AtlasTexture;ck(tex!=null and tex.atlas==game.CampusShop.ART and not atlas_regions.has(tex.region.position),"real distinct shop atlas image "+id);atlas_regions[tex.region.position]=true
 for b:Button in nav.get_children():
  ck(b.focus_mode==Control.FOCUS_ALL and fit_button(b) and outer.grow(2).encloses(b.get_global_rect()),"full actual navigation "+b.text)
  if b.icon!=null:nav_icons+=1
 if side=="after":
  var head:PanelContainer=summary.get_meta("premium_bag_head");var row:=head.get_child(0) as HBoxContainer;var caption:Label=row.get_node("BagCount");var mark:TextureRect=row.get_node("BagMark");var meter:ProgressBar=row.get_node("BagEnergy")
  ck(head.visible and mark.texture!=null and caption.text=="РЮКЗАК · %d"%total and icons==found,"real inventory count and art")
  ck(absf(meter.value-game.nutrition.kcal)<.01 and meter.max_value==6000,"real exact energy meter")
  ck(head.get_global_rect().grow(2).encloses(summary.get_global_rect()) and (not caption.visible or fit_label(caption)),"header hierarchy fits")
  ck(nav_icons>0,"actual navigation icon")
 results.append({"mode":mode,"size":[root.size.x,root.size.y],"pref":PC.HUD_TEXT[game.hud_text_index],"height_px":outer.size.y*px,"items":found,"stock":total,"rows":rows.size(),"summary_font_px":summary.get_theme_font_size("font_size")*px,"item_font_px":typed if found>0 else 0.,"button_min_px":min_button if found>0 else 0.,"art":icons,"nav_icons":nav_icons,"summary":summary.text})
 print("BAG MATRIX ",side," ",results[-1])
func capture(page:String):
 if not native:return
 await spin(8);root.grab_focus();await spin(4);RenderingServer.force_draw(true,1./60.);await spin(3);RenderingServer.force_draw(true,1./60.)
 var client:=Rect2i(DisplayServer.window_get_position(),DisplayServer.window_get_size());var si:=DisplayServer.window_get_current_screen();var screen:=Rect2i(DisplayServer.screen_get_position(si),DisplayServer.screen_get_size(si));var im:=root.get_texture().get_image();var source:="exact root framebuffer"
 if not screen.encloses(client) or not DisplayServer.window_is_focused():ck(false,"actual focused client outside screen");return
 if im==null or im.is_empty() or im.get_size()!=client.size:im=DisplayServer.screen_get_image_rect(client);source="actual focused Windows client pixels"
 if im==null or im.is_empty() or im.get_size()!=client.size:ck(false,"exact actual raster unavailable");return
 var low:=1.;var high:=0.;for x in range(3,im.get_width(),19):
  for y in range(3,im.get_height(),19):
   var lum:=im.get_pixel(x,y).get_luminance();low=minf(low,lum);high=maxf(high,lum)
 if high-low<.22:ck(false,"nonblank original raster");return
 var name:="%s-%s-%dx%d-130.png"%[side,page,client.size.x,client.size.y];var path:=output.path_join(name);ck(im.save_png(path)==OK,"unaltered native raster "+name)
 captures.append({"page":page,"file":name,"source":source,"width":im.get_width(),"height":im.get_height(),"window":[client.size.x,client.size.y],"sha256":FileAccess.get_sha256(path),"renderer":RenderingServer.get_current_rendering_method(),"driver":RenderingServer.get_current_rendering_driver_name(),"adapter":RenderingServer.get_video_adapter_name(),"os":OS.get_name()});print("NATIVE ORIGINAL ",name," ",source)
func matrix(mode:String):
 var snap:Dictionary=game.economy.snapshot();var nutrition:Dictionary=game.nutrition.status();var body:Dictionary=game.physique.duplicate(true)
 var sizes:Array=[root.size] if native else [Vector2i(800,600),Vector2i(1280,720),Vector2i(1920,1080)]
 for wh:Vector2i in sizes:
  if not native:root.size=wh
  await spin()
  var prefs:Array=[2] if native else [1,0,2]
  for idx:int in prefs:
   game.hud_text_index=idx;game.apply_hud_text_scale();game.refresh_hud();await spin();var nav:Control=game.bag_button.get_parent();var originals:Array=[]
   for b:Button in nav.get_children():originals.append(b.icon)
   var dock:Control=game.bottom_panel.get_parent();var original_dock:=Vector2(dock.offset_left,dock.offset_right)
   await click(game.bag_button);await inspect_bag(mode)
   if native and mode in ["empty","all-seven-real-purchases","active-boost"]:await capture(mode)
   if idx==0:await pad(JOY_BUTTON_B)
   else:await click(game.bag_button)
   ck(not game.bag_open and not game.bag_summary.visible,"actual bag collapse/back")
   ck(Vector2(dock.offset_left,dock.offset_right)==original_dock,"field dock exact geometry restored")
   for i in nav.get_child_count():ck(nav.get_child(i).icon==originals[i],"field nav icon fully restored")
 ck(game.economy.snapshot()==snap and game.nutrition.status()==nutrition and game.physique==body,"browsing never changes real career")
func go():
 if side not in ["before","after"] or output.is_empty() or not OS.get_user_data_dir().contains("dvor-premium-bag-qa"):quit(2);return
 if native and (OS.get_name()!="Windows" or OS.get_environment("GITHUB_ACTIONS")!="true" or DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus" or RenderingServer.get_current_rendering_driver_name()!="d3d12"):quit(4);return
 root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS;root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP;root.content_scale_size=Vector2i(1920,1080);root.content_scale_factor=.85;root.size=Vector2i(1280,720)
 seed(42872);var app:=Start.new();var d:="user://premium-bag-%d"%Time.get_ticks_usec();app.store=Slots.new(d,d+"/legacy.json");root.add_child(app);await spin();await app.start_slot(0,"Мария");game=app.game
 if not is_instance_valid(game) or not game.session_ready:quit(3);return
 game.set_process(false);game.set_physics_process(false)
 if native:
  root.mode=Window.MODE_WINDOWED;root.borderless=true;await spin(3);root.size=Vector2i(1024,600)
  var si:=DisplayServer.window_get_current_screen();root.position=DisplayServer.screen_get_position(si);root.grab_focus();await spin(8)
  var actual:=DisplayServer.window_get_size();var screen:=Rect2i(DisplayServer.screen_get_position(si),DisplayServer.screen_get_size(si));var client:=Rect2i(DisplayServer.window_get_position(),actual)
  print("NATIVE actual geometry: requested=1024x600 root=",root.size," client=",client," desktop=",screen," focus=",DisplayServer.window_is_focused())
  if actual.x<800 or actual.y<450 or not screen.encloses(client) or not DisplayServer.window_is_focused():quit(5);return
 await matrix("empty")
 # Test-only funding fixture saved in the disposable career, never user's save.
 game.economy.balance=500;game.save_game()
 if not native:root.size=Vector2i(1280,720)
 game.hud_text_index=1;game.apply_hud_text_scale();await spin()
 await shop("grocery",["stew","drink","snack","meal"]);await shop("sports",["massage","protein","spark"]);ck(game.economy.balance==230,"actual seven item purchases total 270")
 await matrix("all-seven-real-purchases")
 if not native:root.size=Vector2i(1280,720)
 game.hud_text_index=1;game.apply_hud_text_scale();game.refresh_hud();await spin();await click(game.bag_button);var cash:int=game.economy.balance
 await click(game.bag_items.stew);ck(game.economy.stock_count("stew")==0 and game.nutrition.kcal==3000 and game.economy.balance==cash,"actual free stew use 600 reserve no debit")
 await click(game.bag_items.drink);ck(game.economy.stock_count("drink")==1 and game.economy.balance==cash,"disabled recovery click no stock/debit")
 await click(game.bag_items.protein);ck(game.economy.stock_count("protein")==0 and game.nutrition.remaining==16 and game.nutrition.boost_id=="protein","actual game-only protein effect")
 await click(game.bag_items.spark);ck(game.economy.stock_count("spark")==1 and game.nutrition.remaining==16,"blocked concurrent fictional effect does not consume stock")
 await click(game.bag_button);await shop("sports",["protein"]);ck(game.economy.balance==185,"actual replenishment");await matrix("active-boost")
 # Stress a valid saved inventory (all stock types, limit20, one free stew)
 # and full reserve without changing production rules or granting any value.
 for id in game.Economy.STOCK_IDS:game.economy.stock[id]=1 if id=="stew" else game.Economy.STOCK_LIMIT
 game.nutrition.kcal=6000;game.economy.stew_claimed=true;game.refresh_hud();await matrix("max-stock-full-reserve-fixture")
 if not native:
  # Actual nearby resident controls coexist with the bag; no hidden side panel.
  root.size=Vector2i(800,600);game.hud_text_index=2;game.apply_hud_text_scale();var located:=false
  # Headless startup does not render actor snapshots until the first real NPC
  # tick; advance the normal roster once rather than fabricating a contact.
  game.npc_crowd.step(.1,[]);await spin(3)
  for npc in game.npc_crowd.actors:
   if not is_instance_valid(npc):continue
   game.walk_pos=npc.position+Vector3(1.0,0,0);game.athlete.position=game.walk_pos;game.yard.target=game.walk_pos+Vector3(0,1.3,0);game.refresh_hud();await spin()
   if game.nearby_npc()>=0 and game.contact_panel.visible:located=true;break
  ck(located,"actual nearby NPC field contact available")
  if located:
   await click(game.bag_button);await spin();ck(game.contact_panel.visible and not game.contact_panel.get_global_rect().grow(-1).intersects(game.bottom_panel.get_global_rect().grow(-1)),"bag and actual resident contact do not overlap at 800/130")
   await inspect_bag("actual-npc-contact");await click(game.bag_button)
 var f:=FileAccess.open(output.path_join(side+"-input.json"),FileAccess.WRITE);f.store_string(JSON.stringify({"checks":checks,"bad":bad,"results":results,"images":captures,"native":native,"side":side,"engine":Engine.get_version_info().string},"\t"));f.close();app.queue_free();await spin();print("PREMIUM BAG RESULT ",side," ",checks," checks, ",bad," failures");quit(1 if bad else 0)
