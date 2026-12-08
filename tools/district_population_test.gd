extends SceneTree
const Yard = preload("res://yard.gd")
const Population = preload("res://district_population.gd")
const Stations = preload("res://station_layout.gd")
var failures := 0
class MockGame extends Node:
	var yard: Node
	var athlete: Node3D
	var online_connection: Node
	func walk_blocked(p: Vector3) -> bool:
		return yard.park.blocked(p) or Stations.blocked(p)

func _initialize() -> void:
	call_deferred("_run")

func check(value: bool, message: String) -> void:
	if not value:
		failures+=1
		push_error(message)

func _run() -> void:
	var game := MockGame.new()
	root.add_child(game)
	game.yard=Yard.new()
	game.add_child(game.yard)
	game.athlete=Node3D.new()
	game.add_child(game.athlete)
	var population := Population.new()
	game.add_child(population)
	population.setup(game)
	population.set_process(false)
	check(population.profiles.size()==25,"25 additional NPCs")
	var names := {}
	var groups := {}
	for i in range(25):
		var p: Dictionary = population.profiles[i]
		names[p.name]=true
		groups[p.home]=int(groups.get(p.home,0))+1
		check(p.strength.size()==6 and p.endurance.size()==6 and p.growth.size()==6,"Physical attributes")
		var plan: Dictionary = population.plans[i]
		check(plan.way.size()>1 and plan.distance>0.0,"Nonempty route %d"%i)
		var cycle := float(plan.work)+float(plan.rest)+2.0*float(plan.travel)
		for j in range(ceili(cycle*5)):
			var t := 1234567.0+float(j)*0.2
			var a := population.sample(i,t)
			var b := population.sample(i,t)
			check(a==b,"Deterministic sample")
			check(not game.walk_blocked(a.position),"Walkable route %d %s"%[i,str(a.position)])
	check(names.size()==25,"Unique names")
	check(groups=={"gym":5,"boxing":4,"peace_park":3,"north_square":2,"central_square":2,"west_gang":3,"east_gang":3,"arena":1,"street":2},"District distribution")
	for p in population.profiles:
		check(p.id.begins_with("district_"),"Independent NPC IDs")
	population._process(0.3)
	check(population.actors.size()<=Population.FULL_BUDGET,"Near-model budget")
	game.athlete.position=Vector3(23,0,25)
	population._process(0.3)
	check(population.actors.size()<=Population.FULL_BUDGET and population.actors.size()+population.free_actors.size()<=Population.FULL_BUDGET,"Pool bounded after travel")
	check(not population.nearby_profiles(Vector3(23,0,25),20).is_empty(),"Nearby profile API")
	game.queue_free()
	await process_frame
	print("District population tests: ",failures," failures")
	quit(0 if failures==0 else 1)
