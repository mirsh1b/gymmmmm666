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
	check(park.instance_count > 500, "Park must include surrounding city and greenery")
	check(park.paths.size() >= 8, "Walking circuit and connecting paths")
	check(park.constrain(Vector3(100,0,-100)).is_equal_approx(Vector3(13.1,0,-10.1)), "Park movement bounds")
	check(not park.blocked(Vector3(10.8,0,7.9)), "Outer path must be passable")
	check(park.blocked(Vector3(-7.2,0,5.15)), "Bench must be solid")
	check(not park.blocked(Vector3.ZERO), "Training station stays clear")
	check(yard.weather.surfaces.size() == park.paths.size()+3, "All park walkways respond to weather")
	yard.weather.set_weather(2)
	yard.weather.follow(Vector3(12,0,10))
	check(yard.weather.snow.position.is_equal_approx(Vector3(12,6,10)), "Precipitation follows player")
	park.set_quality(0)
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
