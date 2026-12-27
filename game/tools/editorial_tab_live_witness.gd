extends SceneTree
const Start=preload("res://startup.gd")
const Slots=preload("res://save_slots.gd")
const Stations=preload("res://station_layout.gd")
const Shape=preload("res://anatomical_physique.gd")
const Editorial=preload("res://ui/editorial/editorial_ui.gd")
const C=preload("res://career_composition.gd")
var game:Node
var board:Control
var checks:=0;var bad:=0
var states:Array=[]
func _initialize():call_deferred("go")
func ck(x:bool,m:String):
 checks+=1
 if not x:bad+=1;printerr("FAIL ",m)
func frames(n:=12):
 for i in n:await process_frame
func key(k:Key,on:bool):
 var e:=InputEventKey.new();e.physical_keycode=k;e.keycode=k;e.pressed=on;Input.parse_input_event(e);Input.flush_buffered_events()
func tap(k:Key):key(k,true);key(k,false)
func step(n:int):
 for i in n:game._physics_process(1./60.)
func click(c:Control):
 await frames();var pos:=c.get_global_rect().get_center();var m:=InputEventMouseMotion.new();m.position=pos;m.global_position=pos;root.push_input(m,true);await frames(1)
 var hovered:=root.gui_get_hovered_control();ck(hovered==c or (hovered!=null and c.is_ancestor_of(hovered)),"real mouse reached "+str(c.name))
 for on in [true,false]:
  var x:=InputEventMouseButton.new();x.button_index=MOUSE_BUTTON_LEFT;x.position=pos;x.global_position=pos;x.pressed=on;x.button_mask=MOUSE_BUTTON_MASK_LEFT if on else 0;root.push_input(x,true)
 await frames()
func expected_text(x:float)->String:
 if x<=0:return "0"
 if x<.001:return "<0,001"
 return ("%.3f"%x).replace(".",",")
func actual_amounts()->Array:
 return Shape.region_doses(game.earned_growth,game.earned_visual_grip,game.exercise,game.grip) if game.active else [0.,0.,0.,0.,0.,0.,0.,0.]
func read_amounts(stage:String,positive:bool):
 # The actual dashboard refreshes every 0.2 simulated seconds. Headless
 # process_frame counts alone may cover less than that interval. Observe
 # the real UI clock for one bounded refresh, then assert exact live values.
 await create_timer(.25).timeout;await frames();var a:=actual_amounts();var values:=[]
 ck(board.current_set.is_visible_in_tree() and not board.muscles.visible and not board.performance.visible,"actual third Tab page "+stage)
 ck((a.max()>0.0)==positive,"actual progression credit "+stage)
 for i in 8:
  var label:Label=board.dose_values[i];ck(board.dose_names[i].text==Shape.REGION_NAMES[i] and label.text==expected_text(float(a[i])),"exact earned region "+Shape.REGION_NAMES[i]+" "+stage)
  values.append(label.text)
 ck(board.dose_legend.text.contains("не кг") and board.dose_legend.text.contains("в конце подхода"),"honest unit and adaptation boundary")
 states.append({"stage":stage,"exercise":game.exercise,"reps":game.reps,"active":game.active,"earned_growth":game.earned_growth.duplicate(),"earned_visual_grip":game.earned_visual_grip,"regional":a,"visible":values,"heading":board.dose_heading.text,"kcal":game.nutrition.kcal,"mass":game.body_mass()})
 print("DOSE ",stage," ",a," visible ",values)
func permanent()->Dictionary:
 return {"strength":game.strength.duplicate(),"endurance":game.endurance.duplicate(),"growth":game.growth.duplicate(),"physique":game.physique.duplicate(true),"power":game.explosive_power,"grip":game.grip_strength,"wallet":game.economy.balance}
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
func layout():
 var permanent_before:=permanent();var earned:Array=game.earned_growth.duplicate()
 for sz in [Vector2i(800,600),Vector2i(1024,768),Vector2i(1280,720),Vector2i(1920,1080)]:
  root.size=sz;await frames()
  for idx in [1,0,2]:
   game.hud_text_index=idx;game.apply_hud_text_scale();board.fit();await frames()
   var rect:Rect2=board.scroll.get_global_rect().grow(2);var px:=root.get_stretch_transform().get_scale().y;var min_font:=1000.
   ck(board.current_set.visible and root.size==sz,"actual size/pref "+str(sz)+" "+str(idx))
   for i in 8:
    for label:Label in [board.dose_names[i],board.dose_values[i]]:
     var font:=label.get_theme_font_size("font_size")*px;min_font=minf(min_font,font)
     ck(rect.encloses(label.get_global_rect()) and label.get_line_count()==1 and label.get_visible_line_count()==1 and font>=14.,"readable one-line dose "+label.text+" "+str(sz)+"/"+str(idx))
   for label:Label in [board.dose_heading,board.dose_legend]:
    ck(rect.encloses(label.get_global_rect()) and label.get_visible_line_count()==label.get_line_count(),"full explanatory text "+str(sz)+"/"+str(idx))
   for b:Button in board.tabs.get_children():
    var need:=b.get_theme_font("font").get_string_size(b.text,HORIZONTAL_ALIGNMENT_LEFT,-1,b.get_theme_font_size("font_size")).x
    var icon_width:=float(mini(b.icon.get_width(),b.get_theme_constant("icon_max_width")))+float(b.get_theme_constant("h_separation")) if b.icon!=null else 0.
    var style_width:=b.get_theme_stylebox("normal").get_minimum_size().x
    ck(b.icon!=null and b.size.x>=need+icon_width+style_width and board.panel.get_global_rect().grow(2).encloses(b.get_global_rect()),"tab caption and real icon fit "+b.text)
   var selected:StyleBoxFlat=board.tabs.get_child(2).get_theme_stylebox("normal");ck(selected.bg_color.to_html(false)==Editorial.ACID.to_html(false),"actual selected Tab new acid identity")
   var wide:bool=board.size.x*px>=1000. and board.size.y*px>=550.
   ck(board.art_column.visible==wide and board.metric_strip.visible==wide and board.summary.visible!=wide,"actual responsive atlas/metric strip")
   ck(board.get_global_rect().grow(2).encloses(board.panel.get_global_rect()),"real dashboard panel fits full canvas")
   var c:=C.stats(game.composition_v1,game.height_cm,game.growth,game.physique,float(game.local_pump.max()),game.Composition.conditioning(game.strength,game.endurance))
   ck(board.metric_values[0].text=="%d см"%game.height_cm and board.metric_values[1].text=="%.1f кг"%game.body_mass() and board.metric_values[2].text=="%.1f%%"%c.fat_percent and board.metric_values[3].text==str(roundi(game.nutrition.kcal)),"actual live metric card values")
   if wide:ck(board.art_caption.text.contains("не текущая внешность") and board.art_column.get_global_rect().grow(2).encloses(board.art_caption.get_global_rect()),"generated portrait honestly captioned and readable")
   var positions:Dictionary={}
   for i in 8:
    var icon:TextureRect=board.region_icons[8+i];var tex:=icon.texture as AtlasTexture
    ck(icon.is_visible_in_tree() and rect.encloses(icon.get_global_rect()) and tex!=null and not positions.has(tex.region.position),"real visible distinct generated dose icon "+Shape.REGION_NAMES[i])
    positions[tex.region.position]=true
   print("DOSE_LAYOUT ",sz," pref=",game.PCSettings.HUD_TEXT[idx]," min_font_px=",min_font)
 ck(permanent_before==permanent() and earned==game.earned_growth,"resizing and reading does not award or spend")
func go():
 if not OS.get_user_data_dir().contains("dvor-ui-dose-qa"):quit(2);return
 root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS;root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP;root.content_scale_size=Vector2i(1920,1080);root.content_scale_factor=.85;root.size=Vector2i(800,600)
 seed(42872);var app:=Start.new();var d:="user://dose-%d"%Time.get_ticks_usec();app.store=Slots.new(d,d+"/legacy.json");root.add_child(app);await frames();await app.start_slot(0,"Атлет");game=app.game
 if not is_instance_valid(game) or not game.session_ready:quit(3);return
 game.set_process(false);game.set_physics_process(false);game.hud_text_index=2;game.apply_hud_text_scale();board=game.status_board
 var start_permanent:=permanent();tap(KEY_TAB);await frames();ck(board.visible and board.muscles.visible and board.tabs.get_child_count()==3,"physical Tab defaults to historical muscle page")
 await click(board.tabs.get_child(2));await read_amounts("idle",false);ck(permanent()==start_permanent,"opening dose when idle no mutation")
 tap(KEY_TAB);ck(not board.visible,"physical Tab closes")
 var pt:=Stations.center(0)+Vector3(0,0,.65);game.walk_pos=pt;game.athlete.position=pt;game.refresh_hud();key(KEY_E,true);step(1);key(KEY_E,false);step(120);ck(game.mounted and game.exercise==9,"actual E mounts bar")
 await click(game.exercise_buttons[0]);ck(game.exercise==0 and not game.active,"real pull-up chosen")
 key(KEY_SPACE,true);step(10);ck(game.active and game.reps==0 and game.height>0 and not game.reached_top,"real uncredited partial ascent")
 tap(KEY_TAB);await frames();await click(board.tabs.get_child(2));await read_amounts("partial",false);ck(game.active and permanent()==start_permanent,"partial/read does not grant permanent stats")
 rep_top();await read_amounts("first-rep",true);var first:=actual_amounts();ck(game.reps==1 and permanent()==start_permanent,"clean unit earns dose but permanent stats wait for finish")
 key(KEY_SPACE,true);step(7);rep_top();await read_amounts("second-rep",true);var second:=actual_amounts();ck(game.reps==2 and second.max()>first.max(),"next clean rep increments cumulative dose");ck(permanent()==start_permanent,"no permanent adaptation before finish")
 await layout();await click(board.tabs.get_child(0));ck(board.muscles.visible,"old muscle page reachable");await click(board.tabs.get_child(1));ck(board.performance.visible,"old strength page reachable");await click(board.tabs.get_child(2));await read_amounts("live-after-old-pages",true)
 tap(KEY_ESCAPE);ck(not board.visible and game.active,"Esc only closes Tab; active set preserved");await click(game.finish_attempt);ck(not game.active,"real finish button ends set");ck(game.strength!=start_permanent.strength or game.growth!=start_permanent.growth or game.physique!=start_permanent.physique,"actual finish grants durable adaptation");var paid:=permanent()
 tap(KEY_TAB);await frames();await click(board.tabs.get_child(2));await read_amounts("after-finish",false);ck(permanent()==paid,"reset dose page no extra progress");tap(KEY_TAB)
 await click(game.exercise_buttons[9]);ck(game.exercise==9 and not game.active,"actual hang selected")
 key(KEY_SPACE,true);step(30);ck(game.active,"real hang started");tap(KEY_TAB);await frames();await click(board.tabs.get_child(2));await read_amounts("hold-under-two-seconds",false)
 for i in 240:
  if game.credited_hold>=2.0 or game.failed:break
  step(1)
 ck(game.credited_hold>=2. and not game.failed,"actual continuous two-second hold credited");await read_amounts("credited-hold",true);key(KEY_SPACE,false);tap(KEY_TAB);await click(game.finish_attempt);ck(not game.active,"actual hold finish")
 var saved:=permanent();game.save_game();app.end_game();await frames();await app.start_slot(0);game=app.game;board=game.status_board;tap(KEY_TAB);await frames();await click(board.tabs.get_child(2));await read_amounts("reopened-save",false);var strength_diff:=0.;for i in 6:strength_diff=maxf(strength_diff,absf(float(game.strength[i])-float(saved.strength[i])))
 var growth_diff:=0.;for i in 6:growth_diff=maxf(growth_diff,absf(float(game.growth[i])-float(saved.growth[i])))
 print("SAVE difference strength=",strength_diff," growth=",growth_diff," wallet=",game.economy.balance," expected=",saved.wallet);ck(strength_diff<.000001 and growth_diff<.000001 and game.economy.balance==saved.wallet,"real save reopened; JSON precision and temporary dose not persisted")
 var out:=OS.get_environment("DOSE_QA_OUT");if not out.is_empty():var f:=FileAccess.open(out.path_join("dose-live.json"),FileAccess.WRITE);f.store_string(JSON.stringify({"checks":checks,"failures":bad,"states":states},"\t"));f.close()
 app.queue_free();await frames();print("EDITORIAL TAB RESULT ",checks," checks, ",bad," failures");quit(1 if bad else 0)
