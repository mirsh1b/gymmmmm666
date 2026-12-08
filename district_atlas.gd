extends Control
# A local view of the authoritative district: no fabricated resident markers.
const District = preload("res://district_map.gd")
const Names = {"workout":"ВОРКАУТ","gym":"КАЧАЛКА","boxing":"БОКС","peace_park":"ПАРК","north_square":"СЕВЕРНЫЙ СКВЕР","central_square":"ПЛОЩАДЬ","west_gang":"ЗАПАД","east_gang":"ВОСТОК","arena":"АРЕНА"}
const Colors = {"workout":Color("#435e69"),"gym":Color("#435e69"),"boxing":Color("#435e69"),"arena":Color("#435e69"),"peace_park":Color("#3e604e"),"north_square":Color("#535c50"),"central_square":Color("#535c50"),"west_gang":Color("#785649"),"east_gang":Color("#546477")}
var game: Node
var route_zone := ""
var refresh_left := 0.0
var close_button: Button

func setup(owner_game: Node) -> void:
	game=owner_game
	mouse_filter=Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	close_button=Button.new()
	close_button.text="Закрыть [K / Esc]"
	close_button.focus_mode=Control.FOCUS_NONE
	add_child(close_button)
	close_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	close_button.offset_left=-200
	close_button.offset_right=-24
	close_button.offset_top=22
	close_button.offset_bottom=56
	close_button.pressed.connect(func(): hide())
	hide()

func map_rect() -> Rect2:
	var scale:=minf((size.x-110.0)/76.0,(size.y-150.0)/92.0)
	scale=maxf(scale,1.0)
	var span:=Vector2(76.0,92.0)*scale
	return Rect2(Vector2((size.x-span.x)*0.5,72.0),span)

func project_point(point: Vector3) -> Vector2:
	var rect:=map_rect()
	return rect.position+Vector2((point.x-District.MIN_X)/76.0,(point.z-District.MIN_Z)/92.0)*rect.size

func unproject_point(point: Vector2) -> Vector3:
	var rect:=map_rect()
	var uv: Vector2=(point-rect.position)/rect.size
	return Vector3(District.MIN_X+uv.x*76.0,0,District.MIN_Z+uv.y*92.0)

func _process(dt: float) -> void:
	if not visible:
		return
	refresh_left-=dt
	if refresh_left<=0.0:
		refresh_left=0.15
		queue_redraw()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index==MOUSE_BUTTON_RIGHT:
			route_zone=""
		elif event.button_index==MOUSE_BUTTON_LEFT and map_rect().has_point(event.position):
			var selected:=District.zone_at(unproject_point(event.position))
			if District.ANCHORS.has(selected):
				route_zone=selected
		queue_redraw()
		accept_event()

func _draw() -> void:
	if not is_instance_valid(game) or not is_instance_valid(game.athlete):
		return
	draw_rect(Rect2(Vector2.ZERO,size),Color(0.035,0.045,0.05,0.98))
	var font: Font=ThemeDB.fallback_font
	draw_string(font,Vector2(24,43),"КАРТА РАЙОНА",HORIZONTAL_ALIGNMENT_LEFT,-1,25,Color("#f0eee7"))
	var rect:=map_rect()
	draw_rect(rect,Color("#242b2c"))
	draw_rect(rect,Color("#788282"),false,1.0)
	for id in District.ZONES:
		var zone: Rect2=District.ZONES[id]
		var start:=project_point(Vector3(zone.position.x,0,zone.position.y))
		var bounds:=Rect2(start,zone.size*rect.size/Vector2(76,92))
		draw_rect(bounds,Colors.get(id,Color("#555555")))
		draw_rect(bounds,Color("#8b9490"),false,1.0)
		var font_size:=12 if bounds.size.x>80.0 else 10
		draw_string(font,bounds.position+Vector2(0,14),str(Names[id]),HORIZONTAL_ALIGNMENT_CENTER,bounds.size.x,font_size,Color("#eee9db"))
	var player: Vector3=game.athlete.position
	for actor in game.npc_crowd.actors:
		if is_instance_valid(actor) and actor.visible:
			var dot:=project_point(actor.position)
			draw_circle(dot,3.0,Color("#ded5bb"),true,-1.0,true)
	for other in game.remote_players.values():
		if is_instance_valid(other) and other.visible:
			draw_circle(project_point(other.position),5.0,Color("#65d0cf"),true,-1.0,true)
	if District.ANCHORS.has(route_zone):
		var goal:=project_point(District.ANCHORS[route_zone])
		draw_dashed_line(project_point(player),goal,Color("#edc36a"),1.5,7.0)
		draw_arc(goal,7.0,0,TAU,32,Color("#edc36a"),2.0,true)
	var marker:=project_point(player)
	var forward:=Vector2(-sin(game.athlete.rotation.y),-cos(game.athlete.rotation.y))
	var tangent:=Vector2(-forward.y,forward.x)
	draw_colored_polygon(PackedVector2Array([marker+forward*9,marker-forward*5+tangent*5,marker-forward*5-tangent*5]),Color("#ffffff"))
	draw_string(font,rect.position+Vector2(7,-8),"С",HORIZONTAL_ALIGNMENT_LEFT,-1,14,Color("#ffffff"))
	var footer:=Vector2(24,minf(size.y-36,rect.end.y+26))
	draw_string(font,footer,"▲ Ты   • NPC   • Партнёр (бирюзовый)   ·   ЛКМ — цель, ПКМ — убрать",HORIZONTAL_ALIGNMENT_LEFT,-1,14,Color("#d4d7d4"))
	if District.ANCHORS.has(route_zone):
		draw_string(font,footer+Vector2(0,20),"Цель: "+str(Names[route_zone])+" · "+str(roundi(player.distance_to(District.ANCHORS[route_zone])))+" м по прямой",HORIZONTAL_ALIGNMENT_LEFT,-1,14,Color("#edc36a"))
