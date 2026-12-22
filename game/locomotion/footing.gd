extends RefCounted
## Tiny, world-local height field for the park's actual walkable meshes.
## Top faces only: a building roof or the top of a bar is never a floor.
const CELL := 3.0
const BASE_Y := -0.01
var cells := {}
var sole_cells := {}
var riser_cells := {}

func predicts_riser(p:Vector3)->bool:
	return riser_cells.has(Vector2i(floori(p.x/CELL),floori(p.z/CELL)))

func needs_sole_envelope(p:Vector3)->bool:
	return sole_cells.has(Vector2i(floori(p.x/CELL),floori(p.z/CELL)))

func register_top(center: Vector3, size: Vector3, yaw: float = 0.0, local_grade := Vector2.ZERO) -> void:
	var half := Vector2(size.x, size.z) * 0.5
	if half.x <= 0.0 or half.y <= 0.0: return
	var cs := cos(yaw)
	var sn := sin(yaw)
	var extent := Vector2(absf(cs)*half.x + absf(sn)*half.y, absf(sn)*half.x + absf(cs)*half.y)
	var xz := Vector2(center.x, center.z)
	var lo := Vector2i(((xz - extent) / CELL).floor())
	var hi := Vector2i(((xz + extent) / CELL).floor())
	var normal := Vector3(-local_grade.x,1.0,-local_grade.y).normalized().rotated(Vector3.UP,yaw)
	var top := [xz, half, cs, sn, center.y + size.y * 0.5, local_grade, normal]
	for x in range(lo.x, hi.x + 1):
		for z in range(lo.y, hi.y + 1):
			var key := Vector2i(x, z)
			if not cells.has(key): cells[key] = []
			cells[key].append(top)

	# Most of a large court is flat. Only border cells, small pads and
	# slopes require seven surface probes per shoe. Include neighbouring toes.
	var pad:=Vector2.ONE*.45
	var start:=Vector2i(((xz-extent-pad)/CELL).floor())
	var end:=Vector2i(((xz+extent+pad)/CELL).floor())
	for x in range(start.x,end.x+1):
		for z in range(start.y,end.y+1):
			if local_grade!=Vector2.ZERO or absf(sn)>.001 and absf(cs)>.001 or x==start.x or x==end.x or z==start.y or z==end.y:
				sole_cells[Vector2i(x,z)]=true
				if not local_grade.is_zero_approx() or center.y+size.y*.5-BASE_Y>.075:
					riser_cells[Vector2i(x,z)]=true

func height_at(point: Vector3) -> float:
	return sample(point).w

func sample(point: Vector3) -> Vector4:
	var xz := Vector2(point.x, point.z)
	var selected := Vector4(0,1,0,BASE_Y)
	for top in cells.get(Vector2i((xz / CELL).floor()), []):
		var offset: Vector2 = xz - Vector2(top[0])
		# Inverse of Godot's positive Y rotation, projected on X/Z.
		var lx := float(top[2])*offset.x - float(top[3])*offset.y
		var lz := float(top[3])*offset.x + float(top[2])*offset.y
		if absf(lx) <= top[1].x and absf(lz) <= top[1].y:
			var grade: Vector2 = top[5]
			var y := float(top[4]) + grade.x*lx + grade.y*lz
			if y > selected.w:
				var n: Vector3 = top[6]
				selected = Vector4(n.x,n.y,n.z,y)
	return selected

func add_mobility_steps(park: Node3D) -> void:
	# Two stair approaches and an inclined approach meeting the same top tread.
	for index in range(5):
		var top := 0.11*float(1+mini(index,4-index))
		var center := Vector3(24.2,top*0.5,23.5+index*0.57)
		var size := Vector3(1.7,top,0.57)
		park.box(center,size,Color("#8e8174"))
		register_top(center,size)
	var run := 2.50
	var rise := 0.33
	var width := 0.54
	var yaw := PI/2.0
	var top_center := Vector3(23.35-run/2.0,rise/2.0,24.64)
	var basis := Basis(Vector3.UP,yaw)*Basis(Vector3.RIGHT,-atan2(rise,run))
	var surface := MeshInstance3D.new()
	var box_mesh := BoxMesh.new()
	box_mesh.size = Vector3(width,0.055,Vector2(run,rise).length())
	surface.mesh = box_mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("#94897d")
	surface.material_override = material
	surface.transform = Transform3D(basis,top_center - basis.y*box_mesh.size.y*0.5)
	surface.name = "MobilityRamp"
	park.add_child(surface)
	register_top(top_center,Vector3(width,0,run),yaw,Vector2(0,rise/run))
