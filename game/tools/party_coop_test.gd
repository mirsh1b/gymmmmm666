extends SceneTree
# Separate OS processes, actual World WebSocket, actual Game/PartyController.
const Game=preload("res://game.gd")
const Net=preload("res://online_client.gd")
const Slots=preload("res://online_slots.gd")
const F=preload("res://combat_fighter.gd")
var net: Net
var game: Game
var role:String=""
var failures:=0
func _initialize()->void:
	call_deferred("_run")
func arg(prefix:String)->String:
	for item in OS.get_cmdline_user_args():
		if item.begins_with(prefix):
			return item.trim_prefix(prefix)
	return ""
func wait_for(predicate:Callable,description:String,seconds:float=35.0)->bool:
	var deadline:int=Time.get_ticks_msec()+int(seconds*1000.0)
	while Time.get_ticks_msec()<deadline:
		if bool(predicate.call()):
			return true
		await create_timer(0.10).timeout
	failures+=1
	push_error(role+": "+description)
	return false
func check(condition:bool,description:String)->void:
	if not condition:
		failures+=1
		push_error(role+": "+description)
func finish()->void:
	print("Party co-op ",role," failures: ",failures)
	if is_instance_valid(game):
		game.queue_free()
	if is_instance_valid(net):
		net.queue_free()
	await process_frame
	quit(0 if failures==0 else 1)
func _run()->void:
	role=arg("--role=")
	net=Net.new()
	root.add_child(net)
	net.connect_to_world(arg("--url="),arg("--key="),"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa")
	if not await wait_for(func():return net.ready_online,"connect"):
		await finish()
		return
	check(net.role==role and net.party_supported,"native capability handshake")
	var store:=Slots.new()
	var storage_error:=store.configure(net,arg("--barrier=").path_join("coop_local_saves"))
	check(storage_error==OK,"create durable local mirror for this role")
	if storage_error!=OK:
		await finish()
		return
	await store.reconcile()
	game=Game.new()
	game.slot_index=0
	game.save_store=store
	game.online_connection=net
	net.save_failed.connect(func(reason: String): print("COOP SAVE ERROR role=",role," reason=",reason))
	var save_error_before:=net.save_error_revision
	if not game.save_game():
		failures+=1
		await finish()
		return
	if not await store.wait_for_saves(save_error_before):
		failures+=1
		await finish()
		return
	check(store.occupied(0) and not store.read_slot(0).is_empty(),"profile is persisted in the local mirror")
	print("COOP SAVE DEBUG role=",net.role," meta=",store.read_meta(0)," state=",net.save_states[0]," local=",store.read_slot(0)," remote=",net.saves[0])
	check(net.save_states[0].revision>=1 and not store.has_pending_local_backups(),"server confirms the same durable revision")
	root.add_child(game)
	if not game.session_ready:
		failures+=1
		await finish()
		return
	game.arena.automatic=false
	# The NPC simulator deliberately receives compact acknowledgements instead
	# of its own large world echo. The follower must receive the full checkpoint.
	var other:String="guest" if role=="host" else "host"
	var world_ready:Callable=func():
		if net.npc_owner==role:
			return game.npc_crowd.authority and game.npc_crowd.profiles.size()==30 and game.npc_crowd.agents.size()==30
		return net.npc_profiles.size()==30 and net.npc_checkpoint.size()==30
	if not await wait_for(func():return net.count==2 and net.players.has(other) and world_ready.call(),"world and remote roster",50.0):
		print(role," world diagnostic: count=",net.count," owner=",net.npc_owner," epoch=",net.npc_epoch," sequence=",net.npc_sequence," revision=",net.npc_revision," remote_profiles=",net.npc_profiles.size()," remote_checkpoint=",net.npc_checkpoint.size()," local_profiles=",game.npc_crowd.profiles.size()," local_authority=",game.npc_crowd.authority)
		await finish()
		return
	game.party.open_menu()
	check(game.party.menu_visible(),"party lobby visible")
	if role=="host":
		game.party.command("invite")
		if not await wait_for(func():return net.party_state.get("members",[]).size()==2,"guest joins"):
			await finish()
			return
		game.party.command("mode",{"mode":"5v5"})
		if not await wait_for(func():return net.party_state.get("mode","")=="5v5","mode confirmed"):
			await finish()
			return
		game.party.command("ready",{"value":true})
		if not await wait_for(func():return net.party_state.get("ready",[]).size()==2,"both ready"):
			await finish()
			return
		# Other NPC activities may temporarily reserve candidates. Retry a
		# bounded request rather than mutating the production roster.
		for attempt in range(10):
			if game.party.in_bout():
				break
			game.party.start_selected()
			await create_timer(0.60).timeout
		if not await wait_for(func():return game.party.in_bout() and game.party.battle!=null,"authority starts bout"):
			await finish()
			return
		var b=game.party.battle
		check(b.ids.size()==10 and b.team_split==5 and b.human_roles.size()==2,"ten fighters, two controlled humans, five per team")
		var guest_index:int=int(b.human_roles.find_key("guest"))
		check(guest_index>=0 and b.human_roles.get(guest_index,"")=="guest","Guest input maps to the guest fighter slot")
		if not await wait_for(func():return b.human_marks.has(guest_index) and b.fighters[guest_index].attacks_started>0,"guest input starts real fighter attack",25.0):
			print("host combat diagnostic: guest_index=",guest_index," roles=",b.human_roles," marks=",b.human_marks," attacks=",b.fighters[guest_index].attacks_started if guest_index>=0 else -1," state=",b.fighters[guest_index].state if guest_index>=0 else -1," target=",b.targets[guest_index] if guest_index>=0 else -1," inputs=",b.human_inputs," pending=",net.party_inputs.size()," ready=",net.ready_online)
			await finish()
			return
		# Deterministically finish through the existing team-elimination logic.
		# This is test-only fixture mutation, never a gameplay network message.
		for i in range(b.team_split,b.ids.size()):
			b.fighters[i].state=F.KO
			b.fighters[i].health=0.0
		if not await wait_for(func():return not game.party.in_bout(),"authority releases result",20.0):
			await finish()
			return
		check(game.party.last_result.contains("Победа"),"authority displays victory")
	else:
		if not await wait_for(func():return net.party_state.get("invite","")=="guest","incoming invitation"):
			await finish()
			return
		game.party.command("accept")
		if not await wait_for(func():return net.party_state.get("mode","")=="5v5" and "host" in net.party_state.get("ready",[]),"leader mode and readiness"):
			await finish()
			return
		game.party.command("ready",{"value":true})
		if not await wait_for(func():return game.party.in_bout(),"guest enters same bout"):
			await finish()
			return
		if not await wait_for(func():return net.arena_slots[game.party.match_slot].get("frame",[]).size()==10,"ten real synchronized actor frames"):
			await finish()
			return
		check(game.party.battle==null,"guest does not simulate duplicate damage")
		check(not game.athlete.visible,"guest replaces world player with combat proxy")
		# Send several bounded attack pulses across the real guest socket.
		for attempt in range(8):
			game.party.requested_target=1
			game.party.requested_attack=F.QUICK
			await create_timer(0.25).timeout
		if not await wait_for(func():return game.party.last_result.contains("Победа"),"guest receives identical winner",30.0):
			print("guest result diagnostic: arena=",net.arena_slots[game.party.match_slot] if game.party.match_slot>=0 else {}," party_error=",net.party_error," owner=",net.arena_slots[game.party.match_slot].get("owner","") if game.party.match_slot>=0 else "")
			await finish()
			return
		if not await wait_for(func():return not game.party.in_bout(),"guest sees lease release",20.0):
			await finish()
			return
	check(game.athlete.visible and game.arena.occupied()==0,"no ghost fighters or ring lease")
	check(net.party_state.get("members",[]).size()==2,"party persists after normal match")
	# Keep both authenticated peers connected until both have checked the
	# final lease. Otherwise a successful client could race disconnect.
	var barrier:String=arg("--barrier=")
	var marker:=FileAccess.open(barrier.path_join(role+".done"),FileAccess.WRITE)
	if marker!=null:
		marker.store_string("done")
		marker.close()
	await wait_for(func():return FileAccess.file_exists(barrier.path_join(other+".done")),"both clients observed result",10.0)
	await finish()
