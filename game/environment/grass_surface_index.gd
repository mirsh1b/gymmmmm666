extends RefCounted
## Short-lived visual grass placement mask for an already built park.
## Surface/navigation/collision and audio queries still use WorkoutPark's
## authoritative original API. The index is discarded after grass creation.
const District=preload("res://district_map.gd")
const CELL:=6.0
# Far more than the real campus requires, but bound malformed/oversized
# input so the optional visual acceleration can never allocate an unbounded grid.
const MAX_CELLS:=4096
const MAX_LINKS:=16384
var links:=0
var source:Node3D
var cells:Dictionary={}
var usable:=false

func _init(park:Node3D)->void:
	source=park
	if not is_instance_valid(park) or park.paths.size()!=park.path_bounds.size() or park.path_bounds.size()!=park.path_local.size() or park.path_bounds.size()!=park.path_half.size():return
	# Every entry is the *original* rectangle and, for rotated paths, the
	# original inverse and half extents. Only candidate selection is new.
	for rect:Rect2 in [District.COURT,District.HALL]:
		if not add_bounds(rect,[rect]):return
	for i in park.path_bounds.size():
		var rect:Rect2=park.path_bounds[i]
		if not add_bounds(rect,[rect,park.path_local[i],park.path_half[i]]):return
	for rectangles:Array in [park.paving_bounds,park.road_bounds]:
		for rect:Rect2 in rectangles:
			if not add_bounds(rect,[rect]):return
	usable=true

static func key(point:Vector2)->Vector2i:
	return Vector2i(floori(point.x/CELL),floori(point.y/CELL))

func add_bounds(rect:Rect2,entry:Array)->bool:
	# Unexpected malformed geometry falls back to the original API, not an
	# incomplete mask. The map's finite boxes are positive and small.
	if not rect.position.is_finite() or not rect.end.is_finite() or rect.size.x<=0. or rect.size.y<=0.:return false
	if rect.position.abs().x>1000000. or rect.position.abs().y>1000000. or rect.end.abs().x>1000000. or rect.end.abs().y>1000000.:return false
	var lo:=key(rect.position);var hi:=key(rect.end)
	var columns:=hi.x-lo.x+1;var rows:=hi.y-lo.y+1
	if columns<=0 or rows<=0 or columns>MAX_CELLS or rows>MAX_CELLS or columns*rows>MAX_CELLS or links+columns*rows>MAX_LINKS:return false
	# Inclusive cell ranges are deliberately conservative even though the
	# final Rect2.has_point excludes its end edge.
	for x in range(lo.x,hi.x+1):
		for z in range(lo.y,hi.y+1):
			var cell:=Vector2i(x,z)
			if not cells.has(cell):
				if cells.size()>=MAX_CELLS:return false
				cells[cell]=[]
			cells[cell].append(entry);links+=1
	return true

func is_grass(point:Vector3)->bool:
	if not usable or not point.is_finite() or absf(point.x)>1000000. or absf(point.z)>1000000.:return source.surface_at(point)=="grass"
	var xy:=Vector2(point.x,point.z)
	var candidates:Variant=cells.get(key(xy))
	if candidates==null:return true
	for entry:Array in candidates:
		var rect:Rect2=entry[0]
		if not rect.has_point(xy):continue
		if entry.size()==1:return false
		var local:Vector3=entry[1]*point
		var half:Vector2=entry[2]
		if absf(local.x)<=half.x and absf(local.z)<=half.y:return false
	return true
