extends RefCounted
const Crowd = preload("res://npc_crowd.gd")

static func collect_humans(crowd: Crowd) -> void:
	crowd.human_points.clear()
	if not is_instance_valid(crowd.owner_game):
		return
	if is_instance_valid(crowd.owner_game.athlete):
		crowd.human_points[crowd.role_key()]=crowd.owner_game.athlete.position
	if crowd.online:
		for role in crowd.owner_game.online_connection.players:
			var state: Variant=crowd.owner_game.online_connection.players[role]
			if state is Array and state.size()==19:
				crowd.human_points[role]=Vector3(float(state[0]),float(state[1]),float(state[2]))

static func notice_players(crowd: Crowd) -> void:
	for role in crowd.human_points:
		if float(crowd.player_notice.get(role,0.0))>0.0:
			continue
		var best:=-1
		var distance:=3.3
		var point: Vector3=crowd.human_points[role]
		for i in range(crowd.agents.size()):
			var a: Dictionary=crowd.agents[i]
			if not crowd.can_chat(i) or float(a.life.notice_left)>0.0 or str(a.phase)!="rest":
				continue
			var d:=Vector3(a.pos).distance_to(point)
			if d<distance and crowd.clear_view(a.pos,point):
				distance=d
				best=i
		if best>=0:
			var a: Dictionary=crowd.agents[best]
			a.life.notice_left=45.0+Crowd.Life.roll(a.life)*45.0
			a.life.look_left=3.5
			a.timer=maxf(float(a.timer),3.5)
			a.life.look_role=str(role)
			crowd.say(best,Crowd.Life.greeting(crowd.profiles[best],Crowd.Social.relationship(crowd.profiles[best],str(role)),a.life))
			crowd.player_notice[role]=18.0

static func step(crowd: Crowd, dt: float, humans: Array) -> void:
	crowd.refresh_event_banner()
	if crowd.online:
		var pending_before: float=crowd.duel_pending
		crowd.duel_pending=maxf(0.0,crowd.duel_pending-dt)
		if pending_before>0.0 and crowd.duel_pending<=0.0 and not crowd.authority:
			if not crowd.guest_duel.is_empty() and int(crowd.guest_duel.get("station",-1))<0:
				crowd.guest_duel.phase="cancelled"
				crowd.guest_duel.reason="Нет ответа от ведущего."
				crowd.owner_game.stop_npc_watch()
				crowd.owner_game.toast="Нет ответа на вызов NPC."
				crowd.owner_game.toast_time=3.0
		var net = crowd.owner_game.online_connection
		if not net.ready_online:
			crowd.sport_replica_seq=-1
			crowd.authority=false
			crowd.guest_duel.clear()
			crowd.duel_pending=0.0
			# Preserve visual actors while reconnecting. Never continue the
			# authoritative simulation without a server lease.
			if net.reconnecting:
				for actor in crowd.actors:
					if is_instance_valid(actor):
						actor.freeze_network_motion()
				return
			for actor in crowd.actors:
				if is_instance_valid(actor):actor.queue_free()
			crowd.actors.clear()
			return
		if net.npc_owner.is_empty():
			crowd.join_clock+=dt
			if crowd.join_clock>=2.0:
				crowd.join_clock=0.0
				net.send({"type":"npc_join"})
		if net.npc_revision!=crowd.last_packet:
			crowd.last_packet=net.npc_revision
			var should_lead: bool = net.npc_owner==net.role and not net.npc_owner.is_empty()
			if should_lead and (not crowd.authority or crowd.world_epoch!=net.npc_epoch):
				crowd.sport_replica_seq=-1
				crowd.world_epoch=net.npc_epoch
				crowd.world_sequence=maxi(0,net.npc_sequence)
				crowd.become_authority(net.npc_profiles,net.npc_checkpoint)
			elif not should_lead:
				if crowd.authority:crowd.sport_replica_seq=-1
				crowd.authority=false
				Crowd.ResidentEvents.replica(crowd,net.npc_checkpoint)
				crowd.render_roster(net.npc_profiles,net.npc_states,net.npc_checkpoint,true,net.npc_sample_ms,net.npc_epoch,net.take_npc_poses())
				if crowd.duel_pending<=0.0:
					var state: Dictionary=net.npc_checkpoint[0].get("duel_state",{}) if net.npc_checkpoint.size()==Crowd.COUNT else {}
					crowd.guest_duel=state.duplicate(true) if str(state.get("role",""))==crowd.role_key() else {}
		for reply in net.npc_duel_replies:
			crowd.duel_pending=0.0
			var state: Dictionary=reply.get("duel",{})
			if not str(reply.get("error","")).is_empty():
				if not crowd.guest_duel.is_empty():
					crowd.guest_duel.phase="cancelled"
					crowd.guest_duel.reason=str(reply.error)
				crowd.owner_game.toast=str(reply.error)
				crowd.owner_game.toast_time=3.0
			else:
				crowd.guest_duel=state.duplicate(true)
		net.npc_duel_replies.clear()
	if not crowd.authority:
		return
	Crowd.Meet.sync_scope(crowd)
	if crowd.online:
		var target:int=crowd.owner_game.online_connection.requested_population
		if target>0:
			crowd.owner_game.online_connection.requested_population=-1
			crowd.apply_population_target(target)
		for action in crowd.owner_game.online_connection.npc_duel_actions:
			crowd.handle_duel_action(action,humans)
		crowd.owner_game.online_connection.npc_duel_actions.clear()
		for action in crowd.owner_game.online_connection.npc_talk_actions:
			var point: Array=action.get("pos",[])
			if point.size()==3:
				var error:=crowd.apply_talk_action(int(action.id),str(action.role),str(action.action),crowd.decode_vector(point),str(action.get("line","")))
				if not error.is_empty():
					crowd.owner_game.online_connection.send({"type":"npc_talk_reply","recipient":str(action.role),"id":int(action.id),"error":error})
		crowd.owner_game.online_connection.npc_talk_actions.clear()
		if crowd.world_duel_active() and str(crowd.world_duel.get("role",crowd.role_key()))!=crowd.role_key():
			crowd.duel_lease-=dt
			if crowd.duel_lease<=0.0 or not crowd.owner_game.online_connection.players.has(str(crowd.world_duel.role)):
				crowd.cancel_world_duel()
		for event in crowd.owner_game.online_connection.npc_social_events:
			var pos: Array=event.get("pos",[])
			if pos.size()==3:
				crowd.event_for(str(event.role),str(event.kind),crowd.decode_vector(pos),int(event.id),int(event.ex),float(event.kg),int(event.grip),float(event.value))
		crowd.owner_game.online_connection.npc_social_events.clear()
	crowd.collect_humans()
	crowd.population_retry+=dt
	if crowd.population_retry>=0.5:
		crowd.population_retry=0.0;crowd.reconcile_population()
	crowd.tick_parties(minf(dt,0.20))
	Crowd.Events.tick(crowd,minf(dt,0.20))
	for role in crowd.player_notice:
		crowd.player_notice[role]=maxf(0.0,float(crowd.player_notice[role])-dt)
	crowd.notice_clock+=dt
	if crowd.notice_clock>=0.55:
		crowd.notice_clock=0.0
		crowd.notice_players()
	# Update motion at display cadence, integrating long frames in small steps.
	var remaining := minf(dt,0.20)
	while remaining>0.000001:
		var tick := minf(remaining,Crowd.MAX_STEP)
		crowd.simulate(tick,humans)
		remaining-=tick
	crowd.render_metadata_clock+=dt
	var refresh_metadata := crowd.render_metadata_clock>=0.25
	if refresh_metadata:
		crowd.render_metadata_clock=fposmod(crowd.render_metadata_clock,0.25)
	crowd._render_local_roster(refresh_metadata)
	crowd.network_clock+=dt
	crowd.save_clock+=dt
	if crowd.online:
		var net = crowd.owner_game.online_connection
		crowd.npc_alive_clock+=dt
		if net.npc_ack_supported and crowd.npc_alive_clock>=2.0:
			crowd.npc_alive_clock=fposmod(crowd.npc_alive_clock,2.0)
			net.send({"type":"npc_alive","epoch":crowd.world_epoch})
		# Never serialize another large checkpoint while the last ones
		# remain unacknowledged. Local NPC simulation still runs each tick.
		var outstanding: int=crowd.world_sequence-int(net.npc_sequence)
		var interval: float=Crowd.NETWORK_INTERVAL
		if net.npc_ack_supported and outstanding>=2:
			interval=0.8 if outstanding<5 else 1.5
		if crowd.network_clock>=interval:
			crowd.network_clock=fposmod(crowd.network_clock,interval)
			crowd.persist()
	elif not crowd.online and crowd.save_clock>=10.0:
		crowd.save_clock=0.0
		crowd.persist(true)
