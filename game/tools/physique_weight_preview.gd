extends SceneTree
# Render-only comparison harness. It does not change gameplay, saves or the
# multiplayer protocol. All cells use the actual in-game MakeHuman body mesh.
# Weight is still measured by the six progression stats; the 16 visual channels
# below independently shape superficial muscle groups for a fair silhouette review.
const Athlete = preload("res://athlete.gd")
const Balance = preload("res://training_balance.gd")
const CELL := Vector2i(420, 720)
const WEIGHTS := [50.0, 75.0, 100.0, 115.0, 130.0]
const LEVELS := [0.0, 0.5, 1.0, 1.3, 1.6]
const GROUP_SCALES := [0.20, 0.58, 1.0, 1.14, 1.28]
const PREVIEW_MUSCLE_SCALE := 1.55
const VIEW_NAMES := ["СПЕРЕДИ", "СБОКУ", "СЗАДИ"]
const VIEW_SLUGS := ["front", "side", "back"]
# Channel order is AnatomicalPhysique.NAMES: chest, lats, traps, abs,
# obliques, glutes, quads, hamstrings, calves, delts L/R, biceps L/R,
# triceps L/R and forearms. Values are visual growth, not kilograms.
const MAIN_PROFILE_GROUPS := [
	1.12, 1.30, 1.18, 0.72, 0.82, 0.95, 1.08, 1.04,
	1.02, 1.28, 1.28, 1.22, 1.22, 1.20, 1.20, 1.12
]
# Four 100 kg physiques use identical mass and growth stats. Only the
# independent muscle distribution and fat percentage change.
const PROFILES := [
	{"name": "АТЛЕТ", "fat": 12.0, "groups": [
		1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0,
		1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0
	]},
	{"name": "БОДИБИЛДЕР V", "fat": 9.0, "groups": [
		1.12, 1.30, 1.18, 0.72, 0.82, 0.95, 1.08, 1.04,
		1.02, 1.28, 1.28, 1.22, 1.22, 1.20, 1.20, 1.12
	]},
	{"name": "СИЛОВИК", "fat": 20.0, "groups": [
		1.12, 1.16, 1.25, 1.05, 1.08, 1.24, 1.24, 1.22,
		1.16, 1.10, 1.10, 1.10, 1.10, 1.10, 1.10, 1.12
	]},
	{"name": "ГРУДЬ + РУКИ", "fat": 10.0, "groups": [
		1.50, 0.90, 1.05, 0.90, 0.92, 0.98, 1.00, 0.98,
		0.98, 1.35, 1.35, 1.45, 1.45, 1.40, 1.40, 1.25
	]}
]
var actor: Athlete
var camera: Camera3D
var header_label: Label
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)

func _growth_level(value: float) -> Array:
	return [value, value, value, value, value, value]

func _scaled_groups(source: Array, factor: float) -> Array:
	var result: Array = []
	for value in source:
		result.append(clampf(float(value) * factor, 0.0, Balance.MAX_GROWTH))
	return result

func _apply_sculpt_preview() -> void:
	for material_value in actor.anatomical_model.material_slots:
		if material_value is ShaderMaterial:
			material_value.set_shader_parameter("muscle_scale", PREVIEW_MUSCLE_SCALE)
			material_value.set_shader_parameter("clay_preview", true)
			material_value.set_shader_parameter("veins_enabled", false)

func _set_growth(growth: Array, fat: float, groups: Array) -> void:
	actor.walk(0.0, 0.0, growth)
	var appearance: Dictionary = {"tone": 3, "fat": fat, "groups": groups.duplicate()}
	actor.anatomical_model.set_physique(appearance, growth)
	actor.anatomical_model.set_physiology([0.0, 0.0, 0.0, 0.0, 0.0, 0.0], 0.0)
	actor.anatomical_model.set_visual_pump(0.0)
	actor.anatomical_model.refresh_muscle_uniforms(true)
	await process_frame

func _set_view(index: int) -> void:
	match index:
		0:
			camera.position = Vector3(0.0, 1.02, -4.4)
		1:
			camera.position = Vector3(4.4, 1.02, -0.08)
		_:
			camera.position = Vector3(0.0, 1.02, 4.4)
	camera.look_at(Vector3(0.0, 0.91, 0.0))

func _capture(label_text: String) -> Image:
	header_label.text = label_text
	for frame_index in range(4):
		await process_frame
	await RenderingServer.frame_post_draw
	var frame: Image = root.get_texture().get_image()
	_check(frame != null and not frame.is_empty(), "Empty render: " + label_text)
	# Forward+ captures may be RGBA16F while the contact sheet is RGBA8.
	# Convert before blitting; Image.blit_rect requires identical formats.
	if frame != null and not frame.is_empty():
		frame.convert(Image.FORMAT_RGBA8)
	return frame

func _new_sheet(columns: int) -> Image:
	var sheet := Image.create(CELL.x * columns, CELL.y, false, Image.FORMAT_RGBA8)
	sheet.fill(Color("#252a31"))
	return sheet

func _place(sheet: Image, frame: Image, column: int) -> void:
	if frame == null or frame.is_empty():
		return
	sheet.blit_rect(frame, Rect2i(Vector2i.ZERO, CELL), Vector2i(column * CELL.x, 0))

func _save_sheet(sheet: Image, filename: String) -> void:
	var result := sheet.save_png("ultimate-preview/" + filename)
	_check(result == OK, "Could not save " + filename)

func _render_weight_sheets() -> void:
	for view in range(3):
		_set_view(view)
		var sheet := _new_sheet(WEIGHTS.size())
		for i in range(WEIGHTS.size()):
			var growth := _growth_level(float(LEVELS[i]))
			var mass := Balance.body_mass(growth)
			var groups := _scaled_groups(MAIN_PROFILE_GROUPS, float(GROUP_SCALES[i]))
			_check(absf(mass - float(WEIGHTS[i])) < 0.01, "Weight mapping mismatch at " + str(WEIGHTS[i]))
			_check(groups.size() == 16, "V-bodybuilder profile must drive all 16 muscle groups")
			await _set_growth(growth, 9.0, groups)
			var frame := await _capture("%d КГ · БОДИБИЛДЕР V · %s" % [int(WEIGHTS[i]), VIEW_NAMES[view]])
			_place(sheet, frame, i)
		_save_sheet(sheet, "physique_weights_" + VIEW_SLUGS[view] + ".png")

func _render_relief_comparison() -> void:
	_set_view(0)
	var growth := _growth_level(1.0)
	await _set_growth(growth, 9.0, MAIN_PROFILE_GROUPS)
	var sheet := _new_sheet(2)
	var scales: Array = [1.0, PREVIEW_MUSCLE_SCALE]
	for i in range(scales.size()):
		for material_value in actor.anatomical_model.material_slots:
			if material_value is ShaderMaterial:
				material_value.set_shader_parameter("muscle_scale", float(scales[i]))
		var label := "100 КГ · БОДИБИЛДЕР V · x%.2f" % float(scales[i])
		var frame := await _capture(label)
		_place(sheet, frame, i)
	_save_sheet(sheet, "physique_relief_compare.png")

func _render_profile_sheets() -> void:
	for view in range(3):
		_set_view(view)
		var sheet := _new_sheet(PROFILES.size())
		for i in range(PROFILES.size()):
			var profile: Dictionary = PROFILES[i]
			var growth := _growth_level(1.0)
			var groups: Array = profile["groups"]
			var mass := Balance.body_mass(growth)
			var fat := float(profile["fat"])
			_check(absf(mass - 100.0) < 0.02, "100 kg archetype mapping mismatch: " + str(profile["name"]))
			_check(groups.size() == 16, "Sixteen-channel profile mismatch: " + str(profile["name"]))
			await _set_growth(growth, fat, groups)
			var frame := await _capture("100 КГ · " + str(profile["name"]) + " · ЖИР " + str(int(fat)) + "% · " + VIEW_NAMES[view])
			_place(sheet, frame, i)
		_save_sheet(sheet, "physique_profiles_" + VIEW_SLUGS[view] + ".png")

func _run() -> void:
	if RenderingServer.get_current_rendering_method() != "forward_plus":
		push_error("Physique preview requires the Forward+ renderer")
		quit(1)
		return
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.min_size = Vector2i.ZERO
	root.size = CELL

	var stage := Node3D.new()
	root.add_child(stage)
	var world := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#252a31")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#dce4ef")
	environment.ambient_light_energy = 0.30
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	world.environment = environment
	stage.add_child(world)

	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-34.0, -36.0, 0.0)
	key.light_energy = 1.18
	key.light_color = Color("#fff0df")
	key.shadow_enabled = true
	stage.add_child(key)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-22.0, 142.0, 0.0)
	rim.light_energy = 0.52
	rim.light_color = Color("#c4dcff")
	stage.add_child(rim)

	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 2.20
	stage.add_child(camera)
	camera.current = true

	var overlay := CanvasLayer.new()
	root.add_child(overlay)
	var header := ColorRect.new()
	header.color = Color(0.035, 0.045, 0.06, 0.82)
	header.position = Vector2.ZERO
	header.size = Vector2(CELL.x, 58.0)
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(header)
	header_label = Label.new()
	header_label.position = Vector2(8.0, 7.0)
	header_label.size = Vector2(CELL.x - 16.0, 44.0)
	header_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	header_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header_label.add_theme_font_size_override("font_size", 23)
	header_label.add_theme_color_override("font_color", Color("#f4f6fa"))
	header_label.add_theme_color_override("font_outline_color", Color("#101318"))
	header_label.add_theme_constant_override("outline_size", 3)
	header.add_child(header_label)

	actor = Athlete.new()
	stage.add_child(actor)
	await process_frame
	_check(is_instance_valid(actor.anatomical_model) and actor.anatomical_model.loaded, "Anatomical body failed to load")
	actor.set_height_cm(178)
	actor.anatomical_model.apply_skin_quality(3, true)
	actor.anatomical_model.set_high_geometry(true)
	_apply_sculpt_preview()
	await _set_growth(_growth_level(0.0), 9.0, _scaled_groups(MAIN_PROFILE_GROUPS, 0.20))

	await _render_weight_sheets()
	await _render_profile_sheets()
	await _render_relief_comparison()

	print("Physique preview: 5 exact weight classes, 4 distinct 100 kg 16-channel physiques, 3 camera angles, clay sculpt scale x", PREVIEW_MUSCLE_SCALE, ". Gameplay default remains x1.0.")
	print("Preview failures: ", failures)
	actor.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)
