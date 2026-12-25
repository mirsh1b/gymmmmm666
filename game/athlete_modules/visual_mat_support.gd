extends RefCounted
## Physical top of the existing rendered rubber pad and its thin trim.
## Presentation only; this component never queries or writes collision, movement or training.
const Stations=preload("res://station_layout.gd")
static var nearby:=_mat_bounds()
static func _mat_bounds()->Rect2:
	var s:Vector2=Stations.FLOOR_MAT_SIZE
	var p:Vector3=Stations.FLOOR_POINTS[0]+Stations.FLOOR_MAT_OFFSET
	var rect:=Rect2(Vector2(p.x,p.z)-s*.5,s)
	for point:Vector3 in Stations.FLOOR_POINTS:
		var c:Vector3=point+Stations.FLOOR_MAT_OFFSET
		rect=rect.merge(Rect2(Vector2(c.x,c.z)-s*.5,s))
	return rect.grow(2.4)
static func top_at(world:Vector3)->float:
	var halfsize:=Stations.FLOOR_MAT_SIZE*.5
	for point:Vector3 in Stations.FLOOR_POINTS:
		var center:Vector3=point+Stations.FLOOR_MAT_OFFSET
		var d:=Vector2(absf(world.x-center.x),absf(world.z-center.z))
		if d.x>halfsize.x or d.y>halfsize.y:continue
		var rim:bool=(absf(d.x-(halfsize.x-.04))<.0175 and d.y<=halfsize.y-.04) or (absf(d.y-(halfsize.y-.04))<.0175 and d.x<=halfsize.x-.04)
		return .056 if rim else .048
	return 0.
static func under_feet(frame:Transform3D,ankles:Array,scale_m:float)->Vector2:
	var s:=Vector2.ZERO
	if not nearby.has_point(Vector2(frame.origin.x,frame.origin.z)):return s
	for side in 2:
		var world:Vector3=frame*Vector3(ankles[side])
		var y:=top_at(world)
		if y>0.:s[side]=maxf(0.,y-frame.origin.y)/maxf(scale_m,.001)
	return s
