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
			check(g.combat.network_position().is_equal_approx(old),"network position anchored")
			for i in range(120):
				g.combat.step(1.0/60.0)
			check(g.combat.opponent.position.distance_to(g.athlete.position)>=0.70,"fighters do not overlap")
			g.athlete.position = g.combat.center+Vector3(-0.5,0,0)
			g.combat.opponent.position = g.combat.center+Vector3(0.5,0,0)
			g.athlete.rotation.y = -PI*0.5
			g.combat.opponent.rotation.y = PI*0.5
			g.combat.enemy.state = Fighter.IDLE
			g.combat.enemy.guarding = false
			g.combat.enemy.health = 1.0
			g.combat.attack(g.combat.player,g.combat.enemy,g.athlete,g.combat.opponent,Fighter.HEAVY,true)
			check(g.combat.effects.droplets.size()>0,"KO contact creates bounded cosmetic droplets")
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
			check(g.combat.opponent.last_pose.head.y<0.35,"KO ends on the ground")
			check(g.combat.effects.droplets.size()<=56 and g.combat.effects.marks.size()<=24,"FX limits")
			g.combat.stop()
			check(not is_instance_valid(g.combat.effects),"FX detached on exit")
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
