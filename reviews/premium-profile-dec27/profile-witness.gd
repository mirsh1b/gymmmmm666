extends SceneTree
const Start=preload("res://startup.gd")
const Slots=preload("res://save_slots.gd")
const PC=preload("res://pc_desktop.gd")
var game:Node;var checks:=0;var bad:=0;var results:Array=[]
var side:=OS.get_environment("PROFILE_SIDE");var output:=OS.get_environment("PROFILE_OUT")
var native:=OS.get_environment("PROFILE_NATIVE")=="1";var captures:Array=[]
func _initialize():call_deferred("go")
func spin(n:=5):
 for i in n:await process_frame
func ck(ok:bool,msg:String):
 checks+=1;if not ok:bad+=1;printerr("FAIL ",msg)
func key(k:Key):
 for down in [true,false]:
  var ev:=InputEventKey.new();ev.keycode=k;ev.physical_keycode=k;ev.pressed=down;Input.parse_input_event(ev);Input.flush_buffered_events();await spin(1)
 await spin()
func pad(k:JoyButton):
 for down in [true,false]:
  var ev:=InputEventJoypadButton.new();ev.device=0;ev.button_index=k;ev.pressed=down;ev.pressure=1. if down else 0.;Input.parse_input_event(ev);Input.flush_buffered_events();await spin(1)
 await spin()
func click(c:Control):
 await spin();var pos:=c.get_global_rect().get_center();var m:=InputEventMouseMotion.new();m.position=pos;m.global_position=pos;root.push_input(m,true);await spin(2)
 var hovered:=root.gui_get_hovered_control();ck(hovered==c or (hovered!=null and c.is_ancestor_of(hovered)),"real hover "+str(c.name))
 for down in [true,false]:
  var ev:=InputEventMouseButton.new();ev.position=pos;ev.global_position=pos;ev.button_index=MOUSE_BUTTON_LEFT;ev.pressed=down;ev.button_mask=MOUSE_BUTTON_MASK_LEFT if down else 0;root.push_input(ev,true)
 await spin()
func scroll_bottom(sc:ScrollContainer):
 var pos:=sc.get_global_rect().get_center();var m:=InputEventMouseMotion.new();m.position=pos;m.global_position=pos;root.push_input(m,true)
 for i in 12:
  for down in [true,false]:
   var ev:=InputEventMouseButton.new();ev.position=pos;ev.global_position=pos;ev.button_index=MOUSE_BUTTON_WHEEL_DOWN;ev.factor=2.;ev.pressed=down;root.push_input(ev,true)
  await spin(2)
func fits_label(v:Label)->bool:
 var w:=v.get_theme_font("font").get_string_size(v.text,HORIZONTAL_ALIGNMENT_LEFT,-1,v.get_theme_font_size("font_size")).x
 return v.get_line_count()==1 and v.get_visible_line_count()==1 and v.size.x+1>=w
func fits_button(v:Button)->bool:
 var w:=v.get_theme_font("font").get_string_size(v.text,HORIZONTAL_ALIGNMENT_LEFT,-1,v.get_theme_font_size("font_size")).x+v.get_theme_stylebox("normal").get_minimum_size().x
 if v.icon!=null:
  var mw:=v.get_theme_constant("icon_max_width");w+=minf(v.icon.get_width(),mw) if mw>0 else v.icon.get_width();w+=v.get_theme_constant("h_separation")
 return v.size.x+1>=w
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
func go():
 if side not in ["before","after"] or output.is_empty() or not OS.get_user_data_dir().contains("dvor-premium-profile-qa"):quit(2);return
 if native and (OS.get_name()!="Windows" or OS.get_environment("GITHUB_ACTIONS")!="true" or DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus" or RenderingServer.get_current_rendering_driver_name()!="d3d12"):quit(4);return
 root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS;root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP;root.content_scale_size=Vector2i(1920,1080);root.content_scale_factor=.85;root.size=Vector2i(1280,720)
 seed(42872);var app:=Start.new();var d:="user://profile-%d"%Time.get_ticks_usec();app.store=Slots.new(d,d+"/legacy.json");root.add_child(app);await spin();await app.start_slot(0,"Мария");game=app.game
 if not is_instance_valid(game) or not game.session_ready:quit(3);return
 game.set_process(false);game.set_physics_process(false);var original:Dictionary=game.economy.snapshot();var body:Dictionary=game.physique.duplicate(true);var before_game:Dictionary={"strength":game.strength.duplicate(),"endurance":game.endurance.duplicate(),"growth":game.growth,"height":game.height_cm,"mass":game.body_mass()}
 if native:
  root.mode=Window.MODE_WINDOWED;root.borderless=true;await spin(3);root.size=Vector2i(1024,600)
  var si:=DisplayServer.window_get_current_screen();root.position=DisplayServer.screen_get_position(si);root.grab_focus();await spin(8)
  var actual:=DisplayServer.window_get_size();var screen:=Rect2i(DisplayServer.screen_get_position(si),DisplayServer.screen_get_size(si));var client:=Rect2i(DisplayServer.window_get_position(),actual)
  print("NATIVE actual geometry: requested=1024x600 root=",root.size," client=",client," desktop=",screen," focus=",DisplayServer.window_is_focused())
  if actual.x<800 or actual.y<450 or not screen.encloses(client) or not DisplayServer.window_is_focused():quit(5);return
 var sizes:Array=[root.size] if native else [Vector2i(800,600),Vector2i(1280,720),Vector2i(1920,1080)]
 for sz:Vector2i in sizes:
  root.size=sz;await spin()
  var prefs:Array=[2] if native else [1,0,2]
  for idx:int in prefs:
   game.hud_text_index=idx;game.apply_hud_text_scale();game.refresh_hud();await spin()
   await key(KEY_ESCAPE);ck(game.pause_panel.visible,"physical Esc opens real pause");await click(game.pause_profile_button);ck(game.character_panel.visible and not game.pause_panel.visible,"real profile entry")
   var px:=root.get_stretch_transform().get_scale().y;var outer:Rect2=game.card_shell.get_global_rect();var sc:ScrollContainer=game.card_scroll;var clip:=sc.get_global_rect();var close:Button=game.character_summary.get_parent().get_child(-1);var heading:Label=game.character_summary
   ck(outer.grow(1).encloses(heading.get_global_rect()) and outer.grow(1).encloses(close.get_global_rect()) and not heading.get_global_rect().grow(-1).intersects(close.get_global_rect().grow(-1)),"title & exit physically separate")
   ck(fits_button(close) and close.focus_mode==Control.FOCUS_ALL,"exit full text and focus")
   var regions:=0;var min_region:=1000.;var min_bar:=1000.;var num:=0
   for i in 8:
    var bar:ProgressBar=game.character_bars[i];var name_label:Label=bar.get_parent().get_child(0);var val:Label=game.character_values[i]
    ck(fits_label(name_label) and fits_label(val) and val.text.ends_with("%") and float(val.text.trim_suffix("%"))>=0.,"real region value fits "+name_label.text)
    ck(absf(float(val.text.trim_suffix("%"))-bar.value)<.051,"bar matches actual value")
    if clip.grow(1).encloses(name_label.get_global_rect()) and clip.grow(1).encloses(val.get_global_rect()) and clip.grow(1).encloses(bar.get_global_rect()):regions+=1
    min_region=minf(min_region,name_label.get_theme_font_size("font_size")*px);min_bar=minf(min_bar,bar.size.x*px)
   ck(regions==8,"all eight regions above scroll boundary")
   if native:ck(game.card_buttons.visible,"native distinct compact profile pages");await capture("muscles")
   if game.card_buttons.visible:
    var a:Button=game.card_buttons.get_child(0);var b:Button=game.card_buttons.get_child(1)
    ck(fits_button(a) and fits_button(b),"actual full tab labels and icons fit")
    await click(b);ck(game.profile_tab==1 and game.profile_sheets[1].visible and not game.profile_sheets[0].visible,"mouse chooses numeric profile")
    a.grab_focus();await key(KEY_ENTER);ck(game.profile_tab==0 and game.profile_sheets[0].visible,"physical Enter chooses development")
    await key(KEY_RIGHT);ck(b.has_focus(),"physical right reaches adjacent tab")
    await pad(JOY_BUTTON_A);ck(game.profile_tab==1 and game.profile_sheets[1].visible,"joypad A chooses characteristics")
   else:ck(game.profile_sheets[0].visible and game.profile_sheets[1].visible,"wide desktop both complete cards")
   clip=sc.get_global_rect();for v:Label in game.character_strength:
    ck(fits_label(v),"strength number fits")
    if clip.grow(1).encloses(v.get_global_rect()):num+=1
   for v:Label in game.character_endurance:ck(fits_label(v),"endurance number fits")
   ck(game.character_stats[0].text=="%d см"%game.height_cm and game.character_stats[1].text=="%.1f кг"%game.body_mass(),"current height/mass actual")
   if sz.x>=1280:ck(num==6,"all six performance figures in first view")
   if native:await capture("characteristics")
   await scroll_bottom(sc)
   ck(sc.get_global_rect().grow(2).encloses(game.character_stats[4].get_global_rect()) or sc.get_v_scroll_bar().max_value<=sc.get_v_scroll_bar().page,"real scroll reaches body details")
   var icons:=0;var strips:=0
   for n in game.card_shell.find_children("*","Control",true,false):
    if n.has_meta("profile_strip"):strips+=1
    if n.has_meta("profile_symbol") or (n is Button and n.icon!=null):icons+=1
   if side=="after":ck(strips==24 and icons>=7,"editorial actual profile real controls")
   results.append({"size":[sz.x,sz.y],"pref":PC.HUD_TEXT[idx],"region_first":regions,"numeric_first":num,"region_font_px":min_region,"bar_width_min_px":min_bar,"title_font_px":heading.get_theme_font_size("font_size")*px,"title_lines":heading.get_line_count(),"title":heading.text,"strip_count":strips,"icon_count":icons})
   if idx==0:await pad(JOY_BUTTON_B)
   elif idx==2:await click(close)
   else:await key(KEY_ESCAPE)
   await spin(8);ck(not game.character_panel.visible and game.pause_panel.visible and game.session_ready,"real profile back restores its actual pause parent")
   await key(KEY_ESCAPE);ck(not game.character_panel.visible and not game.pause_panel.visible and game.session_ready,"physical Esc resumes live career")
 ck(game.economy.snapshot()==original and game.physique==body and game.strength==before_game.strength and game.endurance==before_game.endurance and game.growth==before_game.growth and game.height_cm==before_game.height and game.body_mass()==before_game.mass,"profile never mutates career")
 var f:=FileAccess.open(output.path_join(side+"-input.json"),FileAccess.WRITE);f.store_string(JSON.stringify({"checks":checks,"bad":bad,"results":results,"images":captures,"native":native,"side":side,"engine":Engine.get_version_info().string},"\t"));f.close();app.queue_free();await spin();print("PREMIUM PROFILE RESULT ",side," ",checks," checks, ",bad," failures");quit(1 if bad else 0)
