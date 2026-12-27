extends SceneTree
const Start=preload("res://startup.gd")
const Slots=preload("res://save_slots.gd")
var app:Node
var menu:Control
var checks:=0;var bad:=0
var states:Array=[]
var side:=OS.get_environment("PREMIUM_SIDE")
var out:=OS.get_environment("PREMIUM_OUT")
func _initialize():call_deferred("go")
func ck(x:bool,m:String):
 checks+=1
 if not x:bad+=1;printerr("FAIL ",m)
func frames(n:=12):
 for i in n:await process_frame
func tap(k:Key):
 for on in [true,false]:
  var x:=InputEventKey.new();x.keycode=k;x.physical_keycode=k;x.pressed=on;Input.parse_input_event(x);Input.flush_buffered_events();await frames(1)
func click(c:Control):
 await frames();var pos:=c.get_global_rect().get_center();var m:=InputEventMouseMotion.new();m.position=pos;m.global_position=pos;root.push_input(m,true);await frames(1)
 var hovered:=root.gui_get_hovered_control();ck(hovered==c or (hovered!=null and c.is_ancestor_of(hovered)),"actual pointer "+str(c.name))
 for on in [true,false]:
  var e:=InputEventMouseButton.new();e.position=pos;e.global_position=pos;e.button_index=MOUSE_BUTTON_LEFT;e.pressed=on;e.button_mask=MOUSE_BUTTON_MASK_LEFT if on else 0;root.push_input(e,true)
 await frames()
func named(parent:Node,caption:String)->Button:
 for b:Button in parent.find_children("*","Button",true,false):
  if b.text==caption and b.is_visible_in_tree() and b.get_window()==root:return b
 return null
func actual_layout(tag:String):
 for sz in [Vector2i(526,360),Vector2i(800,600),Vector2i(1024,768),Vector2i(1280,720),Vector2i(1920,1080)]:
  root.size=sz;await frames();var px:=root.get_stretch_transform().get_scale().y;var bounds:=menu.get_global_rect();var font_min:=1000.;var button_height_min:=1000.;var icon_count:=0;var labels:=0
  ck(menu.cards.get_child_count()==4,"real four slots")
  ck(is_instance_valid(menu.landing_action) and menu.landing_action.is_visible_in_tree(),"safe primary exists")
  var btns:=[]
  for b:Button in menu.find_children("*","Button",true,false):
   if not b.is_visible_in_tree() or b.get_window()!=root:continue
   if b.icon!=null:icon_count+=1
   if not b.text.is_empty():
    var f:=b.get_theme_font_size("font_size")*px;font_min=minf(font_min,f)
    var text_w:=b.get_theme_font("font").get_string_size(b.text,HORIZONTAL_ALIGNMENT_LEFT,-1,b.get_theme_font_size("font_size")).x
    var style_w:=b.get_theme_stylebox("normal").get_minimum_size().x
    var icon_w:=0.
    if b.icon!=null:icon_w=minf(b.icon.get_width(),b.get_theme_constant("icon_max_width")) + b.get_theme_constant("h_separation")
    ck(b.size.x+1.>=text_w+style_w+icon_w,"button label fits "+b.text+" "+str(sz))
    if menu.cards.is_ancestor_of(b) or b.text in ["Настройки ПК","Создать сервер","Подключиться","Выйти из игры"]:
     button_height_min=minf(button_height_min,b.size.y*px)
     if side=="after":ck(f>=13.3 and b.size.y*px>=33.,"physically readable touch target "+b.text+" "+str(sz))
   btns.append({"caption":b.text,"font_px":b.get_theme_font_size("font_size")*px,"width_px":b.size.x*px,"height_px":b.size.y*px,"icon":b.icon!=null})
  for item:Label in menu.cards.find_children("*","Label",true,false):
   if not item.is_visible_in_tree() or item.text.is_empty():continue
   labels+=1;ck(item.get_theme_font("font").get_height(item.get_theme_font_size("font_size"))<=item.size.y+1,"card label allocated")
   if side=="after":ck(item.get_theme_font_size("font_size")*px>=11.5,"physically readable card text "+item.text)
  for card:Control in menu.cards.get_children():ck(card.size.x<=menu.slot_scroll.size.x+1,"slot fits scroll width")
  for title:String in ["Настройки ПК","Подключиться","Выйти из игры"]:
   var b:=named(menu,title);ck(is_instance_valid(b) and bounds.grow(2).encloses(b.get_global_rect()),"top action within real viewport "+title+" "+str(sz))
  if side=="after":ck(icon_count>=7,"meaningful custom vector controls visible");ck(not menu.showcase.is_visible_in_tree(),"new hero has no overlapping showcase by default");ck(menu.cards.columns==menu.card_columns(menu.slot_scroll.size.x/menu.front_unit),"real responsive career columns");ck(bounds.grow(2).encloses(menu.landing_action.get_global_rect()),"main CTA fits canvas");ck(bounds.grow(2).encloses(menu.slot_scroll.get_global_rect()),"career scroll fits canvas")
  var record={"tag":tag,"viewport":[sz.x,sz.y],"physical_canvas":[bounds.size.x*px,bounds.size.y*px],"card_columns":menu.cards.columns,"card_width_px":menu.slot_scroll.size.x*px,"primary_font_px":menu.landing_action.get_theme_font_size("font_size")*px,"min_button_font_px":font_min,"min_action_height_px":button_height_min,"icon_count":icon_count,"labels":labels,"showcase":menu.showcase.is_visible_in_tree(),"buttons":btns};states.append(record)
  print("MENU_WITNESS ",side," ",tag," ",sz," primary=",record.primary_font_px," minbutton=",font_min," action_height=",button_height_min," icons=",icon_count," showcase=",menu.showcase.is_visible_in_tree())
func go():
 if not OS.get_user_data_dir().contains("dvor-premium-qa") or side not in ["before","after"] or out.is_empty():quit(2);return
 root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS;root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP;root.content_scale_size=Vector2i(1920,1080);root.content_scale_factor=.85;root.size=Vector2i(1280,720)
 seed(42872);app=Start.new();var d:="user://premium-menu-%d"%Time.get_ticks_usec();app.store=Slots.new(d,d+"/legacy.json");root.add_child(app);await frames();menu=app.menu
 if not is_instance_valid(menu):quit(3);return
 ck(menu.visible and menu.landing_action.has_focus(),"actual Startup safe keyboard focus")
 await actual_layout("empty")
 if side=="after":
  for sz in [Vector2i(526,360),Vector2i(800,600),Vector2i(1280,720),Vector2i(1920,1080)]:
   root.size=sz;await frames();await click(named(menu,"Атлас движений"));ck(menu.showcase.is_visible_in_tree() and menu.showcase_drawer.visible,"actual Atlas opens "+str(sz));ck(menu.get_global_rect().grow(2).encloses(menu.showcase_drawer.get_global_rect()),"Atlas drawer fits "+str(sz));var old=menu.showcase.clip_index;menu.showcase.clip_buttons[(old+1)%menu.showcase.CLIPS.size()].grab_focus();await frames();await click(menu.showcase.clip_buttons[(old+1)%menu.showcase.CLIPS.size()]);ck(menu.showcase.clip_index==(old+1)%menu.showcase.CLIPS.size(),"actual Atlas clip button");await click(menu.showcase_close);ck(not menu.showcase.is_visible_in_tree() and menu.showcase_toggle.has_focus(),"Atlas closes, restores focus")
 root.size=Vector2i(1280,720);await frames();await click(named(menu,"Настройки ПК"));ck(menu.settings_dialog.visible,"actual settings opens");menu.settings_dialog.hide();await frames()
 await click(named(menu,"Подключиться"));ck(menu.connection_dialog.visible and menu.connection_link.secret,"private LAN form opens");menu.connection_dialog.hide();await frames()
 tap(KEY_4);await frames();ck(menu.nickname_dialog.visible and menu.pending_create_slot==3 and not app.store.occupied(3),"physical key4 selects fourth profile but no implicit create");menu.nickname_dialog.dismiss();await frames()
 await click(menu.landing_action);ck(menu.nickname_dialog.visible,"real primary opens nickname");menu.nickname_input.text="Атлет";menu.nickname_input.text_changed.emit("Атлет");menu.nickname_dialog.ok.pressed.emit()
 for n in 180:
  if is_instance_valid(app.game) and app.game.session_ready:break
  await process_frame
 ck(is_instance_valid(app.game) and app.game.session_ready and app.store.occupied(0) and app.game.height_cm==167,"real new career creates saved slot at exact height167")
 if not is_instance_valid(app.game):quit(4);return
 app.game.strength[0]=45.0;await app.game.leave_to_menu();await frames();menu=app.menu;ck(menu.visible and not is_instance_valid(app.game) and float(app.store.read_slot(0).strength[0])==45.,"actual return saves test athlete")
 await actual_layout("occupied")
 root.size=Vector2i(1280,720);await frames();var delete_btn:=named(menu.cards,"Удалить");await click(delete_btn);ck(menu.confirm.visible and app.store.occupied(0),"delete still requires confirmation");menu.confirm.hide();await frames();ck(app.store.occupied(0),"cancel leaves save")
 await click(named(menu.cards,"Продолжить"));for n in 180:
  if is_instance_valid(app.game) and app.game.session_ready:break
  await process_frame
 ck(is_instance_valid(app.game) and app.game.session_ready and float(app.game.strength[0])==45.,"real resume exact save")
 if is_instance_valid(app.game):await app.game.leave_to_menu();await frames()
 var f:=FileAccess.open(out.path_join("menu-"+side+".json"),FileAccess.WRITE);f.store_string(JSON.stringify({"side":side,"checks":checks,"failures":bad,"states":states},"\t"));f.close();app.queue_free();await frames();print("EDITORIAL MENU RESULT ",side," ",checks," checks, ",bad," failures");quit(1 if bad else 0)
