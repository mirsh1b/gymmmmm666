extends SceneTree
const Yard = preload("res://yard.gd")
var failures := 0
func _initialize() -> void:
	call_deferred("_run")
func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)
func _run() -> void:
	var yard := Yard.new()
	root.add_child(yard)
	var park := yard.park
	yard.set_rack_stack(0,[5.0,2.5])
	yard.set_rack_stack(1,[5.0])
	var shared_mesh:Mesh=yard.rack_plates[1][0].mesh
	yard.set_rack_stack(0,[20.0])
	check(yard.rack_plates[1][0].mesh==shared_mesh and yard.rack_plates[1][0].get_meta("casting_kg")==5.0 and yard.rack_plates[0][0].get_meta("casting_kg")==20.0,"Updating one rack cannot alter cached surfaces or stamps on another")
	check(park.instance_count > 500, "Park must include surrounding city and greenery")
	var rendered:=0
	for batch in park.render_batches:
		rendered+=batch.multimesh.instance_count
	check(rendered==park.instance_count,"Spatial batches preserve all instances")
	var points: Array[Vector3]=[]
	for x in range(-76,77):
		for z in range(-64,73):
			points.append(Vector3(float(x)*0.5,0,float(z)*0.5))
	for rect in park.obstacles:
		for xy in [rect.position,rect.end,rect.get_center()]:
			points.append(Vector3(xy.x,0,xy.y))
	var rng:=RandomNumberGenerator.new()
	rng.seed=50248
	for i in range(3000):
		points.append(Vector3(rng.randf_range(-45,45),0,rng.randf_range(-40,68)))
	var reference: Array[bool]=[]
	var before:=Time.get_ticks_usec()
	for point in points:
		var hit:=false
		for rect in park.obstacles:
			if rect.has_point(Vector2(point.x,point.z)):
				hit=true
				break
		reference.append(hit)
	var linear_us:=Time.get_ticks_usec()-before
	before=Time.get_ticks_usec()
	var candidates:=0
	for i in range(points.size()):
		var point: Vector3=points[i]
		check(park.blocked(point)==reference[i],"Spatial index must match linear collision")
		candidates+=park.obstacle_cells.get(park.obstacle_key(Vector2(point.x,point.z)),[]).size()
	var indexed_us:=Time.get_ticks_usec()-before
	print("Spatial collision: ",points.size()," queries; linear usec=",linear_us," indexed usec=",indexed_us," candidates=",candidates," full scan upper bound=",points.size()*park.obstacles.size()," batches=",park.render_batches.size())
	check(candidates<points.size()*park.obstacles.size()/4.0,"Spatial index reduces candidate count")
	var extra:=Vector3(37,0,-31)
	park.obstacle(extra,Vector2(0.1,0.1))
	check(park.blocked(extra),"New obstacle indexed immediately")
	park.obstacles.pop_back()
	check(not park.blocked(extra),"Index rebuild after obstacle removal")
	check(park.paths.size() >= 8, "Walking circuit and connecting paths")
	check(park.constrain(Vector3(100,0,-100)).is_equal_approx(Vector3(38,0,-32)), "Park movement bounds")
	var map=preload("res://district_map.gd")
	check(map.FACILITIES.keys()==["gym","workout","grocery","sports"], "One hall, one outdoor park, two separate stores")
	check(park.blocked(Vector3(-28,0,9)) and not park.blocked(Vector3(-25,0,9)), "Solid bench alongside a walkable promenade")
	check(not park.blocked(Vector3.ZERO) and not park.blocked(map.GATE), "Equipment and main entrance stay clear")
	check(not park.blocked(Vector3(0,0,-5)) and not park.blocked(Vector3(0,0,-20)), "Both hall doorways clear")
	check(park.blocked(Vector3(4,0,-5)) and park.blocked(Vector3(4,0,-20)), "Solid hall front and back elsewhere")
	check(map.sheltered_at(Vector3(9.4,0,-7.5)) and not map.sheltered_at(Vector3.ZERO),"Squat racks roofed, outdoor equipment exposed")
	check(park.camera_distance(Vector3(4,1,-7),Vector3(4,1,1))<2.1,"Gym facade stops the third-person camera")
	check(park.camera_distance(Vector3(2,1,-11),Vector3(2,9,-11))<4.6,"Gym roof stops the elevated camera")
	check(park.surface_at(Vector3(4,0,19))=="concrete" and park.surface_at(Vector3(3.5,0,21.5))=="grass","Paving queries distinguish crossing and verge")
	for side in [-1,1]:
		var service:Vector3=map.SHOP_POINTS["grocery" if side<0 else "sports"]
		check(map.shop_at(service)==("grocery" if side<0 else "sports"),"Independent shop service point")
		check(map.shop_at(Vector3(7.8*side,0,19))=="" and map.shop_at(Vector3(service.x,8,19))=="","Cannot buy outside / above shop")
		check(not park.blocked(Vector3(8.5*side,0,19)) and not park.blocked(service),"Physical shop doorway and customer aisle")
		check(park.blocked(Vector3(8.5*side,0,16.5)) and park.blocked(Vector3(13.4*side,0,19)),"Window and counter physically solid")
	for point in [Vector3(-22,0,25),Vector3(23,0,25),Vector3(22,0,32),Vector3(0,0,-12)]:
		check(park.zone_kind(point)=="safe","No combat zoning anywhere on campus")
	# Walking graph from the southern gate to each public destination.
	var grid := AStarGrid2D.new()
	grid.region = Rect2i(-76,-64,153,137)
	grid.cell_size = Vector2(0.5,0.5)
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	grid.update()
	for x in range(-76,77):
		for z in range(-64,73):
			if park.blocked(Vector3(float(x)*0.5,0,float(z)*0.5)):
				grid.set_point_solid(Vector2i(x,z),true)
	for anchor in preload("res://district_map.gd").ANCHORS.values():
		var target := Vector2i(roundi(float(anchor.x)*2.0),roundi(float(anchor.z)*2.0))
		check(not grid.get_id_path(Vector2i(0,68),target).is_empty(), "Connected landmark: %s" % str(anchor))
	for event_spot in [map.EVENT_ENTRY]+map.EVENT_WAIT:
		var step:=Vector2i(roundi(event_spot.x*2.0),roundi(event_spot.z*2.0))
		check(not park.blocked(event_spot) and not grid.get_id_path(Vector2i(0,68),step).is_empty(),"Physical access to registration or spectator mark")
	check(map.competition_at(map.EVENT_ENTRY) and park.blocked(map.EVENT_BOARD) and not map.competition_at(map.EVENT_BOARD+Vector3.RIGHT) and not map.competition_at(map.SHOP_POINTS.sports),"Registration from service side only")
	var used:={}
	for id in range(30):
		var spawn:Vector3=map.resident_spawn(id)
		var dest:=Vector2i(roundi(spawn.x*2),roundi(spawn.z*2))
		check(not used.has(spawn) and not park.blocked(spawn) and not preload("res://station_layout.gd").blocked(spawn) and preload("res://station_layout.gd").nearest(spawn)<0,"Distinct resident entry away from apparatus interaction or collision")
		check(not grid.get_id_path(Vector2i(0,68),dest).is_empty(),"Resident entry connected to entrance %s"%id)
		used[spawn]=true
	yard.weather.set_weather(1)
	yard.weather.follow(Vector3(2,0,-12))
	check(not yard.weather.rain.visible,"Rain stays outside roofed hall")
	yard.weather.follow(map.GATE)
	check(yard.weather.rain.visible,"Rain visible again at main entrance")
	check(yard.weather.surfaces.size() == park.paths.size()+2, "All park walkways respond to weather")
	yard.weather.set_weather(2)
	yard.weather.follow(Vector3(12,0,10))
	check(yard.weather.snow.position.is_equal_approx(Vector3(12,6,10)), "Precipitation follows player")
	park.set_visuals(2,2)
	check(park.scenery_materials.size()>=6,"Distinct batched surface types")
	for mat in park.scenery_materials:
		check(float(mat.get_shader_parameter("weather"))==2.0,"District materials follow snow")
	park.set_quality(0)
	for mat in park.scenery_materials:
		check(float(mat.get_shader_parameter("detail"))==0.0,"Low quality disables fine scenery shader")
	for node in park.detail_nodes:
		check(not node.visible, "Low graphics hides secondary detail")
	yard.target = Vector3(0,1.6,-9)
	yard.yaw = PI
	yard.zoom = 7.0
	yard._update_camera(1.0)
	check(yard.camera.position.z < -12.0, "Camera no longer clips at old facade")
	yard.queue_free()
	await process_frame
	if failures == 0:
		print("Park tests OK")
	quit(0 if failures == 0 else 1)
