extends SceneTree
## Numerical motion gate only. No headless screenshot is accepted as evidence.
const Athlete = preload("res://athlete.gd")
const Balance = preload("res://training_balance.gd")
const Physique = preload("res://anatomical_physique.gd")
const Head = preload("res://head_accessories.gd")
const Catalog = preload("res://cosmetic_catalog.gd")

var failures := 0
var checks := 0
var covered := 0
var samples := 0
var worst_head_error := 0.0
var actor: Athlete

func _initialize() -> void:
	call_deferred("_run")

func require(ok: bool, detail: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures <= 20:
			push_error(detail)

func exercise_pose(ex: int, t: float, growth: Array) -> void:
	# The actual release/catch for 180° and 360° uses a separate pose API.
	if ex in [7, 8]:
		actor.airborne_pose(t, growth, ex == 8)
		return
	var pose_id := 0 if ex == 9 else ex
	var p := smoothstep(0.0, 0.5, t) if ex in Balance.STATICS else 0.5-0.5*cos(t*TAU)
	var mass := 0.0
	if ex in [6, Balance.SQUAT]:
		mass = 80.0
	elif ex in [0, 1, 2, 5]:
		mass = 15.0
	elif ex == 23:
		mass = 18.0
	elif ex in [24, 25, 26, 27]:
		mass = 8.0
	elif ex == 29:
		mass = 7.5
	actor.pose(pose_id, 0.0 if ex == 9 else p, 0.15*sin(t*TAU), 0.94,
		mass, growth, 0, false, 1.0, 1.0/60.0, ex)

func sample_attachments(style: int, outfit: Array, tag: String) -> void:
	var model = actor.anatomical_model
	var rig: Skeleton3D = model.rig
	var head = model.head_accessories
	var expected := rig.get_bone_pose(1)*rig.get_bone_rest(1).affine_inverse()
	var at_neck: Vector3 = head.transform*model.rest_a[1]
	var error := at_neck.distance_to(rig.get_bone_pose_position(1))
	worst_head_error = maxf(worst_head_error,error)
	require(error < 0.002 and head.transform.basis.is_equal_approx(expected.basis), tag+" head attachment")
	var visible_hair: bool=style>0 and int(outfit[2]) not in Catalog.CAP_HAIR_HIDDEN
	require(head.hairstyle == style and head.hair.visible == visible_hair, tag+" hair/cap selection")
	if style > 0:
		require(head.hair.mesh != null and head.hair.global_transform.is_finite(), tag+" hair mesh")
	require(head.brows.size() == 2 and head.eye_material.shader != null, tag+" moving face")
	for brow in head.brows:
		require(is_instance_valid(brow.mesh) and brow.global_transform.is_finite(), tag+" brow")
	require(model.outfit == outfit and model.cosmetic_head.get_parent() == head, tag+" outfit selection")
	require(model.shoes.mesh != null and model.shoes.skin != null and model.shoes.get_node(model.shoes.skeleton) == rig, tag+" footwear binding")
	require(model.body.skin != null and model.body.get_node(model.body.skeleton) == rig, tag+" body binding")
	require(model.body.mesh.get_surface_count() >= 2 and model.material_slots[0].shader != null, tag+" skin/fabric surfaces")
	for bone in range(rig.get_bone_count()):
		var bone_pose := rig.get_bone_pose(bone)
		require(bone_pose.is_finite() and bone_pose.basis.get_scale().is_equal_approx(Vector3.ONE),
			tag+" joint "+str(bone))
	samples += 1

func _run() -> void:
	actor = Athlete.new()
	root.add_child(actor)
	var model = actor.anatomical_model
	if not is_instance_valid(model) or not model.loaded:
		push_error("Character matrix: no loaded body")
		quit(1)
		return
	var neutral := PackedVector3Array()
	var seen := {}
	for amount: float in [0.0, float(Balance.MAX_GROWTH)]:
		var growth: Array = []
		growth.resize(6)
		growth.fill(amount)
		var groups: Array = []
		groups.resize(Physique.NAMES.size())
		groups.fill(amount)
		var tone := 0 if amount == 0.0 else Physique.TONES.size()-1
		model.set_physique({"groups":groups, "fat":14.0, "tone":tone},growth)
		actor.walk(0.0,0.0,growth)
		var vertices: PackedVector3Array = model.source_body_mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		require(not vertices.is_empty(),"Morph has vertices")
		if amount == 0.0:
			neutral = vertices.duplicate()
		else:
			require(neutral.size() == vertices.size(),"Growth preserves topology")
			var biggest := 0.0
			for i in range(mini(neutral.size(),vertices.size())):
				require(vertices[i].is_finite() and neutral[i].is_finite(),"Non-finite morph")
				biggest = maxf(biggest,neutral[i].distance_to(vertices[i]))
			require(biggest > 0.03,"Min and max must deform the actual body")
		for ex in range(Balance.EXERCISE_COUNT):
			var style := ex % Head.STYLE_NAMES.size()
			var outfit: Array = []
			for category in range(Catalog.ITEMS.size()):
				outfit.append(ex % Catalog.item_count(category))
			model.set_hairstyle(style)
			model.set_outfit(outfit)
			actor.walk(0.0,0.0,growth)
			for frame in range(9):
				exercise_pose(ex,float(frame)/8.0,growth)
				sample_attachments(style,outfit,"growth=%s ex=%d sample=%d" % [amount,ex,frame])
			seen[ex] = true
			covered += 1
			await process_frame
	require(seen.size() == Balance.EXERCISE_COUNT and covered == 2*Balance.EXERCISE_COUNT,"Missing exercise/physique case")
	print("CHARACTER_MATRIX ",JSON.stringify({"exercises":seen.size(), "profiles":2,"cases":covered,
		"pose_samples":samples,"checks":checks,"worst_head_error_m":worst_head_error,"failures":failures}))
	actor.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)
