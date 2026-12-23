extends CanvasLayer
## One screen-space block per nearby resident: name, activity and speech share a baseline layout.
## This draws after 3D resolution scaling/temporal AA. Camera projection is sampled every render frame.
var crowd:Node
var cards:Array[PanelContainer]=[]
var captions:Array[Label]=[]
var occupants:Array[int]=[]
var screen:Control
var density:=-1.0

func _ready()->void:
	layer=-1
	process_priority=100
	screen=Control.new();screen.mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_child(screen);screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for i in 3:
		var card:=PanelContainer.new();card.mouse_filter=Control.MOUSE_FILTER_IGNORE
		screen.add_child(card);cards.append(card)
		var cap:=Label.new();cap.mouse_filter=Control.MOUSE_FILTER_IGNORE
		cap.add_theme_color_override("font_color",Color("#f6f1df"))
		card.add_child(cap);captions.append(cap);occupants.append(-1)
		card.hide()

func restyle(px:float)->void:
	density=px
	var style:=StyleBoxFlat.new()
	style.bg_color=Color("#142323eb");style.set_corner_radius_all(roundi(5/px))
	style.content_margin_top=3/px;style.content_margin_bottom=3/px
	style.content_margin_left=7/px;style.content_margin_right=7/px
	for i in cards.size():
		cards[i].add_theme_stylebox_override("panel",style)
		captions[i].add_theme_font_size_override("font_size",maxi(10,roundi(15/px)))
		captions[i].add_theme_constant_override("line_spacing",roundi(1/px))

func _process(_dt:float)->void:
	if not is_instance_valid(crowd) or not is_instance_valid(crowd.owner_game):return
	var game:Node=crowd.owner_game
	var vp:=get_viewport();var cam:=vp.get_camera_3d()
	var active:bool=is_instance_valid(game.athlete) and is_instance_valid(cam) and is_instance_valid(game.hud_root) and game.hud_root.is_visible_in_tree() and not game.modal_ui_open()
	if not active:
		for card in cards:card.hide()
		return
	var px:=maxf(.25,vp.get_stretch_transform().get_scale().y)
	if not is_equal_approx(density,px):restyle(px)
	var bounds:=vp.get_visible_rect().grow(-4/px)
	var people:Array=[]
	var player:Node3D=game.athlete
	for person in crowd.actors:
		if not is_instance_valid(person) or not person.is_visible_in_tree() or not is_instance_valid(person.tag) or person.tag.text.is_empty():continue
		var point:Vector3=person.tag.global_position
		var d:float=person.position.distance_to(player.position)
		if d>=5.5 or cam.is_position_behind(point):continue
		var anchor:=cam.unproject_position(point)
		if not bounds.has_point(anchor):continue
		var id:int=person.get_instance_id()
		people.append({"id":id,"anchor":anchor,"d":d,"rank":d-(.22 if id in occupants else 0.0),"person":person})
	people.sort_custom(func(a:Dictionary,b:Dictionary):return float(a.rank)<float(b.rank) if a.rank!=b.rank else int(a.id)<int(b.id))
	var occupied:Array[Rect2]=[]
	var center:=player.global_position+Vector3.UP
	if not cam.is_position_behind(center):
		var feet:=cam.unproject_position(player.global_position)
		var head:=cam.unproject_position(player.global_position+Vector3.UP*2.0*float(game.athlete.stature_scale))
		var margin:=maxf(10/px,cam.unproject_position(center+cam.global_basis.x*.44).distance_to(cam.unproject_position(center)))
		occupied.append(Rect2(Vector2(minf(feet.x,head.x)-margin,minf(feet.y,head.y)),Vector2(absf(feet.x-head.x)+2*margin,absf(feet.y-head.y))))
	var drawn:=0;var spoke:=false
	for entry in people:
		if drawn>=cards.size():break
		var caption:=captions[drawn];var card:=cards[drawn]
		var speech:String=entry.person.speech_line if not spoke and float(entry.d)<3.5 else ""
		var title:String=entry.person.tag.text
		var font:=caption.get_theme_font("font");var fs:=caption.get_theme_font_size("font_size")
		var message:=title if speech.is_empty() else title.get_slice("\n",0)+"\n"+speech
		var width:=minf(228/px,font.get_multiline_string_size(message,HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x+2)
		if caption.text!=message:caption.text=message
		caption.custom_minimum_size.x=width
		caption.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		# Measure the actual wrapped text at this width now; container minima catch up deferred.
		var ts:=font.get_multiline_string_size(message,HORIZONTAL_ALIGNMENT_LEFT,width,fs,-1,TextServer.BREAK_MANDATORY|TextServer.BREAK_WORD_BOUND|TextServer.BREAK_ADAPTIVE)
		var extent:=Vector2(width+14/px,ts.y+10/px).ceil()
		# Keep walls opaque without altering the orbit camera's own query cache.
		var eye:=cam.global_position
		var point:Vector3=entry.person.tag.global_position
		var blocked:=false
		if is_instance_valid(game.yard.park):
			for wall:AABB in game.yard.park.camera_solids:
				if not wall.has_point(eye) and wall.intersects_segment(eye,point)!=null:blocked=true;break
		if blocked:continue
		var base:Vector2=entry.anchor
		var solved:=false;var slot:=Rect2()
		for offset in [Vector2.ZERO,Vector2(0,-extent.y-4/px),Vector2(-extent.x*.53,-9/px),Vector2(extent.x*.53,-9/px),Vector2(0,-2*extent.y-8/px)]:
			slot=Rect2(((base-Vector2(extent.x*.5,extent.y)+Vector2(offset))*px).round()/px,extent)
			if not bounds.encloses(slot):continue
			var overlap:=false
			for prior in occupied:
				if prior.intersects(slot.grow(3/px)):overlap=true;break
			if not overlap:solved=true;break
		if not solved:continue
		card.position=slot.position;card.size=extent;card.show()
		occupied.append(slot);occupants[drawn]=entry.id
		if not speech.is_empty():spoke=true
		drawn+=1
	for i in range(drawn,cards.size()):cards[i].hide();occupants[i]=-1
