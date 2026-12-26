extends SceneTree
const S=preload("res://startup.gd")
const Slots=preload("res://save_slots.gd")
const Map=preload("res://district_map.gd")
var output:=OS.get_environment("SHOP_EVIDENCE_OUT")
var side:=OS.get_environment("SHOP_EVIDENCE_SIDE")
func _initialize():
 call_deferred("go")
func spin(n:int):
 for i in n: await process_frame
func go():
 if side not in ["before","after"] or output.is_empty() or not OS.get_user_data_dir().contains("dvor-shop-audit-664"):
  quit(3);return
 root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
 root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP
 root.content_scale_size=Vector2i(1920,1080)
 root.content_scale_factor=.85
 root.size=Vector2i(1024,600)
 seed(20261226)
 var app=S.new();var d:="user://isolated-proof-profile"
 app.store=Slots.new(d,d+"/unused.json");root.add_child(app);await spin(3)
 print("SHOP PROBE startup")
 await app.start_slot(0,"Игрок")
 var g=app.game
 if not is_instance_valid(g) or not g.session_ready:quit(4);return
 g.set_process(false);g.set_physics_process(false)
 var native:=DisplayServer.get_name()!="headless"
 if native:
  if OS.get_name()!="Windows" or OS.get_environment("GITHUB_ACTIONS")!="true" or RenderingServer.get_current_rendering_driver_name()!="d3d12":quit(10);return
  root.mode=Window.MODE_WINDOWED;root.borderless=true;await spin(3);root.size=Vector2i(1024,600)
  var si:=DisplayServer.window_get_current_screen()
  root.position=DisplayServer.screen_get_position(si)
  root.grab_focus()
  await spin(4)
 var wallet:int=g.economy.balance
 g.hud_text_index=2;g.apply_hud_text_scale();g.refresh_hud()
 if g.PCSettings.HUD_TEXT[2]!=1.3 or wallet!=200:printerr("unexpected fixture ",wallet);quit(5);return
 g.athlete.position=Map.SHOP_POINTS["sports"];g.walk_pos=g.athlete.position
 var sh=g.campus_shop
 if not sh.enter():quit(6);return
 await spin(5)
 var tile:Control=sh.product_rows["3:8"];tile.grab_focus();await spin(8)
 var bag:Label=sh.stocks["3:8"];var b:Button=sh.buttons["3:8"]
 var expected:="Не хватает 40 ₽" if side=="before" else "Ещё 40 ₽"
 if not (bag.text==expected and b.disabled and b.text.contains("240") and wallet==g.economy.balance and tile.has_focus()):
  printerr("FAILED screenshot state ",bag.text," ",b.text);quit(7);return
 print("SHOP PROBE ready ",side," ",bag.text)
 if DisplayServer.get_name()=="headless":
  print("SHOP HEADLESS PREFLIGHT ONLY, NO RASTER");quit(0);return
 RenderingServer.force_draw(true,1./60.);await spin(3);RenderingServer.force_draw(true,1./60.)
 var im:=root.get_texture().get_image()
 var raw:=im.get_size() if im!=null and not im.is_empty() else Vector2i.ZERO
 var si:=DisplayServer.window_get_current_screen();var screen:=Rect2i(DisplayServer.screen_get_position(si),DisplayServer.screen_get_size(si))
 var client:=Rect2i(DisplayServer.window_get_position(),DisplayServer.window_get_size())
 print("SHOP ACTUAL geometry: root=",root.size," raw=",raw," client=",client," desktop=",screen," focus=",DisplayServer.window_is_focused()," transform=",root.get_stretch_transform())
 var capture_source:="actual game GPU framebuffer"
 if not screen.encloses(client) or not DisplayServer.window_is_focused():printerr("Focused client was not fully on the dedicated desktop");quit(12);return
 if raw!=client.size:
  if not screen.encloses(client) or not DisplayServer.window_is_focused():printerr("Exact focused Windows client not fully inside dedicated desktop");quit(12);return
  im=DisplayServer.screen_get_image_rect(client);capture_source="actual focused Windows client pixels on isolated CI"
 if im==null or im.is_empty() or im.get_size()!=client.size:printerr("Exact Windows client raster unavailable");quit(8);return
 var lo:=1.;var hi:=0.
 for i in range(3,im.get_width(),37):
  for j in range(3,im.get_height(),29):
   var lum:=im.get_pixel(i,j).get_luminance();lo=minf(lo,lum);hi=maxf(hi,lum)
 if hi-lo<0.24:printerr("Uniform frame");quit(13);return
 var path=output.path_join("shop-"+side+".png")
 if im.save_png(path)!=OK:quit(9);return
 var xf:=bag.get_viewport_transform();var tr:=xf*tile.get_global_rect();var br:=xf*bag.get_global_rect()
 var meta={"source":capture_source,"raw_size":[raw.x,raw.y],"client_position":[client.position.x,client.position.y],"driver":RenderingServer.get_current_rendering_driver_name(),"side":side,"viewport":[im.get_width(),im.get_height()],"os":OS.get_name(),"engine":Engine.get_version_info().string,"renderer":RenderingServer.get_current_rendering_method(),"adapter":RenderingServer.get_video_adapter_name(),"display":DisplayServer.get_name(),"wallet":wallet,"price":b.text,"title":sh.item_title("3:8"),"disabled":b.disabled,"text":bag.text,"full_tooltip":bag.tooltip_text,"font_size":bag.get_theme_font_size("font_size"),"tile_rect": [tr.position.x,tr.position.y,tr.size.x,tr.size.y],"status_rect":[br.position.x,br.position.y,br.size.x,br.size.y],"sha256":FileAccess.get_sha256(path)}
 var f:=FileAccess.open(output.path_join("shop-"+side+".json"),FileAccess.WRITE);f.store_string(JSON.stringify(meta,"  "));f.close()
 print("SHOP ACTUAL FRAME ",meta)
 if client.size!=Vector2i(1024,600):printerr("Retained genuine diagnostic at actual dimensions; not the 1024x600 target");quit(11);return
 quit()
