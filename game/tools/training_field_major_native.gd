extends SceneTree
## Actual game HUD before and after the editorial change; no fabricated state.
const Game=preload("res://game.gd")
const Slots=preload("res://save_slots.gd")
const Stations=preload("res://station_layout.gd")
const Shape=preload("res://anatomical_physique.gd")
var game:Node
var checks:=0;var bad:=0;var states:Array=[];var captures:Array=[]
var side:=OS.get_environment("FIELD_SIDE")
var output:=OS.get_environment("FIELD_OUT")
var native:=OS.get_environment("FIELD_NATIVE")=="1"
var native_size:=Vector2i(int(OS.get_environment("FIELD_WIDTH")),int(OS.get_environment("FIELD_HEIGHT")))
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
func rep_top():
 for i in 300:
  if game.reached_top or game.failed:break
  step(1)
 ck(game.reached_top and not game.failed,"real concentric completed")
 key(KEY_SPACE,false)
 var before:int=game.reps
 for i in 300:
  if game.reps>before or game.failed:break
  step(1)
 ck(game.reps==before+1 and not game.failed,"real clean repetition")
# The original central-only A/B missed children with minimum sizes extending
# past the visible lanes. Inspect every actual side-panel control, including
# offscreen vertically scrolled items, not just the panel's parent rect.
func intersects(a:Rect2,b:Rect2)->bool:
 return a.intersection(b).get_area()>1.
func side_width(node:Control,span:Rect2,where:String):
 for child in node.get_children():
  if not child is Control or not child.is_visible_in_tree():continue
  var c:=child as Control;var rect:=c.get_global_rect()
  if not (c is HScrollBar or c is VScrollBar):
   ck(rect.position.x>=span.position.x-2. and rect.end.x<=span.end.x+2.,"bounded side x "+where+" "+str(c.name)+" "+str(rect)+" within "+str(span))
  if c is Label:
   var label:=c as Label
   ck(label.get_visible_line_count()>=label.get_line_count(),"all side text lines "+where+" "+label.text)
  if c is Button and not c.text.is_empty():
   var btn:=c as Button;var st:=btn.get_theme_stylebox("normal");var font:=btn.get_theme_font("font");var fs:=btn.get_theme_font_size("font_size")
   var arrow_width:=0.
   if btn is OptionButton:
    var icon:=btn.get_theme_icon("arrow");arrow_width=float(icon.get_width()) if icon!=null else 0.
   var width:=maxf(1.,btn.size.x-st.get_minimum_size().x-arrow_width)
   var wrapped:=font.get_multiline_string_size(btn.text,HORIZONTAL_ALIGNMENT_LEFT,width,fs)
   ck(wrapped.y+st.get_minimum_size().y<=btn.size.y+3.0,"full wrapped button height "+where+" "+btn.text+" "+str(wrapped)+" in "+str(btn.size))
  if c is ScrollContainer:
   var sc:=c as ScrollContainer;var scrollrect:=sc.get_global_rect();var vb:=sc.get_v_scroll_bar()
   if vb.visible:scrollrect.size.x-=vb.size.x
   ck(sc.clip_contents and sc.scroll_horizontal==0,"side scroller bounded, no hidden horizontal navigation")
   side_width(sc,scrollrect,where)
  else:side_width(c,span,where)

func side_proof(stage:String,px:float,top:Rect2,bottom:Rect2,hud:Rect2):
 if side!="after" or not game.mounted:return
 var right:Control=game.readiness_panel
 var right_rect:=right.get_global_rect()
 ck(hud.grow(1.).encloses(right_rect) and not intersects(right_rect,top) and not intersects(right_rect,bottom),"actual right panel fully visible/deck disjoint")
 ck(right.clip_contents and right.get_global_rect().grow(1.).encloses(game.readiness_title.get_global_rect()),"fixed readiness title rendered inside right")
 side_width(right,right_rect,"readiness")
 var rs:=right.find_child("FieldReadinessScroll",true,false) as ScrollContainer
 ck(rs!=null and rs.get_global_rect().grow(1.).encloses(game.readiness_summary.get_global_rect()),"default readiness summary fully inside visible right scroll")
 if not game.active and not game.readiness_expanded:
  for required:Control in [game.readiness_tip,game.readiness_toggle]:
   if required.is_visible_in_tree():ck(rs.get_global_rect().grow(1.).encloses(required.get_global_rect()),"default readiness guidance/action wholly visible")
 if game.left_panel.visible:
  var left:Control=game.left_panel;var lr:=left.get_global_rect()
  ck(hud.grow(1.).encloses(lr) and not intersects(lr,top) and not intersects(lr,bottom),"actual left panel fully visible/deck disjoint")
  ck(left.clip_contents and lr.grow(1.).encloses(game.station_heading.get_global_rect()) and lr.grow(1.).encloses(game.load_workbench.trigger.get_global_rect()),"fixed visible station header and workbench")
  side_width(left,lr,"station")
  var ls:=left.find_child("FieldStationScroll",true,false) as ScrollContainer
  ck(ls!=null and not ls.is_ancestor_of(game.station_heading) and ls.scroll_vertical==0,"station starts at top while header is fixed")
  var footer:=left.find_child("FieldStationScrollActions",true,false) as Control
  ck(footer!=null and lr.grow(1.).encloses(footer.get_global_rect()) and not intersects(footer.get_global_rect(),ls.get_global_rect()),"fixed footer visible outside scroll")
  ck(left.find_child("FieldScrollDown",true,false).is_visible_in_tree() and left.find_child("FieldScrollUp",true,false).is_visible_in_tree(),"visible explicit scroll controls")
  print("SIDE BOUNDS ",stage," px=",px," left ",lr," right ",right_rect," station scroll=",ls.scroll_vertical)
func layout(stage:String):
 var sizes:Array=[root.size] if native else [Vector2i(800,600),Vector2i(960,540),Vector2i(1024,768),Vector2i(1280,720),Vector2i(1920,1080)]
 for sz:Vector2i in sizes:
  if not native:root.size=sz
  for pref:int in ([2] if native else [0,1,2]):
   game.hud_text_index=pref;game.apply_hud_text_scale();game.refresh_hud();await frames()
   var px:=root.get_stretch_transform().get_scale().y;var top:Rect2=game.hud_tools.get_global_rect();var bottom:Rect2=game.bottom_panel.get_global_rect();var hud:Rect2=game.hud_root.get_global_rect()
   ck(hud.grow(2).encloses(top) and hud.grow(2).encloses(bottom) and top.end.y<bottom.position.y,"actual HUD remains separated "+stage+str(sz)+str(pref))
   if game.mounted:ck(game.counter.text==("%d повт."%game.reps) and game.output_state.text==("ПОДХОД" if game.active else "ПОДГОТОВКА"),"actual stage and repetition counter")
   if side=="after":
    side_proof(stage,px,top,bottom,hud)
    ck((bottom.position.y-top.end.y)*px>=4.0,"physical clear gap between the console and actions")
    for action:Button in [game.floor_button,game.rest_button,game.station_button,game.effort_button,game.finish_attempt,game.bag_button]:
     if action.is_visible_in_tree():
      ck(action.get_theme_font_size("font_size")*px>=11.5 and action.size.y*px>=24.,"actual readable input target "+action.text+" font "+str(action.get_theme_font_size("font_size")*px)+" height "+str(action.size.y*px)+" "+str(sz)+"/"+str(pref))
    if game.mounted:
     ck(game.training_header.get_node("FieldCard_result")!=null and game.training_header.get_node("FieldCard_best")!=null and game.training_header.get_node("FieldCard_movement")!=null,"separate actual scoreboard cards")
     ck(game.counter.get_theme_font_size("font_size")*px>=22. and game.movement_name.get_theme_font_size("font_size")*px>=15.,"actual score and exercise font")
    var strip:=game.hud_tools.get_meta("editorial_vitals") as Control;var labels:Array=strip.get_meta("readouts")
    ck(strip.is_visible_in_tree() and top.grow(1).encloses(strip.get_global_rect()),"persistent metric cards inside actual top")
    ck(labels[0].text=="%.1f кг · МАССА"%game.body_mass() and labels[1].text=="%d ккал"%roundi(game.nutrition.kcal),"current true body mass and remaining energy")
    for l:Label in labels:
     var card:=l.get_parent() as Control;var fpx:=l.get_theme_font_size("font_size")*px
     ck(card.get_global_rect().grow(1).encloses(l.get_global_rect()) and l.get_line_count()==1 and fpx>=12.5,"one-line readable actual vital "+l.name)
    if game.mounted and not game.active:
     var card:=game.exercise_focus.get_meta("editorial_region_card") as Control;var art:=card.get_meta("icon") as TextureRect
     var loads:=Shape.region_loads(game.exercise,game.grip);var index:=loads.find(loads.max());var atlas:=art.texture as AtlasTexture
     ck(card.is_visible_in_tree() and art.is_visible_in_tree() and int(art.get_meta("region"))==index and atlas.region.position==Vector2(index%4,floori(index/4.0))*Vector2(418.,470.5),"actual strongest planned region original art")
     ck(game.exercise_focus.text==Shape.training_focus(game.exercise,game.grip),"complete real coaching text retained")
   var gap:float=(bottom.position.y-top.end.y)*px;print("HUD GAP ",stage," ",sz," ",pref," ",gap)
 states.append({"stage":stage,"exercise":game.exercise,"reps":game.reps,"active":game.active,"mounted":game.mounted,"mass":game.body_mass(),"kcal":game.nutrition.kcal,"record":game.records.duplicate(true),"size":[root.size.x,root.size.y]})
 print("FIELD LIVE ",states[-1])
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
 print("NATIVE FIELD ORIGINAL ",name," ",source)
func go():
 if side not in ["before","after"] or output.is_empty() or not OS.get_user_data_dir().contains("dvor-editorial-field-qa"):quit(2);return
 if native and (OS.get_name()!="Windows" or OS.get_environment("GITHUB_ACTIONS")!="true" or DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus" or RenderingServer.get_current_rendering_driver_name()!="d3d12"):quit(3);return
 root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS;root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP;root.content_scale_size=Vector2i(1920,1080);root.content_scale_factor=.85;root.size=Vector2i(1280,720)
 if native:
  if native_size not in [Vector2i(800,600),Vector2i(960,540)]:quit(4);return
  root.mode=Window.MODE_WINDOWED;root.borderless=true;await frames(3);root.size=native_size;root.position=DisplayServer.screen_get_position(DisplayServer.window_get_current_screen());root.grab_focus();await frames();ck(root.size==native_size,"actual requested client size")
 seed(42872);game=Game.new();var d:="user://editorial-field-%d"%Time.get_ticks_usec();game.save_store=Slots.new(d,d+"/legacy.json");game.slot_index=1;root.add_child(game);await frames();game.set_process(false);game.set_physics_process(false);game.npc_crowd.set_process(false)
 var energy:float=game.nutrition.kcal;var mass:float=game.body_mass();await layout("walking");await capture("walking")
 var pt:=Stations.center(0)+Vector3(0,0,.65);game.walk_pos=pt;game.athlete.position=pt;game.refresh_hud();key(KEY_E,true);step(1);key(KEY_E,false);step(120);ck(game.mounted and game.exercise==9,"physical E enters real bar")
 await click(game.exercise_buttons[0]);ck(game.exercise==0 and not game.active,"real pull-up chosen");await layout("preparation")
 if side=="after":
  var ls:=game.left_panel.find_child("FieldStationScroll",true,false) as ScrollContainer
  var down:=game.left_panel.find_child("FieldScrollDown",true,false) as Button;var up:=game.left_panel.find_child("FieldScrollUp",true,false) as Button
  if native:ck(not down.disabled,"compact native list has explicit available down action")
  if not down.disabled:
   await click(down);ck(ls.scroll_vertical>0 and game.station_heading.is_visible_in_tree(),"real button scrolls options but fixed header stays")
   await click(up);ck(ls.scroll_vertical==0,"real up button returns list top")
 await capture("preparation")
 key(KEY_SPACE,true);step(10);ck(game.active and game.reps==0 and game.height>0,"actual initial partial");rep_top();ck(game.reps==1 and game.nutrition.kcal<energy and is_equal_approx(game.body_mass(),mass),"clean rep consumes real energy but permanent mass waits")
 await layout("one-rep");await capture("one-rep")
 tap(KEY_TAB);await frames();ck(game.status_board.visible and game.active,"physical Tab remains available in actual set");tap(KEY_ESCAPE);await frames();ck(not game.status_board.visible and game.active,"Esc only closes Tab")
 await click(game.finish_attempt);ck(not game.active,"real finish ends set");await layout("finished");await capture("finished")
 # Follow the same real athlete to bench prep and actual weight transaction.
 key(KEY_E,true);step(1);key(KEY_E,false);step(150);ck(not game.mounted,"physical E exited prior set")
 var bid:=Stations.TYPES.find(6);ck(bid>=0,"actual bench station exists")
 var bench:=Stations.center(bid)+Vector3(0,0,1.05);game.walk_pos=bench;game.athlete.position=bench;game.refresh_hud()
 key(KEY_E,true);step(1);key(KEY_E,false);step(120);game.refresh_hud();await frames();ck(game.mounted and game.exercise==6,"physical E enters bench")
 await layout("bench-preparation");await capture("bench-preparation")
 var w:Control=game.load_workbench;await click(w.trigger);ck(w.visible,"real workbench open")
 var old_load:float=game.mass;var old_cash:int=game.economy.balance;var key_index:int=game.PlateLoad.VALUES.find(10.)
 var chip:Button=w.chips[key_index];await frames()
 var hover:=InputEventMouseMotion.new();hover.position=chip.get_global_rect().get_center();hover.global_position=hover.position;root.push_input(hover,true);await frames()
 if side=="after":ck(int(w.get("pair_preview"))==key_index and w.detail.text.contains("→  "+str(roundi(old_load+20.))+" кг"),"actual legal pair preview on pointer "+str(w.get("pair_preview"))+" expected "+str(key_index)+" text "+w.detail.text)
 ck(game.mass==old_load and game.economy.balance==old_cash,"no mutation just by preview")
 await click(chip);ck(game.mass==old_load+20. and game.bench_stack.back()==10.,"actual two-plate transaction")
 await capture("bench-workbench")
 ledger.append({"mass_before":old_load,"mass_after":game.mass,"stack":game.bench_stack.duplicate(),"wallet":game.economy.balance,"body":game.body_mass(),"kcal":game.nutrition.kcal})
 await click(w.previous);ck(game.mass==old_load and game.economy.balance==old_cash,"actual remove restores load; no charges")
 tap(KEY_ESCAPE);await frames();ck(not w.visible and game.mounted,"Esc closes live console, not station")
 var f:=FileAccess.open(output.path_join(side+"-input.json"),FileAccess.WRITE);f.store_string(JSON.stringify({"side":side,"checks":checks,"bad":bad,"images":captures,"states":states,"ledger":ledger,"engine":Engine.get_version_info().string},"\t"));f.close()
 game.queue_free();await frames();print("EDITORIAL FIELD INPUT ",side," ",checks," checks, ",bad," failures");quit(1 if bad else 0)
