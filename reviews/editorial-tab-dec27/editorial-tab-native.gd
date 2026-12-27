extends SceneTree
const Start=preload("res://startup.gd")
const Slots=preload("res://save_slots.gd")
const Stations=preload("res://station_layout.gd")
const Shape=preload("res://anatomical_physique.gd")
const C=preload("res://career_composition.gd")
var side:=OS.get_environment("EDITORIAL_SIDE")
var output:=OS.get_environment("EDITORIAL_OUT")
var app:Node;var game:Node;var board:Control
var checks:=0;var bad:=0;var captures:Array=[]
func _initialize():call_deferred("go")
func spin(n:=8):
 for i in n:await process_frame
func ck(ok:bool,msg:String):
 checks+=1
 if not ok:bad+=1;printerr("FAIL ",msg)
func key(k:Key,on:bool):
 var e:=InputEventKey.new();e.physical_keycode=k;e.keycode=k;e.pressed=on;Input.parse_input_event(e);Input.flush_buffered_events()
func tap(k:Key):key(k,true);key(k,false)
func step(n:int):
 for i in n:game._physics_process(1./60.)
func click(c:Control):
 await spin();var pos:=c.get_global_rect().get_center();var m:=InputEventMouseMotion.new();m.position=pos;m.global_position=pos;root.push_input(m,true);await spin(1)
 var hovered:=root.gui_get_hovered_control();ck(hovered==c or (hovered!=null and c.is_ancestor_of(hovered)),"actual pointer reaches "+str(c.name))
 for on in [true,false]:
  var e:=InputEventMouseButton.new();e.position=pos;e.global_position=pos;e.button_index=MOUSE_BUTTON_LEFT;e.pressed=on;e.button_mask=MOUSE_BUTTON_MASK_LEFT if on else 0;root.push_input(e,true)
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
 print("NATIVE TAB ORIGINAL ",name," ",source)
func go():
 if side not in ["before","after"] or output.is_empty() or OS.get_name()!="Windows" or OS.get_environment("GITHUB_ACTIONS")!="true" or DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus" or RenderingServer.get_current_rendering_driver_name()!="d3d12" or not OS.get_user_data_dir().contains("dvor-editorial-tab-qa"):
  quit(2);return
 root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS;root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP;root.content_scale_size=Vector2i(1920,1080);root.content_scale_factor=.85
 var si:=DisplayServer.window_get_current_screen();var ss:=DisplayServer.screen_get_size(si);var pos:=DisplayServer.screen_get_position(si)
 root.size=Vector2i(mini(1280,ss.x-16),mini(720,ss.y-112));root.position=pos+Vector2i(maxi(0,(ss.x-root.size.x)/2),48)
 seed(42872);app=Start.new();var d:="user://editorial-native-tab-%d"%Time.get_ticks_usec();app.store=Slots.new(d,d+"/legacy.json");root.add_child(app);await spin();await app.start_slot(0,"Дворовой атлет");game=app.game
 ck(is_instance_valid(game) and game.session_ready and game.height_cm==167,"actual native saved career");if not is_instance_valid(game):quit(3);return
 game.set_process(false);game.set_physics_process(false);game.hud_text_index=2;game.apply_hud_text_scale();board=game.status_board
 var c:=C.stats(game.composition_v1,game.height_cm,game.growth,game.physique,float(game.local_pump.max()),game.Composition.conditioning(game.strength,game.endurance))
 tap(KEY_TAB);await spin();ck(board.visible and board.muscles.visible,"physical Tab opens actual muscle data")
 ck(board.summary.text.contains("%d см"%game.height_cm) and board.summary.text.contains("%.1f кг"%game.body_mass()) and board.summary.text.contains("%.1f%%"%c.fat_percent),"actual readouts")
 for i in 8:ck(board.muscle_names[i].text==Shape.REGION_NAMES[i] and board.muscle_values[i].text=="%.1f%%"%clampf(100.*float(c.regions[i])/game.Balance.MAX_GROWTH,0.,100.),"actual regional development")
 if side=="after":
  ck(board.art_column.visible and board.art_caption.text.contains("не текущая внешность"),"generated art honestly labelled on real native dashboard")
  ck(board.metric_strip.visible and board.metric_values[0].text=="167 см" and board.metric_values[1].text=="%.1f кг"%game.body_mass(),"real metric cards")
 await capture("muscles")
 await click(board.tabs.get_child(1));ck(board.performance.visible and board.grip.text.contains("%.1f"%game.grip_strength),"real strength page")
 for i in 6:ck(board.cells[i][1].text=="%.1f"%game.strength[i] and board.cells[i][2].text=="%.1f"%game.endurance[i],"actual strength/endurance")
 await capture("strength")
 board.scroll.scroll_vertical=999999;await spin();ck(board.body_details.visible and board.body_details.text.contains("Мышцы %.1f кг"%c.muscle_kg),"real old-scale detail kept")
 await capture("body-details")
 tap(KEY_TAB);var pt:=Stations.center(0)+Vector3(0,0,.65);game.walk_pos=pt;game.athlete.position=pt;game.refresh_hud();key(KEY_E,true);step(1);key(KEY_E,false);step(120)
 ck(game.mounted and game.exercise==9,"actual E mounts bar");await click(game.exercise_buttons[0]);ck(game.exercise==0 and not game.active,"actual pull-up choice")
 key(KEY_SPACE,true);step(10);tap(KEY_TAB);await spin();await click(board.tabs.get_child(2));ck(board.current_set.visible and game.active and game.reps==0,"actual partial set dose page")
 for i in 300:
  if game.reached_top or game.failed:break
  step(1)
 key(KEY_SPACE,false)
 for i in 300:
  if game.reps>0 or game.failed:break
  step(1)
 board.refresh();await spin();ck(game.reps==1 and not game.failed and board.current_set.visible,"real completed rep while board open")
 var dose:=Shape.region_doses(game.earned_growth,game.earned_visual_grip,game.exercise,game.grip);ck(dose.max()>0.,"real earned regional dose positive")
 for i in 8:ck(board.dose_values[i].text==board.dose_text(float(dose[i])),"exact current dose "+Shape.REGION_NAMES[i])
 ck(board.dose_legend.text.contains("не кг") and board.dose_legend.text.contains("в конце подхода"),"honest adaptation boundary")
 await capture("current-set")
 tap(KEY_ESCAPE);ck(not board.visible and game.active,"Esc closes only readout");game.finish_set();ck(not game.active,"actual finish")
 var f:=FileAccess.open(output.path_join(side+"-input.json"),FileAccess.WRITE);f.store_string(JSON.stringify({"side":side,"checks":checks,"bad":bad,"images":captures,"engine":Engine.get_version_info().string,"real_reps":1,"dose":dose},"\t"));f.close()
 app.queue_free();await spin();print("EDITORIAL NATIVE TAB RESULT ",side," ",checks," checks, ",bad," failures");quit(1 if bad else 0)
