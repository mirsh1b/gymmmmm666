extends Node
const Origins = preload("res://npc_origins.gd")
const Fighter = preload("res://combat_fighter.gd")
const ArenaWire = preload("res://arena_wire.gd")
const ArenaRelations = preload("res://arena_relationships.gd")
const FaceDamage = preload("res://face_damage.gd")
const FightAI = preload("res://combat_ai.gd")
const CombatPose = preload("res://combat_animation.gd")
const Knockout = preload("res://combat_knockout.gd")
const Ragdoll = preload("res://combat_ragdoll.gd")
const Contact = preload("res://combat_contact.gd")
const FightFX = preload("res://combat_fx.gd")
const BodyModel = preload("res://body_model.gd")
const FightAudio = preload("res://combat_audio.gd")
const FightCamera = preload("res://combat_camera.gd")
const HUD = preload("res://combat_hud.gd")
const Athlete = preload("res://athlete.gd")
const Train = preload("res://npc_training.gd")
const Cosmetics = preload("res://cosmetic_catalog.gd")
const RADIUS = 2.45
const ROUND_TIME = 90.0
const BODY_GAP = 0.72
var game: Node
var hud: HUD
var active := false
var player := Fighter.new()
var enemy := Fighter.new()
var opponent: Athlete
var ring: MeshInstance3D
var effects: FightFX
var blood_enabled := true
var fight_audio: FightAudio
var fight_camera: FightCamera
var enemy_profile: Dictionary = {}
var match_mode := "practice"
var opponent_id := -1
var match_recorded := false
var workload_applied := false
var arena_slot := -1
var arena_event := 0
var arena_last_hits := 0
var arena_last_impact: Array=[]
var center := Vector3.ZERO
var return_position := Vector3.ZERO
var return_yaw := 0.0
var requested := Fighter.IDLE
var finish_pending := false
var dodge_direction := Vector3.ZERO
var enemy_ai := FightAI.new()
var clock := 0.0
var result_clock := 0.0
var ai_wait := 0.0
var round_left := ROUND_TIME
var result := ""
var note := ""
var note_time := 0.0
var rng := RandomNumberGenerator.new()

func setup(owner_game: Node) -> void:
	game = owner_game
	hud = HUD.new()
	add_child(hud)
	fight_camera = FightCamera.new()
	add_child(fight_camera)
	fight_camera.setup(game)
	rng.randomize()

func sync_blood_preference() -> void:
	blood_enabled = BodyModel.preferred_blood_visible
	if is_instance_valid(effects):
		effects.set_blood(blood_enabled)

func set_blood_preference(value: bool) -> void:
	blood_enabled = value
	BodyModel.preferred_blood_visible = value
	if is_inside_tree():
		get_tree().call_group("body_visuals","set_injury_blood_visible",value)
	if is_instance_valid(effects):
		effects.set_blood(value)

func roster() -> Array:
	if is_instance_valid(game.online_connection):
		return game.online_connection.npc_profiles if game.online_connection.ready_online and not game.npc_crowd.authority else (game.npc_crowd.profiles if game.online_connection.ready_online else [])
	return game.npc_crowd.profiles

func can_start() -> bool:
	return is_instance_valid(game) and game.session_ready and not active and not (is_instance_valid(game.party) and (game.party.in_bout() or game.party.menu_visible())) and not game.mounted and not game.wardrobe_open and game.watch_id<0 and game.death_time<=0.0 and game.slip_time<=0.0 and not game.tree_panel.visible and not game.record_book.visible and not game.visual_settings.visible and not game.npc_dialogue.visible and not game.npc_crowd.duel_active() and not (is_instance_valid(game.league_menu) and game.league_menu.visible) and game.npc_crowd.valid_profiles(roster())

func tell(value: String) -> void:
	game.toast = value
	game.toast_time = 3.0
	game.message = value

# Validate the actual park/station geometry instead of assuming an empty court.
func clear_circle(c: Vector3) -> bool:
	for x in range(-5,6):
		for z in range(-5,6):
			var offset := Vector3(float(x)*0.55,0,float(z)*0.55)
			if offset.length()>RADIUS+0.38:
				continue
			var point := c+offset
			if game.yard.park.constrain(point).distance_to(point)>0.01 or game.walk_blocked(point):
				return false
	return true

func find_arena(official: bool = false) -> Variant:
	if official:
		for c in [Vector3(0,0,48),Vector3(0,0,46),Vector3(0,0,50),Vector3(2,0,48),Vector3(-2,0,48)]:
			if clear_circle(c):
				return c
		return null
	for c in [Vector3(0,0,9.3),Vector3(-3.5,0,9.2),Vector3(3.5,0,9.2),Vector3(-10.2,0,7.5),Vector3(10.2,0,7.5),Vector3(0,0,-7.0)]:
		if clear_circle(c):
			return c
	for x in range(-10,11,2):
		for z in range(-7,11,2):
			var c := Vector3(x,0,z)
			if clear_circle(c):
				return c
	return null

func draw_ring() -> void:
	ring = MeshInstance3D.new()
	var mesh := ImmediateMesh.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color("#d0cfc5")
	mesh.surface_begin(Mesh.PRIMITIVE_LINE_STRIP,mat)
	for i in range(65):
		var a := TAU*float(i)/64.0
		mesh.surface_add_vertex(Vector3(cos(a)*RADIUS,0.04,sin(a)*RADIUS))
	mesh.surface_end()
	ring.mesh = mesh
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	game.add_child(ring)
	ring.position = center

func start(selected_id: int = -1, mode: String = "practice", reserved_slot: int = -1) -> bool:
	if not can_start():
		if is_instance_valid(game.online_connection) and not game.online_connection.ready_online:
			tell("Сначала дождись подключения к общему двору.")
		return false
	if mode not in ["practice","ranked","cup"]:
		return false
	var id: int = selected_id if selected_id>=0 else game.npc_crowd.nearest_conversation(game.athlete.position,3.0)
	if id<0:
		id=0
	if id>=roster().size():
		return false
	if reserved_slot<0:
		reserved_slot=game.arena.request_player(id,mode)
		if reserved_slot==-2:
			tell("Бронируем ринг…")
			return true
		if reserved_slot<0:
			tell("Оба ринга заняты или соперник уже участвует в бою.")
			return false
	if reserved_slot>=2 or not clear_circle(ArenaWire.CENTERS[reserved_slot]):
		game.arena.release(reserved_slot)
		tell("Ринг временно недоступен.")
		return false
	center=ArenaWire.CENTERS[reserved_slot]
	enemy_profile = roster()[id].duplicate(true)
	if mode!="practice":
		if not game.fight_league.begin(mode,id,Origins.display_name(enemy_profile,id)):
			game.arena.release(reserved_slot)
			return false
		if not game.save_game():
			game.fight_league.pending.clear()
			game.arena.release(reserved_slot)
			tell("Не удалось сохранить начало официального боя.")
			return false
	arena_slot=reserved_slot
	arena_event=0
	arena_last_hits=0
	arena_last_impact.clear()
	match_mode=mode
	opponent_id=id
	match_recorded=false
	workload_applied=false
	hud.set_mode(mode,game.fight_league.stage_name() if mode=="cup" else "",game.fight_league.title())
	var enemy_stats: Dictionary = enemy_profile.duplicate(true)
	enemy_stats.mass = Train.mass(enemy_profile)
	enemy_stats.combat_skill=ArenaRelations.merged(enemy_stats,game.fight_league.skill_for(id))
	enemy.configure(enemy_stats)
	enemy_ai.configure(enemy_profile,rng.randi(),id)
	player.configure({"strength":game.strength,"endurance":game.endurance,"fatigue":game.fatigue,"power":game.explosive_power,"power_fatigue":game.power_fatigue,"mass":game.body_mass(),"combat_skill":game.fight_league.skill_for(-1)})
	return_position = game.athlete.position
	return_yaw = game.athlete.rotation.y
	game.preview_stage = -1
	game.resting = false
	game.scale_active = false
	game.net_walk_speed = 0.0
	game.effort_touch = false
	game.control_touch = false
	# The shared arena remains visible; only the leased opponent is replaced.
	opponent = Athlete.new()
	game.add_child(opponent)
	opponent.set_height_cm(enemy_profile.get("height_cm",178))
	opponent.anatomical_model.set_hairstyle(int(enemy_profile.get("hair",2)))
	opponent.anatomical_model.set_outfit(Cosmetics.npc_outfit(enemy_profile))
	opponent.anatomical_model.set_face_damage(enemy_profile.get("face_damage",[]))
	opponent.anatomical_model.set_physique(enemy_profile.get("physique",{}),enemy_profile.growth,id)
	opponent.anatomical_model.set_physiology(enemy_profile.get("local_pump",[]),0.0)
	game.athlete.anatomical_model.set_face_damage(game.face_damage)
	game.athlete.position = center+Vector3(-0.88,0,0)
	opponent.position = center+Vector3(0.88,0,0)
	game.athlete.rotation.y = -PI*0.5
	opponent.rotation.y = PI*0.5
	game.athlete.set_meta("boxing_root_velocity",Vector3.ZERO)
	if game.athlete.has_meta("finish_origin"):
		game.athlete.remove_meta("finish_origin")
	opponent.set_meta("boxing_root_velocity",Vector3.ZERO)
	if game.athlete.has_meta("combat_ragdoll"):
		game.athlete.remove_meta("combat_ragdoll")
	game.athlete.set_meta("boxing_arena_center",center)
	opponent.set_meta("boxing_arena_center",center)
	game.athlete.walk(0.0,0.0,game.growth)
	opponent.walk(0.0,0.0,enemy_profile.growth)
	CombatPose.pose(game.athlete,player,game.growth,0.0,0.0,1.0/60.0,1.0,0.0)
	CombatPose.pose(opponent,enemy,enemy_profile.growth,0.0,0.0,1.0/60.0,1.0,0.0)
	sync_blood_preference()
	effects = FightFX.new()
	game.add_child(effects)
	effects.enabled = blood_enabled
	if not is_instance_valid(fight_audio):
		fight_audio = FightAudio.new()
		add_child(fight_audio)
	fight_audio.reset_round()
	fight_audio.set_muted(game.courtyard_audio.muted)
	fight_audio.play("round",center+Vector3.UP,-17.0,2)
	clock = 0.0
	result_clock = 0.0
	round_left = ROUND_TIME
	result = ""
	note = enemy_ai.style_description
	note_time = 2.0
	ai_wait = 0.65
	requested = Fighter.IDLE
	finish_pending = false
	dodge_direction = Vector3.ZERO
	active = true
	game.hud_root.hide()
	game.yard.set_camera_context(false,-1)
	fight_camera.begin(game.athlete.position,opponent.position)
	hud.show()
	hud.render(player,enemy,Origins.display_name(enemy_profile,opponent_id),note,result,round_left,enemy_ai.name_of_style())
	publish_arena()
	return true

func stop() -> void:
	if not active:
		return
	if not match_recorded and result.is_empty() and match_mode!="practice":
		result="ПОРАЖЕНИЕ · ВЫХОД"
		commit_result("loss","forfeit")
	if not workload_applied:
		apply_workout_fatigue()
		game.save_game()
	active = false
	requested = Fighter.IDLE
	finish_pending = false
	if is_instance_valid(effects):
		effects.hide()
		effects.queue_free()
		effects = null
	if is_instance_valid(opponent):
		opponent.hide()
		opponent.queue_free()
	if is_instance_valid(ring):
		ring.hide()
		ring.queue_free()
	# Publish the final visible damage before releasing the ring.
	# publish_arena checks active, so use the existing packed frame directly.
	if arena_slot>=0 and is_instance_valid(opponent):
		var p: Dictionary={"growth":game.growth,"hair":game.hairstyle,"outfit":game.outfit}
		var e: Dictionary=enemy_profile.duplicate()
		e.outfit=Cosmetics.npc_outfit(enemy_profile)
		game.arena.publish(arena_slot,[ArenaWire.pack(game.athlete,-1,player,p),ArenaWire.pack(opponent,opponent_id,enemy,e)],0)
	game.arena.release(arena_slot)
	arena_slot=-1
	if game.athlete.has_meta("combat_ragdoll"):
		game.athlete.remove_meta("combat_ragdoll")
	if game.athlete.has_meta("boxing_arena_center"):
		game.athlete.remove_meta("boxing_arena_center")
	game.athlete.position = return_position
	game.athlete.rotation.y = return_yaw
	game.athlete.walk(0.0,0.0,game.growth)
	fight_camera.end()
	if is_instance_valid(fight_audio):
		fight_audio.stop_all()
	game.yard.target = return_position+Vector3(0,1.14,0)
	game.yard.focus = game.yard.target
	game.yard._update_camera(1.0)
	# Suppress keys held across the mode boundary.
	game.last_e = Input.is_physical_key_pressed(KEY_E)
	game.last_f = Input.is_physical_key_pressed(KEY_F)
	game.last_f2 = Input.is_physical_key_pressed(KEY_F2)
	game.last_j = Input.is_physical_key_pressed(KEY_J)
	game.last_t = Input.is_physical_key_pressed(KEY_T)
	game.previous_control = Input.is_physical_key_pressed(KEY_SHIFT)
	hud.hide()
	game.hud_root.show()
	tell(result if not result.is_empty() else "Спарринг завершён.")
	game.refresh_hud()

func clear_menu_input() -> void:
	requested=Fighter.IDLE
	finish_pending=false

func handle_input(event: InputEvent) -> bool:
	if not active:
		if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode==KEY_B:
			start()
			return true
		return false
	if fight_camera.input_event(event):
		return true
	if event is InputEventKey:
		if event.pressed and not event.echo:
			if event.physical_keycode==KEY_B:
				if result.is_empty() or result_clock>=Knockout.DURATION:
					stop()
			elif event.physical_keycode==KEY_V:
				note = "Камера: " + fight_camera.cycle()
				note_time = 1.4
			elif event.physical_keycode==KEY_R:
				fight_camera.reset()
			elif event.physical_keycode==KEY_M:
				game.toggle_audio()
				fight_audio.set_muted(game.courtyard_audio.muted)
				note = "Звук: " + ("выкл." if fight_audio.muted else "вкл.")
				note_time = 1.4
			elif event.physical_keycode==KEY_F5:
				fight_camera.set_shake(not fight_camera.shake_enabled)
				note = "Отдача камеры: " + ("вкл." if fight_camera.shake_enabled else "выкл.")
				note_time = 1.4
			elif event.physical_keycode==KEY_F4:
				set_blood_preference(not BodyModel.preferred_blood_visible)
				note = "Кровь: " + ("вкл." if blood_enabled else "выкл.")
				note_time = 1.4
			elif result.is_empty() and requested==Fighter.IDLE:
				if event.physical_keycode in [KEY_F,KEY_C]:
					requested = Fighter.FINISH
				elif event.physical_keycode==KEY_Q:
					requested = Fighter.HEAVY
				elif event.physical_keycode==KEY_SPACE:
					requested = Fighter.DODGE
		return true
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		if event.pressed and result.is_empty() and requested==Fighter.IDLE:
			requested = Fighter.QUICK
		return true
	return false

func network_position() -> Vector3:
	return game.athlete.position

func network_yaw() -> float:
	return game.athlete.rotation.y

func publish_arena() -> void:
	if not active or arena_slot<0 or not is_instance_valid(opponent):
		return
	var p: Dictionary={"growth":game.growth,"hair":game.hairstyle,"outfit":game.outfit}
	var e: Dictionary=enemy_profile.duplicate()
	e.outfit=Cosmetics.npc_outfit(enemy_profile)
	var total: int=player.hits+enemy.hits
	var event: int=arena_event
	if total>arena_last_hits and event==0:
		event=2 if player.state==Fighter.DOWN or enemy.state==Fighter.DOWN else 1
	arena_last_hits=total
	arena_event=0
	var impact: Array=arena_last_impact.duplicate()
	arena_last_impact.clear()
	game.arena.publish(arena_slot,[ArenaWire.pack(game.athlete,-1,player,p),ArenaWire.pack(opponent,opponent_id,enemy,e)],event,impact)

func record_arena_impact(collision: Dictionary,is_finish: bool,heavy: bool,knockout: bool) -> void:
	var point: Vector3=Vector3(collision.get("point",Vector3.ZERO))
	var normal: Vector3=Vector3(collision.get("normal",Vector3.UP)).normalized()
	if normal.length_squared()<0.001:
		normal=Vector3.UP
	var strike_index: int=clampi(int(collision.get("index",0)),0,4)
	arena_last_impact=[point.x,point.y,point.z,normal.x,normal.y,normal.z,1 if is_finish else 0,1 if heavy else 0,1 if knockout else 0,strike_index]

func movement() -> Vector3:
	if game.pause_interface_active():
		return Vector3.ZERO
	var d := Vector3(float(Input.is_physical_key_pressed(KEY_D))-float(Input.is_physical_key_pressed(KEY_A)),0,float(Input.is_physical_key_pressed(KEY_S))-float(Input.is_physical_key_pressed(KEY_W)))
	return d.normalized().rotated(Vector3.UP,game.yard.rendered_yaw)

# The locomotion controller requests a velocity; inertia, impulses and the
# arena constraints determine the actual translation. Fallen bodies retain
# their fixed reference frame while their free joints continue to simulate.
func move_actor(actor: Node3D, other: Node3D, vector: Vector3, speed: float, dt: float) -> float:
	var old:=actor.position
	var fighter: Fighter=player if actor==game.athlete else enemy
	if fighter.state==Fighter.FINISH:
		return finish_move(actor,other,fighter,dt)
	if actor.has_meta("finish_origin"):
		actor.remove_meta("finish_origin")
	if fighter.state in [Fighter.DOWN,Fighter.GETUP,Fighter.KO]:
		actor.set_meta("boxing_root_velocity",Vector3.ZERO)
		return 0.0
	var velocity: Vector3=actor.get_meta("boxing_root_velocity",Vector3.ZERO)
	var desired:=vector.limit_length(1.0)*speed
	var acceleration:=15.0 if desired.length_squared()>0.01 else 21.0
	if fighter.state==Fighter.STAGGER:
		acceleration=5.0
	velocity=velocity.move_toward(desired,acceleration*dt)
	velocity=velocity.limit_length(3.75)
	var next:=old+velocity*dt
	var radius:=next-center
	radius.y=0.0
	next=center+radius.limit_length(RADIUS-0.18)
	if next.distance_to(other.position)<BODY_GAP and next.distance_to(other.position)<=old.distance_to(other.position):
		var separation:=old-other.position
		separation.y=0.0
		if separation.length_squared()>0.0001:
			var outward:=separation.normalized()
			next=old+velocity.slide(outward)*dt
			next=center+(next-center).limit_length(RADIUS-0.18)
		if next.distance_to(other.position)<BODY_GAP:
			next=old
	if not game.walk_blocked(next):
		actor.position=next
	actor.set_meta("boxing_root_velocity",(actor.position-old)/maxf(dt,0.0001))
	return old.distance_to(actor.position)/maxf(dt,0.0001)

# Root travel is restricted to this private arena and the short authored
# sequence. The ordinary upright collision gap is intentionally bypassed
# only for a valid ground action; obstacles still block root motion.
func finish_move(actor: Node3D,other: Node3D,fighter: Fighter,dt: float) -> float:
	var old: Vector3=actor.position
	if not actor.has_meta("finish_origin") or fighter.age<=0.0001:
		actor.set_meta("finish_origin",old)
		actor.set_meta("boxing_root_velocity",Vector3.ZERO)
	var start: Vector3=actor.get_meta("finish_origin")
	var hip: Vector3=other.to_global(Vector3(other.last_pose.get("hip",Vector3.ZERO)))
	var head: Vector3=other.to_global(Vector3(other.last_pose.get("head",Vector3(0,0.2,0.5))))
	var chest: Vector3=other.to_global(Vector3(other.last_pose.get("shoulder",Vector3(0,0.2,0.3))))
	var target: Vector3=hip.lerp(chest,0.30)
	target.y=center.y
	target=center+(target-center).limit_length(RADIUS-0.18)
	var progress: float=clampf((fighter.age+dt)/maxf(fighter.duration,0.001),0.0,1.0)
	var approach: float=smoothstep(0.0,0.27,progress)
	var retreat: float=smoothstep(0.84,1.0,progress)
	var desired: Vector3=start.lerp(target,approach*(1.0-retreat))
	# Bound root travel even when the action begins across the entire ring.
	var next: Vector3=old.move_toward(desired,7.0*dt)
	if not game.walk_blocked(next):
		actor.position=next
	var forward: Vector3=head-hip
	forward.y=0.0
	if forward.length_squared()>0.02:
		var yaw: float=atan2(-forward.x,-forward.z)
		actor.rotation.y=rotate_toward(actor.rotation.y,yaw,dt*11.0)
	return old.distance_to(actor.position)/maxf(dt,0.0001)

func face(actor: Node3D, other: Node3D, dt: float) -> void:
	var d := other.position-actor.position
	if d.length_squared()>0.0001:
		actor.rotation.y = lerp_angle(actor.rotation.y,atan2(-d.x,-d.z),minf(1.0,dt*15.0))

func ai_action(dt: float, _distance: float) -> Vector3:
	ai_wait = maxf(0.0,ai_wait-dt)
	return enemy_ai.step(dt,enemy,player,opponent.position,game.athlete.position,center,RADIUS-0.18,ground_distance(opponent,game.athlete),ai_wait<=0.0)

func ground_distance(from: Node3D,to: Node3D) -> float:
	var local: Vector3=to.last_pose.get("hip",Vector3.ZERO)
	var delta:=to.to_global(local)-from.global_position
	delta.y=0.0
	return delta.length()

func begin_ragdoll(fighter: Fighter,actor: Node3D,impulse: Vector3) -> void:
	var rag=actor.get_meta("combat_ragdoll") if actor.has_meta("combat_ragdoll") else null
	if rag==null:
		rag=Ragdoll.new()
		var muscles: Array=game.growth if actor==game.athlete else enemy_profile.growth
		rag.setup(actor,muscles)
		actor.set_meta("combat_ragdoll",rag)
	rag.rebase(actor)
	rag.release(impulse.rotated(Vector3.UP,-actor.global_rotation.y),fighter.ko_heavy)

func attack(attacker: Fighter, defender: Fighter, from: Node3D, to: Node3D, action: int, yours: bool, collision: Dictionary) -> void:
	if action==Fighter.IDLE or collision.is_empty():
		return
	var outcome := "miss"
	var attacking_rig=from.get_meta("combat_ragdoll") if from.has_meta("combat_ragdoll") else null
	if attacking_rig!=null and collision.has("center"):
		attacking_rig.resist_hand(from,int(collision.side),Vector3(collision.center),Vector3(collision.normal),Contact.fist(from.anatomical_model,int(collision.side)),collision)
	if action==Fighter.FINISH:
		outcome=defender.receive_finish(attacker.attack_damage(action),attacker.state==Fighter.FINISH)
		if outcome!="miss":
			attacker.hits+=1
			record_arena_impact(collision,true,false,outcome=="ko")
			finish_impact(attacker,to,yours,outcome=="ko",collision.point,Vector3(collision.get("normal",Vector3.UP)),int(collision.get("index",0)))
	else:
		var direction: Vector3 = -Vector3(collision.direction)
		# Glancing contacts transfer less visual momentum; damage is unchanged.
		var transfer:=clampf(float(collision.get("closing_speed",3.0))/3.0,0.65,1.25)
		var impulse_direction:=(-direction).lerp(-Vector3(collision.get("normal",direction)),0.35).normalized()
		if impulse_direction.length_squared()<0.001:
			impulse_direction=-direction
		outcome = defender.receive(attacker.attack_damage(action),action==Fighter.HEAVY,bool(collision.guard),true)
		if outcome in ["hit","block","down","ko"]:
			var rig=to.get_meta("combat_ragdoll") if to.has_meta("combat_ragdoll") else null
			if rig!=null:
				rig.rebase(to)
				rig.impact(impulse_direction.rotated(Vector3.UP,-to.global_rotation.y),attacker.attack_damage(action)*transfer,action==Fighter.HEAVY,outcome=="block",to.to_local(Vector3(collision.point)))
			if outcome in ["hit","block"]:
				var velocity: Vector3=to.get_meta("boxing_root_velocity",Vector3.ZERO)
				var kick:=clampf(attacker.attack_damage(action)/22.0,0.3,1.8)*(0.85 if action==Fighter.HEAVY else 0.38)*(0.30 if outcome=="block" else 1.0)
				to.set_meta("boxing_root_velocity",(velocity+Vector3(impulse_direction.x,0,impulse_direction.z)*kick*transfer).limit_length(2.0))
				CombatPose.react(to,float(attacker.side),action==Fighter.HEAVY,outcome=="block",CombatPose.reaction_zone(to,collision),float(collision.get("closing_speed",3.0)))
		if outcome in ["hit","ko","down"]:
			attacker.hits += 1
			attacker.clean_hits+=1
			var heavy := action==Fighter.HEAVY
			record_arena_impact(collision,false,heavy,outcome=="ko")
			var hit_point: Vector3=collision.point
			fight_audio.play("ko" if outcome=="ko" else ("heavy" if heavy else "quick"),hit_point,-3.0 if outcome=="ko" else (-5.0 if heavy else -9.0),3 if outcome=="ko" else 2)
			var impact_weight: float=clampf(attacker.attack_damage(action)/22.0,0.55,1.65)
			fight_camera.impact(1.0 if outcome=="ko" else (0.88 if outcome=="down" else clampf((0.63 if heavy else 0.22)*impact_weight,0.12,0.86)),-direction,yours)
			if is_instance_valid(effects):
				var blood_direction: Vector3=Vector3(collision.get("normal",-direction)).normalized()
				if blood_direction.length_squared()<0.001:
					blood_direction=-direction
				effects.hit(hit_point,blood_direction,heavy,outcome=="ko")
			if outcome in ["ko","down"]:
				defender.ko_source = to.last_pose.duplicate(true)
				defender.ko_side = float(attacker.side)
				defender.ko_heavy = heavy
				begin_ragdoll(defender,to,-direction)
		elif outcome=="block":
			fight_audio.play("guard",collision.point,-11.0,2)
			fight_camera.impact(0.12,-direction,yours)
	FaceDamage.apply_contact(to,collision,attacker.attack_damage(action),outcome)
	if to==game.athlete:
		game.face_damage=game.athlete.anatomical_model.face_damage.duplicate()
	elif game.npc_crowd.authority and opponent_id>=0 and opponent_id<game.npc_crowd.profiles.size():
		game.npc_crowd.profiles[opponent_id].face_damage=opponent.anatomical_model.face_damage.duplicate()
	# Swing foley already occurs just before contact, including misses.
	var labels := {"miss":"мимо","dodge":"уклонение","block":"блок","hit":"попадание","ko":"нокаут","down":"нокдаун","ground_hit":"добивание"}
	note = ("Ты: " if yours else Origins.display_name(enemy_profile,opponent_id)+": ")+str(labels[outcome])
	note_time = 0.85

func finish_contact_point(actor: Node3D) -> Vector3:
	var head: Vector3=actor.last_pose.get("head",Vector3(0,0.24,0))
	var shoulder: Vector3=actor.last_pose.get("shoulder",head)
	return actor.to_global(shoulder.lerp(head,0.72))

func finish_impact(attacker: Fighter,to: Node3D,yours: bool,knockout: bool,point: Vector3,spray_direction: Vector3,strike_index: int) -> void:
	var rag=to.get_meta("combat_ragdoll") if to.has_meta("combat_ragdoll") else null
	if rag!=null:
		rag.impact(Vector3.DOWN,attacker.attack_damage(Fighter.FINISH),true,false,to.to_local(point))
	fight_audio.play("ko" if knockout else "heavy",point,-5.0,3 if knockout else 2)
	fight_camera.impact(1.0 if knockout else 0.57,Vector3.DOWN,yours)
	if is_instance_valid(effects):
		effects.finish_burst(point,knockout,spray_direction,strike_index)

# Damage is resolved exclusively by the swept collision results.
# Each strike window is latched once; KO prevents further damage.
func resolve_contacts(attacker: Fighter,defender: Fighter,from: Node3D,to: Node3D,info: Dictionary,hits: Array,dt: float,yours: bool) -> void:
	if info.is_empty():
		return
	var action:=int(info.action)
	for collision in hits:
		var bit:=1<<int(collision.index)
		if (attacker.physical_hits&bit)!=0:
			continue
		attack(attacker,defender,from,to,action,yours,collision)
		attacker.physical_hits|=bit
		if action!=Fighter.FINISH:
			attacker.physical_resolved=true
			return
	var end:=Contact.active_window(action,float(info.contact),float(info.duration),dt).y
	if float(info.age)+dt>=end:
		if attacker.physical_hits==0:
			note=("Ты: " if yours else Origins.display_name(enemy_profile,opponent_id)+": ")+"мимо"
			note_time=0.85
		attacker.physical_resolved=true


func knockout_landing(fighter: Fighter, actor: Node3D) -> void:
	if fighter.state not in [Fighter.KO,Fighter.DOWN] or fighter.ko_landed:
		return
	var rag=actor.get_meta("combat_ragdoll") if actor.has_meta("combat_ragdoll") else null
	var elapsed: float=result_clock if fighter.state==Fighter.KO else fighter.age
	if rag!=null and rag.points.size()==15:
		if not rag.landed:
			return
	elif elapsed<Knockout.LANDING:
		return
	fighter.ko_landed = true
	var point := actor.to_global(Vector3(actor.last_pose.get("hip",Vector3.ZERO)))
	point.y=0.04
	fight_audio.play("fall",point,-4.0,3)
	if is_instance_valid(effects):
		effects.landing(point)
	fight_camera.impact(0.75,Vector3.DOWN,false)

func swing_audio(f: Fighter, actor: Node3D, dt: float) -> void:
	if f.state in [Fighter.QUICK,Fighter.HEAVY] and not f.emitted:
		var cue := maxf(0.0,f.contact-(0.13 if f.state==Fighter.HEAVY else 0.085))
		if f.age<=cue and f.age+dt>cue:
			fight_audio.play("swing",actor.position+Vector3(0,1.3,0),-12.0 if f.state==Fighter.HEAVY else -17.0,1,0.85 if f.state==Fighter.HEAVY else 1.18)
	elif f.state==Fighter.DODGE and f.age==0.0:
		fight_audio.play("dodge",actor.position+Vector3(0,0.8,0),-16.0,1)

func finish_round() -> void:
	if player.state!=Fighter.KO and enemy.state!=Fighter.KO:
		fight_audio.play("round",center+Vector3.UP,-13.0,2)
	var p := player.health/player.max_health
	var e := enemy.health/enemy.max_health
	if absf(p-e)<0.001:
		result = "НИЧЬЯ"
	elif p>e:
		result = "ПОБЕДА · "+("НОКАУТ" if enemy.state==Fighter.KO else "ПО ОЧКАМ")
	else:
		result = "ПОРАЖЕНИЕ · "+("НОКАУТ" if player.state==Fighter.KO else "ПО ОЧКАМ")
	player.guarding = false
	enemy.guarding = false
	if player.state not in [Fighter.KO,Fighter.DOWN,Fighter.GETUP]:
		player.state = Fighter.IDLE
	if enemy.state not in [Fighter.KO,Fighter.DOWN,Fighter.GETUP]:
		enemy.state = Fighter.IDLE
	note = "Чистые попадания: %d / %d · B — вернуться · Esc — меню" % [player.hits,enemy.hits]
	commit_result("draw" if absf(p-e)<0.001 else ("win" if p>e else "loss"),"ko" if player.state==Fighter.KO or enemy.state==Fighter.KO else "points")

func apply_workout_fatigue() -> void:
	if workload_applied:
		return
	workload_applied=true
	var added: Array=player.workout_fatigue()
	for i in range(6):
		game.fatigue[i]=clampf(float(game.fatigue[i])+float(added[i]),0.0,100.0)
	game.power_fatigue=clampf(game.power_fatigue+float(added[6]),0.0,100.0)

func commit_result(outcome: String, method: String) -> void:
	if match_recorded:
		return
	match_recorded=true
	arena_event=3
	var update: Dictionary=game.fight_league.record(match_mode,opponent_id,Origins.display_name(enemy_profile,opponent_id),outcome,method,player.hits,enemy.hits,ROUND_TIME-round_left,roster(),true)
	apply_workout_fatigue()
	if not update.is_empty():
		var gains: Array=[0.0,0.0,0.0]
		if method!="forfeit":
			gains=game.fight_league.learn_bout(opponent_id,player,enemy,ROUND_TIME-round_left)
		game.fight_league.attach_bout_details(player,enemy,gains)
		if float(gains[0])+float(gains[1])+float(gains[2])>0.0:
			note+=" · Опыт: +%.1f / +%.1f / +%.1f" % gains
	if not update.is_empty() and match_mode!="practice":
		note += " · %+d ELO" % int(update.delta)
		if not update.awards.is_empty():
			note += " · Награда: "+str(update.awards.back())
		var champion: bool=match_mode=="cup" and game.fight_league.tournament.status=="champion"
		var bout_number: int=game.fight_league.wins+game.fight_league.losses+game.fight_league.draws
		var event_id: String="official-bout:%d" % bout_number
		var cash: int=game.economy.award_bout(match_mode,outcome,method,int(update.delta),champion,event_id)
		if match_mode=="ranked" and outcome=="win" and method!="forfeit":
			cash+=game.economy.advance_contract("ranked",game.total_training)
		if cash>0:
			note += " · +%d ₽" % cash
		if champion:
			result="ЧЕМПИОН РАЙОНА"
	game.save_game()

func boxing_aim(from: Node3D,to: Node3D,body_target: bool=false) -> Vector3:
	# Aim at the near surface, not the centre of the opponent's mesh.
	var local_point:=Vector3(0,1.48,-0.12)
	var last: Dictionary=to.last_pose
	if not last.is_empty():
		if body_target:
			local_point=Vector3(last.hip).lerp(Vector3(last.shoulder),0.40)+Vector3(0,0.04,-0.08)
		else:
			local_point=Vector3(last.shoulder).lerp(Vector3(last.head),0.50)+Vector3(0,0,-0.10)
	return from.to_local(to.to_global(local_point))

func check_physical_support(fighter: Fighter,actor: Node3D) -> void:
	if fighter.state!=Fighter.STAGGER or fighter.balance>0.60:
		return
	var rag=actor.get_meta("combat_ragdoll") if actor.has_meta("combat_ragdoll") else null
	if rag==null or not rag.driven or not rag.lost_support():
		return
	fighter.ko_source=actor.last_pose.duplicate(true)
	fighter.knockdown(true)
	var direction: Vector3=rag.points[1]-rag.points[0]
	direction.y=0.0
	if direction.length_squared()<0.01:
		direction=Vector3.BACK
	begin_ragdoll(fighter,actor,direction.rotated(Vector3.UP,actor.global_rotation.y))
	note="Потеря равновесия · нокдаун"
	note_time=1.0

func step(dt: float) -> void:
	var remaining:=minf(dt,0.20)
	while remaining>0.000001 and active:
		var tick:=minf(remaining,1.0/60.0)
		step_frame(tick)
		remaining-=tick

func follow_contact_pair() -> void:
	var p=game.athlete.get_meta("combat_ragdoll") if game.athlete.has_meta("combat_ragdoll") else null
	var e=opponent.get_meta("combat_ragdoll") if opponent.has_meta("combat_ragdoll") else null
	if p!=null and p.has_active_contacts():
		p.follow_contacts(Contact.snapshot(opponent,enemy.guarding))
	if e!=null and e.has_active_contacts():
		e.follow_contacts(Contact.snapshot(game.athlete,player.guarding))

func separate_upright_bodies(dt: float) -> void:
	if not Contact.upright_for_separation(player.state) or not Contact.upright_for_separation(enemy.state):
		return
	if game.athlete.position.distance_to(opponent.position)>1.05:
		return
	var correction:=Contact.trunk_separation(Contact.snapshot(game.athlete,player.guarding),Contact.snapshot(opponent,enemy.guarding)).limit_length(dt*1.8)
	if correction.length_squared()<0.000001:
		return
	var a: Vector3=game.athlete.position
	var b: Vector3=opponent.position
	var next_a:=center+(a+correction*0.5-center).limit_length(RADIUS-0.18)
	var next_b:=center+(b-correction*0.5-center).limit_length(RADIUS-0.18)
	if not game.walk_blocked(next_a):
		game.athlete.position=next_a
	if not game.walk_blocked(next_b):
		opponent.position=next_b

func step_frame(dt: float) -> void:
	if not active:
		return
	if is_instance_valid(game.online_connection) and (not game.online_connection.ready_online or arena_slot<0 or game.arena.player_slot(game.arena.role())!=arena_slot):
		stop()
		return
	clock += dt
	var p_speed := 0.0
	var e_speed := 0.0
	var old_player: Dictionary={}
	var old_enemy: Dictionary={}
	var player_action: Dictionary={}
	var enemy_action: Dictionary={}
	var was_fighting:=result.is_empty()
	if result.is_empty():
		round_left = maxf(0.0,round_left-dt)
		note_time = maxf(0.0,note_time-dt)
		var d := movement()
		player.set_guard(not game.pause_interface_active() and Input.is_physical_key_pressed(KEY_SHIFT))
		if requested==Fighter.FINISH:
			# Buffer one press through the falling animation and punch recovery.
			# Never buffer against a standing or already knocked-out fighter.
			if enemy.state==Fighter.DOWN and not enemy.ground_used and player.state not in [Fighter.DOWN,Fighter.GETUP,Fighter.KO,Fighter.FINISH]:
				finish_pending=true
			else:
				note="Добивание доступно после нокдауна."
				note_time=1.2
			requested=Fighter.IDLE
		elif requested!=Fighter.IDLE:
			finish_pending=false
			if player.begin(requested) and requested==Fighter.DODGE:
				dodge_direction=d if d.length_squared()>0.01 else (game.athlete.position-opponent.position).normalized()
			requested=Fighter.IDLE
		if finish_pending:
			if enemy.state!=Fighter.DOWN or enemy.ground_used or player.state in [Fighter.DOWN,Fighter.GETUP,Fighter.KO]:
				finish_pending=false
			elif player.state==Fighter.IDLE and enemy.can_finish():
				player.set_guard(false)
				if player.begin(Fighter.FINISH):
					finish_pending=false
				else:
					finish_pending=false
					note="Недостаточно выносливости для серии."
					note_time=1.5
		var distance: float = game.athlete.position.distance_to(opponent.position)
		var enemy_move := ai_action(dt,distance)
		old_player=Contact.snapshot(game.athlete,player.guarding)
		old_enemy=Contact.snapshot(opponent,enemy.guarding)
		player_action=Contact.action_info(player)
		enemy_action=Contact.action_info(enemy)
		if player.state not in [Fighter.DOWN,Fighter.GETUP,Fighter.KO,Fighter.FINISH]:
			face(game.athlete,opponent,dt)
		if enemy.state not in [Fighter.DOWN,Fighter.GETUP,Fighter.KO,Fighter.FINISH]:
			face(opponent,game.athlete,dt)
		p_speed = move_actor(game.athlete,opponent,dodge_direction if player.state==Fighter.DODGE else d,2.25*player.movement_factor(),dt)
		e_speed = move_actor(opponent,game.athlete,enemy_move,2.05*enemy.movement_factor(),dt)
		separate_upright_bodies(dt)
		swing_audio(player,game.athlete,dt)
		swing_audio(enemy,opponent,dt)
		var hold_player: bool=enemy.state==Fighter.FINISH and player.state==Fighter.DOWN
		var hold_enemy: bool=player.state==Fighter.FINISH and enemy.state==Fighter.DOWN
		if not hold_player:
			player.tick(dt)
		if not hold_enemy:
			enemy.tick(dt)
	else:
		result_clock += dt
		if player.state in [Fighter.DOWN,Fighter.GETUP]:
			player.tick(dt)
		if enemy.state in [Fighter.DOWN,Fighter.GETUP]:
			enemy.tick(dt)
	# Sample both targets before drawing either athlete so render order does
	# not influence the opponent's visual strike.
	var player_aim:=boxing_aim(game.athlete,opponent,player.state==Fighter.HEAVY and CombatPose.heavy_style(player)==2)
	var enemy_aim:=boxing_aim(opponent,game.athlete,enemy.state==Fighter.HEAVY and CombatPose.heavy_style(enemy)==2)
	if player.state==Fighter.FINISH:
		player_aim=game.athlete.to_local(finish_contact_point(opponent))
	if enemy.state==Fighter.FINISH:
		enemy_aim=opponent.to_local(finish_contact_point(game.athlete))
	follow_contact_pair()
	CombatPose.pose(game.athlete,player,game.growth,clock,p_speed,dt,1.0,result_clock,player_aim)
	CombatPose.pose(opponent,enemy,enemy_profile.growth,clock+0.7,e_speed,dt,1.0,result_clock,enemy_aim)
	if was_fighting:
		var current_player:=Contact.snapshot(game.athlete,player.guarding)
		var current_enemy:=Contact.snapshot(opponent,enemy.guarding)
		var p_hits:=Contact.contacts(player_action,old_player,current_player,old_enemy,current_enemy,dt)
		var e_hits:=Contact.contacts(enemy_action,old_enemy,current_enemy,old_player,current_player,dt)
		# Order genuinely different collision times; preserve close trades.
		if not p_hits.is_empty() and not e_hits.is_empty() and float(e_hits[0].t)+0.08<float(p_hits[0].t):
			resolve_contacts(enemy,player,opponent,game.athlete,enemy_action,e_hits,dt,false)
			if player.state not in [Fighter.STAGGER,Fighter.DOWN,Fighter.KO]:
				resolve_contacts(player,enemy,game.athlete,opponent,player_action,p_hits,dt,true)
		else:
			resolve_contacts(player,enemy,game.athlete,opponent,player_action,p_hits,dt,true)
			if p_hits.is_empty() or e_hits.is_empty() or absf(float(p_hits[0].t)-float(e_hits[0].t))<=0.08 or enemy.state not in [Fighter.STAGGER,Fighter.DOWN,Fighter.KO]:
				resolve_contacts(enemy,player,opponent,game.athlete,enemy_action,e_hits,dt,false)
		if (player.state==Fighter.KO or enemy.state==Fighter.KO or round_left<=0.0) and player.state!=Fighter.FINISH and enemy.state!=Fighter.FINISH:
			finish_round()
	if result.is_empty():
		check_physical_support(player,game.athlete)
		check_physical_support(enemy,opponent)
	if fight_audio.muted!=game.courtyard_audio.muted:
		fight_audio.set_muted(game.courtyard_audio.muted)
	fight_audio.movement(0,game.athlete.position,p_speed,player.stamina/player.max_stamina,dt,player.state!=Fighter.KO)
	fight_audio.movement(1,opponent.position,e_speed,enemy.stamina/enemy.max_stamina,dt,enemy.state!=Fighter.KO)
	knockout_landing(player,game.athlete)
	knockout_landing(enemy,opponent)
	if is_instance_valid(effects):
		effects.step(dt)
	var knockout := player.state==Fighter.KO or enemy.state==Fighter.KO
	var downed_player:=player.state in [Fighter.KO,Fighter.DOWN]
	var downed_enemy:=enemy.state in [Fighter.KO,Fighter.DOWN]
	var down_actor: Node3D=game.athlete if downed_player else opponent
	var down: Vector3=down_actor.to_global(Vector3(down_actor.last_pose.get("hip",Vector3.ZERO)))
	var down_time:=result_clock if knockout else player.age if downed_player else enemy.age
	fight_camera.update_view(game.athlete.position,opponent.position,down,downed_player or downed_enemy,down_time,dt)
	var hint:=note if note_time>0.0 or not result.is_empty() else "Держи дистанцию · восстанавливай выносливость"
	if result.is_empty() and (player.state==Fighter.FINISH or enemy.state==Fighter.FINISH):
		var variant: int=player.finish_variant if player.state==Fighter.FINISH else enemy.finish_variant
		hint="%s · %d / %d" % [Fighter.FinishStyles.title(variant),enemy.ground_hits if player.state==Fighter.FINISH else player.ground_hits,Fighter.FINISH_CUES.size()]
	elif result.is_empty() and finish_pending:
		hint="Добивание готовится · дождись окончания падения"
	elif result.is_empty() and enemy.can_finish():
		hint="НОКДАУН · C / F — добивание (автосближение)"
	elif result.is_empty() and player.state in [Fighter.DOWN,Fighter.GETUP]:
		hint="НОКДАУН · восстановление %.1f с" % maxf(0.0,player.duration-player.age)
	hud.render(player,enemy,Origins.display_name(enemy_profile,opponent_id),hint,result,round_left,enemy_ai.name_of_style())
