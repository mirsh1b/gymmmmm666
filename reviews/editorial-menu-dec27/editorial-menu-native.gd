extends SceneTree
const Start=preload("res://startup.gd")
const Slots=preload("res://save_slots.gd")
var side:=OS.get_environment("EDITORIAL_SIDE")
var output:=OS.get_environment("EDITORIAL_OUT")
var app:Node
var menu:Control
var checks:=0
var bad:=0
var captures:Array=[]
func _initialize():call_deferred("go")
func spin(n:=8):
 for i in n:await process_frame
func ck(ok:bool,msg:String):
 checks+=1
 if not ok:bad+=1;printerr("FAIL ",msg)
func tap(k:Key):
 for v in [true,false]:
  var e:=InputEventKey.new();e.physical_keycode=k;e.keycode=k;e.pressed=v;Input.parse_input_event(e);Input.flush_buffered_events();await spin(1)
 await spin()
func capture(page:String):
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
 print("NATIVE MENU ORIGINAL ",name," ",source)
func fit_menu():
 var b:=menu.get_global_rect()
 ck(menu.cards.get_child_count()==4,"four real slots")
 ck(menu.landing_action.visible and b.grow(2).encloses(menu.landing_action.get_global_rect()),"real main action visible")
 ck(b.grow(2).encloses(menu.slot_scroll.get_global_rect()),"real career scroll on screen")
 for card:Control in menu.cards.get_children():
  ck(card.size.x<=menu.slot_scroll.size.x+1.,"real slot fits available width")
 for text:String in ["Настройки ПК","Подключиться","Выйти из игры"]:
  var found:=false
  for x:Button in menu.find_children("*","Button",true,false):
   if x.text==text and x.is_visible_in_tree() and b.grow(2).encloses(x.get_global_rect()):found=true
  ck(found,"real main service "+text)
func go():
 if side not in ["before","after"] or output.is_empty() or OS.get_name()!="Windows" or OS.get_environment("GITHUB_ACTIONS")!="true" or DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus" or RenderingServer.get_current_rendering_driver_name()!="d3d12" or not OS.get_user_data_dir().contains("dvor-editorial-menu-qa"):
  quit(2);return
 root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS;root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP;root.content_scale_size=Vector2i(1920,1080);root.content_scale_factor=.85
 var si:=DisplayServer.window_get_current_screen();var ss:=DisplayServer.screen_get_size(si);var pos:=DisplayServer.screen_get_position(si)
 root.size=Vector2i(mini(1280,ss.x-16),mini(720,ss.y-112));root.position=pos+Vector2i(maxi(0,(ss.x-root.size.x)/2),48)
 seed(48273);app=Start.new();var d:="user://editorial-native-%d"%Time.get_ticks_usec();app.store=Slots.new(d,d+"/legacy.json");root.add_child(app);await spin(20);menu=app.menu
 ck(menu.visible and menu.landing_action.has_focus(),"real Startup focus");fit_menu()
 await capture("empty")
 await tap(KEY_1);ck(menu.nickname_dialog.visible and menu.pending_create_slot==0 and not app.store.occupied(0),"actual keyboard creates nickname form")
 menu.nickname_input.text="Атлет";menu.nickname_input.text_changed.emit("Атлет");menu.nickname_dialog.ok.pressed.emit()
 for n in 360:
  if is_instance_valid(app.game) and app.game.session_ready:break
  await process_frame
 ck(is_instance_valid(app.game) and app.game.session_ready and app.store.occupied(0) and app.game.height_cm==167,"actual native new career, durable 167")
 if not is_instance_valid(app.game) or not app.game.session_ready:quit(3);return
 app.game.strength[0]=45.0;await app.game.leave_to_menu();await spin(16);menu=app.menu
 ck(menu.visible and not is_instance_valid(app.game) and float(app.store.read_slot(0).strength[0])==45.,"actual return saves exact career")
 fit_menu();await capture("occupied")
 await tap(KEY_1)
 for n in 360:
  if is_instance_valid(app.game) and app.game.session_ready:break
  await process_frame
 ck(is_instance_valid(app.game) and app.game.session_ready and app.game.height_cm==167 and float(app.game.strength[0])==45.,"actual native resume same slot")
 var f:=FileAccess.open(output.path_join(side+"-input.json"),FileAccess.WRITE);f.store_string(JSON.stringify({"side":side,"checks":checks,"bad":bad,"images":captures,"engine":Engine.get_version_info().string},"\t"));f.close()
 app.queue_free();await spin();print("EDITORIAL NATIVE MENU RESULT ",side," ",checks," checks, ",bad," failures");quit(1 if bad else 0)
