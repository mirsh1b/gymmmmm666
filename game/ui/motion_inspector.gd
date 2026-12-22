extends Control
## The actual athlete feeds the schematic: no second 3D world or invented demonstration.
var game:Node
func setup(g:Node)->void:
	game=g;name="ExerciseMotionInspector";mouse_filter=Control.MOUSE_FILTER_IGNORE
	custom_minimum_size=Vector2(205,116)
	set_process(false)
func _notification(what:int)->void:
	if what==NOTIFICATION_VISIBILITY_CHANGED and is_node_ready():
		set_process(is_visible_in_tree() and is_instance_valid(game) and game.mounted)
var clock:=0.
func _process(dt:float)->void:
	clock+=dt
	if clock>=.11:clock=0.;queue_redraw()
func _draw()->void:
	if not is_instance_valid(game) or not is_instance_valid(game.athlete):return
	var p:Dictionary=game.athlete.last_pose
	if not p.has("hip") or not p.has("hands") or p.hands.size()<2:return
	var x:Array=[p.head,p.shoulder,p.hip,p.hands[0],p.hands[1],p.knees[0],p.knees[1],p.ankles[0],p.ankles[1]]
	var pts:=PackedVector2Array()
	var box:=Rect2()
	for i in range(x.size()):
		var v:Vector3=x[i];var projected:=Vector2(v.x*.77+v.z*.70,-v.y+v.z*.09)
		pts.append(projected)
		if i==0:box=Rect2(projected,Vector2.ZERO)
		else:box=box.expand(projected)
	var r:=Rect2(5,5,size.x*.46-8.,size.y-24.)
	var k:=minf(r.size.x/maxf(box.size.x,.02),r.size.y/maxf(box.size.y,.02))
	for i in range(pts.size()):pts[i]=(pts[i]-box.get_center())*k+r.get_center()
	var text:=Color("#e9ecef");var accent:=Color("#efb264")
	for pair in [[0,1],[1,2],[1,3],[1,4],[2,5],[2,6],[5,7],[6,8]]:draw_line(pts[pair[0]],pts[pair[1]],text,2.4,true)
	for j in [3,4,7,8]:draw_circle(pts[j],2.7,accent)
	draw_circle(pts[0],3.7,text)
	draw_string(ThemeDB.fallback_font,Vector2(5,size.y-3),"Поза · сейчас",HORIZONTAL_ALIGNMENT_LEFT,-1,12,text)
	# Two simple body maps (front / back); highlighted locations correspond to the same six groups used in gameplay.
	var mid:=size.x*.49;var w:=size.x-mid
	var values:Array=game.weights()
	for side in range(2):
		var cx:=mid+w*(.23+float(side)*.48);var top:=14.
		draw_circle(Vector2(cx,top),5.0,text)
		draw_line(Vector2(cx,top+8),Vector2(cx,top+43),text,9.)
		for sign_ in [-1,1]:
			draw_line(Vector2(cx+sign_*4,top+10),Vector2(cx+sign_*14,top+33),text,3.8,true)
			draw_line(Vector2(cx,top+42),Vector2(cx+sign_*8,top+67),text,4.,true)
		var groups: Array=[[1,Vector2(0,15)],[5,Vector2(0,32)],[3,Vector2(-10,22)]] if side==0 else [[0,Vector2(0,22)],[2,Vector2(-7,12)],[4,Vector2(10,22)]]
		for entry in groups:
			var id:int=entry[0];var local:Vector2=entry[1]
			var color:=Color("#424950").lerp(accent,clampf(float(values[id]),0,1))
			draw_circle(Vector2(cx,top)+local,4.7,color)
			if not is_zero_approx(local.x):draw_circle(Vector2(cx-local.x,top+local.y),4.7,color)
		draw_string(ThemeDB.fallback_font,Vector2(cx-16,size.y-3),"Перед" if side==0 else "Спина",HORIZONTAL_ALIGNMENT_LEFT,-1,12,text)
