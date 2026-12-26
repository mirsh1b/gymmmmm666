extends SceneTree
# Read-only layout witness for exact #664. Separate dummy slot/user folder. No renderer screenshots.
const Start=preload("res://startup.gd")
const Slots=preload("res://save_slots.gd")
const Map=preload("res://district_map.gd")
var out:=OS.get_environment("DVOR_UI_AUDIT_OUT")
var rows:Array=[]
var stages:Array=[]
var checks:=0
var bad:=0
var wh:=Vector2i.ZERO
var pct:=0
var px:=1.0
func _initialize():call_deferred("go")
func settle(n:=12):
 for i in n:await process_frame
func check(ok:bool,msg:String):
 checks+=1
 if not ok:bad+=1;printerr("HARNESS FAILURE ",msg)
func label_text(n:Control)->String:
 if n is Label:return (n as Label).text
 if n is OptionButton:
  var b:=n as OptionButton;return b.get_item_text(b.selected) if b.selected>=0 else ""
 if n is Button:return (n as Button).text
 if n is LineEdit:
  var e:=n as LineEdit;return e.text if not e.text.is_empty() else e.placeholder_text
 return ""
func content_width(n:Control)->float:
 var w:=n.size.x
 if n is Button:
  var b:=n as Button;var sb:StyleBox=n.get_theme_stylebox("normal");w-=sb.get_minimum_size().x
  if b.icon!=null:
   w-=minf(b.icon.get_width(),b.size.y)+n.get_theme_constant("h_separation")
  if n is OptionButton:
   var a:=n.get_theme_icon("arrow");if a!=null:w-=a.get_width()+n.get_theme_constant("arrow_margin")+4
  elif n is CheckBox or n is CheckButton:
   var ico:=n.get_theme_icon("checked");if ico!=null:w-=ico.get_width()+n.get_theme_constant("h_separation")
 elif n is LineEdit:
  w-=n.get_theme_stylebox("normal").get_minimum_size().x
 elif n is Label:
  w-=n.get_theme_stylebox("normal").get_minimum_size().x
 return maxf(0.,w)
func scan(node:Node,stage:String)->void:
 var controls:Array[Node]=node.find_children("*","Control",true,false);if node is Control:controls.push_front(node)
 var ncount:=0;var badcount:=0
 var bounds:=root.get_visible_rect()
 for c in controls:
  var n:=c as Control
  if not n.is_visible_in_tree() or n.get_viewport()!=root:continue
  var t:=label_text(n)
  if t.strip_edges().is_empty():continue
  ncount+=1
  var rr:=n.get_global_rect();var font:Font=n.get_theme_font("font");var fs:=n.get_theme_font_size("font_size")
  var physical_font:=float(fs)*px;var minsize:=n.get_combined_minimum_size()*px
  var wanted:=0.0
  for line in t.split("\n"):wanted=maxf(wanted,font.get_string_size(line,HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x)
  var available:=content_width(n)
  var lc:=-1;var vl:=-1;var autowrap:=false;var cut:=false;var overrun:=-1
  if n is Label:
   var l:=n as Label;lc=l.get_line_count();vl=l.get_visible_line_count();autowrap=l.autowrap_mode!=TextServer.AUTOWRAP_OFF;cut=l.clip_text;overrun=l.text_overrun_behavior
  elif n is Button:overrun=(n as Button).text_overrun_behavior
  var xoverflow:=0.0;var yoverflow:=0.0;var horizontal_scroll:=false;var vertical_scroll:=false;var clip_path:=""
  var par:=n.get_parent()
  while par!=null and par!=root:
   if par is ScrollContainer:
    var s:=par as ScrollContainer;var cr:=s.get_global_rect()
    if s.horizontal_scroll_mode!=ScrollContainer.SCROLL_MODE_DISABLED:horizontal_scroll=true
    else:
     var xx:=maxf(maxf(cr.position.x-rr.position.x,rr.end.x-cr.end.x),0.0)*px
     if xx>xoverflow:xoverflow=xx;clip_path=str(s.get_path())
    if s.vertical_scroll_mode!=ScrollContainer.SCROLL_MODE_DISABLED:vertical_scroll=true
    else:yoverflow=maxf(yoverflow,maxf(maxf(cr.position.y-rr.position.y,rr.end.y-cr.end.y),0.0)*px)
   elif par is Control and par.clip_contents:
    var cr:Rect2=par.get_global_rect();xoverflow=maxf(xoverflow,maxf(maxf(cr.position.x-rr.position.x,rr.end.x-cr.end.x),0.0)*px)
    yoverflow=maxf(yoverflow,maxf(maxf(cr.position.y-rr.position.y,rr.end.y-cr.end.y),0.0)*px)
   par=par.get_parent()
  var screen_x:=maxf(maxf(bounds.position.x-rr.position.x,rr.end.x-bounds.end.x),0.0)*px
  var screen_y:=maxf(maxf(bounds.position.y-rr.position.y,rr.end.y-bounds.end.y),0.0)*px
  if not horizontal_scroll:xoverflow=maxf(xoverflow,screen_x)
  if not vertical_scroll:yoverflow=maxf(yoverflow,screen_y)
  var kinds:Array=[]
  if not autowrap and wanted>available+4.0/px and not n is LineEdit:kinds.append("text_width")
  if lc>=0 and vl>=0 and vl<lc:kinds.append("label_lines")
  if xoverflow>3.0 and not horizontal_scroll:kinds.append("horizontal_clip")
  if yoverflow>3.0 and not vertical_scroll:kinds.append("vertical_clip")
  if physical_font<11.0:kinds.append("font_under11")
  if not kinds.is_empty():badcount+=1
  rows.append({"stage":stage,"size":"%dx%d"%[wh.x,wh.y],"text_scale":pct,"type":n.get_class(),"path":str(n.get_path()),"text":t,"tooltip":n.tooltip_text,"accessibility":n.accessibility_name,"font_px":physical_font,"width_px":rr.size.x*px,"height_px":rr.size.y*px,"natural_text_px":wanted*px,"available_text_px":available*px,"minimum_px":[minsize.x,minsize.y],"label_lines":lc,"visible_lines":vl,"wrap":autowrap,"clip_text":cut,"overrun":overrun,"x_clip_px":xoverflow,"y_clip_px":yoverflow,"h_scroll":horizontal_scroll,"v_scroll":vertical_scroll,"clip_ancestor":clip_path,"flags":kinds})
 stages.append({"stage":stage,"size":"%dx%d"%[wh.x,wh.y],"text_scale":pct,"texts":ncount,"flags":badcount})
 if ncount==0:check(false,"missing actual controls "+stage)
 print("LAYOUT ",wh," ",pct," ",stage," texts ",ncount," flags ",badcount)
func put(path:String,v:Variant):
 var f:=FileAccess.open(path,FileAccess.WRITE);assert(f!=null);f.store_string(JSON.stringify(v));f.close()
var graphic_rows:Array=[]
var image_rows:Array=[]
var native_dir:=OS.get_environment("DVOR_UI_AUDIT_PNG")
var variant:=OS.get_environment("DVOR_UI_AUDIT_VARIANT")
func capture(stage:String):
 if native_dir.is_empty() or pct!=130:return
 for i in 12:await process_frame
 await RenderingServer.frame_post_draw
 var im:=root.get_texture().get_image()
 if im==null or im.is_empty() or im.get_size()!=wh:
  check(false,"actual client raster does not equal requested size "+stage+" "+str(wh))
  return
 var file:=variant+"-"+stage+"-%dx%d-130.png"%[wh.x,wh.y]
 var path:=native_dir.path_join(file)
 check(im.save_png(path)==OK,"save original native raster "+file)
 if FileAccess.file_exists(path):image_rows.append({"file":file,"size":[wh.x,wh.y],"sha256":FileAccess.get_sha256(path),"stage":stage})

var panel_bounds:Array=[]
func walking(g,tag:String):
 await settle()
 scan(g.hud_root,tag)
 var t:Rect2=g.hud_tools.get_global_rect();var b:Rect2=g.bottom_panel.get_global_rect();var screen:Rect2=g.hud_root.get_global_rect()
 var overlap:=t.intersection(b)
 if tag in ["walking-collapsed","walking-tools-open"]:await capture(tag)
 panel_bounds.append({"tag":tag,"size":"%dx%d"%[wh.x,wh.y],"text_scale":pct,"top_px":[t.size.x*px,t.size.y*px],"bottom_px":[b.size.x*px,b.size.y*px],"tops_gap_px":(b.position.y-t.end.y)*px,"enclosed":screen.grow(1).encloses(t) and screen.grow(1).encloses(b),"overlap_px2":overlap.get_area()*px*px})
func go():
 if out.is_empty() or not OS.get_user_data_dir().contains("dvor-ui-audit-664") or variant not in ["before","after"]:quit(2);return
 if not native_dir.is_empty():
  if OS.get_name()!="Windows" or DisplayServer.get_name()=="headless" or RenderingServer.get_rendering_device()==null or RenderingServer.get_current_rendering_method()!="forward_plus" or RenderingServer.get_current_rendering_driver_name() not in ["d3d12","vulkan"]:quit(2);return
  DirAccess.make_dir_recursive_absolute(native_dir)

 root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS;root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP;root.content_scale_size=Vector2i(1920,1080);root.content_scale_factor=.85;root.size=Vector2i(1280,720)
 seed(20261226)
 var app:=Start.new();var d:="user://focused-layout-%d"%Time.get_ticks_usec();app.store=Slots.new(d,d+"/unused.json");root.add_child(app);await settle();await app.start_slot(0,"Мария");var g=app.game
 check(is_instance_valid(g) and g.session_ready,"actual isolated solo scene")
 if not is_instance_valid(g):quit(2);return
 g.set_process(false);g.set_physics_process(false)
 var wallet:int=g.economy.balance;var physique:Dictionary=g.physique.duplicate(true);var before_pos:Vector3=g.athlete.position
 for sz:Vector2i in [Vector2i(800,600),Vector2i(1024,600),Vector2i(1280,720),Vector2i(1920,1080)]:
  wh=sz;root.size=wh;await settle()
  for idx in [1,0,2]:
   g.hud_text_index=idx;g.apply_hud_text_scale();g.refresh_hud();await settle();pct=roundi(100.*g.PCSettings.HUD_TEXT[idx]);px=root.get_stretch_transform().get_scale().y
   if g.tools_expanded:g.toggle_field_tools()
   await walking(g,"walking-collapsed")
   g.toggle_field_tools();await walking(g,"walking-tools-open")
   for st in ["grocery","sports","locker"]:
    g.athlete.position=g.yard.locker_position+Vector3(0,0,-.65) if st=="locker" else Map.SHOP_POINTS[st]
    g.walk_pos=g.athlete.position;g.refresh_hud();await walking(g,"walking-near-"+st)
   g.athlete.position=before_pos;g.walk_pos=before_pos;g.refresh_hud();await settle()
   g.toggle_bag();await walking(g,"walking-bag");g.toggle_bag();await settle()
   g.toggle_field_tools()
   g.open_pause_menu();await settle();g.open_pause_settings();await settle()
   var tab:TabContainer=g.visual_settings.find_child("SettingsPages",true,false);tab.current_tab=2;await settle()
   for key in g.graphics_options:
    var choice:OptionButton=g.graphics_options[key];var selected:=choice.selected
    for i in choice.item_count:
     choice.select(i);await settle(2)
     var fs:=choice.get_theme_font_size("font_size");var txt:=choice.get_item_text(i)
     var natural:=choice.get_theme_font("font").get_string_size(txt,HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x*px
     var avail:=content_width(choice)*px
     var box:=choice.get_parent() as BoxContainer;var rect:=choice.get_global_rect()
     graphic_rows.append({"size":"%dx%d"%[wh.x,wh.y],"scale":pct,"key":key,"choice":txt,"selected_actual":choice.selected==i,"font_px":fs*px,"need_px":natural,"available_px":avail,"control_px":rect.size.x*px,"row_vertical":box.vertical,"enclosed_by_frame":g.visual_settings.get_global_rect().grow(1).encloses(Rect2(Vector2(rect.position.x,g.visual_settings.position.y),Vector2(rect.size.x,1)))})
    choice.select(selected)
   await settle();scan(g.visual_settings,"graphics-actual-selected")
   if not native_dir.is_empty() and pct==130:
    for key in ["skin","npc_pose"]:
     var choice:OptionButton=g.graphics_options[key];var selected:=choice.selected
     choice.grab_focus();await settle();await capture("graphics-"+key+"-current")
     choice.select(choice.item_count-1);choice.grab_focus();await settle();await capture("graphics-"+key+"-long")
     choice.select(selected)
   g.toggle_visual_settings();await settle();g.close_pause_menu();await settle()
   # Isolated mounted UI state only: verify presentation restores exact old scale, no exercise action.
   g.mounted=true;g.active=true;g.station_id=0;g.station=0;g.exercise=0;g.mass=0.;g.mount_blend=1.0;g.refresh_hud()
   await walking(g,"mounted-ui-only")
   g.mounted=false;g.active=false;g.station_id=-1;g.refresh_hud();await settle()
 check(g.economy.balance==wallet and g.physique==physique and g.session_ready,"no purchase/application/career mutation")
 if variant=="after":
  for row in graphic_rows:
   check(row.selected_actual and row.need_px<=row.available_px+.5 and row.enclosed_by_frame,"actual graph option fit "+row.key)
  for row in panel_bounds:
   if row.tag.begins_with("walking"):check(row.enclosed and row.overlap_px2==0.0,"walking panels do not overlap "+row.tag)
  for row in rows:
   if row.stage.begins_with("walking"):check(row.flags.is_empty(),"actual walking readable/inside")
 if not native_dir.is_empty():check(image_rows.size()==24,"all exact native frames at four resolutions and six scenes")
 var doc={"variant":variant,"engine":Engine.get_version_info().string,"mode":"headless numeric layout only" if native_dir.is_empty() else "Windows native Forward+ actual viewport PNG","renderer":RenderingServer.get_current_rendering_method(),"driver":RenderingServer.get_current_rendering_driver_name(),"display":DisplayServer.get_name(),"gpu":RenderingServer.get_video_adapter_name(),"os":OS.get_name(),"images":image_rows,"stages":stages,"rows":rows,"graphics":graphic_rows,"panel_bounds":panel_bounds,"checks":checks,"failed_harness":bad}
 put(out.path_join("native-witness-"+variant+".json"),doc)
 app.queue_free();await settle();print("FOCUSED LAYOUT ",stages.size()," panel views; ",graphic_rows.size()," all graphics option states; ",checks," harness checks, ",bad," failures");quit(1 if bad else 0)
