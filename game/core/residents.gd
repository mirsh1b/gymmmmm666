extends RefCounted
## Resident interactions, competitions, invitations and NPC observation.

const Contest=preload("res://competition/rules.gd")
const Series=preload("res://competition/series.gd")
const State = preload("res://core/session_state.gd")

static func competition_scope(g: State) -> String:
	if is_instance_valid(g.online_connection) and g.online_connection.ready_online and not g.online_connection.meet_key.is_empty():return "room:"+g.online_connection.meet_key
	return g.meet_career_key

static func competition_status(g: State) -> Dictionary:
	return g.sport_meet.data()

static func register_competition(g: State, tier:int) -> bool:
	return g.sport_meet.enrollment(tier)

static func nutrition_status(g: State) -> Dictionary:
	return g.nutrition.status()

static func npc_count_settings(g: State) -> Dictionary:
	return g.npc_crowd.population_settings() if is_instance_valid(g.npc_crowd) else {"min":1,"max":State.NPCCrowd.COUNT,"current":0,"editable":false,"reason":"Состав двора загружается."}

static func request_npc_count(g: State, n:int) -> bool:
	if not is_instance_valid(g.npc_crowd) or not g.npc_crowd.request_population(n):return false
	if not g.npc_crowd.online:
		g.saved_population=n
		g.save_game()
	return true

static func nearby_npc(g: State) -> int:
	if not is_instance_valid(g.npc_crowd) or g.watch_id>=0 or g.mounted or g.wardrobe_open or g.death_time>0.0 or g.slip_time>0.0 or g.record_book.visible or g.visual_settings.visible or g.npc_dialogue.visible:
		return -1
	return g.npc_crowd.nearest_conversation(g.athlete.position)

static func nearest_remote_player(g: State) -> String:
	if not is_instance_valid(g.online_connection) or not g.online_connection.ready_online:
		return ""
	var nearest := ""
	var best := 2.4
	for key in g.remote_players:
		var remote=g.remote_players[key]
		if not is_instance_valid(remote) or not remote.visible or remote.snapshot.size()!=19:
			continue
		var distance: float=remote.position.distance_to(g.athlete.position)
		if distance<=best:
			best=distance
			nearest=str(key)
	return nearest

static func toggle_npc_dialogue(g: State) -> void:
	if g.npc_dialogue.visible:
		g.npc_dialogue.close_dialogue()
		return
	var id := g.nearby_npc()
	if id<0:
		if not g.mounted and not g.wardrobe_open and not g.record_book.visible and not g.visual_settings.visible:
			g.toast="Подойди к спортсмену и нажми G для вызова на 1×1."
			g.toast_time=2.5
		return
	g.preview_stage=-1
	g.net_walk_speed=0.0
	var error: String=g.npc_crowd.talk_action(id,"begin")
	if not error.is_empty():
		g.toast=error
		g.toast_time=3.0
		return
	g.talk_clock=0.0
	g.talk_wait_left=8.0
	g.npc_dialogue.open_for(id,g.npc_crowd.conversation_data.bind(id),true)
	if not g.npc_dialogue.visible:
		g.end_player_conversation(id)

static func end_player_conversation(g: State, id: int) -> void:
	if is_instance_valid(g.npc_crowd):
		g.npc_crowd.talk_action(id,"end")
	g.talk_wait_left=0.0
	g.talk_clock=0.0

static func update_player_conversation(g: State, dt: float) -> void:
	if is_instance_valid(g.online_connection):
		for reply in g.online_connection.npc_talk_replies:
			if g.npc_dialogue.visible and int(reply.get("id",-1))==g.npc_dialogue.target_id:
				g.npc_dialogue.close_dialogue()
				g.toast=str(reply.get("error","Спортивный вызов недоступен."))
				g.toast_time=3.0
		g.online_connection.npc_talk_replies.clear()
	if not g.npc_dialogue.visible:
		return
	var id: int=g.npc_dialogue.target_id
	if not g.npc_crowd.can_converse(id,g.athlete.position,4.8):
		g.npc_dialogue.close_dialogue()
		g.toast="Спортсмен отошёл. Подойди снова, чтобы предложить старт."
		g.toast_time=3.0
		return
	if not g.npc_dialogue.waiting and not g.npc_crowd.talk_ready(id):
		g.npc_dialogue.close_dialogue()
		g.toast="Соперник больше не ждёт. Вызов можно открыть заново."
		g.toast_time=3.0
		return
	if g.npc_dialogue.waiting:
		g.talk_wait_left-=dt
		if g.npc_crowd.talk_ready(id):
			g.npc_dialogue.confirm_ready()
		elif g.talk_wait_left<=0.0:
			g.npc_dialogue.close_dialogue()
			g.toast="Соперник не подтвердил готовность. Попробуй ещё раз."
			g.toast_time=3.0
			return
	g.talk_clock+=dt
	if g.talk_clock>=2.0:
		g.talk_clock=0.0
		g.npc_crowd.talk_action(id,"keep")

static func start_npc_watch(g: State, id: int) -> void:
	if g.mounted or g.wardrobe_open or g.death_time>0.0 or g.slip_time>0.0 or g.npc_crowd.conversation_data(id).is_empty():
		return
	g.npc_dialogue.close_dialogue()
	g.watch_id=id
	g.net_walk_speed=0.0
	g.preview_stage=-1
	g.watch_button.show()
	g.watch_button.text="Вернуться к себе [V]"
	g.talk_button.hide()
	g.free_controls.hide()
	g.sync_hud_visibility()

static func stop_npc_watch(g: State) -> void:
	g.watch_id=-1
	g.yard.set_camera_context(false,-1)
	g.yard.target=g.athlete.position+Vector3(0,1.14,0)
	g.refresh_hud()

static func toggle_npc_watch(g: State) -> void:
	if g.watch_id>=0:
		g.stop_npc_watch()
		return
	var id := g.nearby_npc()
	if id>=0:
		g.start_npc_watch(id)

static func begin_sport_match_reward(g: State) -> void:
	g.duel_reward_pending=true
	g.duel_reward_key=g.economy.new_event_id("sports-1x1")
	if is_instance_valid(g.npc_crowd) and g.npc_crowd.duel.get("mode") in [Contest.WEEKLY,Contest.SEASON]:
		g.save_game()

static func process_sport_match_reward(g: State) -> void:
	if not g.duel_reward_pending or not is_instance_valid(g.npc_crowd):
		return
	var duel: Dictionary=g.npc_crowd.duel
	var phase: String=str(duel.get("phase",""))
	if phase=="done":
		if duel.get("more",false) or (not g.npc_crowd.authority and duel.has("mode") and not duel.get("confirmed",false)): return
		var career=g.sport_meet.meet.contest_career
		if duel.has("rounds") and career.record(str(duel.get("series_key",g.duel_reward_key)),duel,g.nickname):
			if g.has_method("quest_contest_result"):g.call("quest_contest_result",duel)
			if int(duel.get("mode",-1)) in [Contest.WEEKLY,Contest.SEASON]:
				var clock:float=g.sport_meet.meet.clock
				career.mark_start(duel.mode,clock)
				if duel.rounds.size()==3 and float(duel.player_score)>float(duel.npc_score):
					var weekly:bool=int(duel.mode)==Contest.WEEKLY
					var period:int=Contest.week(clock) if weekly else Contest.season(clock)
					g.economy.credit_once("cup:%s:%d:%d"%[g.economy.meet_scope,int(duel.mode),period],180 if weekly else 450,"Кубок недели" if weekly else "Чемпионат сезона")
		# A draw or shared session is not a win/loss. Result faces are local
		# visual events only; scores, persistence, wallet and packets are unchanged.
		var player_score:=float(duel.get("player_score",0.0))
		var npc_score:=float(duel.get("npc_score",0.0))
		if duel.get("mode")==Contest.MEDLEY and duel.get("rounds",[]).size()==3:
			player_score=Contest.count_points(duel.rounds,true)
			npc_score=Contest.count_points(duel.rounds,false)
		if not bool(duel.get("shared",false)) and is_instance_valid(g.courtyard_audio) and g.courtyard_audio.has_method("sport_event") and is_instance_valid(g.athlete):
			g.courtyard_audio.call("sport_event","victory" if player_score>npc_score else "crowd_finish",g.athlete.global_position)
		if not bool(duel.get("shared",false)) and not is_equal_approx(player_score,npc_score):
			var won:=player_score>npc_score
			show_match_face(g.athlete,won)
			var id:=int(duel.get("id",-1))
			if id>=0 and id<g.npc_crowd.actors.size() and is_instance_valid(g.npc_crowd.actors[id]):
				show_match_face(g.npc_crowd.actors[id].actor,not won)
		# Casual 1×1 retains its score and progression, never mints cash.
		g.duel_reward_pending=false
		g.duel_reward_key=""
		g.save_game()
	elif phase=="cancelled" or duel.is_empty():
		g.duel_reward_pending=false
		g.duel_reward_key=""

static func show_match_face(actor, won: bool) -> void:
	if not is_instance_valid(actor) or not is_instance_valid(actor.anatomical_model):
		return
	var face=actor.anatomical_model.head_accessories
	if is_instance_valid(face):
		face.react_to_result(won)

static func update_economy_events(g: State) -> void:
	g.process_sport_match_reward()

static func player_can_receive_invitation(g: State) -> bool:
	return g.session_ready and not g.returning_to_menu and not g.mounted and g.watch_id<0 and g.death_time<=0.0 and g.slip_time<=0.0 and not g.modal_ui_open() and not g.npc_crowd.duel_active() and not g.resting and g.preview_stage<0 and not g.scale_active and not g.locker_near() and absf(g.net_walk_speed)<0.25

static func update_player_invitation(g: State, dt: float, humans: Array) -> void:
	g.npc_invitation.tick(dt)
	if not g.npc_invitation.offer.is_empty():
		if g.npc_invitation.remaining<=0.0 or not g.player_can_receive_invitation() or not g.npc_crowd.invitation_valid(int(g.npc_invitation.offer.id),true):
			g.answer_player_invitation(false)
		else:
			g.invitation_timer.text="Можно просто проигнорировать · %d с" % ceili(g.npc_invitation.remaining)
		return
	if not g.npc_invitation.ready():
		return
	g.npc_invitation.defer_scan()
	if not g.player_can_receive_invitation() or g.max_fatigue()>45.0:
		return
	# One opportunity per scan for the whole yard, not per NPC.
	if randf()>0.45:
		return
	var candidate: Dictionary=g.npc_crowd.make_player_invitation(g.npc_invitation.last_id,humans,g.bench_limit(),State.Progression.best(g.records,4,0.0)>=3.0)
	if candidate.is_empty():
		return
	g.npc_invitation.cooldown=0.0
	if not g.npc_invitation.open(candidate):
		return
	g.npc_crowd.hold_player_invitation(int(candidate.id))
	var exercise_name: String=State.NAMES[int(candidate.ex)]
	if int(candidate.ex)==6:
		exercise_name+=" · %.1f кг" % float(candidate.kg)
	g.invitation_text.text="%s предлагает старт 1×1\n%s" % [str(candidate.name),exercise_name]
	g.invitation_timer.text="Можно просто проигнорировать · %d с" % ceili(g.npc_invitation.remaining)
	g.invitation_panel.show()

static func answer_player_invitation(g: State, accepted: bool) -> void:
	if g.npc_invitation.offer.is_empty():
		return
	var unexpired: bool=g.npc_invitation.can_accept()
	var current:=g.npc_invitation.close()
	g.invitation_panel.hide()
	var id:=int(current.id)
	var valid: bool=accepted and unexpired and g.player_can_receive_invitation() and g.npc_crowd.invitation_valid(id,true)
	g.npc_crowd.release_player_invitation(id)
	if not accepted:
		return
	if not valid:
		g.toast="Спортсмен уже занят. Приглашение закрыто."
		g.toast_time=2.5
		return
	var humans: Array=g.remote_occupied_stations()
	if not g.npc_crowd.invitation_station_available(int(current.ex),id,humans):
		g.toast="Снаряд уже занят. Приглашение закрыто."
		g.toast_time=3.0
		return
	var error: String=g.npc_crowd.start_duel(id,int(current.ex),float(current.kg),humans,false)
	if not error.is_empty():
		g.toast=error
		g.toast_time=3.0
		return
	g.begin_sport_match_reward()
	g.start_npc_watch(id)

static func request_npc_duel(g: State, id: int,ex: int,kg: float,shared: bool=false) -> void:
	if g.mounted or g.watch_id>=0 or not g.npc_crowd.can_converse(id,g.athlete.position,3.8) or not g.npc_crowd.talk_ready(id):
		g.npc_dialogue.show_error("Спортсмен больше не готов к старту. Подойди снова.")
		return
	var error := g.npc_crowd.start_duel(id,ex,kg,g.remote_occupied_stations(),shared)
	if not error.is_empty():
		g.npc_dialogue.show_error(error)
		return
	if not shared:
		g.begin_sport_match_reward()
	g.npc_dialogue.close_dialogue()
	g.start_npc_watch(id)

static func continue_contest(g:State) -> void:
	if g.mounted or g.dismounting: return
	var d:Dictionary=g.npc_crowd.duel
	if d.get("phase")!="done": return
	var more:bool=d.get("more",false)
	var id:int=d.get("id",-1)
	var err:=preload("res://npc/duels.gd").continue_duel(g.npc_crowd,g.remote_occupied_stations())
	if not err.is_empty(): g.toast=err;g.toast_time=3.0;return
	if not more: g.begin_sport_match_reward()
	if g.npc_crowd.authority: id=int(g.npc_crowd.duel.get("id",id))
	g.start_npc_watch(id)

static func cancel_npc_duel(g: State) -> void:
	if g.npc_crowd.duel_active():
		g.npc_crowd.cancel_duel()
	else:
		g.npc_crowd.dismiss_duel()
	if g.watch_id>=0:
		g.stop_npc_watch()

static func update_npc_features(g: State, dt: float) -> void:
	var duel: Dictionary=g.npc_crowd.duel
	var phase := str(duel.get("phase",""))
	if g.watch_id>=0:
		var data: Dictionary=g.npc_crowd.conversation_data(g.watch_id)
		if data.is_empty() or (phase in ["ready","cancelled","done"] and g.watch_id==int(duel.get("id",-1))):
			g.stop_npc_watch()
		else:
			var s: Array=data.state
			var actor_position: Vector3=g.npc_crowd.actors[g.watch_id].position
			var ex := int(s[5])
			g.yard.set_camera_context(int(s[4])==1,ex)
			g.yard.target=actor_position+Vector3(0,1.10 if ex==State.Balance.SQUAT and int(s[4])==1 else (0.95 if ex in [1,6,14,15,16] and int(s[4])==1 else 1.45),0)
	g.duel_ui_clock+=dt
	if g.duel_ui_clock<0.12:
		return
	g.duel_ui_clock=0.0
	if not g.modal_ui_open() and not g.mounted and g.death_time <= 0.0 and g.slip_time<=0.0:
		if g.watch_id>=0:
			g.npc_info.render(g.npc_crowd.conversation_data(g.watch_id),true)
		else:
			var npc_id := g.nearby_npc()
			var player_id := g.nearest_remote_player()
			var show_player := false
			if not player_id.is_empty():
				var remote=g.remote_players[player_id]
				var npc_distance := INF
				if npc_id>=0 and npc_id<g.npc_crowd.actors.size():
					npc_distance=g.npc_crowd.actors[npc_id].position.distance_to(g.athlete.position)
				var player_distance: float=remote.position.distance_to(g.athlete.position)
				var profile: Variant=remote.motion.get("profile",{})
				if player_distance<=npc_distance and profile is Dictionary and not profile.is_empty():
					g.npc_info.render_player(profile,remote.snapshot,player_id,remote.motion.get("physique",[]))
					show_player=true
			if not show_player:
				g.npc_info.render(g.npc_crowd.conversation_data(npc_id),false)
	else:
		g.npc_info.hide()
	g.sync_hud_visibility()
	if not g.duel_panel.visible:
		return
	var ex := int(duel.ex)
	var mode:=int(duel.get("mode",ex))
	var title := ("%s · %s · %s" % ["СОВМЕСТНЫЙ ПОДХОД" if bool(duel.get("shared",false)) else "ДУЭЛЬ",str(duel.name),Contest.title(mode) if mode not in [Contest.MEDLEY,Contest.WEEKLY,Contest.SEASON] else State.NAMES[ex]])
	if float(duel.kg)>0.0:
		title+=" · %.1f кг" % float(duel.kg)
	var npc_score := float(duel.npc_score)
	if phase=="npc" and int(duel.id)<g.npc_crowd.agents.size():
		var a: Dictionary=g.npc_crowd.agents[int(duel.id)]
		npc_score=Contest.score(mode,ex,int(a.reps),float(a.hold))
	elif phase=="npc" and int(duel.id)<g.npc_crowd.actors.size() and is_instance_valid(g.npc_crowd.actors[int(duel.id)]):
		var state: Array=g.npc_crowd.actors[int(duel.id)].snapshot
		if state.size()==19:
			npc_score=Contest.score(mode,ex,int(state[17]),float(state[18]))
	var yours := Contest.score(mode,ex,g.reps,g.best_hold) if phase=="player" else float(duel.player_score)
	var summary := "%s: %s  /  Ты: %s" % [str(duel.name),Contest.format_score(mode,ex,npc_score),Contest.format_score(mode,ex,yours)]
	match phase:
		"npc","exit": summary+="\nПопытка соперника. V — вернуться к себе."
		"ready":
			var wait:=ceili(float(duel.get("ready_in",0.0)))
			var target:="мат (%.1f, %.1f)"%[Contest.location(duel).x,Contest.location(duel).z] if duel.has("mat") else "снаряд №%d"%State.Stations.number(int(duel.station))
			summary+="\n"+("До старта: %d"%wait if wait>0 else "Твой ход: "+target+" · E")
		"player": summary+="\nОдин подход. Заверши его кнопкой или E."
		"done":
			var verdict := "Ничья!" if is_equal_approx(yours,npc_score) else "Ты победил!" if yours>npc_score else "%s победил." % str(duel.name)
			if mode==Contest.MEDLEY and not duel.get("more",false):
				var advantage:=Contest.count_points(duel.get("rounds",[]),true)-Contest.count_points(duel.get("rounds",[]),false)
				verdict="Многоборье: ничья!" if is_zero_approx(advantage) else ("Ты выиграл многоборье!" if advantage>0 else "Многоборье выиграл соперник.")
			summary+="\n"+("Совместная тренировка завершена!" if bool(duel.get("shared",false)) else verdict)
		"cancelled": summary+="\n"+str(duel.get("reason","Соревнование отменено."))
	var series_text:=Series.summary(duel)
	if not series_text.is_empty(): summary+="\n"+series_text
	g.duel_label.text=title+"\n"+summary
	if is_instance_valid(g.duel_again):
		g.duel_again.visible=phase=="done" and (duel.get("more",false) or mode not in [Contest.WEEKLY,Contest.SEASON])
		g.duel_again.text="Следующий раунд" if duel.get("more",false) else "Реванш"
		g.duel_again.disabled=g.mounted or g.dismounting or g.npc_crowd.duel_pending>0.0
	g.duel_cancel.text="Отменить соревнование" if g.npc_crowd.duel_active() else "Закрыть результат"
