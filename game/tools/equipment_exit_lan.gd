extends SceneTree
## Positive two-seat LAN workflow, using the shipped main scene, connection,
## save slots, real input and state replication. No packet replay or mock seat.
const MAIN=preload("res://main.tscn")
const RemoteSlots=preload("res://online_slots.gd")
const L=preload("res://station_layout.gd")
const SID=0
var seat:=OS.get_environment("QA_SEAT")
var app
var g
var failed:=false
func _initialize()->void:call_deferred("run")
func check(ok:bool,what:String)->bool:
	if not ok:failed=true;printerr("LAN_FAIL ",seat," ",what)
	return ok
func until(f:Callable,what:String,ms:=45000)->bool:
	var started:=Time.get_ticks_msec();var deadline:=started+ms;var next_report:=started+2000
	print("LAN_STAGE ",seat," ",what)
	while not bool(f.call()) and Time.get_ticks_msec()<deadline:
		if Time.get_ticks_msec()>=next_report and is_instance_valid(g):
			next_report+=8000
			var id:="guest" if seat=="host" else "host";var peer=g.remote_players.get(id);var pos:Variant=peer.position if is_instance_valid(peer) else null
			var frame:Array=g.online_connection.players.get(id,[])
			print("LAN_WAIT ",seat," ",what," here=",g.athlete.position," peer=",pos," first3=",frame.slice(0,3)," st=",g.online_connection.player_stations," mounted=",g.mounted," gid=",g.station_id," message=",g.message)
		await create_timer(.05).timeout
	return check(bool(f.call()),what)
func tap()->void:
	for down in [true,false]:
		var k:=InputEventKey.new();k.keycode=KEY_E;k.physical_keycode=KEY_E;k.pressed=down
		Input.parse_input_event(k);Input.flush_buffered_events();await physics_frame;await physics_frame
func setfeet(p:Vector3)->void:
	g.athlete.position=p;g.athlete.rotation=Vector3.ZERO;g.walk_pos=p;g.net_walk_speed=0.;g.walk_angular_velocity=0.
func finish()->void:
	if is_instance_valid(app):app.quitting=true;app.end_game();app.queue_free()
	await process_frame;await process_frame;quit(1 if failed else 0)
func private_profile()->bool:
	if DisplayServer.get_name()!="headless":return false
	var env_root:=OS.get_environment("APPDATA" if OS.get_name()=="Windows" else "XDG_DATA_HOME").replace("\\","/").simplify_path().trim_suffix("/")
	var user:=OS.get_user_data_dir().replace("\\","/").simplify_path()
	if not env_root.is_absolute_path() or not user.begins_with(env_root+"/"):return false
	for part in env_root.split("/",false):
		if part=="DvorExitAudit" or part.begins_with("DvorExitAudit-"):return true
	return false
func run()->void:
	var link:=OS.get_environment("QA_LINK")
	if not private_profile() or not link.begins_with("http://127.0.0.1:") or seat not in ["host","guest"]:quit(2);return
	app=MAIN.instantiate();root.add_child(app);await process_frame
	app.connect_desktop(link)
	if not await until(func():return is_instance_valid(app.online) and app.online.ready_online and app.store is RemoteSlots and is_instance_valid(app.menu) and app.menu.store==app.store,"connect + actual remote slots"):await finish();return
	await app.start_slot(0,"Хозяин" if seat=="host" else "Гость")
	g=app.game
	if not check(is_instance_valid(g) and g.session_ready and g.online_connection.role==seat,"main scene -> slot -> correct network seat"):await finish();return
	if seat=="host" and g.npc_crowd.authority:g.request_npc_count(1)
	var peer:="guest" if seat=="host" else "host"
	var front:=L.center(SID)+Vector3(0,0,1.25)
	var entry:=L.center(SID)+Vector3(-.90,0,.92)
	setfeet(entry if seat=="host" else front+Vector3(0,0,2.0))
	if not await until(func():return g.remote_players.has(peer) and is_instance_valid(g.remote_players[peer]),"other rendered seat exists"):await finish();return
	if seat=="host":
		if not await until(func():return g.remote_players.has(peer) and Vector2(g.remote_players[peer].position.x-front.x,g.remote_players[peer].position.z-front.z).length()<.07,"guest packet physically occupies front landing"):await finish();return
		await tap()
		if not await until(func():return g.mounted and g.station_id==SID and g.mount_blend>=1.,"physical E fully mounted",5000):await finish();return
		# Guest turns in place only after *receiving* server reservation; do
		# not release based on a timer before a slow guest can observe mount.
		if not await until(func():return g.online_connection.players.has(peer) and absf(float(g.online_connection.players[peer][3])-1.3)<.03,"guest saw reservation and acknowledged via actual yaw"):await finish();return
		var gap:=g.athlete.position.distance_to(g.remote_players[peer].position) as float
		await tap();var end:=Time.get_ticks_msec()+5000
		while g.mounted and Time.get_ticks_msec()<end:
			gap=minf(gap,g.athlete.position.distance_to(g.remote_players[peer].position));await physics_frame
		gap=minf(gap,g.athlete.position.distance_to(g.remote_players[peer].position))
		check(not g.mounted and not g.dismounting and g.station_id==-1,"player physically released")
		print("LAN_HOST final=",g.athlete.position," min_horizontal_gap=",gap," guest=",g.remote_players[peer].position)
		check(gap>=.779,"server-fed guest never intersected")
		if not await until(func():return g.remote_players.has(peer) and g.remote_players[peer].position.distance_to(front)>2.,"guest acknowledged observing released station",9000):await finish();return
	else:
		if not await until(func():return g.remote_players.has(peer) and g.remote_players[peer].position.distance_to(entry)<.08,"host waiting in start position"):await finish();return
		setfeet(front)
		if not await until(func():return int(g.online_connection.player_stations.get(peer,-1))==SID,"server broadcasts host reservation"):await finish();return
		g.athlete.rotation.y=1.3
		if not await until(func():return int(g.online_connection.player_stations.get(peer,SID))==-1 and g.online_connection.players.has(peer) and g.online_connection.players[peer][4]==0,"server broadcasts walking host and station release",12000):await finish();return
		var snap:Array=g.online_connection.players[peer];var last:=Vector3(float(snap[0]),float(snap[1]),float(snap[2]));var distance:=last.distance_to(front)
		print("LAN_GUEST observed_station=-1 mounted=",snap[4]," host_landing=",last," guest_distance=",distance)
		check(distance>=.779,"other seat receives real clear host position")
		setfeet(front+Vector3(0,0,3.));await create_timer(1.7).timeout
	await finish()
