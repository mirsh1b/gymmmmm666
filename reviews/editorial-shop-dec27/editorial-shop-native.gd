extends SceneTree
## Matched real shop scenes. Headless measurements or original native Windows frames, never mock pixels.
const Start=preload("res://startup.gd")
const Slots=preload("res://save_slots.gd")
const Map=preload("res://district_map.gd")
var game:Node
var checks:=0;var bad:=0
var states:Array=[];var captures:Array=[]
var side:=OS.get_environment("PREMIUM_SHOP_SIDE")
var output:=OS.get_environment("PREMIUM_SHOP_OUT")
var native:=OS.get_environment("PREMIUM_SHOP_NATIVE")=="1"
func _initialize():call_deferred("go")
func ck(ok:bool,what:String):
 checks+=1
 if not ok:bad+=1;printerr("FAIL ",what)
func frames(n:=6):
 for i in n:await process_frame
func key(k:Key,on:bool,unicode:=0):
 var e:=InputEventKey.new();e.physical_keycode=k;e.keycode=k;e.unicode=unicode;e.pressed=on;Input.parse_input_event(e);Input.flush_buffered_events()
func open_shop(place:String):
 game.walk_pos=Map.SHOP_POINTS[place];game.athlete.position=game.walk_pos;game.refresh_hud();key(KEY_E,true);game._physics_process(1./60.);key(KEY_E,false);await frames(8)
 ck(game.campus_shop.visible and game.campus_shop.store==place,"physical E enters real "+place+" shop")
func click(c:Control):
 await frames();var pos:=c.get_global_rect().get_center();var m:=InputEventMouseMotion.new();m.position=pos;m.global_position=pos;root.push_input(m,true);await frames(2)
 var hovered:=root.gui_get_hovered_control();ck(hovered==c or (hovered!=null and c.is_ancestor_of(hovered)),"actual pointer "+str(c.name))
 for on in [true,false]:
  var e:=InputEventMouseButton.new();e.position=pos;e.global_position=pos;e.button_index=MOUSE_BUTTON_LEFT;e.pressed=on;e.button_mask=MOUSE_BUTTON_MASK_LEFT if on else 0;root.push_input(e,true)
 await frames()
func scroll_to(shop:Control,target:Control):
 for i in 28:
  await frames(2);var view:Rect2=shop.scroll.get_global_rect();var center:=target.get_global_rect().get_center()
  if view.has_point(center):return
  var pos:=view.get_center();var m:=InputEventMouseMotion.new();m.position=pos;m.global_position=pos;root.push_input(m,true)
  for on in [true,false]:
   var e:=InputEventMouseButton.new();e.position=pos;e.global_position=pos;e.button_index=MOUSE_BUTTON_WHEEL_DOWN if center.y>view.end.y else MOUSE_BUTTON_WHEEL_UP;e.factor=2.;e.pressed=on;root.push_input(e,true)
  await frames(3)
 ck(shop.scroll.get_global_rect().has_point(target.get_global_rect().get_center()),"real wheel exposes exact button")
func fit_label(l:Label)->bool:
 var required:=l.get_theme_font("font").get_string_size(l.text,HORIZONTAL_ALIGNMENT_LEFT,-1,l.get_theme_font_size("font_size")).x
 return required<=l.size.x+1. or (l.autowrap_mode!=TextServer.AUTOWRAP_OFF and l.get_visible_line_count()==l.get_line_count())
func button_fits(b:Button)->bool:
 var w:=b.get_theme_font("font").get_string_size(b.text,HORIZONTAL_ALIGNMENT_LEFT,-1,b.get_theme_font_size("font_size")).x+b.get_theme_stylebox("normal").get_minimum_size().x
 if b.icon!=null:
  var max_width:=b.get_theme_constant("icon_max_width");w+=minf(b.icon.get_width(),max_width) if max_width>0 else b.icon.get_width();w+=b.get_theme_constant("h_separation")
 return b.size.x+1.>=w
func status_check(shop:Control,amount:int):
 var b:Button=shop.buttons["3:8"];var label:Label=shop.stocks["3:8"];var full:="Не хватает %d ₽"%amount;var compact:="Ещё %d ₽"%amount
 ck(b.disabled and b.text.contains("240"),"same blocked purchase + exact price")
 ck(label.text in [full,compact] and label.tooltip_text==full and b.tooltip_text.contains(full) and b.accessibility_name.contains(full),"visible correct shortfall/full detail "+str(label.text))
 ck(label.get_visible_line_count()==label.get_line_count(),"no clipped shortfall text")
 print("SHORTFALL ",side," ",root.size," ",label.text," wallet=",game.economy.balance)
func measure(zone:String):
 var shop:Control=game.campus_shop;var px:=root.get_stretch_transform().get_scale().y;var outer:Rect2=shop.shop_frame.get_global_rect().grow(2);var view:Rect2=shop.scroll.get_global_rect()
 shop.scroll.scroll_vertical=0;shop.close_button.grab_focus();await frames()
 ck(outer.encloses(shop.heading.get_global_rect()) and outer.encloses(shop.wallet.get_global_rect()) and outer.encloses(shop.close_button.get_global_rect()),"actual header fits")
 ck(shop.wallet.get_line_count()==1 and shop.wallet.get_visible_line_count()==1 and shop.wallet.text.contains(str(game.economy.balance)+" ₽"),"actual wallet and one visible line")
 ck(not shop.heading.get_global_rect().grow(-1).intersects(shop.wallet.get_global_rect().grow(-1)) and not shop.wallet.get_global_rect().grow(-1).intersects(shop.close_button.get_global_rect().grow(-1)),"title, wallet and exit never intersect")
 ck(shop.energy.text.contains("2400 / 6000") and shop.energy.is_visible_in_tree() and fit_label(shop.energy),"actual reserve remains fully visible")
 ck(button_fits(shop.close_button),"exit label and optional icon fit")
 var total:=0;var full:=0;var buy_icons:=0;var clipped_info:=0;var min_buy:=1000.;var min_title:=1000.;var art_seen:={}
 for id in shop.product_rows:
  var tile:Control=shop.product_rows[id];if not tile.visible:continue
  total+=1;var b:Button=shop.buttons[id];var title:Label=shop.titles[id];var brief:Label=shop.product_copy[id];var bag:Label=shop.stocks[id];var im:TextureRect=shop.icons[id];var tex:=im.texture as AtlasTexture
  ck(tex!=null and not art_seen.has(tex.region.position) and (side!="after" or tex.region.size==shop.ART_CELL),"real distinct product illustration "+id);art_seen[tex.region.position]=true
  if view.grow(1).encloses(tile.get_global_rect()) and view.grow(1).encloses(b.get_global_rect()):full+=1
  if b.icon!=null:buy_icons+=1
  if not fit_label(brief):clipped_info+=1
  min_title=minf(min_title,title.get_theme_font_size("font_size")*px);min_buy=minf(min_buy,b.get_theme_font_size("font_size")*px)
  ck(tile.get_global_rect().grow(2).encloses(b.get_global_rect()) and button_fits(b),"actual buy target and label fit "+id)
  ck(title.get_line_count()<=2 and title.get_visible_line_count()==title.get_line_count() and tile.get_global_rect().grow(2).encloses(title.get_global_rect()),"visible title "+id)
  if bag.has_meta("market_shortfall_amount") and int(bag.get_meta("market_shortfall_amount"))>=0:
   var amount:=int(bag.get_meta("market_shortfall_amount"));var full_text:="Не хватает %d ₽"%amount
   ck(bag.text in [full_text,"Ещё %d ₽"%amount] and bag.get_visible_line_count()==bag.get_line_count() and bag.tooltip_text==full_text,"actual shortfall fits "+id)
  if side=="after":
   ck(shop.art_frames[id].get_global_rect().grow(1).encloses(im.get_global_rect()),"framed actual illustration "+id)
   ck(tex.atlas==shop.ART and im.size.y*px>=(100. if shop.gallery_mode else 45.),"real authored photographic product art size "+id)
 ck(total==shop.catalog(zone).size() and full>0,"all real items/first shelf")
 if side=="after":
  ck(shop.wallet_panel.get_global_rect().grow(2).encloses(shop.wallet.get_global_rect()) and shop.wallet_icon.texture!=null,"actual wallet capsule")
  var expected:bool=shop.size.x*px>=1000. and shop.size.y*px>=540.
  ck(shop.gallery_mode==expected and shop.get_global_rect().grow(2).encloses(shop.shop_frame.get_global_rect()),"real adaptive gallery/compact panel bounds")
  if shop.gallery_mode:
   ck(shop.market_body.is_ancestor_of(shop.scroll) and shop.market_body.is_ancestor_of(shop.footer_panel),"actual separate catalogue and selected inspector")
   ck(shop.view_toggle.visible and button_fits(shop.view_toggle),"actual compact toggle")
   ck(shop.selected_art.is_visible_in_tree() and shop.selected_art.texture!=null and shop.selected_title.text==shop.item_title(shop.inspect_id),"real selected product image/title")
   var selected:=shop.selected_art.texture as AtlasTexture;var expected_art:=shop.product_texture(shop.inspect_id) as AtlasTexture
   ck(selected!=null and selected.atlas==shop.ART and selected.region==expected_art.region,"correct selected product asset")
   if zone=="sports":ck(shop.market_sidebar.visible and shop.bar.vertical and shop.shelf_filter.vertical,"real vertical category and search")
   ck(full>=2,"multiple complete product cards initially, real scroll for rest")
  ck(shop.energy_meter.max_value==6000 and shop.energy_meter.value==2400 and shop.energy_icon.texture!=null,"energy meter tied to real data, not illustrative")
  ck(shop.close_button.icon!=null and shop.inspector_icon.texture!=null and buy_icons>0,"real meaningful purchase and navigation icons")
  if zone=="sports":
   for b:Button in shop.chips:ck(b.icon!=null and button_fits(b),"actual category icon and text fit")
   ck(shop.search_icon.texture!=null and outer.encloses(shop.search_row.get_global_rect()) and outer.encloses(shop.count_panel.get_global_rect()),"search and result capsule fit")
 if zone=="sports":status_check(shop,40)
 var info={"zone":zone,"size":[root.size.x,root.size.y],"pref":game.PCSettings.HUD_TEXT[game.hud_text_index],"wallet_font_px":shop.wallet.get_theme_font_size("font_size")*px,"buy_font_min_px":min_buy,"title_font_min_px":min_title,"fully_visible":full,"products":total,"buy_icons":buy_icons,"brief_clipped":clipped_info,"gallery":shop.gallery_mode if side=="after" else false,"scroll_height_px":view.size.y*px,"wallet":shop.wallet.text,"reserve":shop.energy.text}
 states.append(info);print("PREMIUM_SHOP ",side," ",zone," ",root.size," ",info)
func capture(zone:String):
 if not native:return
 await frames(10);root.grab_focus();await frames(4);RenderingServer.force_draw(true,1./60.);await frames(3);RenderingServer.force_draw(true,1./60.)
 var client:=Rect2i(DisplayServer.window_get_position(),DisplayServer.window_get_size());var si:=DisplayServer.window_get_current_screen();var screen:=Rect2i(DisplayServer.screen_get_position(si),DisplayServer.screen_get_size(si));var im:=root.get_texture().get_image();var source:="exact root framebuffer"
 if not screen.encloses(client) or not DisplayServer.window_is_focused():ck(false,"actual focused client not inside runner display");return
 if im==null or im.is_empty() or im.get_size()!=client.size:
  if not screen.encloses(client) or not DisplayServer.window_is_focused():ck(false,"actual focused client not inside runner display");return
  im=DisplayServer.screen_get_image_rect(client);source="actual focused Windows client pixels"
 if im==null or im.is_empty() or im.get_size()!=client.size:ck(false,"actual raster missing");return
 var low:=1.;var high:=0.;for x in range(3,im.get_width(),19):
  for y in range(3,im.get_height(),19):
   var lum:=im.get_pixel(x,y).get_luminance();low=minf(low,lum);high=maxf(high,lum)
 if high-low<.22:ck(false,"nonblank actual image");return
 var name:="%s-%s-%dx%d-130.png"%[side,zone,client.size.x,client.size.y];var path:=output.path_join(name);ck(im.save_png(path)==OK,"unaltered native raster "+name)
 captures.append({"zone":zone,"file":name,"source":source,"width":im.get_width(),"height":im.get_height(),"window":[client.size.x,client.size.y],"sha256":FileAccess.get_sha256(path),"renderer":RenderingServer.get_current_rendering_method(),"driver":RenderingServer.get_current_rendering_driver_name(),"adapter":RenderingServer.get_video_adapter_name(),"os":OS.get_name()});print("NATIVE ORIGINAL ",name," ",source)
func native_size(sz:Vector2i)->bool:
 if not native:root.size=sz;await frames(8);return true
 # Windows hosted desktop can report a non-client work area inconsistent
 # with borderless client dimensions. Use the actual focused client, not
 # the preflight work-area estimate or a fabricated target.
 root.mode=Window.MODE_WINDOWED;root.borderless=true;await frames(3);root.size=sz
 var si:=DisplayServer.window_get_current_screen();root.position=DisplayServer.screen_get_position(si);root.grab_focus();await frames(8)
 var actual:=DisplayServer.window_get_size();var screen:=Rect2i(DisplayServer.screen_get_position(si),DisplayServer.screen_get_size(si));var client:=Rect2i(DisplayServer.window_get_position(),actual)
 print("NATIVE actual geometry: requested=",sz," root=",root.size," client=",client," desktop=",screen," focus=",DisplayServer.window_is_focused())
 return actual.x>=800 and actual.y>=450 and screen.encloses(client) and DisplayServer.window_is_focused()
func go():
 if side not in ["before","after"] or output.is_empty() or not OS.get_user_data_dir().contains("dvor-premium-shop-qa"):quit(2);return
 if native and (OS.get_name()!="Windows" or OS.get_environment("GITHUB_ACTIONS")!="true" or DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus" or RenderingServer.get_current_rendering_driver_name()!="d3d12"):quit(3);return
 root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS;root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP;root.content_scale_size=Vector2i(1920,1080);root.content_scale_factor=.85;root.size=Vector2i(1280,720)
 seed(42872);var app:=Start.new();var d:="user://premium-shop-%d"%Time.get_ticks_usec();app.store=Slots.new(d,d+"/legacy.json");root.add_child(app);await frames();await app.start_slot(0,"Атлет");game=app.game
 if not is_instance_valid(game) or not game.session_ready:quit(4);return
 game.set_process(false);game.set_physics_process(false);var original:Dictionary=game.economy.snapshot();var body:Dictionary=game.physique.duplicate(true)
 var requested:Array=[Vector2i(1024,600)] if native else [Vector2i(800,600),Vector2i(1024,768),Vector2i(1280,720),Vector2i(1920,1080)]
 for sz:Vector2i in requested:
  var exact:bool=await native_size(sz)
  if not exact:ck(false,"physical size unavailable "+str(sz));continue
  var fonts:Array=[2] if native else [1,0,2]
  for idx:int in fonts:
   game.hud_text_index=idx;game.apply_hud_text_scale();game.refresh_hud();await frames()
   for zone:String in ["grocery","sports"]:
    await open_shop(zone);if not game.campus_shop.visible:continue
    await measure(zone);await capture(zone);await click(game.campus_shop.close_button);ck(not game.campus_shop.visible,"real exit button")
 ck(game.economy.snapshot()==original and game.physique==body,"browsing never awards or spends")
 if not native:root.size=Vector2i(1024,600)
 if true:
  await frames();game.hud_text_index=2;game.apply_hud_text_scale();await open_shop("sports");var sh:Control=game.campus_shop
  if side=="after":
   ck(sh.gallery_mode and sh.view_toggle.visible,"gallery is the default at suitable actual viewport")
   await click(sh.view_toggle);ck(not sh.gallery_mode and sh.bar.vertical==false,"actual toggle to compact")
   await click(sh.view_toggle);ck(sh.gallery_mode and sh.bar.vertical,"actual return to authored gallery")
  await click(sh.chips[2]);ck(sh.buttons["1:1"].visible and not sh.buttons.massage.visible,"real equipment category")
  await click(sh.search_box);key(KEY_E,true,1091);key(KEY_E,false,1091);await frames();ck(sh.visible and sh.search_box.text=="у","Cyrillic physical E stays in real search")
  sh.search_box.text="";sh.search_box.text_changed.emit("");await click(sh.chips[0]);await frames()
  var blocked:Button=sh.buttons["3:8"];await scroll_to(sh,blocked);await click(blocked);ck(game.economy.balance==200 and not game.economy.owned.has("3:8"),"actual blocked click cannot debit")
  var buy:Button=sh.buttons.massage;await scroll_to(sh,buy);await click(buy);ck(game.economy.balance==175 and game.economy.stock_count("massage")==1,"real 25 rouble purchase")
  await frames();status_check(sh,65);await click(sh.close_button);await open_shop("sports");status_check(sh,65)
  var saved:Dictionary=app.store.read_slot(0).economy;ck(int(saved.balance)==175 and int(saved.stock.massage)==1,"actual persisted wallet and purchased item")
  sh.product_rows["3:8"].grab_focus();await frames();await scroll_to(sh,sh.buttons["3:8"]);await capture("sports-after-purchase")
  await click(sh.close_button)
  if side=="after":
   game.toggle_bag();await frames();var bag_icon:=game.bag_items["massage"].icon as AtlasTexture;var expected_art:=sh.product_texture("massage") as AtlasTexture
   ck(game.bag_items["massage"].visible and bag_icon!=null and bag_icon.atlas==sh.ART and bag_icon.region==expected_art.region,"actual purchased stock uses identical genuine product photo in backpack")
   game.toggle_bag()
 var f:=FileAccess.open(output.path_join(side+"-receipt.json"),FileAccess.WRITE);f.store_string(JSON.stringify({"checks":checks,"bad":bad,"states":states,"images":captures,"side":side,"native":native,"engine":Engine.get_version_info().string,"display":DisplayServer.get_name(),"adapter":RenderingServer.get_video_adapter_name()},"\t"));f.close();app.queue_free();await frames();print("EDITORIAL SHOP RESULT ",side," ",checks," checks, ",bad," failures; originals=",captures.size());quit(1 if bad else 0)
