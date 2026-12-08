extends SceneTree
const Game = preload("res://game.gd")
const Slots = preload("res://save_slots.gd")
const Fighter = preload("res://combat_fighter.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)

func _run() -> void:
	var dir := "user://combat_test_%d" % OS.get_process_id()
	var store := Slots.new(dir,dir.path_join("legacy.json"))
	var g := Game.new()
	g.slot_index = 0
	g.save_store = store
	g.save_game()
	root.add_child(g)
	for i in range(4):
		await process_frame
	check(g.session_ready,"game must start")
	if g.session_ready:
		var old := g.athlete.position
		var strength := g.strength.duplicate()
		var old_fatigue := g.fatigue.duplicate()
		g.set_physics_process(false)
		g.set_process(false)
		g.mounted = true
		check(not g.combat.can_start(),"no combat on station")
		g.mounted = false
		check(g.combat.can_start(),"combat must be available")
		var started: bool = g.combat.start()
		check(started,"clear arena must exist")
		if started:
			check(g.combat.active and not g.hud_root.visible and g.combat.hud.visible,"combat HUD isolation")
			var launch_speed: float=g.combat.move_actor(g.athlete,g.combat.opponent,Vector3.BACK,2.25,1.0/60.0)
			check(launch_speed>0.0 and launch_speed<1.0,"Root accelerates rather than snapping to full speed")
			g.athlete.set_meta("boxing_root_velocity",Vector3.ZERO)
			check(g.athlete.get_meta("combat_ragdoll").driven and g.combat.opponent.get_meta("combat_ragdoll").driven,"Both fighters start with active physical bodies")
			check(g.combat.network_position().is_equal_approx(g.athlete.position),"arena position shared")
			check(g.arena.occupied()==1 and g.arena.npc_slot(g.combat.opponent_id)>=0,"arena lease reserved")
			check(g.combat.enemy_ai.personality_id>=0 and g.combat.enemy_ai.personality_id<30,"NPC individual style selected from roster")
			check(g.combat.hud.enemy_style.text.contains(g.combat.enemy_ai.name_of_style().to_upper()),"style shown in HUD")
			check(g.yard.combat_camera_active and g.combat.fight_camera.active,"camera owns match view")
			check(g.combat.fight_audio.samples.size()==10 and g.combat.fight_audio.pool.size()==12,"cached sound bank and bounded pool")
			for kind in g.combat.fight_audio.samples:
				var variants: Array = g.combat.fight_audio.samples[kind]
				check(variants.size()>=3,"multiple samples per kind")
				check(variants[0].data!=variants[1].data,"distinct samples")
				for sample in variants:
					check(sample.mix_rate==32000 and sample.data.size()>3000,"valid PCM sample")
					check(sample.data.decode_s16(0)==0 and sample.data.decode_s16(sample.data.size()-2)==0,"click-free endpoints")
			var vp := g.yard.camera.get_viewport().get_visible_rect()
			for actor in [g.athlete,g.combat.opponent]:
				var body_point: Vector3 = actor.position+Vector3.UP*0.9
				check(not g.yard.camera.is_position_behind(body_point) and vp.has_point(g.yard.camera.unproject_position(body_point)),"both fighters initially in frame")
			check(g.combat.fight_camera.cycle()=="Свободная","free camera")
			g.combat.fight_camera.reset()
			g.combat.fight_camera.set_shake(false)
			g.combat.fight_camera.impact(1.0,Vector3.RIGHT,true)
			check(g.combat.fight_camera.shake==0.0,"camera shake toggle")
			g.combat.fight_camera.set_shake(true)
			g.combat.fight_audio.set_muted(true)
			var before: int = int(g.combat.fight_audio.events.get("heavy",0))
			g.combat.fight_audio.play("heavy",g.athlete.position)
			check(int(g.combat.fight_audio.events.get("heavy",0))==before,"mute suppresses sound")
			g.combat.fight_audio.set_muted(false)
			for i in range(120):
				g.combat.step(1.0/60.0)
			check(g.combat.opponent.position.distance_to(g.athlete.position)>=0.70,"fighters do not overlap")
			g.athlete.position = g.combat.center+Vector3(-0.5,0,0)
			g.combat.opponent.position = g.combat.center+Vector3(0.5,0,0)
			g.athlete.rotation.y = -PI*0.5
			g.combat.opponent.rotation.y = PI*0.5
			g.combat.enemy.state = Fighter.IDLE
			g.combat.enemy.guarding = false
			g.combat.enemy.health = 73.0
			var active_rig=g.combat.opponent.get_meta("combat_ragdoll")
			g.combat.attack(g.combat.player,g.combat.enemy,g.athlete,g.combat.opponent,Fighter.HEAVY,true)
			check(g.combat.enemy.state==Fighter.DOWN,"Heavy hit triggers physical knockdown")
			var rag=g.combat.opponent.get_meta("combat_ragdoll",null)
			check(rag==active_rig and rag.points.size()==15 and not rag.driven,"Active rig becomes a free ragdoll")
			g.combat.ai_wait=100.0
			for i in range(100):
				g.combat.step(1.0/60.0)
			check(g.combat.enemy.can_finish() and rag.landed,"Ragdoll lands and opens follow-up window")
			for point in rag.points:
				check(Vector3(point).is_finite() and Vector3(point).y>=0.025,"Ragdoll stays above floor")
			check(g.combat.opponent.last_pose.head.y<0.45,"Knockdown collapses")
			# Play the actual F sequence, including approach, cosmetic contacts,
			# single damage event and recovery. Position the player within the
			# pre-existing follow-up range using the actual fallen hip.
			var grounded: Vector3=g.combat.opponent.to_global(Vector3(g.combat.opponent.last_pose.hip))
			var start: Vector3=grounded+Vector3(-0.65,0,0)
			start.y=g.combat.center.y
			g.athlete.position=start
			g.combat.player.configure({})
			g.combat.enemy.health=10.0
			g.combat.requested=Fighter.FINISH
			var contact_count: int=int(g.combat.fight_audio.events.get("heavy",0))
			var hit_count: int=g.combat.player.hits
			var lowest: float=INF
			var blood_seen: bool=false
			for i in range(210):
				g.combat.step(1.0/60.0)
				lowest=minf(lowest,float(g.athlete.last_pose.hip.y))
				for droplet in g.combat.effects.droplets:
					blood_seen=blood_seen or bool(droplet.blood)
				if not g.combat.result.is_empty():
					break
			check(g.combat.enemy.state==Fighter.KO,"F sequence resolves downed opponent")
			check(g.combat.player.hits==hit_count+1,"Finisher damage emitted exactly once")
			check(int(g.combat.fight_audio.events.get("heavy",0))>=contact_count+2,"Two additional cosmetic contacts")
			check(lowest<0.65 and blood_seen,"Mount and blood burst rendered")
			check(g.combat.player.state==Fighter.IDLE,"Sequence recovers before round result")
			# Reset the fixture for the existing standing KO regression.
			g.combat.player.configure({})
			g.combat.opponent.remove_meta("combat_ragdoll")
			g.combat.enemy.configure({})
			g.combat.result=""
			g.combat.result_clock=0.0
			g.combat.fight_audio.reset_round()
			g.combat.opponent.walk(0.0,0.0,g.combat.enemy_profile.growth)
			g.combat.opponent.position = g.combat.center+Vector3(0.5,0,0)
			g.athlete.position = g.combat.center+Vector3(-0.5,0,0)
			g.combat.enemy.health = 1.0
			g.combat.attack(g.combat.player,g.combat.enemy,g.athlete,g.combat.opponent,Fighter.HEAVY,true)
			check(g.combat.effects.droplets.size()>0,"KO contact creates bounded cosmetic droplets")
			check(int(g.combat.fight_audio.events.get("ko",0))==1,"KO sound emitted at contact")
			check(g.combat.fight_camera.shake>0.0,"KO camera impulse")
			g.combat.effects.set_blood(false)
			check(g.combat.effects.droplets.is_empty() and g.combat.effects.marks.is_empty(),"blood off clears active effects")
			g.combat.effects.hit(g.combat.opponent.position+Vector3.UP,Vector3.RIGHT,true,true)
			check(g.combat.effects.droplets.is_empty(),"blood off suppresses new drops")
			g.combat.effects.set_blood(true)
			g.combat.effects.hit(g.combat.opponent.position+Vector3.UP,Vector3.RIGHT,true,true)
			check(g.combat.effects.droplets.size()>0,"blood on restores new effects")
			check(not g.combat.enemy.ko_source.is_empty(),"KO captures the exact contact pose")
			g.combat.step(1.0/60.0)
			check(not g.combat.result.is_empty(),"KO ends fight")
			for i in range(100):
				g.combat.step(1.0/60.0)
			check(g.combat.enemy.ko_landed,"ground contact fires once")
			check(int(g.combat.fight_audio.events.get("fall",0))==1,"single landing sound")
			check(g.yard.camera.position.is_finite() and g.yard.camera.fov>=44.0 and g.yard.camera.fov<=72.0,"finite bounded camera")
			check(g.combat.opponent.last_pose.head.y<0.35,"KO ends on the ground")
			check(g.combat.effects.droplets.size()<=56 and g.combat.effects.marks.size()<=24,"FX limits")
			g.combat.stop()
			check(not is_instance_valid(g.combat.effects),"FX detached on exit")
			check(not g.yard.combat_camera_active and not g.combat.fight_camera.active,"ordinary camera restored")
			check(not g.combat.active and g.hud_root.visible and not g.combat.hud.visible,"exit restores UI")
			check(g.athlete.position.is_equal_approx(old),"exit restores position")
			check(g.strength==strength and g.fatigue==old_fatigue,"practice leaves workout stats unchanged")
			check(g.npc_crowd.visible,"NPC visibility restored")
			check(g.combat.start(),"second sparring starts")
			if g.combat.active:
				g.combat.stop()
		g.queue_free()
		await process_frame
	store.delete_slot(0)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(dir))
	print("Combat integration tests: ",failures," failures")
	quit(0 if failures==0 else 1)
