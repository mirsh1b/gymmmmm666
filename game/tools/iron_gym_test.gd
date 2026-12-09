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
	check(Layout.CENTERS.size()==12 and game.yard.rack_bars.size()==3 and game.yard.squat_bars.size()==3,"Twelve stations including three squat racks")
	for kind in [0,5,6,22]:
		check(Layout.TYPES.count(kind)==3,"Three of each station")
	for id in range(Layout.CENTERS.size()):
		var approach:=Layout.center(id)+Vector3(0,0,1.25)
		check(not game.walk_blocked(approach),"Approach clear %d"%id)
		check(not crowd.route(Vector3(0,0,6),approach).is_empty(),"Reachable station %d"%id)
	check(crowd.training_spots.size()==3,"Three explicit floor mats")
	check(Layout.FLOOR_MAT_SIZE.y>=2.8 and Layout.FLOOR_MAT_OFFSET.z>0.5,"Mats cover hands, head and feet of the longest floor pose")
	for point in Layout.FLOOR_POINTS:
		check(crowd.floor_spot_allowed(point),"Reserved mat")
		check(not game.walk_blocked(point),"Mat is walkable")
		check(not crowd.route(Vector3(0,0,6),point).is_empty(),"Mat reachable")
	check(not crowd.floor_spot_allowed(Vector3(0,0,8)),"No push-ups on main walkway")
	check(not crowd.floor_spot_allowed(Vector3(22,0,25)),"No push-ups in boxing club")
	for a in crowd.agents:
		a.phase="rest"
		a.station=-1
	crowd.agents[0].ex=1
	crowd.agents[0].phase="walk"
	check(crowd.pushup_reserved(1),"Walking NPC reserves the only push-up slot")
	crowd.agents[0].phase="rest"
	check(not crowd.pushup_reserved(1),"Rest releases push-up slot")
	check(crowd.pick_station(6,1,[2,5])==8,"NPC finds third bench")
	check(crowd.pick_station(5,1,[1,4])==7,"NPC finds third dips station")
	check(crowd.pick_station(0,1,[0,3])==6,"NPC finds third pull-up bar")
	check(crowd.pick_station(6,1,[2,5,8])==-1,"Occupied benches not double booked")
	check(crowd.pick_station(22,1,[9,10])==11,"Third squat rack is reachable and distinct")
	check(crowd.pick_station(22,1,[9,10,11])==-1,"Occupied squat racks not double booked")
	# Older saves may contain multiple NPCs already doing push-ups.
	for i in range(2):
		var agent: Dictionary=crowd.agents[i]
		agent.phase="train"
		agent.ex=1
		agent.station=-1
		agent.pos=Layout.FLOOR_POINTS[i]
	var saved: Array=JSON.parse_string(JSON.stringify(crowd.checkpoint_data()))
	crowd.restore_checkpoint(saved)
	check(crowd.agents[0].phase=="train" and crowd.agents[1].phase=="rest","Legacy saves keep at most one push-up set")
	game.queue_free()
	await process_frame
	print("IRON gym tests: ",failures," failures")
	quit(0 if failures==0 else 1)
