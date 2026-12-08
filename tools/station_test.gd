extends SceneTree
const Game = preload("res://game.gd")
const Layout = preload("res://station_layout.gd")
var failures := 0
func _initialize() -> void:
	call_deferred("_run")
func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)
func _run() -> void:
	var g := Game.new()
	root.add_child(g)
	g.set_physics_process(false)
	check(g.yard.rack_bars.size() == 2, "Two independent bench racks")
	for id in range(6):
		var pos := Layout.center(id)
		check(g.yard.park.constrain(pos).is_equal_approx(pos), "Station inside park")
		check(Layout.nearest(pos) == id, "Distinct interaction target")
		check(not g.yard.park.blocked(pos), "Station not obstructed")
		g.athlete.position = pos + Vector3(0,0,1.1)
		g.toggle_mount()
		check(g.mounted and g.station_id == id, "Mount exact apparatus")
		check(g.station == Layout.station_type(id), "Correct exercise family")
		if g.station == 6:
			var row := 0 if id == 2 else 1
			check(not g.yard.rack_bars[row].visible, "Only mounted rack is hidden")
			check(g.yard.rack_bars[1-row].visible, "Other bench remains available")
		g.toggle_mount()
		check(not g.mounted and g.station_id == -1, "Dismount releases exact station")
		check(g.athlete.position.is_equal_approx(pos+Vector3(0,0,1.25)), "Dismount stays at same apparatus")
		check(g.yard.rack_bars[0].visible and g.yard.rack_bars[1].visible, "Racks restored")
	var snapshot := [0,0,-8.5,0,1,9,0,0,1,0,0,0,1,[0,0,0,0,0,0],2,-1,0,0,0]
	check(Layout.remote_station(snapshot) == 3, "Remote uses second pull-up bar")
	snapshot[4] = 0
	check(Layout.remote_station(snapshot) == -1, "Walking player does not occupy equipment")
	check(Layout.blocked(Layout.center(3)+Vector3(1.22,0,0)), "Second bar posts are solid")
	g.yard.update_bench_racks([2,5])
	check(not g.yard.rack_bars[0].visible and not g.yard.rack_bars[1].visible, "Both benches can be occupied")
	g.queue_free()
	await process_frame
	if failures == 0:
		print("Equipment tests OK")
	quit(0 if failures == 0 else 1)
