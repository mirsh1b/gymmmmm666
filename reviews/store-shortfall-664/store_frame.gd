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
 root.size=Vector2i(1280,720)
 seed(20261226)
 var app=S.new();var d:="user://isolated-proof-profile"
 app.store=Slots.new(d,d+"/unused.json");root.add_child(app);await spin(3)
 print("SHOP PROBE startup")
 await app.start_slot(0,"Игрок")
 var g=app.game
 if not is_instance_valid(g) or not g.session_ready:quit(4);return
 g.set_process(false);g.set_physics_process(false)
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
 await RenderingServer.frame_post_draw
 var im:=root.get_texture().get_image()
 if im==null or im.is_empty() or im.get_size()!=Vector2i(1280,720):quit(8);return
 var path=output.path_join("shop-"+side+".png")
 if im.save_png(path)!=OK:quit(9);return
 var xf:=bag.get_viewport_transform();var tr:=xf*tile.get_global_rect();var br:=xf*bag.get_global_rect()
 var meta={"side":side,"viewport":[im.get_width(),im.get_height()],"os":OS.get_name(),"engine":Engine.get_version_info().string,"renderer":RenderingServer.get_current_rendering_method(),"adapter":RenderingServer.get_video_adapter_name(),"display":DisplayServer.get_name(),"wallet":wallet,"price":b.text,"title":sh.item_title("3:8"),"disabled":b.disabled,"text":bag.text,"full_tooltip":bag.tooltip_text,"font_size":bag.get_theme_font_size("font_size"),"tile_rect": [tr.position.x,tr.position.y,tr.size.x,tr.size.y],"status_rect":[br.position.x,br.position.y,br.size.x,br.size.y],"sha256":FileAccess.get_sha256(path)}
 var f:=FileAccess.open(output.path_join("shop-"+side+".json"),FileAccess.WRITE);f.store_string(JSON.stringify(meta,"  "));f.close()
 print("SHOP ACTUAL FRAME ",meta)
 quit()
