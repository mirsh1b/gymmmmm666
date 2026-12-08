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
	check(yard.rack_plates[0][0].material_override!=yard.rack_plates[0][1].material_override and yard.rack_plates[0][0].material_override!=yard.rack_plates[1][0].material_override,"Mutable weight plate materials stay independent")
	check(park.instance_count > 500, "Park must include surrounding city and greenery")
	var rendered:=0
	for batch in park.render_batches:
		rendered+=batch.multimesh.instance_count
	check(rendered==park.instance_count,"Spatial batches preserve all instances")
	var points: Array[Vector3]=[]
	for x in range(-76,77):
		for z in range(-64,121):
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
	check(not park.blocked(Vector3(10.8,0,7.9)), "Outer path must be passable")
	check(park.blocked(Vector3(-7.2,0,5.15)), "Bench must be solid")
	check(not park.blocked(Vector3.ZERO), "Training station stays clear")
	check(not park.blocked(Vector3(0,0,13.65)), "Old gate opens to district")
	check(park.blocked(Vector3(8,0,13.65)), "Fence is solid outside gate")
	check(park.blocked(Vector3(13.7,0,3)), "Side fence is solid")
	check(not park.blocked(Vector3(0,0,-15.75)), "Gym rear exit is open")
	check(park.blocked(Vector3(4,0,-15.75)), "Gym back wall is solid")
	check(park.zone_kind(Vector3(-22,0,25)) == "safe", "Peace park zoning")
	check(park.zone_kind(Vector3(23,0,25)) == "sport", "Boxing zoning")
	check(park.zone_kind(Vector3(22,0,48)) == "gang", "Gang zoning")
	check(park.zone_kind(Vector3(0,0,-12)) == "safe", "Gym zoning")
	# Verify a connected walking grid from the old yard to every new landmark.
	var grid := AStarGrid2D.new()
	grid.region = Rect2i(-76,-64,153,185)
	grid.cell_size = Vector2(0.5,0.5)
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	grid.update()
	for x in range(-76,77):
		for z in range(-64,121):
			if park.blocked(Vector3(float(x)*0.5,0,float(z)*0.5)):
				grid.set_point_solid(Vector2i(x,z),true)
	for anchor in preload("res://district_map.gd").ANCHORS.values():
		var target := Vector2i(roundi(float(anchor.x)*2.0),roundi(float(anchor.z)*2.0))
		check(not grid.get_id_path(Vector2i(0,12),target).is_empty(), "Connected landmark: %s" % str(anchor))
	check(yard.weather.surfaces.size() == park.paths.size()+3, "All park walkways respond to weather")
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
