extends SceneTree
# Runs against the real solo session and its actual resident navigation/physics,
# never a save from a previous installation.
const Game=preload("res://game.gd")
const Slots=preload("res://save_slots.gd")
const D=preload("res://district_map.gd")
const Stations=preload("res://station_layout.gd")
var failures:=0
var checks:=0
func check(ok:bool,why:String)->void:
	checks+=1
	if not ok:
		failures+=1
		if failures<=15:push_error(why)
func inside(p:Vector3)->bool:
	return p.is_finite() and p.x>=D.MIN_X and p.x<=D.MAX_X and p.z>=D.MIN_Z and p.z<=D.MAX_Z
func _initialize()->void:call_deferred("_run")
func _run()->void:
	seed(23122026)
	var game:=Game.new()
	game.slot_index=-1
	game.save_store=Slots.new("user://boundary_fixture_%d"%OS.get_process_id(),"")
	root.add_child(game)
	game.set_process(false);game.set_physics_process(false)
	var crowd=game.npc_crowd
	crowd.apply_population_target(30)
	var outside:=[Vector3(0,0,49),Vector3(-43,0,10),Vector3(2,0,-40),Vector3(39.1,0,11)]
	for p in outside:
		check(crowd._path_blocked(p),"Outside goal accepted as walkable: "+str(p))
		check(inside(crowd.safe_destination(p)),"Outside safe destination "+str(p))
		check(crowd.route(D.GATE,p).is_empty(),"Navigator offers a route past boundary: "+str(p))
	var a:Dictionary=crowd.agents[22]
	var prior:Dictionary=a.duplicate(true)
	a.pos=Vector3(0,0,35.99);a.collision_velocity=Vector3(0,0,2.4);a.timer=50.0
	crowd.simulate(1./30.,[])
	check(inside(a.pos),"Impulse carried gate caretaker into exterior physics: "+str(a.pos))
	crowd.agents[22]=prior
	# Synthesize an out-of-campus handoff, as can happen when map authority
	# changes. No player data or legacy profile fixture is used.
	var handoff:Array=crowd.checkpoint_data()
	for i in [3,7,10,14,17,20]:
		handoff[i].pos=[float(i)-10.0,0.0,48.0+float(i%3)]
		handoff[i].phase="social";handoff[i].social_kind="lookaround"
		handoff[i].social_time=0.0;handoff[i].social_duration=180.0
	handoff[1].phase="social_walk";handoff[1].social_kind="stroll";handoff[1].path=[[0.0,0.0,44.0]]
	crowd.restore_checkpoint(handoff)
	crowd._render_local_roster(true)
	var recovered:=0
	for i in 30:
		var resident:Dictionary=crowd.agents[i]
		var model=crowd.actors[i]
		model._process(.016)
		if inside(resident.pos) and inside(model.global_position):recovered+=1
		for point in resident.path:check(inside(point),"Out-of-bounds transient waypoint after restore")
	check(recovered==30,"Physical and rendered residents inside: %d/30"%recovered)
	# Test actual navigation from the check-in area (reachable from the gate)
	# to the entrance radius of each station, not the solid bench itself.
	# A visible resident is never discarded to conceal the boundary defect.
	# Exercise the exact snapshot consumer without connecting a second client.
	var witness=preload("res://remote_athlete.gd").new()
	root.add_child(witness)
	witness.npc_identity=22
	var outside_sample:Array=crowd.snapshots()[22].duplicate(true)
	outside_sample[0]=0.;outside_sample[2]=49.
	witness.set_npc_snapshot(outside_sample,"Смотритель","Двор",true,false)
	witness._process(.05)
	check(witness.visible and witness.position.is_equal_approx(D.resident_spawn(22)),"First bad sample must not place any actor in forest")
	var legal_sample:Array=outside_sample.duplicate()
	legal_sample[0]=-.5;legal_sample[2]=33.
	witness.set_npc_snapshot(legal_sample,"Смотритель","Двор",true,false)
	witness._process(.05)
	check(witness.position.is_equal_approx(Vector3(-.5,0,33.)),"Legal actor update recovered normally")
	witness.set_npc_snapshot(outside_sample,"Смотритель","Двор",true,false)
	witness._process(.05)
	check(witness.visible and witness.position.is_equal_approx(Vector3(-.5,0,33.)),"Bad later sample must preserve previous legal pose")
	witness.free()
	var routes:=0
	for i in Stations.CENTERS.size():
		var end:Vector3=Stations.center(i)+Vector3.BACK*1.25
		var path:Array=crowd.route(D.GATE,end)
		var good:=not path.is_empty() and Vector3(path.back()).distance_to(end)<.55
		check(good,"Unreachable operator position, station #"+str(i))
		if good:routes+=1
	for point in Stations.FLOOR_POINTS:
		var path:Array=crowd.route(D.GATE,point)
		var good:=not path.is_empty() and Vector3(path.back()).distance_to(point)<.12
		check(good,"Mat unreachable: "+str(point))
		if good:routes+=1
	var max_z:float=-INF
	var moved:Dictionary={}
	var starts:Array=[]
	for resident in crowd.agents:starts.append(resident.pos)
	crowd.collect_humans()
	var sim_time:=12 if OS.get_cmdline_user_args().has("--short") else 180
	for frame in range(sim_time*30):
		crowd.simulate(1./30.,[])
		for i in 30:
			var p:Vector3=crowd.agents[i].pos
			max_z=maxf(max_z,p.z)
			if not inside(p):check(false,"Off-campus at tick %d id %d"%[frame,i])
			if p.distance_to(starts[i])>.5:moved[i]=true
		if frame%300==0:
			crowd._render_local_roster(false)
			for model in crowd.actors:
				model._process(.033)
				check(inside(model.global_position),"Visible actor beyond fence")
	print("CAMPUS_FENCE checks=%d fails=%d recovered=%d/30 routes=%d/24 moved=%d/30 max_z=%.2f simulation_seconds=%d"%[checks,failures,recovered,routes,moved.size(),max_z,sim_time])
	game.free();quit(0 if failures==0 else 1)
