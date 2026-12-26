extends SceneTree
# Six original Windows game-client frames: prep, full coaching and first real record, all at 800x600.
# Headless is exclusively a functional check; it never creates any PNG.
const Start=preload("res://startup.gd")
const Slots=preload("res://save_slots.gd")
const Stations=preload("res://station_layout.gd")
var game:Node
var out:=OS.get_environment('BAR_SCORE_OUT')
var variant:=OS.get_environment('BAR_SCORE_SIDE')
var native:=OS.get_environment('BAR_SCORE_NATIVE')=='1'
var failures:=0
var checks:=0
var states:Array=[]
var images:Array=[]
func _initialize()->void:call_deferred('run')
func ck(ok:bool,why:String)->void:
 checks+=1
 if not ok:failures+=1;push_error('BAR_SCORE: '+why)
func frames(n:=6):
 for i in n:await process_frame
func step(n:int):
 for i in n:game._physics_process(1./60.)
func key(k:Key,on:bool):
 var e:=InputEventKey.new();e.physical_keycode=k;e.keycode=k;e.pressed=on;Input.parse_input_event(e);Input.flush_buffered_events()
func size_font(wh:Vector2i):
 if native:
  # Correct the real window frame, not the captured bitmap. Two corrections
  # at most after a normal request, and keep the actual size in the receipt.
  var requested:=wh
  for n in 3:
   var measured:=DisplayServer.window_get_size()
   if measured==wh:break
   if n>0:requested+=wh-measured
   print('BAR_CLIENT request ',requested,' measured ',measured,' desired ',wh)
   DisplayServer.window_set_size(requested);await frames(6)
  ck(DisplayServer.window_get_size()==wh,'measured native client actual '+str(DisplayServer.window_get_size())+' wanted '+str(wh))
 else:root.size=wh;await frames();ck(root.size==wh,'actual test viewport '+str(wh))
 game.hud_text_index=2;game.apply_hud_text_scale();game.refresh_hud();await frames();ck(is_equal_approx(game.PCSettings.HUD_TEXT[game.hud_text_index],1.3),'actual 130%')
func panel_gap()->float:
 var t:Rect2=game.hud_tools.get_global_rect();var b:Rect2=game.bottom_panel.get_global_rect();return (b.position.y-t.end.y)*root.get_stretch_transform().get_scale().y
func observe(tag:String):
 var g=game;var px:float=root.get_stretch_transform().get_scale().y;var top:Rect2=g.hud_tools.get_global_rect();var right:Rect2=g.readiness_panel.get_global_rect();var edge:Rect2=g.hud_root.get_global_rect();var br:Rect2=g.bottom_panel.get_global_rect();var lgap:float=(top.position.x-g.left_panel.get_global_rect().end.x)*px
 ck(edge.grow(1).encloses(top) and edge.grow(1).encloses(br),'actual panels inside client '+tag)
 ck(not g.left_panel.is_visible_in_tree() or lgap>=0.,'no contact with visible left sidebar '+tag);ck(not g.readiness_panel.is_visible_in_tree() or (right.position.x-top.end.x)*px>=0.,'no contact with readiness '+tag)
 var top_labels:Array=[]
 for l in g.training_header.find_children('*','Label',true,false):
  if l.is_visible_in_tree():top_labels.append([l.text,l.get_line_count(),l.get_theme_font_size('font_size')*px])
 states.append({'stage':tag,'width':root.size.x,'height':root.size.y,'font_percent':130,'gap_px':panel_gap(),'top_width_px':top.size.x*px,'labels':top_labels,'mounted':g.mounted,'active':g.active,'reps':g.reps,'exercise':g.exercise,'wallet':g.economy.balance,'measured_client':str(DisplayServer.window_get_size()) if native else 'headless-no-client','record_visible':g.record_popup.is_visible_in_tree(),'record_text':g.record_popup_text.text,'record_width_px':g.record_popup.size.x*px,'stack_gap_px':(br.position.y-maxf(top.end.y,g.record_popup.get_global_rect().end.y if g.record_popup.is_visible_in_tree() else top.end.y))*px})
 print('BAR_SCORE ',variant,' ',tag,' ',root.size,' gap=',panel_gap(),' reps=',g.reps)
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
 var name:='%s-bar-%s-%dx%d-130%s.png'%[variant,stage,wh.x,wh.y,'' if exact else '-actual-not-requested'];var path:=out.path_join(name);ck(im.save_png(path)==OK,'save '+name)
 if FileAccess.file_exists(path):images.append({'file':name,'sha256':FileAccess.get_sha256(path),'width':wh.x,'height':wh.y,'source':source,'stage':stage,'exact_requested':exact,'desired':str(desired)})
func run():
 if variant not in ['before','after'] or out.is_empty() or not OS.get_user_data_dir().contains('bar-score-isolated'):quit(2);return
 if native and (OS.get_name()!='Windows' or OS.get_environment('GITHUB_ACTIONS')!='true' or DisplayServer.get_name()=='headless' or RenderingServer.get_rendering_device()==null or RenderingServer.get_current_rendering_method()!='forward_plus' or RenderingServer.get_current_rendering_driver_name()!='d3d12'):push_error('Dedicated Windows D3D12 only');quit(2);return
 ck(DirAccess.make_dir_recursive_absolute(out)==OK,'output');root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS;root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP;root.content_scale_size=Vector2i(1920,1080);root.content_scale_factor=.85;root.size=Vector2i(800,600)
 seed(42872);var app:=Start.new();var d:='user://ui07-bar-'+str(Time.get_ticks_usec());app.store=Slots.new(d,d+'/unused.json');root.add_child(app);await frames();await app.start_slot(0,'Атлет');game=app.game
 if not is_instance_valid(game) or not game.session_ready:ck(false,'isolated solo startup');quit(1);return
 if native:
  var screen:=DisplayServer.window_get_current_screen();var usable:=DisplayServer.screen_get_usable_rect(screen)
  if usable.size.x<816 or usable.size.y<616:push_error('No physical room for original 800x600 client');quit(2);return
  root.mode=Window.MODE_WINDOWED;root.borderless=true;root.size=Vector2i(800,600);root.position=usable.position+Vector2i(8,8);DisplayServer.window_move_to_foreground();await frames()
  print('Physical display ',DisplayServer.screen_get_size(screen),' usable ',usable,' real client ',DisplayServer.window_get_size(),' position ',DisplayServer.window_get_position())
 game.set_process(false);game.set_physics_process(false);await size_font(Vector2i(800,600));var entry_wallet:int=game.economy.balance;var ordinary_width:float=game.hud_tools.get_global_rect().size.x*root.get_stretch_transform().get_scale().y
 var pt:Vector3=Stations.center(0)+Vector3(0,0,.65);game.walk_pos=pt;game.athlete.position=pt;game.refresh_hud();key(KEY_E,true);step(1);key(KEY_E,false);step(120);ck(game.mounted and game.exercise==9 and not game.active,'real E mounts bar; default hang');var pick:Button=game.exercise_buttons[0];ck(pick.is_visible_in_tree() and not pick.disabled and pick.text=='Подтягивания','actual menu choice');pick.pressed.emit();await frames();ck(game.exercise==0 and not game.active,'pull-up selected');observe('preparation');await save_frame(Vector2i(800,600),'preparation')
 key(KEY_SPACE,true);step(7);await frames();ck(game.active and game.reps==0 and not game.failed,'physical Space begins pull-up');observe('effort')
 for i in 300:
  if game.reached_top or game.failed:break
  step(1)
 key(KEY_SPACE,false)
 for i in 300:
  if game.reps>0 or game.failed:break
  step(1)
 ck(game.reps==1 and not game.failed,'one clean repetition posted');var help:Button=game.active_set_actions.get_node('FieldHelp');ck(help.is_visible_in_tree() and help.toggle_mode,'real help control visible');help.button_pressed=true
 var sizes:Array=[Vector2i(800,600)] if native else [Vector2i(800,600),Vector2i(1280,720),Vector2i(1920,1080)]
 for wh:Vector2i in sizes:
  await size_font(wh);ck(game.hint.is_visible_in_tree() and game.hint.text.contains('Пробел'),'full unabridged coaching visible');observe('one-rep-with-help');var gap:=panel_gap()
  if wh.x==800:ck(gap>8.0 if variant=='after' else gap<0.,'correct measured before/after state')
  else:ck(gap>0.,'large-screen center panels separate')
  await save_frame(wh,'one-rep-with-help')
 await size_font(Vector2i(800,600));help.button_pressed=false;ck(game.finish_attempt.is_visible_in_tree() and not game.finish_attempt.disabled,'actual finish command');game.finish_attempt.pressed.emit();await frames();game._process(.18);await frames()
 ck(game.mounted and not game.active and game.record_popup_time>0.0 and game.record_popup.is_visible_in_tree() and game.record_popup_text.text.contains('1 повт.'),'first real result visible after ending actual set');observe('first-record');ck(absf(game.hud_tools.get_global_rect().size.x*root.get_stretch_transform().get_scale().y-ordinary_width)<.5,'no widened record/duel column, including first record transition');await save_frame(Vector2i(800,600),'first-record')
 key(KEY_E,true);step(1);key(KEY_E,false);step(120);ck(not game.mounted and not game.active and entry_wallet==game.economy.balance,'real E releases; no money spent')
 ck(images.size()==(3 if native else 0),'exact frame count');var f:=FileAccess.open(out.path_join(variant+'-receipt.json'),FileAccess.WRITE);f.store_string(JSON.stringify({'checks':checks,'failures':failures,'states':states,'images':images,'os':OS.get_name(),'engine':Engine.get_version_info().string,'renderer':RenderingServer.get_current_rendering_method(),'driver':RenderingServer.get_current_rendering_driver_name(),'adapter':RenderingServer.get_video_adapter_name(),'native':native},'\t'));f.close();app.queue_free();await frames();print('BAR_SCORE FINISH checks=',checks,' failures=',failures,' originals=',images.size());quit(1 if failures else 0)
