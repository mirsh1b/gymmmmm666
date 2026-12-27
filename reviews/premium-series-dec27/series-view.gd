extends SceneTree
## The completed save is produced by the exact production physical-career
## witness, not invented or edited score data. Capture focused Windows pixels.
const Start=preload("res://startup.gd")
const Slots=preload("res://save_slots.gd")
const Game=preload("res://game.gd")
const Map=preload("res://district_map.gd")
var game:Node;var checks:=0;var bad:=0;var captures:Array=[];var receipt:Dictionary={}
var side:=OS.get_environment("SERIES_SIDE");var output:=OS.get_environment("SERIES_OUT")
func _initialize():call_deferred("go")
func spin(n:=5):
 for i in n:await process_frame
func ck(ok:bool,msg:String):
 checks+=1;if not ok:bad+=1;printerr("FAIL ",msg)
func key(k:Key,on:bool):
 var e:=InputEventKey.new();e.physical_keycode=k;e.keycode=k;e.pressed=on;Input.parse_input_event(e);Input.flush_buffered_events()
func press(k:Key):
 key(k,true);await spin(1);key(k,false);await spin()
func click(c:Control):
 await spin();var pos:=c.get_global_rect().get_center();var m:=InputEventMouseMotion.new();m.position=pos;m.global_position=pos;root.push_input(m,true);await spin(2)
 var hovered:=root.gui_get_hovered_control();ck(hovered==c or (hovered!=null and c.is_ancestor_of(hovered)),"real hover "+str(c.name))
 for down in [true,false]:
  var e:=InputEventMouseButton.new();e.position=pos;e.global_position=pos;e.button_index=MOUSE_BUTTON_LEFT;e.pressed=down;e.button_mask=MOUSE_BUTTON_MASK_LEFT if down else 0;root.push_input(e,true)
 await spin()
func open_board():
 game.walk_pos=Map.EVENT_ENTRY;game.athlete.position=game.walk_pos;game.refresh_hud();key(KEY_E,true);game._physics_process(1./60.);key(KEY_E,false);await spin(8)
 ck(game.competition_panel.visible and game.competition_panel.state.series,"actual E opens real series board")
func capture(page:String):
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
func configure_game():
 game.set_process(false);game.set_physics_process(false);game.hud_text_index=2;game.apply_hud_text_scale();game.refresh_hud();await spin()
func go():
 if side not in ["before","after"] or output.is_empty() or not OS.get_user_data_dir().contains("dvor-premium-series-native-qa") or OS.get_name()!="Windows" or OS.get_environment("GITHUB_ACTIONS")!="true" or DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus" or RenderingServer.get_current_rendering_driver_name()!="d3d12":quit(2);return
 root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS;root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP;root.content_scale_size=Vector2i(1920,1080);root.content_scale_factor=.85;root.size=Vector2i(1280,720)
 var dir:="user://premium-series-native-completed";var app:=Start.new();app.store=Slots.new(dir,dir+"/never_used.json");var saved:Dictionary=app.store.read_slot(0)
 if saved.is_empty():quit(3);return
 # A separate new private starter in slot1 supplies the genuine next cards.
 var fixture:=Game.new();fixture.slot_index=1;fixture.save_store=app.store;fixture.height_cm=167;fixture.nickname="Мария";fixture.meet_career_key="career:premium-series-ui-fixed";ck(fixture.save_game(),"fresh real preview career saved");fixture.free()
 root.add_child(app);await spin();await app.start_slot(0);game=app.game
 if not is_instance_valid(game) or not game.session_ready:quit(4);return
 await configure_game();root.mode=Window.MODE_WINDOWED;root.borderless=true;await spin(3);root.size=Vector2i(1024,600)
 var si:=DisplayServer.window_get_current_screen();root.position=DisplayServer.screen_get_position(si);root.grab_focus();await spin(8)
 var actual:=DisplayServer.window_get_size();var screen:=Rect2i(DisplayServer.screen_get_position(si),DisplayServer.screen_get_size(si));var client:=Rect2i(DisplayServer.window_get_position(),actual)
 print("NATIVE actual geometry: requested=1024x600 root=",root.size," client=",client," desktop=",screen," focus=",DisplayServer.window_is_focused())
 if actual.x<800 or actual.y<450 or not screen.encloses(client) or not DisplayServer.window_is_focused():quit(5);return
 var last:Dictionary=game.competition_status().last;var cash:int=game.economy.balance
 ck(bool(last.get("completed",false)) and last.get("rounds",[]).size()==3 and last.get("standings",[]).size()>1,"real completed 3 rounds loaded from prior physical-career fixture")
 var scores:Array=[];var actual_names:Array=[]
 for row:Dictionary in last.get("rounds",[]):
  ck(float(row.player_score)>0. and row.standings.size()>1,"actual nonzero player score with real resident field")
  scores.append({"exercise":row.exercise,"score":row.player_score,"units":row.units});actual_names.append(row.name)
 ck(game.economy.balance==200+int(last.get("paid",0)) and int(last.get("paid",0))>0,"actual completed one-time prize persisted")
 await open_board();var board:Control=game.competition_panel;await click(board.tabs[2]);ck(board.page==2 and board.state.last==last and board.result_title.text.contains("Три дисциплины"),"actual history board matches saved runtime result")
 var prize_text:="Приз: %d ₽"%int(last.paid)
 print("NATIVE HISTORY aggregate rows=",board.result_rows.get_child_count()," actual overall field=",last.standings.size()," notice=",board.notice.text," expected prize=",prize_text)
 ck(board.result_rows.get_child_count()>last.standings.size() and board.notice.text.contains(prize_text),"actual aggregate, round rows and payout shown")
 await capture("history-overall")
 var third:Label=null
 for label in board.result_rows.get_children():
  if label is Label and label.text.begins_with("Раунд 3."):third=label;break
 ck(third!=null,"actual third completed round header exists")
 if third!=null:
  board.scroll.scroll_vertical=roundi(float(board.scroll.scroll_vertical)+third.get_global_rect().position.y-board.scroll.get_global_rect().position.y-8.);await spin(6)
  ck(board.scroll.get_global_rect().grow(2).encloses(third.get_global_rect()),"real scroll reaches third actual round")
  await capture("history-round3")
 await press(KEY_ESCAPE);ck(not board.visible and game.economy.balance==cash and game.competition_status().last==last,"browsing history never changes actual prize/results")
 receipt.last=last;receipt.scores=scores;receipt.exercise_names=actual_names;receipt.cash=cash
 app.end_game();await spin(8);await app.start_slot(1);game=app.game
 if not is_instance_valid(game) or not game.session_ready:quit(6);return
 await configure_game();await open_board();board=game.competition_panel;var data:Dictionary=game.competition_status();var sc:Rect2=board.scroll.get_global_rect();var full:=0;var icons:=0
 ck(data.registered==-1 and data.tiers.size()==3 and data.last.is_empty(),"actual fresh preview has no signup or past result")
 for i in 3:
  var row:Dictionary=board.tiers[i];var spec:Dictionary=data.tiers[i]
  ck(spec.plan.size()==3 and row.plan.text.count("\n")==2 and row.plan.get_visible_line_count()==row.plan.get_line_count(),"actual complete visible plan")
  ck(row.action.disabled==not spec.eligible,"real signup gate")
  if sc.grow(2).encloses(row.root.get_global_rect()) and sc.grow(2).encloses(row.action.get_global_rect()):full+=1
 ck(full==3,"all three cards and signup buttons visible")
 for n in board.frame.find_children("*","Control",true,false):
  if n.has_meta("board_symbol") and n.is_visible_in_tree() and n.texture!=null:icons+=1
  elif n is Button and n.icon!=null and n.is_visible_in_tree():icons+=1
 if side=="after":ck(icons>=5 and board.timing.text.contains("Макс. повт. / удерж."),"actual vector icons and visible scoring rule")
 receipt.preview=data.tiers;receipt.full_cards=full;receipt.icon_count=icons
 await capture("fresh-entry")
 await press(KEY_ESCAPE);ck(not board.visible and game.competition_status().registered==-1 and game.economy.balance==200,"preview does not enroll or spend")
 receipt.checks=checks;receipt.bad=bad;receipt.images=captures;receipt.side=side;receipt.engine=Engine.get_version_info().string
 var f:=FileAccess.open(output.path_join(side+"-receipt.json"),FileAccess.WRITE);f.store_string(JSON.stringify(receipt,"\t"));f.close();app.queue_free();await spin();print("PREMIUM SERIES NATIVE ",side," ",checks," checks, ",bad," failures; originals=",captures.size());print("REAL SERIES SCORES ",scores," prize=",last.get("paid",0)," cards=",full," icons=",icons);quit(1 if bad else 0)
