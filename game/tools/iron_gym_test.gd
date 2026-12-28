extends SceneTree
const Yard=preload("res://yard.gd")
const Layout=preload("res://station_layout.gd")
const Crowd=preload("res://npc_crowd.gd")
var failures:=0
class MockGame extends Node:
	var yard: Node
	var athlete: Node3D
	var online_connection: Node
	func walk_blocked(p: Vector3) -> bool:
		return yard.park.blocked(p) or Layout.blocked(p)

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures+=1
		push_error(message)

func _run() -> void:
	var game:=MockGame.new()
	root.add_child(game)
	game.yard=Yard.new()
	game.add_child(game.yard)
	game.athlete=Node3D.new()
	game.add_child(game.athlete)
	var crowd:=Crowd.new()
	game.add_child(crowd)
	crowd.setup(game)
	check(Layout.CENTERS.size()==19 and game.yard.rack_bars.size()==3 and game.yard.squat_bars.size()==3,"Nineteen real stations, including three independent squat racks")
	for kind in [0,5,6,22,23,24,28]:
		check(Layout.TYPES.count(kind)==(5 if kind in [0,5] else 3 if kind in [6,22] else 1),"Exact usable count for type %d"%kind)
	for id in range(Layout.CENTERS.size()):
		var approach:=Layout.center(id)+Vector3(0,0,1.25)
		check(not game.walk_blocked(approach),"Approach clear %d"%id)
		check(not crowd.route(Vector3(0,0,6),approach).is_empty(),"Reachable station %d"%id)
	check(crowd.training_spots.size()==5,"Five explicit outdoor floor mats")
	check(Layout.FLOOR_MAT_SIZE.y>=2.8 and Layout.FLOOR_MAT_OFFSET.z>0.5,"Mats cover hands, head and feet of the longest floor pose")
	for point in Layout.FLOOR_POINTS:
		check(crowd.floor_spot_allowed(point),"Reserved mat")
		check(not game.walk_blocked(point),"Mat is walkable")
		check(not crowd.route(Vector3(0,0,6),point).is_empty(),"Mat reachable")
	check(not crowd.floor_spot_allowed(Vector3(0,0,8)),"No push-ups on main walkway")
	check(not crowd.floor_spot_allowed(Vector3(22,0,25)),"No push-ups on mobility promenade")
	for a in crowd.agents:
		a.phase="rest"
		a.station=-1
	# Five simultaneous reservations; approach, work and exit reserve only the actual mat.
	for i in range(5):
		var spot:Variant=crowd.floor_training_point(i)
		check(spot!=null,"Independent free mat %d"%i)
		var a:Dictionary=crowd.agents[i]
		a.phase="walk";a.ex=1;a.station=-1;a.path=[spot]
	check(crowd.floor_training_point(5)==null,"Sixth user cannot double-book a mat")
	var expected:Vector3=crowd.agents[1].path[-1]
	crowd.agents[1].phase="rest"
	check(crowd.floor_training_point(5)==expected,"Releasing one frees only that mat")
	for a in crowd.agents: a.phase="rest"
	check(crowd.pick_station(6,1,[2,5])==8,"NPC finds third bench")
	check(crowd.pick_station(5,1,[1,4,13,15])==7,"NPC finds third dips station")
	check(crowd.pick_station(0,1,[0,3,12,14])==6,"NPC finds third pull-up bar")
	check(crowd.pick_station(6,1,[2,5,8])==-1,"Occupied benches not double booked")
	check(crowd.pick_station(22,1,[9,10])==11,"Third squat rack is reachable and distinct")
	check(crowd.pick_station(22,1,[9,10,11])==-1,"Occupied squat racks not double booked")
	for id in range(Layout.CENTERS.size()):
		var kind:=Layout.station_type(id)
		var point:=Layout.center(id)
		check(preload("res://district_map.gd").sheltered_at(point)==(kind in [6,22,23,24]),"Correct indoor/outdoor station %d"%id)
		var taken:Array=range(Layout.CENTERS.size())
		taken.erase(id)
		check(crowd.pick_station(kind,1,taken)==id,"Unique reachable reservation %d"%id)
	for point in Layout.FLOOR_POINTS:
		check(preload("res://district_map.gd").zone_at(point)=="workout" and not preload("res://district_map.gd").sheltered_at(point),"No mats inside hall")
	var sp=game.yard.specialty
	game.yard.update_free_weight_racks([16,17,18],[10.0,5.0])
	check(not sp.free_bars[16].visible and not sp.free_bars[18].visible,"Scott and ring apparatus replace their fixed props")
	var actual=preload("res://athlete.gd").new();root.add_child(actual)
	for pair:Array in sp.dumbbells.pairs.values():
		for bell:Node3D in pair:check(bell.is_visible_in_tree(),"Occupied bay, not yet held: real casting stays parked")
	actual.pose(27,.5,0.,1.,6.,[0,0,0,0,0,0]);game.yard.update_free_weight_racks([17],[10.,5.],actual.hand_equipment)
	check(actual.hand_equipment.db[0].is_visible_in_tree() and not sp.dumbbells.pairs[6.][0].is_visible_in_tree() and sp.dumbbells.pairs[6.][1].is_visible_in_tree(),"One physically rendered bell withdraws one matching stocked object")
	actual.walk(1./60.,0.,[0,0,0,0,0,0]);game.yard.update_free_weight_racks([],[10.0,5.0]);actual.queue_free()
	check(sp.free_bars[16].visible and sp.dumbbells.pairs[6.][0].is_visible_in_tree() and sp.free_bars[18].visible and sp.scott_discs[1].visible and not sp.scott_discs[2].visible,"Restored free fixtures display exact manual plates")
	game.queue_free()
	await process_frame
	print("IRON gym tests: ",failures," failures")
	quit(0 if failures==0 else 1)
