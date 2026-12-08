extends SceneTree

# Native visual review of all 30 procedural ground-sequence variants.
# The same Fighter, CombatAnimation, Knockout and Athlete code used in-game
# drives the real skinned character. No gameplay values or saves are changed.
const Athlete = preload("res://athlete.gd")
const Fighter = preload("res://combat_fighter.gd")
const Pose = preload("res://combat_animation.gd")
const Knockout = preload("res://combat_knockout.gd")

const FRAME_COUNT := 58
const SUBSTEPS := 4
const STEP := 1.0 / 60.0
const MUSCLES: Array = [0.72, 0.72, 0.72, 0.72, 0.72, 0.72]
const START_POSITION := Vector3(0.0, 0.0, -1.28)
const TARGET_POSITION := Vector3(0.0, 0.0, 0.295)
const RESET_META: Array[String] = [
	"combat_ragdoll", "boxing_getup_source", "boxing_age", "boxing_origin",
	"boxing_direction", "boxing_phase", "boxing_speed", "combat_pose_state",
	"combat_pose_from", "combat_pose_time", "boxing_step_active",
	"boxing_anchors", "boxing_guard_weight", "boxing_reaction",
	"boxing_blocked", "boxing_mocap", "boxing_last_feet"
]

var output_dir := ""
var attacker
var defender
var title_label: Label

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Finisher visual review needs a display; run under xvfb-run.")
		quit(1)
		return

	output_dir = ProjectSettings.globalize_path("user://finisher-review")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			output_dir = arg.trim_prefix("--output=")

	if DirAccess.make_dir_recursive_absolute(output_dir) != OK:
		push_error("Cannot create finisher review directory: " + output_dir)
		quit(1)
		return

	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.min_size = Vector2i.ZERO
	root.size = Vector2i(512, 512)

	var stage := Node3D.new()
	root.add_child(stage)

	var world := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#1b2229")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#d9e1e8")
	environment.ambient_light_energy = 0.72
	world.environment = environment
	stage.add_child(world)

	var sun := DirectionalLight3D.new()
	stage.add_child(sun)
	sun.rotation_degrees = Vector3(-38.0, -34.0, 0.0)
	sun.light_energy = 1.28
	sun.shadow_enabled = true

	var floor_node := MeshInstance3D.new()
	var floor_mesh := BoxMesh.new()
	floor_mesh.size = Vector3(8.0, 0.10, 8.0)
	floor_node.mesh = floor_mesh
	floor_node.position.y = -0.05
	var floor_material := StandardMaterial3D.new()
	floor_material.albedo_color = Color("#343d44")
	floor_material.roughness = 0.94
	floor_node.material_override = floor_material
	stage.add_child(floor_node)

	# The defender is held in the same landed knockout pose used by combat.
	defender = Athlete.new()
	defender.position = Vector3.ZERO
	defender.rotation.y = 0.0
	stage.add_child(defender)
	if not defender.anatomical_model.loaded:
		push_error("Finisher review defender model did not load")
		quit(1)
		return
	defender.walk(0.0, 0.0, MUSCLES)
	var downed := Fighter.new()
	downed.configure({})
	downed.state = Fighter.KO
	downed.ko_heavy = true
	downed.ko_side = 1.0
	downed.ko_source = defender.last_pose.duplicate(true)
	Knockout.pose(defender, downed, MUSCLES, Knockout.DURATION)

	attacker = Athlete.new()
	stage.add_child(attacker)
	if not attacker.anatomical_model.loaded:
		push_error("Finisher review attacker model did not load")
		quit(1)
		return

	var camera := Camera3D.new()
	stage.add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 3.05
	camera.position = Vector3(2.75, 1.70, 3.0)
	camera.look_at(Vector3(0.0, 0.43, 0.22))
	camera.current = true

	title_label = Label.new()
	title_label.position = Vector2(18.0, 16.0)
	title_label.size = Vector2(476.0, 38.0)
	title_label.add_theme_font_size_override("font_size", 22)
	title_label.add_theme_color_override("font_color", Color("#f4f6f8"))
	title_label.add_theme_color_override("font_outline_color", Color("#10151a"))
	title_label.add_theme_constant_override("outline_size", 4)
	root.add_child(title_label)

	var clips: Array = []
	for variant in range(Fighter.FinishStyles.COUNT):
		var title := Fighter.FinishStyles.title(variant)
		title_label.text = "%02d / %02d   %s" % [variant + 1, Fighter.FinishStyles.COUNT, title]
		var frame_dir := output_dir.path_join("frames").path_join("%02d" % (variant + 1))
		if DirAccess.make_dir_recursive_absolute(frame_dir) != OK:
			push_error("Cannot create frame directory: " + frame_dir)
			quit(1)
			return
		if not await render_variant(variant, frame_dir):
			quit(1)
			return
		clips.append({
			"id": variant + 1,
			"title": title,
			"gif": "gifs/finisher_%02d.gif" % (variant + 1)
		})
		print("Rendered finisher %02d/%02d: %s" % [variant + 1, Fighter.FinishStyles.COUNT, title])

	var manifest := {"count": clips.size(), "clips": clips}
	var manifest_file := FileAccess.open(output_dir.path_join("manifest.json"), FileAccess.WRITE)
	if manifest_file == null:
		push_error("Cannot write finisher manifest")
		quit(1)
		return
	manifest_file.store_string(JSON.stringify(manifest, "\t"))
	manifest_file.close()

	print("Finisher visual review complete: %d clips" % clips.size())
	quit(0)

func reset_attacker() -> void:
	for key in RESET_META:
		if attacker.has_meta(key):
			attacker.remove_meta(key)
	attacker.motion_mode = -1
	attacker.position = START_POSITION
	attacker.rotation = Vector3(0.0, PI, 0.0)
	attacker.walk(0.0, 0.0, MUSCLES)

func finisher_aim() -> Vector3:
	var shoulder: Vector3=Vector3(defender.last_pose.get("shoulder",Vector3(0,0.2,0.3)))
	var head: Vector3=Vector3(defender.last_pose.get("head",Vector3(0,0.24,0.5)))
	return attacker.to_local(defender.to_global(shoulder.lerp(head,0.72)))

func render_variant(variant: int, frame_dir: String) -> bool:
	reset_attacker()
	var fighter := Fighter.new()
	fighter.configure({})
	if not fighter.begin(Fighter.FINISH):
		push_error("Could not start finisher variant %d" % variant)
		return false
	# Override only the visual variant so the preview covers every exact ID.
	fighter.finish_variant = variant

	fighter.age = 0.0
	Pose.pose(attacker, fighter, MUSCLES, 0.0, 0.0, STEP, 1.0, 0.0, finisher_aim())
	if not pose_is_finite():
		push_error("Non-finite initial pose in finisher variant %d" % variant)
		return false
	if not await capture(frame_dir.path_join("000.png")):
		return false

	for frame in range(1, FRAME_COUNT):
		for substep in range(SUBSTEPS):
			var sample := (float(frame - 1) + float(substep + 1) / float(SUBSTEPS)) / float(FRAME_COUNT - 1)
			fighter.age = fighter.duration * sample

			# Mirror the game's bounded approach and retreat root motion.
			var progress := clampf(sample, 0.0, 1.0)
			var approach := smoothstep(0.0, 0.27, progress)
			var retreat := smoothstep(0.84, 1.0, progress)
			var desired := START_POSITION.lerp(TARGET_POSITION, approach * (1.0 - retreat))
			var old_position: Vector3 = attacker.position
			attacker.position = old_position.move_toward(desired, 7.0 * STEP)
			var movement := old_position.distance_to(attacker.position) / STEP

			Pose.pose(attacker, fighter, MUSCLES, fighter.age, movement, STEP, 1.0, 0.0, finisher_aim())
			if not pose_is_finite():
				push_error("Non-finite pose in finisher variant %d at frame %d" % [variant, frame])
				return false
			if sample>0.34 and sample<0.84 and not pose_is_anatomically_plausible():
				push_error("Arm IK out of range in finisher variant %d at frame %d" % [variant, frame])
				return false

		if not await capture(frame_dir.path_join("%03d.png" % frame)):
			return false

	return true

func pose_is_finite() -> bool:
	var pose: Dictionary = attacker.last_pose
	if pose.is_empty():
		return false
	var values: Array = [pose.get("hip", Vector3(INF, INF, INF)),
		pose.get("shoulder", Vector3(INF, INF, INF)),
		pose.get("head", Vector3(INF, INF, INF))]
	for key in ["knees", "ankles", "hands"]:
		values.append_array(pose.get(key, []))
	for value in values:
		if not (value is Vector3) or not value.is_finite():
			return false
	return true

func pose_is_anatomically_plausible() -> bool:
	var model=attacker.anatomical_model
	if not is_instance_valid(model) or not model.loaded:
		return false
	for error in model.last_target_errors:
		if float(error)>0.035:
			return false
	var bends: Vector4=model.joint_bends
	return bends.x>0.025 and bends.y>0.025 and bends.x<0.94 and bends.y<0.94

func capture(path: String) -> bool:
	await process_frame
	await RenderingServer.frame_post_draw
	var image: Image = root.get_texture().get_image()
	if image == null or image.is_empty():
		push_error("Empty finisher preview frame: " + path)
		return false
	if image.save_png(path) != OK:
		push_error("Cannot save finisher preview frame: " + path)
		return false
	return true
