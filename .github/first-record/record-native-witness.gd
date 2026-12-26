extends SceneTree
const Start=preload('res://startup.gd')
const Slots=preload('res://save_slots.gd')
const Stations=preload('res://station_layout.gd')
var native:=OS.get_environment('RECORD_NOTICE_NATIVE')=='1'
var variant:=OS.get_environment('RECORD_NOTICE_SIDE')
var images:Array=[]
var g:Node
var out:=OS.get_environment('DVOR_UI_AUDIT_OUT')
var pointers:Array=[];var states:Array=[];var checks:=0;var bad:=0
func _initialize()->void:call_deferred('run')
func ck(x:bool,m:String):
 checks+=1;if not x:bad+=1;printerr('RECORD FAIL ',m)
func frames(n:=6):
 for i in n:await process_frame
func step(n:int):
 for i in n:g._physics_process(1./60.)
func key(k:Key,on:bool):
 var e:=InputEventKey.new();e.physical_keycode=k;e.keycode=k;e.pressed=on;Input.parse_input_event(e);Input.flush_buffered_events()
func click(c:Control):
 await frames()
 var pos:=c.get_global_rect().get_center();var m:=InputEventMouseMotion.new();m.position=pos;m.global_position=pos;root.push_input(m,true);await frames(1)
 var under:=root.gui_get_hovered_control()
 pointers.append({'expected':str(c.name),'hovered':str(under.get_path()) if under else '-','center':[pos.x,pos.y]})
 ck(under==c or (under!=null and c.is_ancestor_of(under)),'actual pointer reached '+str(c.name))
 for on in [true,false]:
  var e:=InputEventMouseButton.new();e.button_index=MOUSE_BUTTON_LEFT;e.position=pos;e.global_position=pos;e.pressed=on;e.button_mask=MOUSE_BUTTON_MASK_LEFT if on else 0;root.push_input(e,true)
 await frames()
func same_history(a:Array,b:Array)->bool:
 # JSON stores numeric values without preserving GDScript int/float types.
 if a.size()!=b.size():return false
 for j in a.size():
  if not (a[j] is Array and b[j] is Array) or a[j].size()!=b[j].size():return false
  for k in a[j].size():
   if float(a[j][k])!=float(b[j][k]):return false
 return true
func size_font(wh:Vector2i):
 if native:
  # Correct the real window frame, not the captured bitmap. Two corrections
  # at most after a normal request, and keep the actual size in the receipt.
  var requested:=wh
  for n in 3:
   var measured:=DisplayServer.window_get_size()
   if measured==wh:break
   if n>0:requested+=wh-measured
   print('RECORD_CLIENT request ',requested,' measured ',measured,' desired ',wh)
   DisplayServer.window_set_size(requested);await frames(6)
  ck(DisplayServer.window_get_size()==wh,'measured native client actual '+str(DisplayServer.window_get_size())+' wanted '+str(wh))
 else:root.size=wh;await frames();ck(root.size==wh,'actual test viewport '+str(wh))
 g.hud_text_index=2;g.apply_hud_text_scale();g.refresh_hud();await frames();ck(is_equal_approx(g.PCSettings.HUD_TEXT[g.hud_text_index],1.3),'actual 130%')
func geom(tag:String):
 await frames();var px:=root.get_stretch_transform().get_scale().y;var p={};var controls:Array=[]
 for name in ['record_popup','hud_tools','bottom_panel','left_panel','readiness_panel']:
  var n:Control=g.get(name);var rect:=n.get_global_rect();p[name]=[n.is_visible_in_tree(),[rect.position.x*px,rect.position.y*px,rect.size.x*px,rect.size.y*px]]
  for l in n.find_children('*','Control',true,false):
   if l.is_visible_in_tree() and (l is Label or l is Button) and not l.text.is_empty():controls.append([name,l.text,l.get_theme_font_size('font_size')*px,l.get_line_count() if l is Label else 0,l.get_visible_line_count() if l is Label else 0])
 var rec:=g.record_popup as Control;states.append({'stage':tag,'wh':[root.size.x,root.size.y],'panels':p,'controls':controls,'notice_parent':str(rec.get_parent().get_path()),'notice_in_top':rec.get_parent()==g.hud_top,'notice_in_side':rec.get_parent()==g.readiness_panel.get_parent(),'record_text':g.record_popup_text.text,'record_timer':g.record_popup_time,'history':g.record_history.duplicate(true),'records':g.records.duplicate(true),'active':g.active,'reps':g.reps,'wallet':g.economy.balance});print('RECORD ',tag,' ',root.size,' actual record=',g.record_popup_text.text,' timer=',g.record_popup_time)
func rep():
 key(KEY_SPACE,true);step(7);ck(g.active and g.reps==0 and not g.failed,'physical Space starts set')
 for i in 300:
  if g.reached_top or g.failed:break
  step(1)
 key(KEY_SPACE,false)
 for i in 300:
  if g.reps>0 or g.failed:break
  step(1)
 ck(g.reps==1 and not g.failed,'real clean rep')
func verify_record_geometry():
 var px:float=root.get_stretch_transform().get_scale().y;var top:Rect2=g.hud_tools.get_global_rect();var bottom:Rect2=g.bottom_panel.get_global_rect();var toast:Rect2=g.record_popup.get_global_rect();var ready:Rect2=g.readiness_panel.get_global_rect();var left:Rect2=g.left_panel.get_global_rect()
 var f:float=g.record_popup_text.get_theme_font_size('font_size')*px
 ck(g.record_popup_text.get_line_count()==g.record_popup_text.get_visible_line_count(),'all actual result lines visible')
 if variant=='before':
  ck(g.record_popup.get_parent()==g.hud_top and (bottom.position.y-toast.end.y)*px < -8.0,'original live record intersects the bottom panel')
 else:
  ck(g.record_popup.get_parent()==g.readiness_panel.get_parent(),'same notice below readiness')
  ck((bottom.position.y-top.end.y)*px>8 and (toast.position.x-bottom.end.x)*px>8 and (toast.position.y-ready.end.y)*px>=5 and (bottom.position.x-left.end.x)*px>8,'clear physical separations in four directions')
  ck(f>=13.0 and f<17.0,'native record line uses legible physical size')
func save_frame(desired:Vector2i,stage:String):
 if not native:return
 var wh:=DisplayServer.window_get_size();var exact:=wh==desired
 if wh.x<=0 or wh.y<=0:ck(false,'no physical client');return
 # Render only the requested moments, not thousands of software D3D12 frames.
 RenderingServer.force_draw(true,1./60.);await frames(2);RenderingServer.force_draw(true,1./60.)
 var im:=root.get_texture().get_image();var source:='exact root render texture'
 if im==null or im.is_empty() or im.get_size()!=wh:
  # Godot may return only the 16:9 drawable (e.g. at 800x600). Only on a
  # dedicated CI Windows desktop read the exact focused client area, black
  # bars included. Never synthesize bars, resize or substitute a screenshot.
  var pos:=DisplayServer.window_get_position();var screen:=DisplayServer.window_get_current_screen();var sr:=Rect2i(DisplayServer.screen_get_position(screen),DisplayServer.screen_get_size(screen));var client:=Rect2i(pos,wh)
  if not sr.encloses(client) or not DisplayServer.window_is_focused():ck(false,'exact focused Windows client not fully available '+str(wh));return
  im=DisplayServer.screen_get_image_rect(client);source='original focused client pixels from Windows'
 if im==null or im.is_empty() or im.get_size()!=wh:ck(false,'exact original unavailable '+str(wh));return
 var low:=1.;var high:=0.;for x in range(3,wh.x,17):
  for y in range(3,wh.y,17):
   var lum:=im.get_pixel(x,y).get_luminance();low=minf(low,lum);high=maxf(high,lum)
 if high-low<0.24:ck(false,'blank or unusable original '+str(wh));return
 var name:='%s-record-%s-%dx%d-130%s.png'%[variant,stage,wh.x,wh.y,'' if exact else '-actual-not-requested'];var path:=out.path_join(name);ck(im.save_png(path)==OK,'save '+name)
 if FileAccess.file_exists(path):images.append({'file':name,'sha256':FileAccess.get_sha256(path),'width':wh.x,'height':wh.y,'source':source,'stage':stage,'exact_requested':exact,'desired':str(desired)})
func run():
 if variant not in ['before','after'] or out.is_empty() or not (OS.get_user_data_dir().contains('record-notice-probe') or (not native and OS.get_user_data_dir().contains('dvor-ui-audit-664'))):quit(2);return
 if native and (OS.get_name()!='Windows' or OS.get_environment('GITHUB_ACTIONS')!='true' or DisplayServer.get_name()=='headless' or RenderingServer.get_rendering_device()==null or RenderingServer.get_current_rendering_method()!='forward_plus' or RenderingServer.get_current_rendering_driver_name()!='d3d12'):push_error('Dedicated Windows D3D12 only');quit(2);return
 root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS;root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP;root.content_scale_size=Vector2i(1920,1080);root.content_scale_factor=.85;root.size=Vector2i(800,600);seed(42872);var app:=Start.new();var d:='user://score-record-'+str(Time.get_ticks_usec());app.store=Slots.new(d,d+'/unused.json');root.add_child(app);await frames();await app.start_slot(0,'Атлет');g=app.game;if not is_instance_valid(g):quit(1);return
 if native:
  var screen:=DisplayServer.window_get_current_screen();var usable:=DisplayServer.screen_get_usable_rect(screen)
  if usable.size.x<816 or usable.size.y<616:push_error('No physical room for original 800x600 client');quit(2);return
  root.mode=Window.MODE_WINDOWED;root.borderless=true;root.size=Vector2i(800,600);root.position=usable.position+Vector2i(8,8);DisplayServer.window_move_to_foreground();await frames()
  print('Physical display ',DisplayServer.screen_get_size(screen),' usable ',usable,' real client ',DisplayServer.window_get_size(),' position ',DisplayServer.window_get_position())
 g.set_process(false);g.set_physics_process(false);await size_font(Vector2i(800,600));var entry_wallet:int=g.economy.balance;var pt:Vector3=Stations.center(0)+Vector3(0,0,.65);g.walk_pos=pt;g.athlete.position=pt;g.refresh_hud();key(KEY_E,true);step(1);key(KEY_E,false);step(120);ck(g.mounted and g.exercise==9,'physical E');var pick:Button=g.exercise_buttons[0];ck(pick.is_visible_in_tree() and not pick.disabled,'real pullup choice');await click(pick);await geom('preparation');rep();var help:Button=g.active_set_actions.get_node('FieldHelp');await click(help);ck(help.button_pressed,"full hint actually opened");await geom('before-finish-with-help')
 await click(help);ck(not help.button_pressed,"full hint actually closed");ck(g.finish_attempt.is_visible_in_tree() and not g.finish_attempt.disabled,'finish command');await click(g.finish_attempt);await frames();g._process(.18);await frames();ck(g.mounted and not g.active and g.record_popup_time>0.0 and g.record_popup.is_visible_in_tree() and g.record_popup_text.text.contains('1 повт.'),'first real result');await geom('real-first-record');verify_record_geometry();await save_frame(Vector2i(800,600),'real-first-record')
 var sizes:Array=[] if native else [Vector2i(1280,720),Vector2i(1920,1080),Vector2i(800,600)]
 for wh:Vector2i in sizes:
  await size_font(wh);await geom('same-record-live-resize');ck(g.record_popup.is_visible_in_tree(),'record retained when resized')
 key(KEY_ESCAPE,true);key(KEY_ESCAPE,false);await frames();ck(g.pause_panel.visible and not g.record_popup.is_visible_in_tree(),'Escape opens pause without leaking toast');await geom('pause-hides-record');await save_frame(Vector2i(800,600),'pause-hides-record')
 key(KEY_ESCAPE,true);key(KEY_ESCAPE,false);await frames();ck(not g.pause_panel.visible and g.record_popup.is_visible_in_tree(),'Escape resumes same record');await geom('resume-record')
 for i in 231:
  g._process(1./60.);g._physics_process(1./60.)
 await frames();ck(g.record_popup_time<=0. and not g.record_popup.is_visible_in_tree(),'notice expires naturally');await geom('naturally-expired')
 key(KEY_E,true);step(1);key(KEY_E,false);step(120);ck(not g.mounted and not g.active,'physical E dismounts after record');ck(g.rest_button.is_visible_in_tree() and not g.rest_button.disabled,'free rest available');await click(g.rest_button);ck(g.resting,'free rest started');
 for tick in 3600:
  if not g.resting:break
  step(1)
 ck(not g.resting and g.max_fatigue()<=.05 and g.economy.balance==entry_wallet,'natural free recovery');await geom('free-rest-before-next-set')
 key(KEY_E,true);step(1);key(KEY_E,false);step(120);ck(g.mounted and g.exercise==9,'physical E remounts');ck(pick.is_visible_in_tree() and not pick.disabled,'pullup option still available');await click(pick);step(1)
 rep();await geom('second-real-rep');await click(g.finish_attempt);await frames();ck(not g.active and g.record_popup_time<=0.,'equal result does not invent a second record');await geom('equal-result-no-toast');await save_frame(Vector2i(800,600),'equal-result-no-toast');
 key(KEY_E,true);step(1);key(KEY_E,false);step(120);ck(not g.mounted and not g.active and entry_wallet==g.economy.balance,'real E releases; no money spent');await geom('E-exit')
 var hist:Array=g.record_history.duplicate(true);var records:Dictionary=g.records.duplicate(true);await g.leave_to_menu();await frames();var saved:Dictionary=app.store.read_slot(0);ck(saved.get('records',{})==records and same_history(saved.get('record_history',[]),hist),'saved record/history exact');await app.start_slot(0);g=app.game;ck(is_instance_valid(g) and g.records==records and same_history(g.record_history,hist) and g.economy.balance==entry_wallet,'real slot reopened exact');await geom('saved-slot-reopened')
 var f:=FileAccess.open(out.path_join('record-receipt.json'),FileAccess.WRITE);f.store_string(JSON.stringify({'checks':checks,'bad':bad,'states':states,'pointers':pointers,'images':images,'os':OS.get_name(),'native':native,'driver':RenderingServer.get_current_rendering_driver_name() if native else 'headless-no-images'},'\t'));f.close();await g.leave_to_menu();await frames();app.queue_free();await frames();print('RECORD FINISH checks=',checks,' failures=',bad);quit(1 if bad else 0)
