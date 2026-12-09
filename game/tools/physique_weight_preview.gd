extends SceneTree
# Render-only comparison harness. It does not change gameplay, saves or the
# multiplayer protocol. All cells use the actual in-game MakeHuman body mesh.
const Athlete = preload("res://athlete.gd")
const Balance = preload("res://training_balance.gd")
const CELL := Vector2i(420, 720)
const WEIGHTS := [50.0, 75.0, 100.0, 115.0, 130.0]
const LEVELS := [0.0, 0.5, 1.0, 1.3, 1.6]
const VIEW_NAMES := ["СПЕРЕДИ", "СБОКУ", "СЗАДИ"]
const VIEW_SLUGS := ["front", "side", "back"]
# Deliberately pronounced test presets: lats, pecs, delts, biceps, triceps, core.
# They are visual prototypes, not final balance values.
const PROFILES := [
	{"name": "АТЛЕТ", "fat": 12.0, "ratio": [1.0, 1.0, 1.0, 1.0, 1.0, 1.0]},
	{"name": "БОДИБИЛДЕР", "fat": 9.0, "ratio": [0.55, 1.35, 1.45, 1.40, 1.35, 0.50]},
	{"name": "СИЛОВИК", "fat": 22.0, "ratio": [0.65, 1.15, 0.80, 0.70, 0.70, 1.45]},
	{"name": "ШИРОКАЯ СПИНА", "fat": 12.0, "ratio": [1.45, 0.70, 0.95, 0.70, 0.75, 0.70]}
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

func _normalized_profile(ratio: Array) -> Array:
	var weighted := 0.0
	for i in range(6):
		weighted += float(ratio[i]) * float(Balance.MASS_WEIGHTS[i])
	var result: Array = []
	for i in range(6):
		result.append(clampf(float(ratio[i]) / maxf(weighted, 0.0001), 0.0, Balance.MAX_GROWTH))
	return result

func _set_growth(growth: Array, fat: float = 12.0) -> void:
	actor.anatomical_model.set_physique({"tone": 3, "fat": fat}, growth)
	actor.walk(0.0, 0.0, growth)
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
	for frame_index in range(7):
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
			_check(absf(mass - float(WEIGHTS[i])) < 0.01, "Weight mapping mismatch at " + str(WEIGHTS[i]))
			await _set_growth(growth)
			var frame := await _capture("%d КГ · %s" % [int(WEIGHTS[i]), VIEW_NAMES[view]])
			_place(sheet, frame, i)
		_save_sheet(sheet, "physique_weights_" + VIEW_SLUGS[view] + ".png")

func _render_profile_sheets() -> void:
	for view in range(3):
		_set_view(view)
		var sheet := _new_sheet(PROFILES.size())
		for i in range(PROFILES.size()):
			var profile: Dictionary = PROFILES[i]
			var growth := _normalized_profile(profile["ratio"])
			var mass := Balance.body_mass(growth)
			var fat := float(profile["fat"])
			_check(absf(mass - 100.0) < 0.02, "100 kg archetype mapping mismatch: " + str(profile["name"]))
			await _set_growth(growth, fat)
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
	await _set_growth(_growth_level(0.0))

	await _render_weight_sheets()
	await _render_profile_sheets()

	print("Physique preview: 5 exact weight classes, 4 distinct 100 kg muscle profiles, 3 camera angles.")
	print("Preview failures: ", failures)
	actor.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)
