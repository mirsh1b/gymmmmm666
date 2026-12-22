extends SceneTree
# Two independent native engine processes; private, ephemeral loopback world.
const Client=preload("res://online_client.gd")
const Crowd=preload("res://npc_crowd.gd")
var client
var crowd
var expected:String
var peer_id:String
var started:int
var joined:=false
var submitted:=false
var next:=0
var seen:=0
var mask_seen:=false
func _initialize()->void:call_deferred("start")
func start()->void:
	expected=OS.get_environment("QA_SEAT");peer_id="guest" if expected=="host" else "host"
	client=Client.new();root.add_child(client)
	crowd=Crowd.new();root.add_child(crowd)
	client.connect_to_world(OS.get_environment("QA_URL"),OS.get_environment("QA_TOKEN"),OS.get_environment("QA_REV"))
	started=Time.get_ticks_msec();process_frame.connect(tick)
func tick()->void:
	var clock:=Time.get_ticks_msec()
	if clock-started>35000:
		printerr("Timeout ",expected," connected=",client.ready_online," owner=",client.npc_owner," synchronized=",seen," mask=",mask_seen," warning=",client.world_warning);quit(1);return
	if not client.ready_online:return
	if expected!=client.role:quit(2);return
	if not joined and (expected=="host" or client.npc_owner=="host"):
		client.send({"type":"npc_join"});joined=true
	if expected=="host" and joined and client.npc_owner=="host" and not submitted and client.count==2:
		crowd.become_authority([])
		if not crowd.request_population(5):quit(3);return
		client.send({"type":"npc_update","epoch":client.npc_epoch,"sequence":1,"profiles":crowd.profiles,"states":crowd.snapshots(),"checkpoint":crowd.checkpoint_data()});submitted=true
	if expected=="guest" and client.npc_checkpoint.size()==30 and not mask_seen:
		crowd.render_roster(client.npc_profiles,client.npc_states,client.npc_checkpoint)
		var count:=0
		for node in crowd.actors:
			if is_instance_valid(node):count+=1
		mask_seen=count==5 and int(client.npc_checkpoint[0].get("population_target",0))==5
	if expected=="host" and client.npc_sequence>=1:mask_seen=true
	if clock>=next:
		next=clock+100
		var marker:=5 if expected=="host" else 7
		var x:float=marker+(.5 if seen>0 and mask_seen else 0.)
		var st:=[x,0,3,0,0,1,0,0,1,0,0,0,0,[0,0,0,0,0,0],2,-1,0,0,0]
		client.send({"type":"state","sample_ms":clock,"state":st,"station":-1})
		var other:Array=client.players.get(peer_id,[])
		if other.size()==19 and (is_equal_approx(float(other[0]),7 if expected=="host" else 5) or is_equal_approx(float(other[0]),7.5 if expected=="host" else 5.5)):seen+=1
		if other.size()==19 and is_equal_approx(float(other[0]),7.5 if expected=="host" else 5.5) and mask_seen:
			print(expected,": real peer=",peer_id,", reciprocal position=",other[0],", world=30 slots / 5 active")
			process_frame.disconnect(tick)
			await create_timer(.65).timeout
			quit(0)
