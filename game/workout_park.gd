extends Node3D
# Batched park scenery; training stations remain unchanged.
const District = preload("res://district_map.gd")
const Scenery = preload("res://yard_scenery.gdshader")
const Stations = preload("res://station_layout.gd")
const MIN_X = District.MIN_X
const MAX_X = District.MAX_X
const MIN_Z = District.MIN_Z
const MAX_Z = District.MAX_Z
var obstacles: Array[Rect2] = []
const OBSTACLE_CELL=4.0
const RENDER_CHUNK=16.0
var obstacle_cells: Dictionary={}
var indexed_obstacles:=0
var camera_padded: Array[AABB]=[]
var camera_query_valid:=false
var camera_query_origin:=Vector3.ZERO
var camera_query_eye:=Vector3.ZERO
var camera_query_result:=0.0
var path_bounds: Array[Rect2]=[]
var render_batches: Array[MultiMeshInstance3D]=[]
var camera_solids: Array[AABB] = []
var paths: Array[MeshInstance3D] = []
var path_local: Array[Transform3D]=[]
var path_half: Array[Vector2]=[]
var road_bounds: Array[Rect2] = []
var paving_bounds: Array[Rect2] = []
var current_night: float = -1.0
var clerestory_keys:Array[SpotLight3D]=[]
var hall_daylight_lamps:Array[OmniLight3D]=[]
var batches: Dictionary = {}
var rng := RandomNumberGenerator.new()
var detail_nodes: Array[MultiMeshInstance3D] = []
var instance_count := 0
var scenery_materials: Array[ShaderMaterial] = []
var resource_pool:=preload("res://environment/scenery_resources.gd").new()
const SolidOccluders=preload("res://environment/solid_occluders.gd")
var retail_spots:Array[SpotLight3D]=[]
const Specimens=preload("res://world/specimen_trees.gd")
var specimen_origins:Array=[]
var specimen_lods:Array[MeshInstance3D]=[]
var specimen_high_shadows:Array[MeshInstance3D]=[]
var specimen_fallback:Array=[]
var specimen_wind:Array[ShaderMaterial]=[]
const TreeBelt=preload("res://world/tree_belt.gd")
var belt_origins:Array=[]
var belt_lods:Array[MultiMeshInstance3D]=[]
var belt_fallback:Array[MultiMeshInstance3D]=[]
var belt_high_shadows:Array[MultiMeshInstance3D]=[]
var recording_belt:=false
var recording_specimen:=false
var crown_lods:Array=[]
var current_quality := 2
var current_weather := 0

func _ready() -> void:
	rng.seed = 192703
	District.build(self)
	preload("res://world/posing_stage.gd").build(self)
	build_floor_mats()
	flush_batches()

func build_floor_mats() -> void:
	# Thin, walkable training mats; no navigation blockers or new exercises.
	for point in Stations.FLOOR_POINTS:
		var pos: Vector3=point+Stations.FLOOR_MAT_OFFSET
		var dimensions: Vector2=Stations.FLOOR_MAT_SIZE
		box(pos+Vector3(0,0.041,0),Vector3(dimensions.x,0.014,dimensions.y),Color("#25292b"))
		for x in [-1.0,1.0]:
			box(pos+Vector3(float(x)*(dimensions.x*0.5-0.04),0.052,0),Vector3(0.035,0.008,dimensions.y-0.08),Color("#9a8566"))
		for z in [-1.0,1.0]:
			box(pos+Vector3(0,0.052,float(z)*(dimensions.y*0.5-0.04)),Vector3(dimensions.x-0.08,0.008,0.035),Color("#9a8566"))

func zone_at(point: Vector3) -> String:
	return District.zone_at(point)

func zone_kind(point: Vector3) -> String:
	return District.zone_kind(point)

func constrain(p: Vector3) -> Vector3:
	return District.constrain_to_site(p)

func obstacle_key(point: Vector2) -> Vector2i:
	return Vector2i(floori(point.x/OBSTACLE_CELL),floori(point.y/OBSTACLE_CELL))

func rebuild_obstacle_index() -> void:
	obstacle_cells.clear()
	for i in range(obstacles.size()):
		index_obstacle(i)

func index_obstacle(i: int) -> void:
	var rect: Rect2=obstacles[i]
	var lo:=obstacle_key(rect.position)
	var hi:=obstacle_key(rect.end)
	for x in range(lo.x,hi.x+1):
		for z in range(lo.y,hi.y+1):
			var key:=Vector2i(x,z)
			if not obstacle_cells.has(key):
				obstacle_cells[key]=[]
			obstacle_cells[key].append(i)
	indexed_obstacles=obstacles.size()

func blocked(p: Vector3) -> bool:
	# Collision is identical to the original Rect2 check. Only candidate
	# selection changes; floori also handles the negative half of the map.
	if indexed_obstacles!=obstacles.size():
		rebuild_obstacle_index()
	var point:=Vector2(p.x,p.z)
	var key:=obstacle_key(point)
	if not obstacle_cells.has(key):
		return false
	for i in obstacle_cells[key]:
		if obstacles[int(i)].has_point(point):
			return true
	return false

func obstacle(p: Vector3, size: Vector2) -> void:
	var padded := size + Vector2(0.48, 0.48)
	obstacles.append(Rect2(Vector2(p.x,p.z)-padded*0.5,padded))
	if indexed_obstacles==obstacles.size()-1:
		index_obstacle(obstacles.size()-1)
	else:
		rebuild_obstacle_index()

# Only opaque walls/buildings block the orbit camera. Thin equipment,
# foliage and open fences must not cause zoom flicker.
func camera_solid(center: Vector3,size: Vector3) -> void:
	camera_solids.append(AABB(center-size*0.5,size))
	camera_padded.append(camera_solids[-1].grow(0.13))
	camera_query_valid=false

func camera_distance(origin: Vector3,eye: Vector3) -> float:
	var full: float=origin.distance_to(eye)
	var distance: float=full
	if full<0.0001:
		return full
	if camera_padded.size()!=camera_solids.size():
		camera_padded.clear()
		camera_query_valid=false
		for solid in camera_solids:
			camera_padded.append(solid.grow(0.13))
	if camera_query_valid and camera_query_origin==origin and camera_query_eye==eye:
		return camera_query_result
	# A segment cannot intersect a box outside its axis-aligned bounds.
	# Inclusive comparisons retain face/edge hits; use the original exact
	# segment test for every remaining candidate.
	var ray_min:=Vector3(minf(origin.x,eye.x),minf(origin.y,eye.y),minf(origin.z,eye.z))
	var ray_max:=Vector3(maxf(origin.x,eye.x),maxf(origin.y,eye.y),maxf(origin.z,eye.z))
	for padded in camera_padded:
		var box_end: Vector3=padded.end
		if ray_max.x<padded.position.x or ray_min.x>box_end.x or ray_max.y<padded.position.y or ray_min.y>box_end.y or ray_max.z<padded.position.z or ray_min.z>box_end.z:
			continue
		if padded.has_point(origin):
			# A target inside a wall can happen during a camera transition.
			# Don't pin the camera to an invalid target; recover on exit.
			continue
		var hit: Variant=padded.intersects_segment(origin,eye)
		if hit is Vector3:
			distance=minf(distance,maxf(0.28,origin.distance_to(hit)-0.07))
			if distance<=0.28:
				break # No later hit can reduce the existing minimum further.
	camera_query_origin=origin
	camera_query_eye=eye
	camera_query_result=distance
	camera_query_valid=true
	return distance

func shape(kind: String, p: Vector3, size: Vector3, color: Color, angle: float = 0.0, layer: int = 0) -> void:
	var key := "%s:%d" % [kind,layer]
	if not batches.has(key):
		batches[key] = []
	var basis := Basis(Vector3.UP,angle) * Basis.from_scale(size)
	var entry:Array=[Transform3D(basis,p),color]
	if recording_belt:entry.append(2)
	elif recording_specimen:entry.append(1)
	batches[key].append(entry)
	instance_count += 1

func shape_transform(kind:String,t:Transform3D,color:Color,layer:int=0)->void:
	var key:="%s:%d"%[kind,layer]
	if not batches.has(key):batches[key]=[]
	var entry:Array=[t,color]
	if recording_belt:entry.append(2)
	batches[key].append(entry)
	instance_count+=1

func box(p: Vector3,size: Vector3,color: Color,angle: float = 0.0,layer: int = 0) -> void:
	shape("box",p,size,color,angle,layer)

func surface_box(p: Vector3,size: Vector3,color: Color,layer: int=2) -> void:
	shape("ground",p,size,color,0.0,layer)
	paving_bounds.append(Rect2(Vector2(p.x,p.z)-Vector2(size.x,size.z)*0.5,Vector2(size.x,size.z)))

func road(p: Vector3,size: Vector3,color: Color) -> void:
	shape("asphalt",p,size,color,0.0,2)
	road_bounds.append(Rect2(Vector2(p.x,p.z)-Vector2(size.x,size.z)*0.5,Vector2(size.x,size.z)))

func surface_at(point: Vector3) -> String:
	var xy:=Vector2(point.x,point.z)
	if District.COURT.has_point(xy) or District.HALL.has_point(xy):
		return "rubber"
	for index in range(paths.size()):
		if not path_bounds[index].has_point(xy):
			continue
		var local:Vector3=path_local[index]*point
		if absf(local.x)<=path_half[index].x and absf(local.z)<=path_half[index].y:
			return "concrete"
	for rect in paving_bounds:
		if rect.has_point(xy):
			return "concrete"
	for rect in road_bounds:
		if rect.has_point(xy):
			return "asphalt"
	return "grass"

func branch(a: Vector3,b: Vector3,width: float,color: Color,layer: int=1) -> void:
	var key: String="cylinder:%d" % layer
	if not batches.has(key):
		batches[key]=[]
	var basis: Basis=Basis(Quaternion(Vector3.UP,(b-a).normalized()))*Basis.from_scale(Vector3(width,a.distance_to(b),width))
	var entry:Array=[Transform3D(basis,(a+b)*0.5),color]
	if recording_belt:entry.append(2)
	elif recording_specimen:entry.append(1)
	batches[key].append(entry)
	instance_count+=1

func leaf(p: Vector3,size: Vector3,color: Color,layer: int = 0) -> void:
	shape("leaf",p,size,color,rng.randf_range(-PI,PI),layer)

# Fruit and flower heads used to share the leaf sphere as a cheap shape.
# They are not foliage and must never acquire a photographic branch texture.
func round_display(p:Vector3,size:Vector3,color:Color,layer:int=0)->void:
	shape("garden_ovoid",p,size,color,rng.randf_range(-PI,PI),layer)

func column(p: Vector3,size: Vector3,color: Color,layer: int = 0) -> void:
	shape("cylinder",p,size,color,0.0,layer)

func campus_path(a:Vector2,b:Vector2,width:float) -> void:
	var direction:=b-a
	var length:=direction.length()
	if length<0.01:
		return
	var angle:=atan2(direction.x,direction.y)
	var center:=(a+b)*0.5
	var node:=MeshInstance3D.new()
	var mesh:=BoxMesh.new()
	# Adjacent pieces overlap just enough to seal the joins. Distinct heights
	# (sub-millimetre variation) avoid coplanar surface shimmer at turns.
	var half:=Vector2(width/2,(length+width*0.52)/2)
	mesh.size=Vector3(width,0.036,half.y*2)
	node.mesh=mesh
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.position=Vector3(center.x,0.003+paths.size()*0.00015,center.y)
	node.rotation.y=angle
	add_child(node)
	paths.append(node)
	path_local.append(node.transform.affine_inverse())
	path_half.append(half)
	var extent:=Vector2(absf(cos(angle))*half.x+absf(sin(angle))*half.y,absf(sin(angle))*half.x+absf(cos(angle))*half.y)
	path_bounds.append(Rect2(center-extent,extent*2))
func fence_run(center: Vector3,length: float,angle: float) -> void:
	var metal := Color("#354746")
	var forward := Vector3.RIGHT.rotated(Vector3.UP,angle)
	for y in [0.20,1.05]:
		box(center+Vector3(0,y,0),Vector3(length,0.055,0.055),metal,angle)
	var segments := maxi(1,ceili(length/1.7))
	for i in range(segments+1):
		var p := center+forward*(-length*0.5+length*float(i)/float(segments))
		box(p+Vector3(0,0.62,0),Vector3(0.075,1.24,0.075),metal)
		if i<segments:
			for j in range(1,5):
				var u := (float(i)+float(j)/5.0)/float(segments)
				box(center+forward*(-length*0.5+length*u)+Vector3(0,0.62,0),Vector3(0.025,0.92,0.025),metal,0.0,1)

func build_boundary() -> void:
	for x in [-13.7,13.7]:
		fence_run(Vector3(x,0,1.5),24.3,PI*0.5)
		obstacle(Vector3(x,0,1.5),Vector2(0.10,24.3))
	fence_run(Vector3(-7.65,0,13.65),12.1,0.0)
	fence_run(Vector3(7.65,0,13.65),12.1,0.0)
	# Open gate connects the original yard with the new district.
	for x in [-7.65,7.65]:
		obstacle(Vector3(x,0,13.65),Vector2(12.1,0.10))
	var dark := Color("#273f3f")
	for x in [-1.72,1.72]:
		box(Vector3(x,1.42,13.65),Vector3(0.20,2.84,0.20),dark)
		obstacle(Vector3(x,0,13.65),Vector2(0.20,0.20))
	box(Vector3(0,2.65,13.65),Vector3(3.64,0.48,0.18),dark)
	box(Vector3(0,2.38,13.65),Vector3(3.64,0.045,0.19),Color("#c4a36a"))
	for side in [-1,1]:
		var sign_label := Label3D.new()
		sign_label.text = "ДВОР  /  WORKOUT PARK"
		sign_label.font_size = 56
		sign_label.pixel_size = 0.003
		sign_label.outline_size = 3
		sign_label.modulate = Color("#f0e2c7")
		sign_label.rotation.y = PI if side<0 else 0.0
		add_child(sign_label)
		sign_label.position = Vector3(0,2.65,13.65+float(side)*0.12)

func bench(p: Vector3) -> void:
	# Municipal graphite steel frames and existing CC0 natural oak. Keep the
	# exact original seating surface, slat positions, NPC target and footprint.
	# The old backrest slats had no physical path to the legs at all.
	var wood := Color("#b18d65")
	var metal := Color("#343b3c")
	for x in [-0.74,0.74]:
		box(p+Vector3(x,0.24,0),Vector3(0.10,0.48,0.40),metal)
		# Footplate and rear slat upright join the original frame through a
		# below-seat bracket; all parts stay within the existing bench blocker.
		box(p+Vector3(x,0.021,0),Vector3(0.18,0.042,0.51),metal)
		box(p+Vector3(x,0.405,-0.184),Vector3(0.085,0.075,0.24),metal)
		box(p+Vector3(x,0.685,-0.264),Vector3(0.075,0.64,0.07),metal)
	# Longitudinal rails support every seating board from below, not through
	# the top surface (the NPC seating witness still uses its original height).
	for z in [-0.105,0.105]:
		box(p+Vector3(0,0.430,z),Vector3(1.61,0.06,0.09),metal)
	for i in range(4):
		shape("wood",p+Vector3(0,0.48,-0.18+0.12*float(i)),Vector3(1.85,0.065,0.105),wood.darkened([.035,0.,.065,.025][i]))
	for i in range(3):
		shape("wood",p+Vector3(0,0.70+0.12*float(i),-0.21),Vector3(1.85,0.10,0.055),wood.darkened([.035,.065,0.][i]))
	obstacle(p,Vector2(1.95,0.68))

var lamp_positions: Array[Vector3] = []

func lamp(p: Vector3) -> void:
	lamp_positions.append(p+Vector3(0,3.55,0.17))
	var metal := Color("#394948")
	column(p+Vector3(0,1.85,0),Vector3(0.085,3.7,0.085),metal)
	box(p+Vector3(0,3.72,0.15),Vector3(0.30,0.10,0.58),metal)
	shape("lamp",p+Vector3(0,3.65,0.17),Vector3(0.23,0.035,0.39),Color("#f5e5bb"))
	obstacle(p,Vector2(0.15,0.15))

func build_recreation() -> void:
	for x in [-7.2,7.2]:
		bench(Vector3(x,0,5.15))
		bench(Vector3(x,0,-3.9))
		for z in [-8.7,10.5]:
			lamp(Vector3(x,0,z))
		var p := Vector3(x,0,10.8)
		box(p+Vector3(0,0.18,0),Vector3(2.45,0.36,1.15),Color("#8d9188"))
		box(p+Vector3(0,0.37,0),Vector3(2.29,0.055,0.99),Color("#554e41"))
		obstacle(p,Vector2(2.45,1.15))
		for i in range(7):
			leaf(p+Vector3(-0.96+float(i)*0.32,0.56,rng.randf_range(-0.22,0.22)),Vector3(0.42,0.42,0.42),Color("#66845e"),1)
	# Pergola and shaded recovery area.
	var shelter := Vector3(-8.1,0,2.7)
	for x in [-1.35,1.35]:
		for z in [-0.75,0.75]:
			var p := shelter+Vector3(x,0,z)
			box(p+Vector3(0,1.15,0),Vector3(0.12,2.30,0.12),Color("#40504a"))
			obstacle(p,Vector2(0.12,0.12))
	for j in range(8):
		box(shelter+Vector3(-1.35+0.39*float(j),2.35,0),Vector3(0.30,0.12,1.85),Color("#8c7358"))
	bench(shelter)

func tree(p: Vector3,height: float,layer: int = 0) -> void:
	recording_specimen=Specimens.selected(p,layer)
	if recording_specimen:specimen_origins.append([p,height])
	var planting:=Vector2(p.x,p.z)
	var street_tree:=layer==2 and p.z>40. and p.z<46.
	if street_tree:p=preload("res://world/residential_facade.gd").south_planting(p)
	var variant:int=absi(hash(planting))%4
	recording_belt=layer==2 and variant!=0
	if recording_belt:belt_origins.append([p,height])
	var green := Color("#536f4c").lerp(Color("#81945a"),rng.randf())
	shape("tree_bark",p+Vector3(0,height*0.35,0),Vector3(height*0.055,height*0.70,height*0.055),Color("#655542"),0.,layer)
	# Beyond the fence the skyline alternates narrow evergreens, spreading
	# double crowns and lighter young trees. All remain instanced far scenery.
	if layer==2 and variant==0:
		shape("evergreen",p+Vector3(0,height*.55,0),Vector3(height*.48,height*.53,height*.47),Color("#4c6959"),0,2)
		shape("evergreen",p+Vector3(0,height*.75,0),Vector3(height*.34,height*.55,height*.34),Color("#5e7765"),0,2)
	elif layer==2 and variant==1:
		leaf(p+Vector3(-height*.095,height*.66,height*.035),Vector3(height*.45,height*.43,height*.45),green,2)
		leaf(p+Vector3(height*.10,height*.77,-height*.045),Vector3(height*.41,height*.53,height*.43),green.lightened(.05),2)
	else:
		leaf(p+Vector3(0,height*0.77,0),Vector3(height*0.48,height*0.58,height*0.46),green,layer)
	if street_tree:preload("res://world/street_court.gd").crown_branches(self,p,height,green,variant==0)
	if layer != 2:
		for i in range(3):
			var a := float(i)*TAU/3.0+rng.randf_range(-0.5,0.5)
			leaf(p+Vector3(cos(a)*height*0.15,height*rng.randf_range(0.65,0.85),sin(a)*height*0.15),Vector3(height*0.36,height*0.40,height*0.34),green.lightened(rng.randf_range(0.01,0.13)),layer)
		# Deterministic sub-crowns and branches, kept in detail batches.
		# Separate RNG preserves all existing district layout choices.
		var local_rng := RandomNumberGenerator.new()
		local_rng.seed=absi(hash(p))
		for i in range(6):
			var angle: float=float(i)*TAU/6.0+local_rng.randf_range(-0.2,0.2)
			var tip: Vector3=p+Vector3(cos(angle)*height*0.18,height*local_rng.randf_range(0.59,0.78),sin(angle)*height*0.18)
			branch(p+Vector3(0,height*0.43,0),tip,height*0.024,Color("#685641"),1)
			shape("leaf",tip+Vector3(0,height*0.12,0),Vector3(height*0.27,height*0.33,height*0.25),green.lightened(local_rng.randf_range(-0.08,0.12)),angle,1)

	recording_specimen=false;recording_belt=false

func build_landscape() -> void:
	for x in [-8.0,8.0]:
		for z in [-2.4,4.0]:
			if x<0.0 and z>0.0:
				continue
			var p := Vector3(x,0,z)
			for i in range(5):
				leaf(p+Vector3(float(i-2)*0.27,0.29,rng.randf_range(-0.15,0.15)),Vector3(0.48,0.58,0.48),Color("#577650").lightened(rng.randf_range(0.0,0.12)))
			obstacle(p,Vector2(1.65,0.65))

func building(p: Vector3,angle: float,floors: int,width: float,depth: float,distant: bool) -> void:
	var rot := Basis(Vector3.UP,angle)
	var h := float(floors)*2.65
	var color := Color("#b7ad9a").lerp(Color("#829293"),rng.randf())
	var layer := 2 if distant else 0
	if not distant:shape("facade",p+Vector3(0,h*0.5,0),Vector3(width,h,depth),color,angle,layer)
	# Buildings are axis-aligned or quarter-turns in the district.
	var ext: Vector3=Vector3(absf(cos(angle))*width+absf(sin(angle))*depth,h,absf(sin(angle))*width+absf(cos(angle))*depth)
	camera_solid(p+Vector3(0,h*0.5,0),ext)
	if distant:
		preload("res://world/residential_facade.gd").build(self,p,angle,floors,width,depth,color)
		# Preserve the old per-window tint draws in the park's private palette RNG.
		for _window in range(floors*maxi(2,floori(width/2.0))):rng.randf()
		return
	box(p+Vector3(0,h+0.17,0),Vector3(width+0.32,0.34,depth+0.32),color.darkened(0.25),angle,layer)
	var windows := maxi(2,floori(width/2.0))
	for f in range(floors):
		for j in range(windows):
			var x := -width*0.5+width*(float(j)+0.5)/float(windows)
			var pos := p+rot*Vector3(x,1.45+float(f)*2.65,depth*0.5+0.035)
			var glass := Color("#546c7b").lerp(Color("#a7b3b0"),rng.randf()*0.48)
			shape("glass",pos,Vector3(1.05,1.27,0.06),glass,angle,2)
			if not distant:
				box(pos+Vector3(0,-0.69,0)+rot*Vector3(0,0,0.07),Vector3(1.28,0.09,0.23),color.lightened(0.2),angle,1)
				var frame: Color=color.darkened(0.38)
				for dx in [-0.55,0.55]:
					box(pos+rot*Vector3(dx,0,0.055),Vector3(0.055,1.38,0.07),frame,angle,1)
				for dy in [-0.66,0.66]:
					box(pos+rot*Vector3(0,dy,0.055),Vector3(1.15,0.055,0.07),frame,angle,1)
				box(pos+rot*Vector3(0,0,0.055),Vector3(0.045,1.27,0.065),frame,angle,1)
	if not distant:
		box(p+rot*Vector3(0,1.1,depth*0.5+0.06),Vector3(1.28,2.2,0.08),Color("#56615e"),angle)
		for f in range(1,floors):
			box(p+rot*Vector3(0,float(f)*2.65+0.12,depth*0.5+0.37),Vector3(2.6,0.18,0.85),color.darkened(0.1),angle,1)

func flush_batches() -> void:
	if is_inside_tree() and get_viewport().use_occlusion_culling:
		SolidOccluders.install(self,batches)
	for key in batches:
		var parts := str(key).split(":")
		var layer := int(parts[1])
		var mesh:=resource_pool.mesh_for(parts[0],layer)
		var mat:ShaderMaterial=mesh.material
		if not scenery_materials.has(mat):scenery_materials.append(mat)
		var entries: Array=batches[key]
		# A district-wide MultiMesh cannot be frustum culled per instance.
		# Spatially partition only large repeated batches; preserve every mesh,
		# transform and tint, and share the same material and primitive mesh.
		var groups: Dictionary={}
		var spatial:bool=entries.size()>=256 and str(parts[0]) not in ["ground","asphalt"]
		for entry in entries:
			var pos:Vector3=entry[0].origin
			# z=1 is *only* geometry authored during the four replaced trees.
			# Splitting the original groups keeps Low/Medium visually intact.
			var tile:=Vector3i(floori(pos.x/RENDER_CHUNK) if spatial else 0,floori(pos.z/RENDER_CHUNK) if spatial else 0,int(entry[2]) if entry.size()>2 else 0)
			if not groups.has(tile):groups[tile]=[]
			groups[tile].append(entry)
		for chunk in groups:
			var group: Array=groups[chunk]
			var mm:=MultiMesh.new()
			mm.transform_format=MultiMesh.TRANSFORM_3D
			mm.use_colors=true
			mm.mesh=mesh
			if parts[0] in ["leaf","evergreen"]:
				var photo:=resource_pool.canopy_for(parts[0],layer)
				crown_lods.append([mm,mesh,photo])
				if not scenery_materials.has(photo.material):scenery_materials.append(photo.material)
				if current_quality>=2:mm.mesh=photo
			resource_pool.provision_residential(self,mm,parts[0],layer)
			mm.instance_count=group.size()
			for i in range(group.size()):
				mm.set_instance_transform(i,group[i][0])
				mm.set_instance_color(i,group[i][1])
			var node:=MultiMeshInstance3D.new()
			node.name="Park_%s_%d_%d"%[str(key).replace(":","_"),chunk.x,chunk.y]
			if chunk.z==1:
				node.name+="_Fallback"
				specimen_fallback.append([node,layer])
			elif chunk.z==2:
				node.name+="_BeltFallback";belt_fallback.append(node)
			node.multimesh=mm
			if parts[0]=="campus_glass" or (layer!=0 and not (layer==1 and parts[0] in ["leaf","garden_ovoid"])):
				node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(node)
			render_batches.append(node)
			if layer==1:
				detail_nodes.append(node)
	batches.clear()
	Specimens.build(self)
	TreeBelt.build(self)
	Specimens.sync(self)
	TreeBelt.sync(self)

func set_quality(value: int) -> void:
	set_visuals(value,current_weather)

func set_visuals(value: int,mode: int) -> void:
	current_quality=value
	current_weather=mode
	resource_pool.set_residential_quality(value)
	preload("res://environment/clerestory_keys.gd").sync(self)
	for i in retail_spots.size():
		retail_spots[i].visible=value>=2
		retail_spots[i].shadow_enabled=(value>=3 or (value==2 and i==0))
	for lod in crown_lods:
		var wanted:Mesh=lod[2] if value>=2 else lod[1]
		if lod[0].mesh!=wanted:lod[0].mesh=wanted
	for node in detail_nodes:
		node.visible = value>0
	Specimens.sync(self)
	TreeBelt.sync(self)
	for mat in scenery_materials:
		mat.set_shader_parameter("detail",0.0 if value==0 else (0.45 if value==1 else 1.0))
		mat.set_shader_parameter("weather",float(mode))

func set_night(value: float) -> void:
	var next: float=clampf(value,0.0,1.0)
	if absf(current_night-next)<0.008:
		return
	current_night=next
	preload("res://environment/clerestory_keys.gd").sync(self)
	for mat in scenery_materials:
		mat.set_shader_parameter("night",next)
