extends "res://tools/editorial_shop_live_witness.gd"
## Exact current-main gallery A/B: same real UI, E, pointer, wallet and item art.
## Native only on hosted Windows/Dummy; never the player's desktop or save.
var variant:=OS.get_environment("SHOP_DENSITY_VARIANT")
var dense:Array=[]
var fixture_hashes:Dictionary={}
var base_wallet:=0

func native_size(sz:Vector2i)->bool:
 if not native:
  root.size=sz;await frames(8);return root.size==sz
 root.mode=Window.MODE_WINDOWED;root.borderless=true
 root.size=sz;root.position=DisplayServer.screen_get_position(DisplayServer.window_get_current_screen())
 await frames(8)
 if DisplayServer.window_get_size()!=sz or root.size!=sz:root.size=sz;await frames(8)
 ck(DisplayServer.window_get_size()==sz and root.size==sz,"exact actual client "+str(sz))
 return DisplayServer.window_get_size()==sz and root.size==sz

func measure(zone:String):
 await super.measure(zone)
 var sh:Control=game.campus_shop;var px:float=root.get_stretch_transform().get_scale().y;var view:Rect2=sh.scroll.get_global_rect()
 var pref:float=game.PCSettings.HUD_TEXT[game.hud_text_index]
 var full:=0;var total:=0;var min_width:=10000.;var min_art:=10000.;var min_buy:=10000.;var last_y:=0.
 var catalog:Array=[]
 for id in sh.product_rows:
  var tile:Control=sh.product_rows[id];if not tile.visible:continue
  total+=1;var b:Button=sh.buttons[id];var r:Rect2=tile.get_global_rect()
  if view.grow(.5).encloses(r) and view.grow(.5).encloses(b.get_global_rect()):full+=1
  min_width=minf(min_width,r.size.x*px);min_art=minf(min_art,sh.icons[id].size.y*px);min_buy=minf(min_buy,b.size.y*px);last_y=maxf(last_y,r.end.y*px)
  var title:Label=sh.titles[id];var short:Label=sh.product_copy[id];var qty:Label=sh.stocks[id];var tex:AtlasTexture=sh.icons[id].texture
  ck(tile.focus_mode==Control.FOCUS_ALL and not tile.accessibility_name.is_empty() and not b.accessibility_name.is_empty(),"actual accessible item and buy "+id)
  ck(b.size.y*px>=29.9*pref,"actual unshrunk buy target "+id)
  catalog.append([str(id),title.text,short.text,qty.text,qty.tooltip_text,b.text,b.disabled,b.tooltip_text,tex.region])
  if root.size==Vector2i(1920,1080) and is_equal_approx(pref,1.0):ck(fit_label(short) and title.get_theme_font_size("font_size")*px>=16.9 and b.get_theme_font_size("font_size")*px>=15.2,"actually readable full title/detail/buy "+id)
 var item_hash:=JSON.stringify(catalog).sha256_text()
 if zone=="sports" and root.size==Vector2i(1920,1080):
  if variant=="candidate":
   ck(sh.purchase_list.columns==5 and min_width>=239. and min_art>=111.9,"five real full width columns, original art at least112px")
   ck(full==19 if is_equal_approx(pref,1.0) else full>=15,"complete real FullHD sports cards "+str(full))
  else:ck(sh.purchase_list.columns==4 and full==12,"exact current four-column baseline")
 if zone=="grocery" and root.size.x>=1280:ck(full==4,"all four actual grocery products preserved")
 if zone=="sports" and root.size==Vector2i(800,600) and is_equal_approx(pref,1.3):ck(full>=4,"real accessible small four cards")
 var info={"zone":zone,"client":[root.size.x,root.size.y],"pref":pref,"columns":sh.purchase_list.columns,"full":full,"total":total,"min_width":min_width,"min_art":min_art,"min_buy_target":min_buy,"last_end":last_y,"view_end":view.end.y*px,"item_sha256":item_hash}
 dense.append(info);print("SHOP_DENSE ",variant," ",JSON.stringify(info))
 if native and root.size==Vector2i(1920,1080) and is_equal_approx(pref,1.0):
  await capture(zone)

func capture(zone:String):
 if not native:return
 var sh:Control=game.campus_shop
 game.yard._update_camera(1.0)
 var cam:Camera3D=game.yard.camera;var weather:Node=game.yard.weather;var sun:DirectionalLight3D=weather.sun
 var key:="%s-%dx%d-%d"%[zone,root.size.x,root.size.y,roundi(100.*float(game.PCSettings.HUD_TEXT[game.hud_text_index]))]
 var fixture:Array=[cam.global_transform,cam.fov,weather.hour,weather.mode,weather.quality,sun.rotation_degrees,sun.light_energy,sun.light_color,game.walk_pos,game.economy.snapshot(),game.nutrition.status(),dense[-1].item_sha256]
 var matched:String=JSON.stringify(fixture).sha256_text();fixture_hashes[key]=matched
 await frames(6);RenderingServer.force_draw(true,1./60.);await frames(3);RenderingServer.force_draw(true,1./60.)
 var im:Image=root.get_texture().get_image();var client:Vector2i=DisplayServer.window_get_size()
 var content:=Vector2i(800,450) if client==Vector2i(800,600) else client
 if im==null or im.is_empty() or im.get_size()!=content or client!=root.size:ck(false,"actual unaltered native root/client "+key);return
 var low:=1.;var high:=0.
 for x in range(3,im.get_width(),19):
  for y in range(3,im.get_height(),19):
   var lum:=im.get_pixel(x,y).get_luminance();low=minf(low,lum);high=maxf(high,lum)
 ck(high-low>.22,"actual nonblank root "+key)
 var name:="shop-%s-client%dx%d-root%dx%d.png"%[key,client.x,client.y,content.x,content.y];var path:=output.path_join(name)
 ck(im.save_png(path)==OK,"actual native PNG "+key)
 var sha:=FileAccess.get_sha256(path)
 captures.append({"tag":key,"file":name,"client":[client.x,client.y],"root":[content.x,content.y],"sha256":sha,"adapter":RenderingServer.get_video_adapter_name(),"match":matched})
 print("SHOP_DENSE_NATIVE ",key," client=",client," root=",content," SHA256=",sha," MATCH=",matched," adapter=",RenderingServer.get_video_adapter_name())

func scroll_to(shop:Control,target:Control):
 for i in 28:
  await frames(2);var view:Rect2=shop.scroll.get_global_rect();var center:=target.get_global_rect().get_center()
  if view.has_point(center):return
  var pos:=view.get_center();var m:=InputEventMouseMotion.new();m.position=pos;m.global_position=pos;root.push_input(m,true)
  var wheel:=MOUSE_BUTTON_WHEEL_DOWN if center.y>view.end.y else MOUSE_BUTTON_WHEEL_UP
  for held in [true,false]:
   var e:=InputEventMouseButton.new();e.position=pos;e.global_position=pos;e.button_index=wheel;e.button_mask=(1 << (int(wheel)-1)) if held else 0;e.factor=2.;e.pressed=held;root.push_input(e,true)
  await frames(3)
 ck(shop.scroll.get_global_rect().has_point(target.get_global_rect().get_center()),"real wheel exposes exact button")

func go():
 if variant not in ["baseline","candidate"] or side!="after" or output.is_empty() or not OS.get_user_data_dir().contains("dvor-premium-shop-qa"):quit(2);return
 if AudioServer.get_driver_name()!="Dummy":quit(3);return
 if native and (OS.get_name()!="Windows" or OS.get_environment("GITHUB_ACTIONS")!="true" or DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus" or RenderingServer.get_current_rendering_driver_name()!="d3d12"):quit(3);return
 DirAccess.make_dir_recursive_absolute(output)
 print("SHOP_DENSE_AUDIO ",AudioServer.get_driver_name())
 root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS;root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP;root.content_scale_size=Vector2i(1920,1080);root.content_scale_factor=.85;root.size=Vector2i(1280,720)
 seed(42872);var app:=Start.new();var d:="user://shop-density-%d"%Time.get_ticks_usec();app.store=Slots.new(d,d+"/legacy.json");root.add_child(app);await frames();await app.start_slot(0,"Атлет");game=app.game
 if not is_instance_valid(game) or not game.session_ready:quit(4);return
 game.set_process(false);game.set_physics_process(false);game.npc_crowd.set_process(false);game.yard.set_process(false)
 game.yard.weather.set_weather(0);game.yard.weather.set_time_mode(2);game.yard.sync_time_visuals()
 var original:Dictionary=game.economy.snapshot();var body:Dictionary=game.physique.duplicate(true);base_wallet=game.economy.balance
 ck(base_wallet==200,"actual new career 200 roubles")
 var dims:Array=[Vector2i(800,600),Vector2i(1280,720),Vector2i(1920,1080)]
 if not native:dims.insert(1,Vector2i(1024,768))
 for sz:Vector2i in dims:
  if not await native_size(sz):quit(5);return
  for idx:int in [1,0,2]:
   game.hud_text_index=idx;game.apply_hud_text_scale();game.refresh_hud();await frames()
   for zone:String in ["grocery","sports"]:
    await open_shop(zone)
    if not game.campus_shop.visible:quit(6);return
    await measure(zone);await click(game.campus_shop.close_button);ck(not game.campus_shop.visible,"actual exit")
 ck(game.economy.snapshot()==original and game.physique==body,"browsing never awards or spends")
 if not await native_size(Vector2i(1920,1080)):quit(5);return
 game.hud_text_index=1;game.apply_hud_text_scale();await frames();await open_shop("sports");var sh:Control=game.campus_shop
 ck(sh.gallery_mode and sh.view_toggle.visible,"gallery default remains")
 await click(sh.view_toggle);ck(not sh.gallery_mode and not sh.bar.vertical,"real compact toggle")
 await click(sh.view_toggle);ck(sh.gallery_mode and sh.bar.vertical,"real gallery toggle")
 var focus_tile:Control=sh.product_rows["height_service"];focus_tile.grab_focus();await frames();ck(focus_tile.has_focus(),"real gallery tile keyboard focus")
 key(KEY_TAB,true);key(KEY_TAB,false);await frames()
 var tab_owner:Control=root.gui_get_focus_owner()
 ck(is_instance_valid(tab_owner) and tab_owner!=focus_tile and sh.is_ancestor_of(tab_owner),"actual Tab traverses gallery")
 for held in [true,false]:
  var joy_event:=InputEventJoypadButton.new();joy_event.device=0;joy_event.button_index=JOY_BUTTON_DPAD_DOWN;joy_event.pressed=held
  Input.parse_input_event(joy_event);Input.flush_buffered_events();await frames(1)
 var pad_owner:Control=root.gui_get_focus_owner()
 ck(is_instance_valid(pad_owner) and pad_owner!=tab_owner and sh.is_ancestor_of(pad_owner),"actual D-pad traverses gallery")
 await click(sh.chips[2]);ck(sh.buttons["1:1"].visible and not sh.buttons.massage.visible,"real equipment category")
 await click(sh.search_box);key(KEY_E,true,1091);key(KEY_E,false,1091);await frames();ck(sh.visible and sh.search_box.text=="у","real Cyrillic E remains in search")
 sh.search_box.text="";sh.search_box.text_changed.emit("");await click(sh.chips[0]);await frames()
 var blocked:Button=sh.buttons["3:8"];await scroll_to(sh,blocked);await click(blocked);ck(game.economy.balance==200 and not game.economy.owned.has("3:8"),"actual 240 rouble blocked purchase cannot debit")
 var buy:Button=sh.buttons.massage;await scroll_to(sh,buy);await click(buy);ck(game.economy.balance==175 and game.economy.stock_count("massage")==1,"actual 25 rouble purchase")
 await frames();status_check(sh,65);await click(sh.close_button);await open_shop("sports");status_check(sh,65)
 var saved:Dictionary=app.store.read_slot(0).economy;ck(int(saved.balance)==175 and int(saved.stock.massage)==1,"actual persisted correct wallet and stock")
 await click(sh.close_button)
 game.toggle_bag();await frames();var bag_icon:=game.bag_items["massage"].icon as AtlasTexture;var expected_art:=sh.product_texture("massage") as AtlasTexture
 ck(game.bag_items["massage"].visible and bag_icon!=null and bag_icon.atlas==sh.ART and bag_icon.region==expected_art.region,"purchased stock retains same genuine bag photo")
 game.toggle_bag()
 var f:=FileAccess.open(output.path_join("shop-dense-receipt.json"),FileAccess.WRITE);f.store_string(JSON.stringify({"variant":variant,"checks":checks,"bad":bad,"states":dense,"images":captures,"match":fixture_hashes,"engine":Engine.get_version_info().string,"display":DisplayServer.get_name(),"adapter":RenderingServer.get_video_adapter_name()},"\t"));f.close()
 app.queue_free();await frames();print("SHOP_DENSE_RESULT ",variant," ",checks," checks ",bad," failures; originals=",captures.size())
 quit(1 if bad else 0)
