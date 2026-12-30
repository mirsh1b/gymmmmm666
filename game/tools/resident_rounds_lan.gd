extends SceneTree
# A real owner and a real guest use OnlineClient's ordinary authenticated websocket.
# Feed the saved output of resident_rounds_witness.gd, not a crafted packet.
const Client=preload("res://online_client.gd")
const Crowd=preload("res://npc_crowd.gd")
class Holder extends Node:
	var online_connection:Node
var client
var crowd
var holder
var role:String
var fixture:Dictionary
var before:=false
var published:=false
var verified:=false
var readyflag:=0
var checks:=0
var bad:=0
var tick_at:=0
var started:=0
var expected_epoch:=-1
func _initialize()->void:call_deferred("start")
func ck(ok:bool,what:String)->void:
	checks+=1
	if not ok:bad+=1;printerr("FAIL ",role," ",what)
func done()->void:
	if process_frame.is_connected(tick):process_frame.disconnect(tick)
	print("LAN_END role=",role," expected=",("old rejection" if before else "accept")," checks=",checks," errors=",bad)
	crowd.free();holder.free();client.queue_free();quit(1 if bad else 0)
func start()->void:
	role=OS.get_environment("QA_SEAT");before=OS.get_environment("QA_EXPECT_REJECT")=="1"
	var raw=JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("QA_ROUNDS_FIXTURE")))
	if not raw is Dictionary or not raw.has("checkpoint") or raw.checkpoint.size()!=30 or not OS.get_environment("QA_URL").begins_with("ws://127.0.0.1:"):
		printerr("Needs a private local test world and a real exported 30-resident career.");quit(2);return
	fixture=raw
	client=Client.new();root.add_child(client)
	crowd=Crowd.new();holder=Holder.new();holder.online_connection=client
	client.connect_to_world(OS.get_environment("QA_URL"),OS.get_environment("QA_TOKEN"),OS.get_environment("QA_REV"))
	started=Time.get_ticks_msec();process_frame.connect(tick)
func validate_guest()->void:
	var worst:=0.;var wrapped:=0;var outings:=0;var live_recorded:=[]
	ck(client.npc_checkpoint.size()==30 and client.npc_states.size()==30 and client.npc_profiles.size()==30,"entire world received")
	if client.npc_checkpoint.size()!=30:return
	for i in 30:
		var orig:Dictionary=fixture.checkpoint[i];var actual:Dictionary=client.npc_checkpoint[i]
		var row:Array=client.npc_states[i]
		# Full non-heading motion payload, including true exercise/load/effort,
		# stays numerically equal to the exact input world.
		for component in 19:
			if component==3:continue
			var prev:Variant=fixture.states[i][component]
			var matched:bool=true
			if prev is Array:
				matched=row[component].size()==prev.size()
				if matched:
					for j in prev.size():matched=matched and absf(float(prev[j])-float(row[component][j]))<.000001
			else:matched=absf(float(prev)-float(row[component]))<.000001
			ck(matched,"unchanged motion component %d/%d"%[i,component])
		var raw_yaw:=float(orig.yaw)
		worst=maxf(worst,absf(angle_difference(raw_yaw,float(row[3]))))
		if absf(raw_yaw)>20.:wrapped+=1
		ck(absf(float(row[3]))<=20.0,"accepted heading at slot %d"%i)
		var point_error:float=crowd.decode_vector(actual.pos).distance_to(crowd.decode_vector(orig.pos))
		var exact_path:bool=actual.path.size()==orig.path.size()
		if exact_path:
			for n in actual.path.size():
				exact_path=exact_path and crowd.decode_vector(actual.path[n]).distance_to(crowd.decode_vector(orig.path[n]))<.000001
		if actual.pos!=orig.pos or actual.path!=orig.path:
			print("LAN_COORDINATE slot=",i," orig=",orig.pos," actual=",actual.pos," error_m=",point_error," original.path=",orig.path," actual.path=",actual.path)
		var same_motion:bool=point_error<.000001 and exact_path and actual.phase==orig.phase and actual.social_next==orig.social_next
		ck(same_motion,"position, route, activity and schedule at slot %d"%i)
		if raw_yaw>=-100. and raw_yaw<=1e7:ck(is_equal_approx(float(actual.yaw),raw_yaw),"already valid saved yaw preserved at slot %d"%i)
		var identity_ok:bool=client.npc_profiles[i].name==fixture.profiles[i].name and client.npc_profiles[i].records==fixture.profiles[i].records
		ck(identity_ok,"resident identity and achievement ledger at slot %d"%i)
		if not str(actual.social_next).is_empty():outings+=1;live_recorded.append(i)
	ck(wrapped>0 and worst<.000001,"real previously unrepresentable turns, equivalent facing")
	print("LAN_GUEST delivery slots=30 wrapped=",wrapped," max_orientation_error_rad=",worst," outings=",outings," participants=",live_recorded)
func tick()->void:
	var now:=Time.get_ticks_msec()
	if now-started>35000:
		ck(false,"timeout owner=%s ready=%s seq=%s warning=%s"%[client.npc_owner,client.ready_online,client.npc_sequence,client.world_warning]);done();return
	if not client.ready_online or now<tick_at:return
	tick_at=now+100
	client.send({"type":"state","sample_ms":now,"state":[readyflag,0,3,0,0,1,0,0,1,0,0,0,0,[0,0,0,0,0,0],2,-1,0,0,0],"station":-1})
	if role=="host":
		if client.npc_owner.is_empty():client.send({"type":"npc_join"});return
		if client.npc_owner!="host" or client.count!=2:return
		if not published:
			crowd.become_authority(fixture.profiles,fixture.checkpoint)
			crowd.online=true;crowd.owner_game=holder;crowd.world_epoch=client.npc_epoch;crowd.world_sequence=client.npc_sequence
			expected_epoch=client.npc_epoch
			crowd.persist();published=true
			return
		var other:Array=client.players.get("guest",[])
		if before:
			if not client.world_warning.is_empty() and not verified:
				ck(client.world_warning.contains("states") and client.npc_sequence==0,"unchanged host rejected whole actual packet; no acknowledgement")
				print("LAN_BASELINE actual_server_warning=",client.world_warning," ack=",client.npc_sequence)
				verified=true;readyflag=1
		elif not verified and client.npc_sequence>=1:
			ck(client.npc_ack_supported and expected_epoch==client.npc_epoch,"actual production acknowledgement for host sequence")
			for i in 30:
				ck(is_equal_approx(float(crowd.agents[i].yaw),float(fixture.checkpoint[i].yaw)),"publisher did not mutate local simulation yaw")
			print("LAN_OWNER ack_seq=",client.npc_sequence," unchanged_local_yaws=30");verified=true;readyflag=1
		if verified and other.size()==19 and other[0]>=2:
			done();return
	else:
		if client.npc_owner.is_empty() or (client.npc_owner=="host" and (not verified or readyflag<2)):client.send({"type":"npc_join"})
		var leader:Array=client.players.get("host",[])
		if before:
			if client.npc_owner=="host" and leader.size()==19 and leader[0]>=1 and not verified:
				ck(client.npc_checkpoint.is_empty() and client.npc_sequence==0,"unaccepted old world not shown to guest");verified=true;readyflag=2
			elif verified and client.npc_owner=="guest":done()
			return
		if not verified and client.npc_owner=="host" and client.npc_sequence>=1 and client.npc_checkpoint.size()==30:
			expected_epoch=client.npc_epoch
			validate_guest();readyflag=2;verified=true;return
		if verified and client.npc_owner=="guest":
			ck(client.npc_epoch>expected_epoch,"fresh lease after host leaves")
			crowd.become_authority(client.npc_profiles,client.npc_checkpoint)
			var n:=0
			for i in 30:
				var a:Dictionary=crowd.agents[i];var prev:Dictionary=fixture.checkpoint[i]
				ck(a.social_next==prev.social_next and a.phase==prev.phase and Vector3(a.pos).distance_to(crowd.decode_vector(prev.pos))<.001,"owner transfer preserved actual resident")
				if not str(a.social_next).is_empty():n+=1
			print("LAN_HANDOFF new_owner=guest restored=30 active_neighborhood_legs=",n)
			done()
