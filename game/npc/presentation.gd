extends RefCounted
const Crowd = preload("res://npc_crowd.gd")
const PairedEyes=preload("res://athlete_modules/paired_eye_focus.gd")

static func snapshots(crowd: Crowd) -> Array:
	var result: Array = []
	for i in range(crowd.agents.size()):
		var a: Dictionary = crowd.agents[i]
		var p: Dictionary = crowd.profiles[i]
		var pos: Vector3 = a.pos
		var mounted := Crowd.snapshot_mounted(str(a.phase),float(a.blend))
		result.append([pos.x,pos.y,pos.z,float(a.yaw),int(mounted),int(a.ex),float(a.height),clampf(float(a.sway),0.0,1.0),clampf(float(a.form),0.0,1.0),float(a.kg),int(a.grip),int(str(a.phase) in ["fall","failed"]),smoothstep(0.0,1.0,float(a.blend)),p.growth,int(p.hair),float(a.fall) if str(a.phase)=="fall" else float(a.air),float(a.speed),int(a.reps),float(a.hold)])
	return result

# Short path lookahead only affects head/torso anticipation and clip matching.
# Host uses Vector3 waypoints; guests receive the existing encoded arrays.
static func visual_gait_intent(crowd: Crowd, state: Array,a: Dictionary) -> float:
	if state.size()!=19 or str(a.get("phase","")) not in ["walk","social_walk"] or float(state[16])<0.15:
		return 0.0
	var points: Variant=a.get("path",[])
	if not points is Array or points.is_empty():
		return 0.0
	var origin:=Vector3(float(state[0]),float(state[1]),float(state[2]))
	for i in range(mini(4,points.size())):
		var raw: Variant=points[i]
		var goal: Vector3
		if raw is Vector3:
			goal=raw
		elif raw is Array and raw.size()==3:
			goal=crowd.decode_vector(raw)
		else:
			continue
		var delta: Vector3=goal-origin
		delta.y=0.0
		if delta.length_squared()<0.16:
			continue
		return wrapf(atan2(-delta.x,-delta.z)-float(state[3]),-PI,PI)
	return 0.0

static func render_roster(crowd: Crowd, ps: Array, states: Array, checkpoint: Array = [], refresh_metadata: bool = true, sample_ms: int=-1, stream_epoch: int=-1, pose_frames: Array=[]) -> void:
	if not crowd.valid_profiles(ps) or states.size()!=Crowd.COUNT:
		return
	crowd._present_roster(ps, states, checkpoint, refresh_metadata, sample_ms, stream_epoch, pose_frames)

static func _render_local_roster(crowd: Crowd, refresh_metadata: bool) -> void:
	if not crowd.authority or crowd.profiles.size()!=Crowd.COUNT or crowd.agents.size()!=Crowd.COUNT:
		return
	# Never trust an incoming roster by a caller-supplied flag. Recheck on
	# ownership/array change, after an invalid result, and on every existing
	# metadata refresh. No snapshot, pose or training value is cached.
	if refresh_metadata or not is_same(crowd._checked_local_profiles,crowd.profiles):
		if not crowd.valid_profiles(crowd.profiles):
			crowd._checked_local_profiles=[]
			return
		crowd._checked_local_profiles=crowd.profiles
	crowd._present_roster(crowd.profiles, crowd.snapshots(), [], refresh_metadata, -1, -1, [])

static func _present_roster(crowd: Crowd, ps: Array, states: Array, checkpoint: Array, refresh_metadata: bool, sample_ms: int, stream_epoch: int, pose_frames: Array) -> void:
	# Resolve shared scene state once per render pass, not once per resident.
	var player_available: bool=is_instance_valid(crowd.owner_game) and is_instance_valid(crowd.owner_game.athlete)
	var full_pose: bool=player_available and is_instance_valid(crowd.owner_game.yard) and is_instance_valid(crowd.owner_game.yard.weather) and crowd.owner_game.yard.weather.npc_pose_quality==1
	crowd.actors.resize(Crowd.COUNT)
	for i in range(Crowd.COUNT):
		var social_state: Dictionary=crowd.agents[i] if crowd.authority else (checkpoint[i] if checkpoint.size()==Crowd.COUNT and checkpoint[i] is Dictionary else {})
		if bool(social_state.get("population_absent",false)):
			if is_instance_valid(crowd.actors[i]):
				crowd.remove_child(crowd.actors[i]);crowd.actors[i].queue_free();crowd.actors[i]=null
			continue
		if not is_instance_valid(crowd.actors[i]):
			var actor := Crowd.Remote.new()
			crowd.add_child(actor)
			actor.npc_identity=i
			actor.actor.anatomical_model.set_face_identity(i)
			actor.actor.set_walk_style(Crowd.AthleteWalkStyle.resident_style(i,Crowd.Life.home(ps[i]),Crowd.Life.temperament(ps[i])),i)
			actor.actor.set_run_style(Crowd.AthleteRunStyle.npc_style(i),i)
			actor.actor.bench_entry_style=posmod(i+int(ps[i].style),4)
			actor.actor.equipment_entry_style=posmod(i*3+int(ps[i].style)+int(ps[i].get("hair",0)),4)
			actor.actor.idle_clock=float(i)*1.71
			crowd.actors[i]=actor
		var p: Dictionary = ps[i]
		crowd.actors[i].actor.set_height_cm(Crowd.Genetics.clean(p.get("height_cm"),Crowd.Genetics.npc_height(i)))
		var state: Array = states[i]
		var previous_phase:=str(crowd.actors[i].get_meta("rendered_training_phase",""))
		crowd.actors[i].set_social(social_state,true)
		# Pick a fresh but deterministic entry variant only when a new set starts.
		# Keep it unchanged throughout training and the reverse dismount path.
		var current_phase:=str(social_state.get("phase",""))
		if current_phase=="mount" and previous_phase!="mount":
			var completed_sets:=int(p.get("sets",0))
			crowd.actors[i].actor.bench_entry_style=posmod(i+int(p.style)+completed_sets,4)
			crowd.actors[i].actor.equipment_entry_style=posmod(i*3+int(p.style)+int(p.get("hair",0))+completed_sets,4)
		crowd.actors[i].set_meta("rendered_training_phase",current_phase)
		# Names are only consumed when the label actually refreshes.
		var label_refresh: bool=refresh_metadata or crowd.actors[i].tag.text.is_empty()
		var display_name: String=Crowd.Origins.display_name(p,i) if label_refresh else ""
		var specialty: String=str(p.get("role",Crowd.Train.STYLES[int(p.style)])) if label_refresh else ""
		if label_refresh and int(social_state.get("party_id",0))>0:
			specialty="Друзья · %d" % int(social_state.party_id)
		# Same relative-force input as the player. Keep the existing snapshot format.
		var ratio: float=1.65
		if int(state[4])==1:
			var ex: int=int(state[5])
			var kg: float=float(state[9])
			var grip: int=int(state[10])
			var transition: bool=bool(social_state.get("transition",false))
			crowd.actors[i].actor.set_muscle_power(p.get("power"))
			ratio=Crowd.Train.ratio(p,ex,kg,grip,transition) if ex!=9 else Crowd.Train.reserve(p,ex,kg,grip)
		# Intermediate packets contribute position samples only. The newest
		# checkpoint still owns all social, training and reservation state.
		if not crowd.authority and crowd.actors[i].npc:
			for frame in pose_frames:
				if frame.states.size()==Crowd.COUNT and frame.states[i] is Array:
					crowd.actors[i].set_snapshot(frame.states[i],"npc",int(frame.sample_ms),int(frame.epoch),int(frame.received_ms))
		crowd.actors[i].set_npc_snapshot(state,display_name,specialty,crowd.authority,label_refresh,ratio,sample_ms,stream_epoch)
		if not crowd.authority and checkpoint.size()==Crowd.COUNT and checkpoint[i] is Dictionary:
			var motion: Variant=checkpoint[i].get("motion",{})
			if motion is Dictionary:
				crowd.actors[i].set_motion(motion)
		if refresh_metadata or not crowd.actors[i].has_meta("cosmetic_records"):
			crowd.actors[i].actor.anatomical_model.set_physique(p.get("physique",{}),p.growth,i)
			crowd.actors[i].actor.set_gait_fatigue(Crowd.Life.fatigue(p)/100.0)
			crowd.actors[i].actor.set_gait_intent(crowd.visual_gait_intent(state,social_state))
			var pump: Array=Crowd.Physique.clean_pump(p.get("local_pump",[]))
			crowd.actors[i].actor.anatomical_model.set_physiology(pump,clampf(float(p.fatigue.max())/100.0,0.0,1.0))
			var signature := hash([p.get("records",{}),p.get("outfit",[])])
			if not crowd.actors[i].has_meta("cosmetic_records") or int(crowd.actors[i].get_meta("cosmetic_records")) != signature:
				crowd.actors[i].set_meta("cosmetic_records",signature)
				crowd.actors[i].set_outfit(Crowd.Cosmetics.npc_outfit(p))
		var body_model=crowd.actors[i].actor.anatomical_model
		var distance: float=crowd.actors[i].position.distance_to(crowd.owner_game.athlete.position) if player_available else 1.0e20
		var geometry_level:=0
		if player_available and body_model.skin_quality>=3:
			geometry_level=2 if distance<3.25 else (1 if distance<9.0 else 0)
		body_model.set_geometry_level(geometry_level)
		if player_available:
			# Only visual skeleton work is throttled. All 30 agents simulate at MAX_STEP.
			crowd.actors[i].pose_interval = Crowd.Weather.pose_interval_for(distance,full_pose)
		# First display is solved from the real snapshot, never the rig rest pose.
		crowd.actors[i].prime_npc_pose()
	# Resolve only after all roster entries are created/removed. Never use an
	# arbitrary nearby person, the local camera/player, or another agent's ID.
	var rows:Array=crowd.agents if crowd.authority else checkpoint
	var duel:Dictionary=crowd.world_duel if crowd.authority else {}
	if not crowd.authority and rows.size()==Crowd.COUNT and rows[0] is Dictionary:
		var raw_duel:Variant=rows[0].get("duel_state",{})
		if raw_duel is Dictionary:duel=raw_duel
	for i in Crowd.COUNT:
		var resident=crowd.actors[i]
		if not is_instance_valid(resident):continue
		if str(resident.social_state.get("social_kind","")) not in ["chat","chat_wait"] and resident.eye_partner_ref==null:continue
		var j:=PairedEyes.partner(rows,states,duel,i)
		resident.set_eye_partner(crowd.actors[j] if j>=0 and is_instance_valid(crowd.actors[j]) else null)
	if player_available:
		crowd.update_nameplates()

static func update_nameplates(crowd: Crowd) -> void:
	var camera: Camera3D=crowd.owner_game.get_viewport().get_camera_3d()
	var candidates: Array=[]
	var modal: bool=crowd.owner_game.modal_ui_open() if crowd.owner_game.has_method("modal_ui_open") else false
	for resident in crowd.actors:
		if not is_instance_valid(resident) or not resident.visible:
			continue
		var distance: float=resident.position.distance_to(crowd.owner_game.athlete.position)
		if distance>=5.5 or modal:
			continue
		if is_instance_valid(camera) and camera.is_position_behind(resident.tag.global_position):
			continue
		candidates.append({"resident":resident,"distance":distance})
	candidates.sort_custom(func(a: Dictionary,b: Dictionary): return float(a.distance)<float(b.distance))
	var used: Array[Rect2]=[]
	# Reserve the projected player silhouette before placing any NPC label.
	# Use viewport coordinates so the exclusion follows camera zoom and stature.
	if is_instance_valid(camera):
		var player=crowd.owner_game.athlete
		var base: Vector3=player.global_position
		if not camera.is_position_behind(base+Vector3.UP):
			var feet: Vector2=camera.unproject_position(base)
			var top: Vector2=camera.unproject_position(base+Vector3.UP*2.0*player.stature_scale)
			var side: Vector2=camera.unproject_position(base+Vector3.UP+camera.global_basis.x*0.52*player.stature_scale)
			var middle: Vector2=camera.unproject_position(base+Vector3.UP)
			var width: float=maxf(30.0,side.distance_to(middle))
			var body_rect:=Rect2(Vector2(minf(feet.x,top.x)-width,minf(feet.y,top.y)-12.0),Vector2(absf(feet.x-top.x)+width*2.0,absf(feet.y-top.y)+24.0))
			used.append(body_rect)
	var shown: int=0
	var speech_used: bool=false
	var chosen: Dictionary={}
	for item in candidates:
		if shown>=3:
			break
		var resident=item.resident
		var talking: bool=not resident.speech_tag.text.is_empty() and not speech_used and float(item.distance)<3.5
		if is_instance_valid(camera):
			var anchor: Vector2=camera.unproject_position(resident.tag.global_position)
			var rect:=Rect2(anchor-Vector2(105,28),Vector2(210,60))
			if not crowd.owner_game.get_viewport().get_visible_rect().encloses(rect):
				continue
			if talking:
				rect=rect.merge(Rect2(camera.unproject_position(resident.speech_tag.global_position)-Vector2(145,40),Vector2(290,80)))
			var overlaps: bool=false
			for prior in used:
				if prior.intersects(rect):
					overlaps=true
					break
			if overlaps:
				continue
			used.append(rect)
		chosen[resident.get_instance_id()]=talking
		speech_used=speech_used or talking
		shown+=1
	for resident in crowd.actors:
		if not is_instance_valid(resident):
			continue
		var id: int=resident.get_instance_id()
		var name_visible: bool=chosen.has(id)
		var speech_visible: bool=bool(chosen.get(id,false))
		if resident.tag.visible!=name_visible:
			resident.tag.visible=name_visible
		resident.speech_distance=speech_visible
		if resident.speech_tag.visible!=speech_visible:
			resident.speech_tag.visible=speech_visible

static func refresh_event_banner(crowd: Crowd) -> void:
	if not is_instance_valid(crowd.event_banner):
		return
	var e: Dictionary={}
	if crowd.authority and not crowd.agents.is_empty():
		e=crowd.agents[0].get("district_event",{})
	elif crowd.online and crowd.owner_game.online_connection.ready_online:
		var cp: Array=crowd.owner_game.online_connection.npc_checkpoint
		if cp.size()==Crowd.COUNT:
			e=cp[0].get("district_event",{})
	crowd.event_banner.text=Crowd.Events.banner(e)
	crowd.event_banner.visible=not crowd.event_banner.text.is_empty() and not crowd.owner_game.modal_ui_open()
