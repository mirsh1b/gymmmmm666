extends SceneTree
# Transport contract, two independent native processes and a private throwaway
# local server. The game-state origin of each fact is tested separately by
# resident_sport_memory_test. No public game, accounts, saves or LAN hosts.
const Client=preload("res://online_client.gd")
const Crowd=preload("res://npc_crowd.gd")
const Facts=preload("res://npc/resident_events.gd")
class Holder extends Node:
	var online_connection: Node
var client
var c
var holder
var role:String
var started:int
var next:=0
var revision:=-1
var sent:=0
var received:=0
var baseline:=false
var acked:=false
func _initialize()->void:call_deferred("start")
func start()->void:
	role=OS.get_environment("QA_SEAT")
	client=Client.new();root.add_child(client)
	c=Crowd.new();holder=Holder.new();holder.online_connection=client
	c.resident_sport_event.connect(func(_id:int,kind:String,data:Dictionary):
		if kind=="contest_result" and data.role=="guest":received+=1)
	client.connect_to_world(OS.get_environment("QA_URL"),OS.get_environment("QA_TOKEN"),OS.get_environment("QA_REV"))
	started=Time.get_ticks_msec();process_frame.connect(tick)
func fail(msg:String)->void:
	process_frame.disconnect(tick);push_error(role+": "+msg);quit(1)
func publish(seq:int)->void:
	var checkpoint:Array=c.checkpoint_data()
	client.send({"type":"npc_update","epoch":client.npc_epoch,"sequence":seq,"profiles":c.profiles,"states":c.snapshots(),"checkpoint":checkpoint})
func tick()->void:
	var now:=Time.get_ticks_msec()
	if now-started>65000:fail("Timed out: owner=%s ready=%s seen=%s sent=%s count=%s"%[client.npc_owner,client.ready_online,received,sent,c.resident_event_total("guest","contest_result")]);return
	if not client.ready_online:return
	if client.role!=role:fail("Wrong seat");return
	if now<next:return
	next=now+120
	var seen:float=1.0 if baseline else 0.0
	if acked:seen=2.0
	client.send({"type":"state","sample_ms":now,"state":[seen,0,3,0,0,1,0,0,1,0,0,0,0,[0,0,0,0,0,0],2,-1,0,0,0],"station":-1})
	if role=="host":
		if client.npc_owner.is_empty():client.send({"type":"npc_join"});return
		if client.npc_owner!="host" or client.count!=2:return
		if sent==0:
			c.become_authority([]);publish(1);sent=1;return
		if client.npc_sequence<sent:return
		var other:Array=client.players.get("guest",[])
		if other.size()!=19:return
		if sent==1 and other[0]>=1:
			var data={"role":"guest","exercise":0,"event_key":"qa:local-meet:1:0","mode":1,"npc_score":3.0,"player_score":4.0,"outcome":"loss","final":true,"spectator":7}
			if not c.record_sport_event(0,"contest_result",data):fail("Could not publish official fact");return
			publish(2);sent=2
		elif sent==2 and other[0]>=2:
			print("NET OWNER: 30 active, guest read new fact and only its role advanced; transfer to remaining seat")
			process_frame.disconnect(tick);c.free();holder.free();quit()
	else:
		if client.npc_owner.is_empty() or (client.npc_owner=="host" and not baseline):
			client.send({"type":"npc_join"})
		if client.npc_checkpoint.size()!=30:return
		if client.npc_revision!=revision and client.npc_owner!="guest":
			revision=client.npc_revision;c.online=true;c.authority=false;c.owner_game=holder
			Facts.replica(c,client.npc_checkpoint);Facts.replica(c,client.npc_checkpoint)
			var n:int=c.resident_event_total("guest","contest_result")
			if not baseline:
				if n!=0 or received!=0:fail("Historical snapshot rewarded the joining player");return
				baseline=true
			elif n==1 and received==1:
				if c.resident_event_total("host","contest_result")!=0:fail("The other role earned the guest result");return
				acked=true
		if acked and client.npc_owner=="guest":
			# Restore through the normal owner migration entry point.
			c.online=false;c.owner_game=null
			c.become_authority(client.npc_profiles,client.npc_checkpoint)
			if c.resident_event_total("guest","contest_result")!=1 or c.resident_event_total("host","contest_result")!=0 or received!=1:
				fail("Owner transfer lost or replayed a fact");return
			print("NET GUEST: received once; new owner restored all 30 plus intact role-scoped totals")
			process_frame.disconnect(tick);c.free();holder.free();quit()
