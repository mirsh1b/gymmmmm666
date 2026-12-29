extends RefCounted
const Crowd = preload("res://npc_crowd.gd")
const Itinerary=preload("res://npc/resident_itinerary_adapter.gd")

static func start_meet_heat(crowd: Crowd, event_id:int,tier:int,ex:int,kg:float,player_station:int) -> bool:
	return Crowd.Meet.start(crowd,event_id,tier,ex,kg,player_station)

static func meet_scores(crowd: Crowd, event_id:int) -> Array:
	if crowd.authority:return Crowd.Meet.scores(crowd.agents,crowd.profiles,event_id,true,Crowd.Meet.scope(crowd))
	if crowd.online and is_instance_valid(crowd.owner_game.online_connection):
		return Crowd.Meet.scores(crowd.owner_game.online_connection.npc_checkpoint,crowd.owner_game.online_connection.npc_profiles,event_id,false,Crowd.Meet.scope(crowd))
	return []

# Mount entry checks this independently of rendered bar ownership: until a
# resident actually mounts, the physical bar stays visible on its rack.
static func meet_lane_reserved(crowd: Crowd, station:int) -> bool:
	if station<0:return false
	var f:Dictionary={}
	if crowd.authority:f=Crowd.Meet.state(crowd)
	elif crowd.online and is_instance_valid(crowd.owner_game.online_connection):
		var rows:Array=crowd.owner_game.online_connection.npc_checkpoint
		if rows.is_empty() or not rows[0] is Dictionary or not Crowd.Meet.valid(rows[0].get("meet_field"),rows.size()):return false
		f=rows[0].meet_field
	if not f.get("active",false) or f.get("scope","")!=Crowd.Meet.scope(crowd):return false
	for lane in f.lanes:
		if int(lane.station)==station and (not lane.done or (f.get("mode","")=="series_v1" and not bool(lane.get("attempted",false)))):return true
	return false

static func end_meet_heat(crowd: Crowd, event_id:int) -> void:
	Crowd.Meet.close(crowd,event_id)

static func occupied(crowd: Crowd) -> Array:
	var result: Array = []
	if crowd.authority:
		for a in crowd.agents:
			if int(a.station)>=0 and str(a.phase) in ["mount","train","exit","failed","fall"]:
				result.append(int(a.station))
	elif crowd.online and is_instance_valid(crowd.owner_game.online_connection):
		for id in crowd.owner_game.online_connection.npc_stations:
			result.append(int(id))
	var reservation: Dictionary=crowd.world_duel if crowd.authority else (crowd.owner_game.online_connection.npc_checkpoint[0].get("duel_state",{}) if crowd.online and crowd.owner_game.online_connection.npc_checkpoint.size()==Crowd.COUNT else {})
	if str(reservation.get("phase","")) in ["ready","player"] and str(reservation.get("role",crowd.role_key()))!=crowd.role_key():
		result.append(int(reservation.station))
	return result

static func pick_station(crowd: Crowd, ex: int, i: int, humans: Array, competition:bool=false) -> int:
	var kind := Crowd.Layout.family(ex)
	if not competition and not crowd.online and kind>=0 and is_instance_valid(crowd.owner_game) and "sport_meet" in crowd.owner_game:
		var controller:Variant=crowd.owner_game.sport_meet
		if is_instance_valid(controller) and controller.has_method("waiting_family") and controller.waiting_family()==kind:return -1
	var taken := humans.duplicate()
	var current_field:Dictionary=Crowd.Meet.state(crowd)
	if current_field.get("active",false):
		taken.append(int(current_field.player_station))
		if not competition and current_field.get("mode","")=="series_v1":
			for lane in current_field.lanes:
				if not lane.done or not bool(lane.get("attempted",false)):taken.append(int(lane.station))
	if str(crowd.world_duel.get("phase","")) in ["ready","player"] or (not crowd.online and crowd.world_duel.get("phase","")=="exit"):
		taken.append(int(crowd.world_duel.station))
	for j in range(crowd.agents.size()):
		if j==i:
			continue
		var id := int(crowd.agents[j].station)
		if id>=0:
			taken.append(id)

	var best := -1
	var dist := INF
	var pos: Vector3 = crowd.agents[i].pos
	for id in range(Crowd.Layout.CENTERS.size()):
		if Crowd.Layout.station_type(id)!=kind or taken.has(id):
			continue
		var approach: Vector3=Crowd.Layout.center(id)+Vector3(0,0,1.25)
		var d := pos.distance_to(approach)
		if crowd.navigation_ready:
			var points:=crowd.route(pos,approach)
			if points.is_empty() or Vector3(points[-1]).distance_to(approach)>0.08:
				continue
			d=0.0
			var previous:=pos
			for point in points:
				d+=previous.distance_to(Vector3(point))
				previous=point
		for j in range(crowd.agents.size()):
			if j!=i and not bool(crowd.agents[j].get("away",false)) and Vector3(crowd.agents[j].pos).distance_to(approach)<1.1:
				d+=3.0
		for person in crowd.human_points.values():
			if Vector3(person).distance_to(approach)<1.1:
				d+=4.0
		if d<dist:
			dist=d
			best=id
	return best

static func begin_plan(crowd: Crowd, i: int, humans: Array) -> void:
	var p: Dictionary = crowd.profiles[i]
	var a: Dictionary = crowd.agents[i]
	if crowd.talk_busy(i):
		a.timer=2.0
		return
	# Explicit legacy API: online ordinary policy, live lessons and old
	# isolated controller fixtures. Natural solo decisions use the adapter.
	var cursor_before:=int(p.cursor)
	var goal_before:=int(p.goal_cursor)
	var lesson:Variant=a.get("resident_lesson")
	var lesson_active:bool=lesson is Dictionary and float(lesson.get("left",0))>0.0 and Crowd.ResidentEvents.rookie(p,int(lesson.get("ex",-1)))
	var ex:int=int(lesson.ex) if not crowd.online and lesson_active else Crowd.Social.planned_exercise(p)
	if lesson_active:ex=int(lesson.ex)
	var id := -1 if Crowd.Train.is_floor(ex) else crowd.pick_station(ex,i,humans)
	# The new iron routines wait for their own implement. A free squat rack is
	# already selected above; no place, weight or reward is reserved while waiting.
	if ex>=22 and ex<=27 and id<0 and Crowd.Train.can_train(p,ex,Crowd.Train.minimum_load(ex)):
		p.cursor=cursor_before
		p.goal_cursor=goal_before
		a.timer=randf_range(3.0,7.0)
		return
	# Push-ups are occasional planned work, never a fallback for full racks.
	# The approach, work and exit reserve a physical mat, never every mat.
	var skip_pushup:=ex==1 and (crowd.floor_training_point(i)==null or randf()>=Crowd.PUSHUP_CHANCE)
	if skip_pushup or (not Crowd.Train.is_floor(ex) and id<0) or not Crowd.Train.can_train(p,ex,Crowd.Train.minimum_load(ex)):
		ex=-1
		var alternatives: Array=[6,5,0] if int(p.style) in [2,3] else [0,5,6]
		var best_score: float=-INF
		for candidate in alternatives:
			var kind: int=int(candidate)
			if not Crowd.Train.can_train(p,kind,20.0 if kind==6 else 0.0):
				continue
			var free_id:=crowd.pick_station(kind,i,humans)
			if free_id>=0:
				var previous: int=int(a.ex) if int(a.life.attempts)>0 else -1
				var score: float=Crowd.Train.alternative_score(p,kind,previous)
				if score>best_score:
					best_score=score
					ex=kind
					id=free_id
		if ex<0:
			a.timer=randf_range(3.0,7.0)
			a.life.leisure_left=maxi(1,int(a.life.leisure_left))
			return
	var effort:=Crowd.Train.effort_mode(p,Crowd.Life.roll(a.life))
	var intensity := Crowd.Train.effort_intensity(p,effort,Crowd.Life.roll(a.life))
	var grip := randi_range(0,2) if ex==0 and int(p.style)!=0 else 0
	var kg := Crowd.Train.load_for(p,ex,intensity,grip)
	var goal: Array=Crowd.Social.goal(p)
	if int(p.goal_cursor)%3==0 and int(goal[0])==ex and float(goal[1])>0.0 and Crowd.Train.weight_unlocked(p,ex) and Crowd.Train.actual_load(ex,float(goal[1])) and Crowd.Train.reserve(p,ex,float(goal[1]),grip)>=1.05:
		kg=float(goal[1])
	if Crowd.Train.reserve(p,ex,kg,grip)<(0.94 if intensity==3 else 1.05):
		a.timer=4.0
		return
	var floor_point: Variant=crowd.floor_training_point(i) if Crowd.Train.is_floor(ex) else null
	if Crowd.Train.is_floor(ex) and floor_point==null:
		a.timer=4.0
		return
	var destination: Vector3 = floor_point if Crowd.Train.is_floor(ex) else Crowd.Layout.center(id)+Vector3(0,0,1.25)
	var points := crowd.route(a.pos,destination)
	# A route can legally end at a nearby free cell. Training cannot: it
	# needs the exact apparatus approach or a marked floor mat.
	if points.is_empty() or Vector3(points[-1]).distance_to(destination)>0.08:
		a.timer=3.0
		return
	a.ex=ex
	a.kg=kg
	a.grip=grip
	a.intensity=intensity
	a.station=id
	a.path=points
	a.phase="walk"
	a.reps=0
	a.hold=0.0
	a.blend=0.0
	Crowd.Train.reset_set(a)
	a.effort_mode=effort
	a.life.record_before=crowd.record_value(p,a)
	a.challenge=false
	a.bad_unit=randf()<Crowd.Train.risk(p,a)
	# Rep ranges are goals only, never guaranteed completions.
	if Crowd.Train.is_hold(ex):
		a.target=randi_range(6,14) if intensity==0 else randi_range(4,10) if intensity==1 else randi_range(2,7)
	elif ex in [7,8]:
		a.target=1
	elif intensity==0:
		a.target=randi_range(12,20)
	elif intensity==1:
		a.target=randi_range(8,15) if int(p.style)==3 else randi_range(6,12)
	elif intensity==2:
		a.target=randi_range(3,6)
	else:
		a.target=randi_range(1,3)
	if effort=="easy" and ex not in [7,8]:
		a.target=maxi(2,roundi(float(a.target)*0.55))
	a.duration=Crowd.Train.duration(p,ex,kg)

static func record_value(crowd: Crowd, p: Dictionary,a: Dictionary) -> float:
	var ex:=int(a.ex)
	var key: String="%d:%d"%[ex,roundi(float(a.kg)*2.0)]
	if ex==0:
		key+=":"+str(int(a.grip))
	return float(p.records.get(key,0.0))

static func react_to_set(crowd: Crowd, i: int,failed: bool) -> void:
	var a: Dictionary=crowd.agents[i]
	var p: Dictionary=crowd.profiles[i]
	var best:=-1
	var distance:=5.0
	for j in range(crowd.agents.size()):
		if j==i or not crowd.can_chat(j) or float(crowd.agents[j].social_cooldown)>0.0:
			continue
		var d:=Vector3(a.pos).distance_to(Vector3(crowd.agents[j].pos))
		if d<distance and d>0.6 and crowd.clear_view(crowd.agents[j].pos,a.pos):
			best=j
			distance=d
	if best<0:
		return
	var other: Dictionary=crowd.agents[best]
	other.life.notice_left=maxf(float(other.life.notice_left),15.0)
	other.social_cooldown=18.0
	if failed:
		crowd.say(best,Crowd.Origins.display_name(p)+", всё нормально? Восстановись.")
	else:
		crowd.say(best,Crowd.Origins.display_name(p)+", новый личный рекорд! Отлично.")
	crowd.face_point(other,a.pos,0.10)

static func finish(crowd: Crowd, i: int) -> void:
	var ordinary_witness:=Itinerary.witness(crowd,i)
	Crowd.Meet.finalize(crowd,i)
	Crowd.Events.finish_set(crowd,i)
	var a: Dictionary = crowd.agents[i]
	var p: Dictionary = crowd.profiles[i]
	Crowd.Train.apply_earned(p,a)
	Itinerary.finish(crowd,i,ordinary_witness)
	a.life.attempts=int(a.life.attempts)+1
	if crowd.record_value(p,a)>float(a.life.get("record_before",0.0))+0.01 and not bool(a.failed):
		crowd.react_to_set(i,false)
	if str(crowd.world_duel.get("phase",""))=="npc" and int(crowd.world_duel.id)==i and bool(a.get("challenge",false)):
		crowd.world_duel.npc_score=Crowd.score(int(a.ex),int(a.reps),float(a.hold))
		crowd.world_duel.phase="exit"
	a.challenge=false
	if int(a.reps)>0 or float(a.hold)>=2.0:
		p.sets=int(p.sets)+1
		Crowd.ResidentEvents.finish_lesson(crowd,i,a,p)
	var was_on_equipment:=str(a.phase) in ["mount","train","failed"]
	a.exit_from=a.pos
	a.exit_to=Crowd.Layout.center(int(a.station))+Vector3(0,0,1.25) if int(a.station)>=0 else a.pos
	a.phase="exit"
	a.timer=0.0
	a.speed=0.0
	a.air=-1.0
	a.blend=1.0 if was_on_equipment else 0.0

static func simulate(crowd: Crowd, dt: float, humans: Array) -> void:
	crowd.traffic_clock+=dt
	if crowd.traffic_clock>=0.15:
		crowd.traffic_clock=0.0
		crowd.update_traffic()
	crowd.court_spacing_clock+=dt
	for i in range(crowd.agents.size()):
		var a: Dictionary = crowd.agents[i]
		if bool(a.get("population_absent",false)):continue
		var p: Dictionary = crowd.profiles[i]
		if a.get("resident_lesson") is Dictionary:
			a.resident_lesson.left=float(a.resident_lesson.get("left",0))-dt
			if float(a.resident_lesson.left)<=0.0:a.erase("resident_lesson")
		Itinerary.reconcile(crowd,i)
		if float(a.get("collision_cooldown",0.0))>0.0:
			a.collision_cooldown=maxf(0.0,float(a.collision_cooldown)-dt)
		if float(a.get("collision_fall",-1.0))>=0.0:
			a.collision_fall+=dt
			if float(a.collision_fall)>=1.90:
				a.collision_fall=-1.0
				a.collision_direction=[0.0,0.0,0.0]
				a.collision_heavy=false
				a.timer=maxf(float(a.timer),2.0)
			continue
		var current_phase:=str(a.get("phase",""))
		if Crowd.Meet.series_waiting(crowd,i) and current_phase in ["rest","social","social_walk"]:
			a.phase="rest";a.social_kind="";a.speed=0.;a.timer=maxf(float(a.timer),1.)
			Crowd.Train.recover(p,dt)
			continue
		var collision_velocity: Vector3=Vector3(a.get("collision_velocity",Vector3.ZERO))
		if current_phase in ["mount","train","exit","failed","fall"]:
			collision_velocity=Vector3.ZERO
			a.collision_velocity=Vector3.ZERO
		if collision_velocity.length_squared()>0.0001:
			var pushed:=Vector3(a.pos)+collision_velocity*dt
			var blocked:=not crowd.pedestrian_clear(i,Vector3(a.pos),pushed)
			if is_instance_valid(crowd.owner_game) and is_instance_valid(crowd.owner_game.yard):
				blocked=blocked or crowd.owner_game.yard.park.blocked(pushed)
			if not blocked:
				a.pos=pushed
			collision_velocity=collision_velocity.move_toward(Vector3.ZERO,dt*3.2)
			a.collision_velocity=Vector3.ZERO if collision_velocity.length_squared()<0.0004 else collision_velocity
		if crowd.player_talk_tick(i,dt):
			continue
		var l: Dictionary=a.life
		l.elapsed=fposmod(float(l.elapsed)+dt,100000.0)
		l.training_left=maxf(0.0,float(l.training_left)-dt)
		l.notice_left=maxf(0.0,float(l.notice_left)-dt)
		l.look_left=maxf(0.0,float(l.look_left)-dt)
		var attending:=false
		if float(l.look_left)>0.0 and str(a.phase) in ["rest","social","walk","social_walk"] and str(a.social_kind) not in ["sit","chat","chat_wait"] and crowd.human_points.has(l.look_role):
			var person: Vector3=crowd.human_points[l.look_role]
			if Vector3(a.pos).distance_to(person)<4.0:
				crowd.face_point(a,person,dt)
				attending=true
			else:
				l.look_left=0.0
		a.speech_left=maxf(0.0,float(a.speech_left)-dt)
		a.social_cooldown=maxf(0.0,float(a.social_cooldown)-dt)
		a.invite_left=maxf(0.0,float(a.invite_left)-dt)
		if not bool(a.away):
			a.visit_left=maxf(0.0,float(a.visit_left)-dt)
		if attending and str(a.phase) in ["walk","social_walk"] and not bool(a.get("challenge",false)):
			a.speed=move_toward(float(a.speed),0.0,dt*6.0)
			Crowd.Train.recover(p,dt)
			continue
		if str(a.phase) in ["social","social_walk","away"]:
			var clearing_lane:bool=not crowd.online and crowd.world_duel.get("phase","")=="exit" and int(crowd.world_duel.get("id",-1))==i and str(a.phase)=="social_walk"
			crowd.social_tick(i,dt,humans)
			if clearing_lane and str(a.phase)!="social_walk":crowd.world_duel.phase="ready"
			continue
		var id := int(a.station)
		if id>=0 and humans.has(id) and str(a.phase) in ["walk","mount","train"]:
			if str(crowd.world_duel.get("phase",""))=="npc" and int(crowd.world_duel.id)==i:
				crowd.world_duel.phase="cancelled"
				crowd.world_duel.reason="Снаряд занял другой игрок."
				a.challenge=false
			if str(a.phase)=="walk":
				Crowd.Meet.finalize(crowd,i)
				a.station=-1
				a.phase="rest"
				a.timer=2.0
				a.speed=0.0
			else:
				crowd.finish(i)
			continue
		match str(a.phase):
			"fall":
				a.timer+=dt
				a.fall=clampf(float(a.timer)/0.72,0.0,1.0)
				var origin: Vector3 = a.exit_from
				a.pos=origin+Vector3(0,-origin.y*smoothstep(0.0,0.65,float(a.fall)),0.90*smoothstep(0.0,1.0,float(a.fall))).rotated(Vector3.UP,float(a.yaw))
				if float(a.timer)>=2.2:
					crowd.finish(i)
			"failed":
				a.timer+=dt
				a.height=move_toward(float(a.height),0.0,dt*(3.4 if int(a.ex)==6 else 1.4))
				if float(a.timer)>=0.8:
					crowd.finish(i)
			"exit":
				a.timer=minf(Crowd.EQUIPMENT_EXIT_DURATION,float(a.timer)+dt)
				a.blend=Crowd.equipment_exit_blend(float(a.timer)) if a.blend>0.0 else 0.0
				var from: Vector3 = a.exit_from
				var to: Vector3 = a.exit_to
				a.pos=from.lerp(to,smoothstep(0.0,Crowd.EQUIPMENT_EXIT_DURATION,float(a.timer)))
				if float(a.timer)>=Crowd.EQUIPMENT_EXIT_DURATION:
					var partner_finished:bool=str(crowd.world_duel.get("phase",""))=="exit" and int(crowd.world_duel.id)==i
					a.station=-1
					a.phase="rest"
					Itinerary.exited(crowd,i)
					a.timer=Crowd.Life.rest_seconds(p,l)
					if bool(a.failed) or str(a.get("effort_mode","balanced"))=="failure":
						a.timer+=4.0+minf(8.0,Crowd.Life.fatigue(p)*0.10)
					a.failed=false
					a.height=0.0
					a.blend=0.0
					if partner_finished and not Crowd.Duels.yield_after_set(crowd,i):crowd.world_duel.phase="ready"
			"rest":
				Crowd.Train.recover(p,dt)
				a.timer=float(a.timer)-dt
				if float(a.timer)<=0.0:
					if str(crowd.world_duel.get("phase","")) in ["ready","player"] and int(crowd.world_duel.id)==i:
						a.timer=1.0
					else:
						crowd.begin_social(i,humans)
			"walk":
				Crowd.Train.recover(p,dt,false)
				if not Itinerary.route_continue(crowd,i,dt):continue
				if crowd.advance_path(i,dt,Crowd.Life.walk_speed(p,i,false)):
					var reached:=crowd.floor_spot_allowed(a.pos) if id<0 else Vector3(a.pos).distance_to(Crowd.Layout.center(id)+Vector3(0,0,1.25))<0.15
					if not reached:
						Crowd.Meet.finalize(crowd,i)
						a.phase="rest"
						a.station=-1
						a.speed=0.0
						a.timer=2.0
						continue
					Itinerary.work_reached(crowd,i)
					a.phase="mount"
					a.speed=0.0
					a.height=1.0 if int(a.ex) in [5,22] else 0.0
					a.mount_yaw=a.yaw
					continue
			"mount":
				a.blend=minf(1.0,float(a.blend)+dt/Crowd.EQUIPMENT_MOUNT_DURATION)
				var blend := smoothstep(0.0,1.0,float(a.blend))
				if id>=0:
					a.pos=Crowd.Layout.center(id)+Vector3(0,0,1.25*(1.0-blend))
				a.yaw=lerp_angle(float(a.mount_yaw),0.0,blend)
				if float(a.blend)>=1.0:
					a.phase="train"
					Itinerary.started(crowd,i)
					if Crowd.Train.uses_grip(int(a.ex)) and not Crowd.Train.grip_step(p,a,dt,false):
						crowd.start_failure(i,true)
			"train":
				var outcome := Crowd.Train.tick(p,a,dt)
				if float(a.air)>=0.0 and int(a.ex) in [7,8]:
					var flight := float(a.air)
					a.pos=Crowd.Layout.center(id)+Vector3(0,sin(flight*PI)*(0.62 if int(a.ex)==8 else 0.46),sin(flight*PI)*0.32)
					a.yaw=wrapf(smoothstep(0.0,1.0,flight)*(TAU if int(a.ex)==8 else PI),-PI,PI)
				match outcome:
					"done": crowd.finish(i)
					"failed": crowd.start_failure(i,false)
					"fall": crowd.start_failure(i,true)

	if crowd.court_spacing_clock>=0.15:
		crowd.court_spacing_clock=0.0
		crowd.resolve_court_crowding()

static func start_failure(crowd: Crowd, i: int,fall: bool) -> void:
	var a: Dictionary = crowd.agents[i]
	var p: Dictionary = crowd.profiles[i]
	Crowd.Train.discard(a)
	p.failures=int(p.failures)+1
	a.failed=true
	crowd.react_to_set(i,true)
	a.timer=0.0
	a.air=-1.0
	a.speed=0.0
	if fall:
		p.deaths=int(p.deaths)+1
		a.phase="fall"
		a.fall=0.0
		a.exit_from=a.pos
	else:
		a.phase="failed"
