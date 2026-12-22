extends SceneTree
# Confirmed simulation facts only. No local save or external account.
const Yard=preload("res://yard.gd")
const Crowd=preload("res://npc_crowd.gd")
const Layout=preload("res://station_layout.gd")
const Events=preload("res://npc/resident_events.gd")
var checks:=0
var failures:=0
var received:Array=[]
class LiveYard extends Node:
	var yard: Node
	var athlete:Node3D
	var online_connection: Node
	func walk_blocked(point:Vector3)->bool:return yard.park.blocked(point) or Layout.blocked(point)
class Reader extends Node:
	var online_connection: Node
class Replication extends Node:
	var ready_online:=true
	var npc_owner:="host"
	var npc_checkpoint:Array=[]
	var role:="guest"
func check(ok:bool,msg:String)->void:
	checks+=1
	if not ok:failures+=1;push_error(msg)
func _initialize()->void:call_deferred("run")
func blank()->Node:
	var c:=Crowd.new();c.become_authority([])
	c.grid.region=Rect2i(-72,-72,145,145);c.grid.cell_size=Vector2(0.5,0.5);c.grid.update()
	return c
func run()->void:
	seed(921337)
	var campus:=LiveYard.new();root.add_child(campus)
	campus.yard=Yard.new();campus.add_child(campus.yard)
	campus.athlete=Node3D.new();campus.add_child(campus.athlete)
	var c:=Crowd.new();campus.add_child(c);c.setup(campus);c.set_process(false)
	# Isolate this apparatus, but do not delete, hide or deactivate residents.
	# Everyone still ticks and recovers on this deterministic initial break.
	for a:Dictionary in c.agents:a.timer=360.0
	check(c.agents.size()==30 and c.resident_event_total("guest","shared_workout")==0,"Thirty active residents start with no credit")
	# Enter through the actual duel authority, simulate the resident set from
	# walking to the equipment through credited reps, and use the accepted
	# player result, never invent the resident score or set a fake ready flag.
	var i:=1;var ex:=0
	c.agents[i].pos=Layout.center(0)+Vector3(0,0,1.25)
	c.human_points.guest=Vector3(0,0,2.4)
	check(c.start_world_duel(i,ex,0.0,[],true,"guest").is_empty(),"Guest co-training gets a true reservation")
	check(c.resident_event_total("guest","shared_workout")==0,"Opening and approaching a station award nothing")
	for step in range(10800):
		if c.world_duel.phase=="ready":break
		c.simulate(1.0/60.0,[])
		if step%120==0:await process_frame
	check(c.world_duel.phase=="ready" and float(c.world_duel.npc_score)>0,"Resident actually mounted, exercised and released the apparatus")
	# This authority applies the same guest submission handler once the
	# participant is at the reserved apparatus; zero reps are not co-training.
	var seat:=Reader.new();var local_net:=Replication.new();seat.online_connection=local_net
	c.owner_game=seat;c.online=true
	check(c.begin_duel_player(int(c.world_duel.station)),"The actual guest seat can begin only after the station was released")
	c.owner_game=campus;c.online=false;seat.free();local_net.free()
	var saved_array:Array=JSON.parse_string(JSON.stringify(c.checkpoint_data()))
	var p:Array=c.profiles.duplicate(true)
	check(c.submit_world_duel(ex,0,0,3,0),"Owner accepted matching completed player set")
	check(c.resident_event_total("guest","shared_workout")==1 and c.resident_event_total("host","shared_workout")==0 and c.resident_event_total("solo","shared_workout")==0,"Only the real participant earns the event")
	check(not c.submit_world_duel(ex,0,0,99,0) and c.resident_event_total("guest","shared_workout")==1,"Submitting completed set twice is not a second workout")
	var sg:Dictionary=c.agents[0].resident_sport_v1.recent[-1];check(not c.record_sport_event(i,"shared_workout",{"exercise":ex,"role":"guest","npc_score":1.0,"player_score":2.0,"event_key":sg.key}),"Same event key cannot score twice")
	var blank_migration=blank();blank_migration.become_authority(p,saved_array)
	check(blank_migration.resident_event_total("guest","shared_workout")==0,"Restoring pre-outcome checkpoint cannot grant a future award")
	# A beginner sees an actual record notification. A distant, failed or
	# different exercise cannot resolve the teaching opportunity.
	var rookie:=0;var a:Dictionary=c.agents[rookie];var b:Dictionary=c.profiles[rookie]
	a.phase="rest";a.away=false;a.social_kind="";a.talk_role="";a.social_cooldown=0.0
	a.pos=Vector3(0,0,0);c.human_points.solo=a.pos
	c.event_for("solo","record",a.pos,rookie,0,0.,0,5.)
	check(a.has("resident_lesson") and c.resident_event_total("solo","mentored_rookie")==0,"A genuine observed PB stores only an opportunity")
	var record_before:float=c.record_value(b,a)
	a.phase="train";a.ex=1;a.reps=1;Events.finish_lesson(c,rookie,a,b)
	check(c.resident_event_total("solo","mentored_rookie")==0,"Unrelated exercise earns nothing")
	a.ex=0;a.reps=0;Events.finish_lesson(c,rookie,a,b)
	check(c.resident_event_total("solo","mentored_rookie")==0,"Failed first rep is not a lesson")
	# Isolate one real rookie on the available station; let the production
	# training state machine complete the attempt and update the record.
	a.phase="rest";a.station=-1;a.social_kind="";a.hold=0.;a.pos=Layout.center(0)+Vector3(0,0,1.25)
	c.human_points.solo=a.pos+Vector3(1.7,0,0);c.world_duel.clear()
	c.begin_plan(rookie,[])
	for step in range(7500):
		if c.resident_event_total("solo","mentored_rookie")>0:break
		c.simulate(1.0/60.0,[])
		if step%120==0:await process_frame
	check(c.resident_event_total("solo","mentored_rookie")==1 and not a.has("resident_lesson"),"Nearby actual rookie reps resolve exactly one demonstration")
	var checkpoint:Array=JSON.parse_string(JSON.stringify(c.checkpoint_data()))
	var migrated=blank();migrated.become_authority(c.profiles.duplicate(true),checkpoint)
	check(migrated.resident_event_total("guest","shared_workout")==1 and migrated.resident_event_total("solo","mentored_rookie")==1,"Owner handoff preserves issued awards")
	var reader:=Reader.new();var net:=Replication.new();reader.online_connection=net
	var guest:=Crowd.new();guest.owner_game=reader;guest.online=true
	guest.resident_sport_event.connect(func(id:int,kind:String,data:Dictionary):received.append([id,kind,data.role]))
	check(guest.resident_event_total("guest","shared_workout")==-1,"Joining client cannot confuse unavailable with zero")
	net.npc_checkpoint=checkpoint;Events.replica(guest,net.npc_checkpoint)
	check(received.is_empty() and guest.resident_event_total("guest","shared_workout")==1,"Historical debts and awards aren't replayed on join")
	var result:={"role":"guest","exercise":4,"event_key":"meet:3:1:guest:1","mode":1,"npc_score":4.1,"player_score":3.2,"outcome":"win","final":true,"spectator":7}
	check(migrated.record_sport_event(1,"contest_result",result),"A committed score has a serial and witness")
	check(not migrated.record_sport_event(1,"contest_result",result),"Round commit is idempotent")
	net.npc_checkpoint=JSON.parse_string(JSON.stringify(migrated.checkpoint_data()))
	Events.replica(guest,net.npc_checkpoint);Events.replica(guest,net.npc_checkpoint)
	check(received==[[1,"contest_result","guest"]] and guest.resident_event_total("guest","contest_result")==1,"Fresh replicated fact arrives once, at the same role")
	print("RESIDENT SPORT MEMORY: ",checks," checks, ",failures," failures. Real simulated resident score=",sg.npc_score,"; record at entry=",record_before)
	guest.free();reader.free();net.free();migrated.free();blank_migration.free();campus.free();quit(1 if failures else 0)
