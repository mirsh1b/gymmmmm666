extends Control
## Opening spread of the same club as the profile menu. Pure presentation:
## reads the real updater state, cannot request/download/install/quit.
const Gate=preload("res://desktop_update.gd")
const UI=preload("res://club_ui.gd")
const BADGE=preload("res://ui/entrance/club_badge.svg")
var worker:Gate
var previous:=""
var wide:=false
var last_layout:Dictionary={}
var typeface:Font
func _ready()->void:
	mouse_filter=MOUSE_FILTER_IGNORE
	focus_mode=FOCUS_NONE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	typeface=ThemeDB.fallback_font
	resized.connect(queue_redraw)
	set_process(false)
func observe(service:Gate)->void:
	worker=service
	set_process(true)
	queue_redraw()
func phase()->String:
	if not is_instance_valid(worker):return "Открываем клуб"
	if worker.launch_started:return "Открываем обновлятор"
	if worker.update_ready:return "Подготавливаем обновление"
	if worker.request_state=="manifest":return "Сверяем список файлов"
	if worker.request_state=="release":return "Проверяем версию игры"
	return "Открываем клуб"
func _process(_delta:float)->void:
	var title:=phase()
	if previous!=title:
		previous=title;queue_redraw()
func _draw()->void:
	if typeface==null:return
	var w:=size.x;var h:=size.y
	draw_rect(Rect2(Vector2.ZERO,size),UI.INK)
	if w<10 or h<10:return
	wide=w>=h*1.35 and w>=560.
	var margin:=clampf(minf(w,h)*.085,12,72)
	var x:=margin
	var hero:=Rect2(Vector2(w*.54,h*.17),Vector2(w*.40,h*.65)) if wide else Rect2(Vector2(w*.47,h*.13),Vector2(w*.48,h*.36))
	var scale0:=clampf(minf(w/1010.,h/600.),.50,2.4)
	var badge:=clampf(52.*scale0,24.,94.)
	draw_texture_rect(BADGE,Rect2(Vector2(x,margin),Vector2.ONE*badge),false)
	rail(hero)
	var headline_y:=h*.52 if wide else h*.54
	var fs:=int(clampf(minf(w*.14,h*.19),29.,143.))
	caption("ДВОР",Vector2(x,headline_y),fs,UI.PAPER)
	var sub:=maxi(11,int(17.*scale0))
	caption("КЛУБ УЛИЧНОЙ ТРЕНИРОВКИ",Vector2(x,headline_y+sub*1.7),sub,UI.WATER)
	var line_y:=h-margin-maxf(20,25*scale0)
	draw_line(Vector2(x,line_y),Vector2(w-margin,line_y),UI.LINE,maxf(1,scale0))
	var title:=phase();var small:=maxi(12,int(19.*scale0))
	var y:=minf(h-5.,line_y+small*1.47)
	caption(title,Vector2(x,y),small,UI.PAPER)
	var notes:="ВХОД В КЛУБ"
	var nx:=w-margin-typeface.get_string_size(notes,HORIZONTAL_ALIGNMENT_LEFT,-1,sub).x
	if nx>x+typeface.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,small).x+30.:caption(notes,Vector2(nx,y),sub,UI.TICKET)
	last_layout={"extent":size,"status":title,"left":x,"status_y":y,"status_fs":small,"title_y":headline_y,"head_fs":fs,"margin":margin,"art":hero}
func caption(txt:String,at:Vector2,fs:int,ink:Color)->void:
	draw_string(typeface,at,txt,HORIZONTAL_ALIGNMENT_LEFT,-1,fs,ink)
func rail(area:Rect2)->void:
	# Two outdoor bars in perspective, warm steel caps and a continuous
	# ground datum. Drawn with the actual club palette, at canvas resolution.
	var o:=area.position;var z:=area.size
	var posts:=[Vector2(.14,.83),Vector2(.55,.95),Vector2(.65,.68),Vector2(.91,.74)]
	var tops:=[Vector2(.14,.22),Vector2(.55,.29),Vector2(.65,.16),Vector2(.91,.21)]
	var shadow:=Color("#26383c");var steel:=Color("#46666a");var edge:=Color("#789593")
	var t:=clampf(z.x*.007,1.3,6.)
	draw_line(o+Vector2(.02,.81)*z,o+Vector2(.89,.99)*z,shadow,t,true)
	for j in 4:
		draw_line(o+posts[j]*z,o+tops[j]*z,steel,t*2,true)
		draw_line(o+posts[j]*z+Vector2(t*.67,0),o+tops[j]*z+Vector2(t*.67,0),edge,t*.63,true)
	for j:int in [0,2]:
		draw_line(o+tops[j]*z,o+tops[j+1]*z,UI.TICKET,t*1.75,true)
