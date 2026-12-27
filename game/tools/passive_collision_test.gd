extends SceneTree
# Controlled actual rendered NPC position/velocity in the real world, with
# genuine player Physics movement. No user save, no modification to stats.
const Startup=preload("res://startup.gd")
const Slots=preload("res://save_slots.gd")
const DT:=1./60.
var after:=false
var checks:=0
var bad:=0
func ck(ok:bool,msg:String)->void:
	checks+=1
	if not ok:bad+=1;printerr("FAIL "+msg)
func _initialize()->void:call_deferred("run")
func tool_key(k:Key,press:bool):
	var ev:=InputEventKey.new();ev.physical_keycode=k;ev.keycode=k;ev.pressed=press;Input.parse_input_event(ev);Input.flush_buffered_events()
func setup_case(g:Node,p:Vector3,npc:Node,offset:Vector3,velocity:float,yaw:float):
	g.athlete.position=p;g.walk_pos=p;g.athlete.rotation.y=0.;g.net_walk_speed=0.;g.walk_motion_direction=Vector3.FORWARD;g.walk_angular_velocity=0.
	g.collision_recoil_velocity=Vector3.ZERO;g.character_collision_cooldown=0.;g.collision_fall_time=-1.;g.collision_fall_direction=Vector3.ZERO;g.collision_fall_heavy=false;g.yard.rendered_yaw=0.
	g.athlete.walk(DT,0.,g.growth)
	npc.position=p+offset;npc.actor.rotation.y=yaw;npc.visual_speed=velocity;npc.social_collision_fall=-1.;npc.social_state={"phase":"walk","speech_left":0.0,"social_kind":""};npc.snapshot[4]=0;npc.snapshot[11]=0
func run():
	after=not OS.get_cmdline_user_args().has("--baseline");seed(92176)
	var d:="user://collision_policy_%d_%d"%[OS.get_process_id(),Time.get_ticks_usec()];var app:=Startup.new();app.store=Slots.new(d,d+"/unused.json");root.add_child(app);await process_frame;await app.start_slot(0,"Тренер")
	var g=app.game;g.set_process(false);g.set_physics_process(false);var c=g.npc_crowd
	c._render_local_roster(true)
	for a in c.actors:
		if is_instance_valid(a):a._process(DT)
	var npc=c.actors[0]
	# Actual park clearance, no obstacles or other characters in this
	# diagnostic contact corridor. Keep the resident's real profile.
	for i in range(c.actors.size()):
		if i!=0:c.actors[i].hide()
	var pos:=Vector3(10,0,4)
	if g.walk_static_blocked(pos) or g.walk_static_blocked(pos+Vector3(0,0,-1.2)):pos=Vector3(0,0,12.)
	ck(not g.walk_static_blocked(pos) and not g.walk_static_blocked(pos+Vector3(0,0,-.8)),"actual open collision corridor")
	for v in [2.6,3.9]:
		setup_case(g,pos,npc,Vector3(0,0,-.77),v,PI)
		var rebound:=0.;var moved:=0.;var fell:=false
		for f in range(24):
			g._physics_process(DT)
			rebound=maxf(rebound,g.collision_recoil_velocity.length());moved=maxf(moved,g.athlete.position.distance_to(pos));fell=fell or g.collision_fall_time>=0.
		print("PASSIVE_NPC ",v," displacement=",moved," fallen=",fell," rebound=",rebound)
		if after:ck(moved<.00001 and not fell and rebound<.00001,"passive NPC never pushes or knocks stationary player")
	# Walking into stationary resident: actual W, same blocking shell remains.
	setup_case(g,pos,npc,Vector3(0,0,-1.6),0.,PI)
	tool_key(KEY_W,true)
	var min_gap:=INF;var max_recoil:=0.;var fall:=false
	for f in range(120):
		g._physics_process(DT);min_gap=minf(min_gap,g.athlete.position.distance_to(npc.position));max_recoil=maxf(max_recoil,g.collision_recoil_velocity.length());fall=fall or g.collision_fall_time>=0.
	tool_key(KEY_W,false)
	print("NORMAL_W moved=",g.athlete.position.distance_to(pos)," minimum_gap=",min_gap," rebound=",max_recoil," fall=",fall)
	if after:ck(min_gap>=.759 and max_recoil<.00001 and not fall,"ordinary walk stops at body shell with no rebound or fall")
	# Intentional retreat from the same existing contact cannot be trapped.
	var blocked_position:Vector3=g.athlete.position
	tool_key(KEY_S,true)
	for f in range(55):g._physics_process(DT)
	tool_key(KEY_S,false)
	ck(g.athlete.position.distance_to(npc.position)>min_gap+.3,"retreat remains possible from contact")
	# Fixed scenery and apparatus blockers stay authoritative.
	var stone:Vector3=preload("res://station_layout.gd").center(0)+Vector3(1.22,0,0)
	ck(g.walk_static_blocked(stone) and g.walk_blocked(stone),"apparatus still solid")
	app.queue_free();await process_frame;print("PASSIVE COLLISION WITNESS ",checks," checks, ",bad," failures");quit(1 if bad else 0)
