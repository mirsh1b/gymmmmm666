extends SceneTree
# Test through the same controller advance() invoked by walk_step's physical inputs.
const Game = preload("res://game.gd")
const Slots = preload("res://save_slots.gd")
const Controller = preload("res://locomotion/player_controller.gd")
const Stations = preload("res://station_layout.gd")
var failures := 0
var checks := 0

func _initialize() -> void: call_deferred("run")
func require(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(why)

func run() -> void:
	var game := Game.new()
	var path := "user://terrain_play_%s"%Time.get_ticks_usec()
	game.save_store=Slots.new(path,path.path_join("unused.json"));game.slot_index=1
	root.add_child(game)
	for frame in 2: await process_frame
	require(game.session_ready,"Real session must initialize")
	game.set_physics_process(false)
	var dt := 1.0/60
	game.athlete.position=Vector3(24.2,0,23.05)
	game.athlete.rotation.y=PI
	game.yard.rendered_yaw=PI
	game.walk_motion_direction=Vector3.BACK
	game.net_walk_speed=0.0
	game.athlete.walk(0,0,game.growth)
	var max_y := -1.0
	var max_speed := 0.0
	var max_rise := 0.0
	var valid_anchors := 0
	var max_drift := 0.0
	for frame in 120:
		var old := game.athlete.position
		var anchors: Array=game.athlete.sole_anchors.duplicate()
		var planted: Array=game.athlete.planted.duplicate()
		Controller.advance(game,dt,Vector2(0,-1),false,false,false,false)
		var pos := game.athlete.position
		max_y=maxf(max_y,pos.y)
		max_speed=maxf(max_speed,game.net_walk_speed)
		max_rise=maxf(max_rise,pos.y-old.y)
		for side in 2:
			if planted[side] and game.athlete.planted[side]:
				var delta:Vector3=game.athlete.sole_anchors[side]-anchors[side]
				max_drift=maxf(max_drift,Vector2(delta.x,delta.z).length())
				valid_anchors+=1
	require(game.athlete.position.z>25.4 and max_y>0.29,"Player must actually climb the three treads: "+str(game.athlete.position))
	require(max_rise<=1.45*dt+0.001 and max_speed>2.0,"Step is smooth and gait follows real travel")
	require(valid_anchors>20 and max_drift < 0.09,"Loaded soles drifted or never planted: "+str(max_drift))
	for frame in 80: Controller.advance(game,dt,Vector2.ZERO,false,false,false,false)
	require(game.net_walk_speed<0.08,"Movement eases to a stop")
	var start := game.athlete.position
	Controller.advance(game,dt,Vector2.ZERO,false,false,false,true)
	game.start_floor()
	require(game.athlete.ground_motion.airborne and not game.mounted,"Jump cannot turn into a midair exercise")
	var apex := start.y
	var landed_count := 0
	for frame in 75:
		Controller.advance(game,dt,Vector2.ZERO,false,false,false,true)
		apex=maxf(apex,game.athlete.position.y)
		if game.athlete.ground_motion.just_landed: landed_count+=1
	require(apex>start.y+0.36 and landed_count==1 and not game.athlete.ground_motion.airborne,"Real jump returns to terrain exactly once")
	# Place player near a *real* bar, start facing away; admission must not snap yaw.
	game.station_id=0
	game.station=Stations.station_type(0)
	game.exercise=0
	game.athlete.position=Stations.center(0)+Vector3(0,0,0.65)
	game.athlete.rotation.y=1.6
	var origin := game.athlete.position
	game.mount_here()
	require(game.mounted and game.athlete.position==origin and absf(game.athlete.rotation.y-1.6)<0.001,"Beginning a mount must not teleport or snap heading")
	var largest_delta := 0.0
	var largest_turn := 0.0
	for frame in range(ceili(Game.EQUIPMENT_MOUNT_DURATION/dt)+2):
		var old := game.athlete.position
		var facing := game.athlete.rotation.y
		game._physics_process(dt)
		largest_delta=maxf(largest_delta,old.distance_to(game.athlete.position))
		largest_turn=maxf(largest_turn,absf(wrapf(game.athlete.rotation.y-facing,-PI,PI)))
	require(game.mount_blend>0.99 and absf(game.athlete.rotation.y)<0.01 and game.athlete.position.distance_to(Stations.center(0))<0.01,"Mount ends at the actual bar")
	require(largest_delta<0.12 and largest_turn<0.23,"Entry is continuous: "+str([largest_delta,largest_turn]))
	game.toggle_mount()
	require(game.dismounting,"Existing E path starts release")
	var before := game.athlete.position
	for frame in range(ceili(Game.EQUIPMENT_DISMOUNT_DURATION/dt)+2):
		if game.dismounting:game.dismount_step(dt)
	require(not game.mounted and game.athlete.position.distance_to(before)>0.3,"Exit finishes walking away, not stranded on the apparatus")
	print("Playable locomotion: ",checks," checks, ",failures," failures. Max tread height ",max_y,", locked-sole drift ",max_drift)
	game.free()
	quit(1 if failures>0 else 0)
