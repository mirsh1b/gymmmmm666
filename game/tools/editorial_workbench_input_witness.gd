extends SceneTree
# Physical input, actual equipment state, original native client pixels.
const Game=preload("res://game.gd")
const Slots=preload("res://save_slots.gd")
const Stations=preload("res://station_layout.gd")
var side:=OS.get_environment("WORKBENCH_SIDE")
var output:=OS.get_environment("WORKBENCH_OUT")
var native:=OS.get_environment("WORKBENCH_NATIVE")=="1"
var g:Node;var w:Control;var checks:=0;var bad:=0;var captures:Array=[];var states:Array=[]
func _initialize():call_deferred("go")
func ck(ok:bool,msg:String):
 checks+=1;if not ok:bad+=1;printerr("FAIL ",msg)
func spin(n:=8):
 for i in n:await process_frame
func key(k:Key,on:bool):
 var e:=InputEventKey.new();e.physical_keycode=k;e.keycode=k;e.pressed=on;Input.parse_input_event(e);Input.flush_buffered_events()
func tap(k:Key):key(k,true);key(k,false)
func step(n:int):
 for i in n:g._physics_process(1./60.)
func reveal(c:Control):
 var p:=c.get_parent()
 while p!=null:
  if p is ScrollContainer:p.ensure_control_visible(c)
  p=p.get_parent()
 await spin()
func click(c:Control):
 await reveal(c);var pos:=c.get_global_rect().get_center();var m:=InputEventMouseMotion.new();m.position=pos;m.global_position=pos;root.push_input(m,true);await spin(1)
 var hovered:=root.gui_get_hovered_control();ck(hovered==c or (hovered!=null and c.is_ancestor_of(hovered)),"actual pointer reaches "+str(c.name))
 for on in [true,false]:
  var e:=InputEventMouseButton.new();e.position=pos;e.global_position=pos;e.button_index=MOUSE_BUTTON_LEFT;e.pressed=on;e.button_mask=MOUSE_BUTTON_MASK_LEFT if on else 0;root.push_input(e,true)
 await spin()
func mount(kind:int,ex:int):
 if g.mounted:key(KEY_E,true);step(1);key(KEY_E,false);step(150)
 ck(not g.mounted,"physical E returned to yard")
 var id:=Stations.TYPES.find(kind);g.walk_pos=Stations.center(id)+Vector3(0,0,1.05);g.athlete.position=g.walk_pos;g.refresh_hud()
 key(KEY_E,true);step(1);key(KEY_E,false);step(120);g.refresh_hud();await spin()
 ck(g.mounted and g.station==kind,"physical E enters real station "+str(kind))
 if g.exercise!=ex:await click(g.exercise_buttons[ex])
 ck(g.exercise==ex,"real exercise selected "+str(ex))
 await click(w.trigger);ck(w.visible and w.selected_ex==ex,"actual workbench opens")
func truth(label:String):
 var bar:bool=w.weight_kind in ["bench","squat","ez"];var ez:bool=w.weight_kind=="ez"
 var box:Rect2=w.get_global_rect().grow(2);var card:Rect2=w.panel.get_global_rect().grow(2)
 ck(box.encloses(w.panel.get_global_rect()) and card.encloses(w.close.get_global_rect()),"real panel and close fit")
 if side=="after":
  var art:=w.art_large.texture as AtlasTexture;var idx:int=w.ART_KINDS.find(w.weight_kind)
  ck(art!=null and art.atlas==w.EQUIPMENT_ART and art.region.position==Vector2(idx%4,floori(idx/4.0))*Vector2(256,288),"actual matching ImageGen equipment photo")
  ck(w.art_box.visible!=w.art_small.visible and (w.art_large.is_visible_in_tree() or w.art_small.is_visible_in_tree()),"actual responsive artwork")
  if bar:
   var stack:Array=g.scott_stack if ez else (g.squat_stack if w.weight_kind=="squat" else g.bench_stack)
   var used:int=g.FreeWeights.scott_used_mm(stack) if ez else g.PlateLoad.used_mm(stack);var cap:int=g.FreeWeights.SCOTT_SLEEVE_MM if ez else g.PlateLoad.SLEEVE_MM
   ck(w.sleeve.stack==stack and w.sleeve.occupied==used and w.sleeve.capacity==cap,"actual loaded ordered diagram")
   ck(w.capacity_meter.value==used and w.capacity_meter.max_value==cap and w.capacity_label.text.contains(str(used)+"/"+str(cap)),"actual exact capacity meter")
   ck(card.encloses(w.sleeve.get_global_rect()) and card.encloses(w.capacity_meter.get_global_rect()),"actual diagram and meter fit")
 for b:Button in w.find_children("*","Button",true,false):
  if b.is_visible_in_tree() and w.panel.is_ancestor_of(b):ck(card.encloses(b.get_global_rect()),"actual full weight target "+b.text)
 states.append({"state":label,"exercise":g.exercise,"kg":g.mass,"size":[root.size.x,root.size.y],"bench":g.bench_stack.duplicate(),"squat":g.squat_stack.duplicate(),"scott":g.scott_stack.duplicate()})
 print("WORKBENCH LIVE ",states[-1])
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
 print("NATIVE WORKBENCH ORIGINAL ",name," ",source)
func go():
 if side not in ["before","after"] or output.is_empty() or not OS.get_user_data_dir().contains("dvor-editorial-workbench-qa"):quit(2);return
 if native and (OS.get_name()!="Windows" or OS.get_environment("GITHUB_ACTIONS")!="true" or DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus" or RenderingServer.get_current_rendering_driver_name()!="d3d12"):quit(3);return
 root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS;root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP;root.content_scale_size=Vector2i(1920,1080);root.content_scale_factor=.85;root.size=Vector2i(1280,720)
 if native:
  root.mode=Window.MODE_WINDOWED;root.borderless=true;await spin(3)
  root.size=Vector2i(1024,600);root.position=DisplayServer.screen_get_position(DisplayServer.window_get_current_screen());root.grab_focus();await spin()
 g=Game.new();var d:="user://editorial-workbench-%d"%Time.get_ticks_usec();g.save_store=Slots.new(d,d+"/legacy.json");g.slot_index=1;root.add_child(g);await spin();g.set_process(false);g.set_physics_process(false);g.npc_crowd.set_process(false);w=g.load_workbench
 var durable:Dictionary=g.physique.duplicate(true);var cash:int=g.economy.balance;var strength:Array=g.strength.duplicate()
 var sizes:Array=[root.size] if native else [Vector2i(800,600),Vector2i(1280,720),Vector2i(1920,1080)]
 for sz:Vector2i in sizes:
  if not native:root.size=sz
  g.hud_text_index=2;g.apply_hud_text_scale();await spin()
  await mount(6,6)
  # The normal first career starts with its actual default loaded bar.
  # Remove that real stack by the actual previous-pair button.
  for i in g.bench_stack.size():await click(w.previous)
  var base:float=g.mass;ck(is_equal_approx(base,g.PlateLoad.BAR),"actual empty baseline bench")
  for value:float in g.PlateLoad.for_weight(g.PlateLoad.MAX_TOTAL):await click(w.chips[g.PlateLoad.VALUES.find(value)])
  ck(g.mass==525. and g.PlateLoad.used_mm(g.bench_stack)==478,"actual 525 kg attained with real pairs")
  truth("bench525");await capture("bench525")
  for i in g.bench_stack.size():await click(w.previous)
  ck(g.mass==base,"actual pair removals return bench to empty");tap(KEY_ESCAPE);await spin();ck(not w.visible and g.mounted,"physical Escape closes only workbench")
  await mount(22,22);var squat:float=g.mass;await click(w.chips[g.PlateLoad.VALUES.find(25.)]);ck(g.mass==squat+50.,"actual squat pair")
  truth("squat");await capture("squat")
  var loaded:float=g.mass;tap(KEY_KP_ADD);await spin();ck(g.mass>loaded,"physical keypad squat increase");tap(KEY_KP_SUBTRACT);await spin();ck(g.mass==loaded,"physical keypad squat decrease")
  await click(w.previous);tap(KEY_ESCAPE);await spin()
  await mount(23,23)
  for i in g.scott_stack.size():await click(w.previous)
  # Two 10 and two 5 kg pairs: the real 8+2*(10+10+5+5)=68kg
  # legacy stack: only the old client treats four pairs as an absolute limit.
  for value:float in [10.,10.,5.,5.]:await click(w.chips[g.FreeWeights.SCOTT_VALUES.find(value)])
  ck(g.mass==68. and g.scott_stack.size()==4 and w.chips[0].disabled==(side=="before"),"same physical 68 kg set; only the old client stops after four pairs")
  truth("scott68");await capture("scott68")
  for i in 4:await click(w.previous)
  tap(KEY_ESCAPE);await spin()
  await mount(24,24);var old:float=g.mass;await click(w.up);ck(g.mass>old and w.mass.text.contains("одна гантель"),"actual single dumbbell mass")
  truth("dumbbell");await capture("dumbbell")
  await click(w.down);ck(g.mass==old,"actual dumbbell return");tap(KEY_ESCAPE);await spin()
 ck(g.physique==durable and g.strength==strength and g.economy.balance==cash,"equipment preparation never grants/spends permanent progression")
 var f:=FileAccess.open(output.path_join(side+"-input.json"),FileAccess.WRITE);f.store_string(JSON.stringify({"side":side,"checks":checks,"bad":bad,"images":captures,"states":states,"engine":Engine.get_version_info().string},"\t"));f.close()
 g.queue_free();await spin();print("EDITORIAL WORKBENCH INPUT ",side," ",checks," checks, ",bad," failures");quit(1 if bad else 0)
