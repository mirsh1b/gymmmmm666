extends RefCounted
## Entrance-only presentation palette. Original vector symbols share a single
## rounded line weight; no global theme or gameplay controls are modified.
const INK=Color("#121918")
const PANEL=Color("#1c2724")
const CARD=Color("#202d29")
const LINE=Color("#3d4d45")
const PAPER=Color("#f4eddf")
const MUTED=Color("#b5c5b9")
const GOLD=Color("#d9b677")
const GOLD_HOVER=Color("#edd09b")
const TEAL=Color("#91baa9")
const RED=Color("#f2a59a")
static var icon_cache:Dictionary={}

class Backdrop extends Control:
 func _ready()->void:
  mouse_filter=Control.MOUSE_FILTER_IGNORE
  resized.connect(queue_redraw)
 func _draw()->void:
  # Matte editorial field: one soft diagonal tone transition, sparse lane
  # rules, no simulated photographic background or distracting animation.
  var w:=size.x;var h:=size.y
  draw_polygon(PackedVector2Array([Vector2.ZERO,Vector2(w,0),size,Vector2(0,h)]),PackedColorArray([Color("#1b2724"),Color("#121a18"),Color("#0f1716"),Color("#14201d")]))
  for i in 7:
   var x:=w*(.57+float(i)*.068)
   draw_line(Vector2(x,0),Vector2(x-w*.18,h),Color(0.52,0.65,0.55,.055),2.0,true)
  draw_line(Vector2(0,0),Vector2(w,0),Color("#806b45"),3.0,true)

static func plate(bg:Color,edge:Color,unit:float,pad:=14.,radius:=10.,raised:=false)->StyleBoxFlat:
 var box:=StyleBoxFlat.new();box.bg_color=bg;box.border_color=edge
 box.set_border_width_all(maxi(1,roundi(unit)));box.set_corner_radius_all(roundi(radius*unit))
 for side in [SIDE_LEFT,SIDE_RIGHT,SIDE_TOP,SIDE_BOTTOM]:box.set_content_margin(side,pad*unit)
 if raised:
  box.shadow_color=Color(0,0,0,.24);box.shadow_size=roundi(6.*unit);box.shadow_offset=Vector2(0,2.*unit)
 return box

static func icon(key:String)->Texture2D:
 if key.is_empty():return null
 if icon_cache.has(key):return icon_cache[key]
 var path:=""
 match key:
  "play":path='<path d="M8 5l12 7-12 7z" fill="white" stroke="none"/>'
  "plus":path='<path d="M12 5v14M5 12h14"/>'
  "trash":path='<path d="M4 7h16M9 7V4h6v3m3 0-1 13H7L6 7m4 3v7m4-7v7"/>'
  "gear":path='<path d="M10 3h4l.7 2.4 2 .8 2.2-1.1 2.8 2.8-1.1 2.2.8 2 2.4.7v4l-2.4.7-.8 2 1.1 2.2-2.8 2.8-2.2-1.1-2 .8-.7 2.4h-4l-.7-2.4-2-.8-2.2 1.1-2.8-2.8 1.1-2.2-.8-2-2.4-.7v-4l2.4-.7.8-2L3.1 7.9 5.9 5.1l2.2 1.1 2-.8z" transform="translate(1 1) scale(.83)"/><circle cx="12" cy="12" r="3"/>'
  "host":path='<rect x="4" y="4" width="16" height="6" rx="2"/><rect x="4" y="14" width="16" height="6" rx="2"/><path d="M7 7h.1M7 17h.1M11 7h5M11 17h5"/>'
  "link":path='<path d="M10 8l2-2a4 4 0 0 1 6 6l-3 3m-1 1-2 2a4 4 0 0 1-6-6l3-3m0 7 6-6"/>'
  "exit":path='<path d="M13 4H5v16h8M11 12h10m-4-4 4 4-4 4"/>'
  "copy":path='<rect x="8" y="8" width="12" height="12" rx="2"/><path d="M16 8V5a1 1 0 0 0-1-1H5a1 1 0 0 0-1 1v10a1 1 0 0 0 1 1h3"/>'
  "stop":path='<rect x="6" y="6" width="12" height="12" rx="1"/>'
  "back":path='<path d="M15 5l-7 7 7 7"/>'
  "next":path='<path d="M9 5l7 7-7 7"/>'
  "pause":path='<path d="M9 5v14m6-14v14" stroke-width="3"/>'
  "muscle":path='<path d="M8 5l2 3h4l2-3 4 3-2 5-2-1-1 8H9l-1-8-2 1-2-5z"/><path d="M10 9v4m4-4v4"/>'
  "strength":path='<path d="M3 9v6m4-8v10m10-10v10m4-8v6M7 12h10"/>'
  "dose":path='<path d="M4 20h16M7 16v-4m5 4V8m5 8V4" stroke-width="2.3"/>'
  "wallet":path='<rect x="3" y="6" width="18" height="14" rx="2"/><path d="M3 8V5a1 1 0 0 1 1-1h13m4 8h-6a2 2 0 0 0 0 4h6m-5-2h.1"/>'
  "grid":path='<rect x="4" y="4" width="6" height="6" rx="1"/><rect x="14" y="4" width="6" height="6" rx="1"/><rect x="4" y="14" width="6" height="6" rx="1"/><rect x="14" y="14" width="6" height="6" rx="1"/>'
  "bottle":path='<path d="M9 3h6v4l3 4v8a2 2 0 0 1-2 2H8a2 2 0 0 1-2-2v-8l3-4zM9 3h6m-7 12h8"/>'
  "shirt":path='<path d="M9 4l3 2 3-2 6 4-3 5-2-1v8H8v-8l-2 1-3-5z"/>'
  "search":path='<circle cx="10" cy="10" r="6"/><path d="M14.4 14.4 20 20"/>'
  "basket":path='<path d="M4 9h16l-2 11H6L4 9zM8 9l4-6 4 6m-7 4v4m3-4v4m3-4v4"/>'
  "info":path='<circle cx="12" cy="12" r="9"/><path d="M12 11v6m0-10h.1"/>'
  "fuel":path='<path d="M13 3 6 13h6l-1 8 7-11h-6z"/>'
  "bag":path='<path d="M8 6V5a4 4 0 0 1 8 0v1m-9 0h10a3 3 0 0 1 3 3v10a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2V9a3 3 0 0 1 3-3zm2 0v4h6V6M7 14h10v4H7z"/>'
  "journal":path='<path d="M6 4h13v16H6a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2zm2 0v16m3-12h5m-5 4h5m-5 4h3"/>'

  _ :return null
 var svg:='<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64" viewBox="0 0 24 24"><g fill="none" color="white" stroke="white" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round">'+path+'</g></svg>'
 var im:=Image.new()
 if im.load_svg_from_string(svg)!=OK:return null
 var texture:=ImageTexture.create_from_image(im);icon_cache[key]=texture;return texture

static func symbol(title:String)->String:
 match title:
  "Создать","Создать спортсмена":return "plus"
  "Продолжить","Одиночная игра":return "play"
  "Удалить":return "trash"
  "Настройки ПК":return "gear"
  "Создать сервер":return "host"
  "Подключиться":return "link"
  "Копировать приглашение":return "copy"
  "Остановить сервер":return "stop"
  "Выйти из игры":return "exit"
 return ""

static func mark_button(b:Button,primary:bool,destructive:bool,key:String="",large:bool=false)->void:
 b.set_meta("premium_role","primary" if primary else ("danger" if destructive else "secondary"))
 b.set_meta("premium_icon",key if not key.is_empty() else symbol(b.text));b.set_meta("premium_large",large)
 b.theme_type_variation=&"DvorPrimary" if primary else &""

static func fit_button(b:Button,unit:float,density:float)->void:
 if not b.has_meta("premium_role"):return
 var role:=str(b.get_meta("premium_role"));var large:=bool(b.get_meta("premium_large",false));var primary:=role=="primary";var danger:=role=="danger"
 var normal:=GOLD if primary else (Color("#302823") if danger else PANEL)
 var edge:=GOLD if primary else (Color("#634842") if danger else LINE)
 var hover:=GOLD_HOVER if primary else (Color("#50332d") if danger else Color("#324139"))
 var ink:=INK if primary else (RED if danger else PAPER)
 var pad:=14. if large else 10.
 for state in ["normal","hover","pressed","disabled"]:
  var color:=normal if state=="normal" else (hover if state=="hover" else (Color("#bc965c") if primary else Color("#36433b")))
  var line:=edge if state=="normal" else (GOLD_HOVER if primary else TEAL)
  if state=="disabled":color=Color("#2a332e");line=LINE
  var box:=plate(color,line,unit,0.,8. if large else 6.)
  box.content_margin_left=pad*unit;box.content_margin_right=pad*unit;box.content_margin_top=7.*unit;box.content_margin_bottom=7.*unit
  b.add_theme_stylebox_override(state,box)
 var focus:=plate(Color(0,0,0,0),Color("#f5dca9"),unit,0.,8. if large else 6.);focus.draw_center=false;focus.set_border_width_all(maxi(1,roundi(2.*unit)));b.add_theme_stylebox_override("focus",focus)
 for state in ["font_color","font_hover_color","font_pressed_color","font_focus_color","icon_normal_color","icon_hover_color","icon_pressed_color","icon_focus_color"]:b.add_theme_color_override(state,ink)
 b.add_theme_color_override("font_disabled_color",Color("#a4afa6"));b.add_theme_color_override("icon_disabled_color",Color("#a4afa6"))
 b.add_theme_font_size_override("font_size",roundi((17. if large else 14.)*unit*density))
 b.add_theme_constant_override("h_separation",roundi(8.*unit));b.add_theme_constant_override("icon_max_width",roundi((20. if large else 17.)*unit*density))
 b.custom_minimum_size=Vector2(0,roundi((43. if large else 34.)*unit*density));b.icon=icon(str(b.get_meta("premium_icon","")))
 b.expand_icon=false
