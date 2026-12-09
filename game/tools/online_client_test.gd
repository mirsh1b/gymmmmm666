extends SceneTree
const Client = preload("res://online_client.gd")
const Remote = preload("res://remote_athlete.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(value: bool, message: String) -> void:
	if not value:
		failures+=1
		push_error(message)

func _run() -> void:
	var net := Client.new()
	root.add_child(net)
	net.set_process(false)
	if not OS.has_feature("web"):
		net.connect_browser()
		check(not net.connecting and not net.ready_online,"Desktop startup must not access the browser bridge")
	net.handle_packet({"type":"welcome","world_sync":Client.WORLD_SYNC,"role":"host","saves":[{"strength":[32,32,32,32,32,32]},null,null]})
	check(not net.heartbeat_supported,"Legacy server does not trigger application heartbeat timeouts")
	check(not net.shared_time_supported,"Legacy welcome remains compatible")
	check(net.saves.size()==4 and net.confirmed_saves.size()==4 and net.saves[3]==null,"Legacy three-slot welcome is padded without shifting profiles")
	check(net.save_states.size()==4 and net.save_states[0].revision==0,"Missing save manifest is safely initialized for older saves")
	net.handle_packet({"type":"gang_treasury","revision":2,"balances":[125,40],"influence_bonus":[0.0,-8.0,0.0],"pending_support":[false,true],"ledger":[],"processed_events":[]})
	check(net.gang_treasury.get("revision",-1)==2 and net.gang_treasury.balances==[125,40] and net.gang_treasury.pending_support==[false,true],"Server treasury snapshot updates both gang balances")
	net.handle_packet({"type":"gang_treasury","revision":1,"balances":[999,999],"influence_bonus":[0.0,0.0,0.0],"pending_support":[false,false]})
	check(net.gang_treasury.balances==[125,40],"Stale treasury snapshot cannot roll back funds")
	net.handle_packet({"type":"gang_treasury_reply","request_id":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","ok":true,"message":"Оплачено","treasury":{"revision":3,"balances":[45,40],"influence_bonus":[0.0,-8.0,0.0],"pending_support":[true,true],"ledger":[],"processed_events":[]}})
	check(net.gang_treasury_replies.size()==1 and net.gang_treasury.balances==[45,40],"Confirmed treasury purchase is delivered once and updates the shared balance")
	net.handle_packet({"type":"record_board","revision":4,"entries":[{"name":"Друг · слот 1","records":{"0:0:0":8.0},"mass":92.5,"human":true}]})
	check(net.record_board.size()==1 and is_equal_approx(float(net.record_board[0].mass),92.5) and net.record_board_revision==4,"Partner leaderboard includes the public body mass")
	net.handle_packet({"type":"record_board","revision":3,"entries":[]})
	check(net.record_board.size()==1 and net.record_board_revision==4,"Stale partner leaderboard cannot erase newer records")
	net.handle_packet({"type":"record_board","revision":5,"entries":[]})
	check(net.record_board.is_empty() and net.record_board_revision==5,"New partner leaderboard revision clears deleted profiles")
	net.handle_packet({"type":"weather","mode":1,"revision":5,"time_mode":4,"hour":23.0,"sample":10.0})
	check(net.shared_time_supported and net.weather_mode==1 and net.weather_time_mode==4 and net.weather_hour_now()==23.0,"Authoritative rain and night")
	var weather_revision_before: int=net.weather_revision
	net.handle_packet({"type":"weather","mode":2,"revision":4,"time_mode":0,"hour":8.0,"sample":11.0})
	net.handle_packet({"type":"weather","mode":2,"revision":5,"time_mode":4,"hour":23.0,"sample":12.0})
	check(net.weather_revision==weather_revision_before and net.weather_mode==1,"Stale or inconsistent weather cannot roll back world")
	net.handle_packet({"type":"weather","mode":2,"revision":6,"time_mode":0,"hour":23.99,"sample":13.0})
	net.weather_received_ms=Time.get_ticks_msec()-1200
	check(net.weather_hour_now()<0.03,"Shared clock wraps at midnight")
	net.handle_packet({"type":"pong","weather_state":{"mode":2,"revision":6,"time_mode":0,"hour":0.2,"sample":14.0}})
	check(net.weather_hour_now()>=0.2 and net.weather_hour_now()<0.23,"Heartbeat corrects clock without a weather change")
	var latest_sample: float=net.server_weather_sample
	net.handle_packet({"type":"weather","mode":2,"revision":6,"time_mode":0,"hour":23.99,"sample":13.0})
	check(net.server_weather_sample==latest_sample,"Older sample cannot rewind shared clock")
	var source:=JSON.stringify({"type":"npc_roster","profiles":["Атлет".repeat(1500)]})
	var compressed:=Client.compress_npc_packet(source)
	var envelope: Dictionary=JSON.parse_string(compressed)
	check(envelope.get("type")=="npc_zip" and compressed.length()<source.to_utf8_buffer().size()/3,"World checkpoints are compressed")
	check(Client.decompress_npc_packet(envelope)==JSON.parse_string(source),"GZIP checkpoint roundtrip")
	var old: Dictionary=net.confirmed_saves[0].duplicate(true)
	var newer := {"strength":[45,45,45,45,45,45]}
	net.pending_operations[1]={"slot":0,"data":newer}
	net.saves[0]=newer
	net.handle_packet({"type":"save_error","op":1,"slot":0,"message":"Test rejection"})
	check(net.saves[0]==old and net.pending_operations.is_empty(),"Rejected save restores last confirmed data")
	check(net.save_error_revision==1,"Rejection is visible to an awaiting operation")
	net.pending_operations[2]={"slot":0,"data":newer}
	net.saves[0]=newer
	net.handle_packet({"type":"saved","op":2,"slot":0})
	check(net.confirmed_saves[0]==newer,"Ack commits the actual operation")
	var newest := {"strength":[50,50,50,50,50,50]}
	net.pending_operations[3]={"slot":0,"data":null}
	net.pending_operations[4]={"slot":0,"data":newest}
	net.saves[0]=newest
	net.handle_packet({"type":"save_error","op":3,"slot":0})
	check(net.saves[0]==newest,"Rejected old operation must not overwrite newer pending save")
	net.handle_packet({"type":"saved","op":4,"slot":0})
	check(await net.wait_for_saves(net.save_error_revision),"Completed operations unblock the caller")
	net.pending_operations[10]={"slot":0,"data":old}
	net.pending_operations[11]={"slot":1,"data":old}
	net.pending_operations[12]={"slot":0,"data":newest}
	net.handle_packet({"type":"saved","op":12,"slot":0})
	check(not net.pending_operations.has(10) and net.pending_operations.has(11),"New ack supersedes only older operations on the same slot")
	net.handle_packet({"type":"saved","op":10,"slot":0})
	check(net.confirmed_saves[0]==newest and net.saves[0]==newest,"Late ack cannot roll back confirmed progress")
	var errors_before: int=net.save_error_revision
	net.handle_packet({"type":"save_error","op":10,"slot":0})
	check(net.save_error_revision==errors_before,"Superseded rejection cannot report a false save failure")
	net.handle_packet({"type":"saved","op":11,"slot":1})
	net.pending_operations[13]={"slot":3,"data":newest}
	net.saves[3]=newest
	net.handle_packet({"type":"saved","op":13,"slot":3})
	check(net.confirmed_saves[3]==newest and net.saves[3]==newest,"Fourth online slot acknowledges and persists normally")
	net.pending_operations[14]={"slot":3,"data":newest,"revision":7}
	net.handle_packet({"type":"saved","op":14,"slot":3,"revision":7})
	check(net.save_states[3].revision==7 and not net.save_states[3].deleted,"Server save acknowledgement advances the persistent slot revision")
	net.pending_operations[15]={"slot":3,"data":null,"revision":8}
	net.handle_packet({"type":"saved","op":15,"slot":3,"revision":8,"deleted":true})
	check(net.save_states[3].revision==8 and net.save_states[3].deleted,"Server deletion acknowledgement preserves a tombstone revision")
	net.handle_packet({"type":"npc_roster","owner":"host","epoch":1,"sequence":5})
	net.handle_packet({"type":"npc_duel_action","action":"request"})
	net.handle_packet({"type":"npc_roster","owner":"guest","epoch":2,"sequence":0})
	check(net.npc_duel_actions.is_empty() and net.npc_owner=="guest","Authority change drops stale requests")
	net.handle_packet({"type":"npc_roster","owner":"host","epoch":1,"sequence":99})
	check(net.npc_owner=="guest","Stale authority cannot reclaim the world")
	net.npc_ack_supported=true
	net.handle_packet({"type":"npc_ack","epoch":1,"sequence":99})
	check(net.npc_sequence==0,"Stale checkpoint ack cannot change authority")
	var accepted_revision:=net.npc_revision
	net.handle_packet({"type":"npc_roster","owner":"host","epoch":2,"sequence":0})
	check(net.npc_revision==accepted_revision and net.npc_owner=="guest","Duplicate world frame cannot overwrite authority")
	# Old packets delivered after a newer lease/tombstone cannot resurrect actors.
	net.handle_packet({"type":"arena_state","revision":8,"slots":[{},{}]})
	net.handle_packet({"type":"arena_state","revision":7,"slots":[{"token":"old"},{}]})
	check(net.arena_slots==[{},{}],"Old arena packet cannot resurrect released ring")
	net.handle_packet({"type":"arena_reply","revision":9,"slot":0,"slots":[{"token":"new"},{}]})
	net.handle_packet({"type":"arena_state","revision":8,"slots":[{},{}]})
	check(net.arena_revision==9 and net.arena_slots[0].get("token")=="new","Claim reply applies full revision before older echoes")
	var frame: Array=[]
	frame.resize(19)
	frame.fill(0)
	var public_profile: Dictionary={"nickname":"Миша","height_cm":178,"role":"Игрок","style":0,"strength":[40,40,40,40,40,40],"endurance":[35,35,35,35,35,35],"growth":[0.2,0.2,0.2,0.2,0.2,0.2],"fatigue":[0,0,0,0,0,0],"grip":50,"grip_endurance":40,"grip_fatigue":0,"power":45,"power_fatigue":0,"deaths":0,"mastery":[0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0]}
	net.handle_packet({"type":"state","role":"guest","revision":10,"state":frame,"motion":{"profile":public_profile},"rack_revision":4,"racks":[[5],[15],[15]]})
	check(str(net.player_motion.get("guest",{}).get("profile",{}).get("nickname",""))=="Миша", "Public player nickname and stats arrive with the world state")
	net.handle_packet({"type":"left","role":"guest","revision":11})
	net.handle_packet({"type":"state","role":"guest","revision":10,"state":frame,"rack_revision":3,"racks":[[50],[15],[15]]})
	check(not net.players.has("guest"),"Old player frame cannot undo disconnect")
	check(not net.player_motion.has("guest"),"Disconnect also clears the public player profile")
	check(net.rack_stacks[0]==[5],"Old packet cannot roll back rack plates")
	check(net.take_player_poses("guest").is_empty(),"Departed player cannot retain buffered poses")
	for i in range(12,42):
		net.handle_packet({"type":"state","role":"guest","revision":i,"sample_ms":i*85,"state":frame})
	var burst: Array=net.take_player_poses("guest")
	check(burst.size()==Client.PLAYER_POSE_LIMIT and int(burst.back().sample_ms)==41*85,"Burst keeps bounded source-timestamp history")
	check(net.take_player_poses("guest").is_empty(),"Render consumes the history once")
	net.handle_packet({"type":"npc_talk_action","epoch":1,"id":2})
	check(net.npc_talk_actions.is_empty(),"Old authority command rejected")
	var command: Dictionary={"type":"npc_duel_reply","recipient":"guest"}
	check(int(net.stamp_world_command(command).epoch)==2 and not command.has("epoch"),"Outgoing command captures current authority without mutating caller data")
	var resident:=Remote.new()
	root.add_child(resident)
	resident.set_process(false)
	resident.npc=true
	resident.set_snapshot([0,0,0,0,0,0,0,0,1,0,0,0,0,[0,0,0,0,0,0],0,-1,1.5,0,0],"npc")
	check(is_equal_approx(resident.motion_buffer.nominal,0.35),"NPC interpolates over actual full checkpoint interval")
	resident.set_motion({"idle_clock":20.0,"walk_phase":0.2})
	resident.actor.idle_clock=20.15
	resident.set_motion({"idle_clock":20.0,"walk_phase":0.2})
	check(is_equal_approx(resident.actor.idle_clock,20.15),"Cached motion packet does not repeatedly rewind idle clock")
	resident.npc=false
	resident.set_snapshot(frame,"guest")
	resident.set_motion({"gait_fatigue":0.8,"profile":public_profile})
	check(is_equal_approx(resident.actor.gait_fatigue_target,0.8),"Remote player receives visual fatigue")
	check(resident.tag.text=="Миша","Remote player nameplate shows the saved nickname")
	resident.queue_free()
	net.handle_packet({"type":"npc_roster","owner":"host","epoch":3,"sequence":0})
	var ack_revision:=net.npc_revision
	net.handle_packet({"type":"npc_ack","epoch":3,"sequence":7,"rack_revision":5,"racks":[[10],[15],[15]]})
	check(net.npc_sequence==7 and net.npc_revision==ack_revision and net.rack_stacks[0]==[10],"Owner acknowledgement updates lease progress without replaying the world")
	net.arena_slots=[{"token":"stale"},{}]
	net.arena_replies.append({"slot":0})
	var now:=Time.get_ticks_msec()
	net.pending_operations[5]={"slot":0,"data":newest,"sent_ms":now}
	check(not net.save_ack_expired(now),"Fresh save is not considered lost")
	check(net.save_ack_expired(now+Client.SAVE_ACK_TIMEOUT_MS+1),"Unacknowledged save triggers reconnect")
	net.retries=2
	net.handle_packet({"type":"pong"})
	check(net.last_pong_ms>=now,"Heartbeat updates connection liveness")
	net.handle_packet({"type":"saved","op":5,"slot":0})
	check(net.retries==0,"Acknowledged replay restores reconnect budget")
	net.pending_operations[5]={"slot":0,"data":newest}
	net.clear_world()
	check(net.arena_slots==[{},{}] and net.arena_replies.is_empty(),"Disconnected client discards arena leases")
	check(net.npc_epoch==-1 and net.npc_checkpoint.is_empty(),"Disconnected client drops old world authority")
	check(net.gang_treasury.get("revision",-1)==-1 and net.gang_treasury_replies.is_empty(),"Disconnected client discards stale treasury state and replies")
	check(net.pending_operations.has(5),"Unacknowledged save survives a lost connection")
	check(net.write_slot(-1,newest)==ERR_INVALID_PARAMETER and net.write_slot(4,newest)==ERR_INVALID_PARAMETER and net.delete_slot(4)==ERR_INVALID_PARAMETER,"Only slots one through four are accepted locally")
	net.queue_free()
	await process_frame
	if failures==0:
		print("Online save acknowledgement and epoch tests OK")
	quit(0 if failures==0 else 1)
