extends Node3D
# Real indexed body topology, adapted from the CC0 MakeHuman assets.
# Four skin weights per vertex; the existing workout controller drives
# the anatomical joints. Growth changes the mesh, never its skeleton height.
const DATA_DIR = "res://assets/body/"
const BONES = ["torso", "head", "upper_r", "fore_r", "hand_r", "thigh_r", "shin_r", "foot_r", "upper_l", "fore_l", "hand_l", "thigh_l", "shin_l", "foot_l"]
var loaded: bool = false
var rig: Skeleton3D
var body: MeshInstance3D
const Subdivision=preload("res://physique_subdivision.gd")
const Traits=preload("res://physique_traits.gd")
static var shared_skin_microdetail: Texture2D
var source_body_mesh: ArrayMesh
var high_geometry:=false
var skin_quality:=2
var joint_bends:=Vector4.ZERO
var rows: Array = []
var faces: Array[PackedInt32Array] = []
var rest_a: PackedVector3Array = PackedVector3Array()
var rest_b: PackedVector3Array = PackedVector3Array()
var base_vertices: PackedVector3Array = PackedVector3Array()
var mid_vertices: PackedVector3Array = PackedVector3Array()
var full_vertices: PackedVector3Array = PackedVector3Array()
var shape_anchors: Array = []
var shape_eyes: Array = []
var finger_data: Dictionary = {}
var bone_names: Array = []
var binds: Skin
var last_target_errors: PackedFloat32Array = PackedFloat32Array([0.0,0.0])
var last_shoulder_corrections: PackedFloat32Array = PackedFloat32Array([0.0,0.0])
var last_foot_errors: PackedFloat32Array = PackedFloat32Array([0.0,0.0])
var bone_indices: PackedInt32Array = PackedInt32Array()
var bone_weights: PackedFloat32Array = PackedFloat32Array()
var masks: Array[PackedFloat32Array] = []
var tints: PackedColorArray = PackedColorArray()
var material_slots: Array[Material] = []
# Local graphics preferences are shared with subsequently spawned NPCs.
static var preferred_skin_detail: int = 2
static var preferred_veins: bool = true
const FaceDamage=preload("res://face_damage.gd")
const NpcFaces=preload("res://npc_faces.gd")
var face_identity: int=-1
var face_profile: Array=NpcFaces.DEFAULT
static var preferred_blood_visible: bool=true
var face_damage: Array=[0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0]
var rendered_face_damage: Array=[]
var visual_pump: float = 0.0
const Physique=preload("res://anatomical_physique.gd")
var physique: Dictionary={}
var local_pump: Array=Physique.zero6()
var sweat:=0.0
var muscle_flex:=PackedFloat32Array()
var last_muscle_uniforms: Array=[]
var physiology_time: int=0
var last_growth: Array = []
var frame_breadth: float = 0.0
var stature: float=1.0
var radius_density: float=1.0
const Tissue=preload("res://muscle_tissue.gd")
var tissue:=Tissue.new()
# Only this body's private RefCounted tissue is accessed by a worker. All
# scene/skeleton/material operations stay on the main thread.
var parallel_tissue: bool=false
var tissue_task: int=-1
var muscle_activation:=PackedFloat32Array()
var muscle_velocity:=PackedFloat32Array()
var contraction_dt:=1.0/60.0
var external_load:=0.0
# Immutable topology is decoded once; bind anchors and materials are local.
static var shared_asset: Dictionary = {}
static var asset_decode_count: int = 0
const MESH_CACHE_LIMIT: int = 12
static var shape_cache: Dictionary = {}
static var shape_cache_order: Array = []
static var mesh_build_count: int = 0
var rest_uv: PackedVector2Array = PackedVector2Array()
var face_blends: PackedFloat64Array = PackedFloat64Array()
var rest_frames: Array[Basis] = []
var rest_lengths: PackedFloat64Array = PackedFloat64Array()
var finger_axes: PackedVector3Array = PackedVector3Array()
var palm_frames: Array[Basis] = []
var palm_normals: PackedVector3Array = PackedVector3Array()
const HeadAccessories = preload("res://head_accessories.gd")
var head_accessories: HeadAccessories
var hairstyle: int = 2
const Cosmetics = preload("res://cosmetic_catalog.gd")
const CosmeticHead = preload("res://cosmetic_head.gd")
var outfit: Array = [0,0,0,0]
var cosmetic_head: CosmeticHead

func read_data(path: String) -> Variant:
	if not FileAccess.file_exists(DATA_DIR + path):
		return null
	var file: FileAccess = FileAccess.open(DATA_DIR + path, FileAccess.READ)
	if file == null:
		return null
	return JSON.parse_string(file.get_as_text())

func vector_from(values: Array) -> Vector3:
	return Vector3(float(values[0]), float(values[1]), float(values[2]))

func load_assets() -> bool:
	if not shared_asset.is_empty():
		faces = shared_asset["faces"]
		base_vertices = shared_asset["base_vertices"]
		mid_vertices = shared_asset["mid_vertices"]
		full_vertices = shared_asset["full_vertices"]
		shape_anchors = shared_asset["shape_anchors"]
		shape_eyes = shared_asset["shape_eyes"]
		finger_data = shared_asset["finger_data"]
		bone_names = shared_asset["bone_names"]
		bone_indices = shared_asset["bone_indices"]
		bone_weights = shared_asset["bone_weights"]
		masks = shared_asset["masks"]
		tints = shared_asset["tints"]
		rest_uv = shared_asset["rest_uv"]
		face_blends = shared_asset["face_blends"]
		finger_axes = shared_asset["finger_axes"]
		rest_a = shared_asset["neutral_a"].duplicate()
		rest_b = shared_asset["neutral_b"].duplicate()
		return true
	var meta: Variant = read_data("meta.json")
	if not meta is Dictionary:
		push_warning("Missing character metadata. Using legacy athlete.")
		return false
	for i in range(6):
		var data: Variant = read_data("vertices_%d.json" % i)
		if not data is Array:
			push_warning("Missing character vertex chunk.")
			return false
		rows.append_array(data)
	if rows.size() != int(meta["count"]):
		push_warning("Character vertex count mismatch.")
		return false
	for i in range(3):
		var data: Variant = read_data("faces_%d.json" % i)
		if not data is Array or data.size() % 3 != 0:
			push_warning("Invalid character triangles.")
			return false
		var ix: PackedInt32Array = PackedInt32Array()
		for value in data:
			var index: int = int(value)
			if index < 0 or index >= rows.size():
				return false
			ix.append(index)
		faces.append(ix)
	var shape_meta: Variant = read_data("shape_meta.json")
	if not shape_meta is Dictionary:
		push_warning("Missing v0.5 shape anchors.")
		return false
	shape_anchors = shape_meta["anchors"]
	shape_eyes = shape_meta["eyes"]
	var shape_rows: Array = []
	for i in range(3):
		var data: Variant = read_data("shape_%d.json" % i)
		if not data is Array:
			return false
		shape_rows.append_array(data)
	if shape_rows.size() != rows.size():
		return false
	var finger_asset: Variant = read_data("fingers.json")
	if not finger_asset is Dictionary:
		push_warning("Missing finger rig.")
		return false
	finger_data = finger_asset
	bone_names = BONES.duplicate()
	bone_names.append_array(finger_data["names"])
	var skin_rows: Array = []
	for i in range(3):
		var data: Variant = read_data("skin_%d.json" % i)
		if not data is Array:
			return false
		skin_rows.append_array(data)
	if skin_rows.size() != rows.size():
		return false
	for anchor in shape_anchors[0]:
		rest_a.append(vector_from(anchor[0]))
		rest_b.append(vector_from(anchor[1]))
	if rest_a.size() != BONES.size():
		return false
	for anchor in finger_data["anchors"]:
		rest_a.append(vector_from(anchor[0]))
		rest_b.append(vector_from(anchor[1]))
	if rest_a.size() != bone_names.size():
		return false
	for i in range(rows.size()):
		var row: Array = rows[i]
		var shape: Array = shape_rows[i]
		var p: Vector3 = Vector3(float(shape[0]),float(shape[1]),float(shape[2])) / 100000.0
		base_vertices.append(p)
		mid_vertices.append(Vector3(float(shape[3]),float(shape[4]),float(shape[5])) / 100000.0)
		full_vertices.append(Vector3(float(shape[6]),float(shape[7]),float(shape[8])) / 100000.0)
		var skin_row: Array = skin_rows[i]
		var total: float = 0.0
		for j in range(4):
			bone_indices.append(int(skin_row[j]))
			total += float(skin_row[4 + j])
		for j in range(4):
			bone_weights.append(float(skin_row[4 + j]) / maxf(total, 1.0))
		masks.append(region_mask(row, p))
		tints.append(skin_tint(p))
	apply_clothing_seam_mask()
	for p in base_vertices:
		rest_uv.append(Vector2(p.x,p.y))
		face_blends.append(smoothstep(1.54,1.60,p.y))
	for axis in finger_data["axes"]:
		finger_axes.append(vector_from(axis).normalized())
	shared_asset = {
		"faces":faces,
		"base_vertices":base_vertices,
		"mid_vertices":mid_vertices,
		"full_vertices":full_vertices,
		"shape_anchors":shape_anchors,
		"shape_eyes":shape_eyes,
		"finger_data":finger_data,
		"bone_names":bone_names,
		"bone_indices":bone_indices,
		"bone_weights":bone_weights,
		"masks":masks,
		"tints":tints,
		"rest_uv":rest_uv,
		"face_blends":face_blends,
		"finger_axes":finger_axes,
		"neutral_a":rest_a.duplicate(),"neutral_b":rest_b.duplicate()
	}
	rows.clear()
	asset_decode_count += 1
	return true

func _ready() -> void:
	if not load_assets():
		return
	rig = Skeleton3D.new()
	rig.name = "AnatomicalRig"
	add_child(rig)
	binds = Skin.new()
	for i in range(bone_names.size()):
		rig.add_bone(str(bone_names[i]))
		var rest: Transform3D = Transform3D(basis_along(rest_a[i],rest_b[i],Vector3.BACK),rest_a[i])
		rig.set_bone_rest(i, rest)
		rig.set_bone_pose_position(i,rest.origin)
		rig.set_bone_pose_rotation(i,rest.basis.get_rotation_quaternion())
		binds.add_bind(i, rest.affine_inverse())
	body = MeshInstance3D.new()
	body.name = "ContinuousBody"
	add_child(body)
	body.skin = binds
	body.skeleton = body.get_path_to(rig)
	body.custom_aabb = AABB(Vector3(-2,-1,-2), Vector3(4,5,4))
	var skin_mat: ShaderMaterial = ShaderMaterial.new()
	skin_mat.shader = preload("res://assets/body/athlete_skin.gdshader")
	skin_mat.set_shader_parameter("pump",0.0)
	material_slots.append(skin_mat)
	var cloth := ShaderMaterial.new()
	cloth.shader = preload("res://assets/body/cosmetic_fabric.gdshader")
	material_slots.append(cloth)
	var shoe := ShaderMaterial.new()
	shoe.shader = cloth.shader
	shoe.set_shader_parameter("footwear",true)
	material_slots.append(shoe)
	head_accessories = HeadAccessories.new()
	head_accessories.hairstyle = hairstyle
	add_child(head_accessories)
	cosmetic_head = CosmeticHead.new()
	head_accessories.add_child(cosmetic_head)
	loaded = true
	add_to_group("body_visuals")
	apply_skin_quality(preferred_skin_detail,preferred_veins)
	set_injury_blood_visible(preferred_blood_visible)
	update_face_uniforms()
	set_outfit(outfit)
	update_growth([0.0,0.0,0.0,0.0,0.0,0.0])
	muscle_flex.resize(16)
	muscle_activation.resize(16)
	muscle_velocity.resize(16)
	set_physique({},[0,0,0,0,0,0])

func apply_skin_quality(detail: int, veins: bool) -> void:
	if material_slots.is_empty():
		return
	var mat: ShaderMaterial = material_slots[0] as ShaderMaterial
	mat.set_shader_parameter("detail_level",clampi(detail,0,3))
	mat.set_shader_parameter("veins_enabled",veins)
	skin_quality=clampi(detail,0,3)
	if skin_quality>=3:
		if shared_skin_microdetail==null:
			shared_skin_microdetail=load("res://assets/body/skin_microdetail.tres") as Texture2D
		mat.set_shader_parameter("skin_micro_map",shared_skin_microdetail)
	if is_instance_valid(source_body_mesh):
		assign_body_mesh(source_body_mesh)

func set_injury_blood_visible(value: bool) -> void:
	preferred_blood_visible=value
	if not material_slots.is_empty():
		(material_slots[0] as ShaderMaterial).set_shader_parameter("injury_blood_visible",value)

func set_face_damage(raw: Variant) -> void:
	var next: Array=FaceDamage.clean(raw)
	if next==face_damage:
		return
	face_damage=next
	update_face_uniforms()

func update_face_uniforms() -> void:
	if material_slots.is_empty():
		return
	var quantized: Array=[]
	for value in face_damage:
		quantized.append(snappedf(float(value),0.01))
	if rendered_face_damage==quantized:
		return
	rendered_face_damage=quantized
	var mat: ShaderMaterial=material_slots[0] as ShaderMaterial
	mat.set_shader_parameter("face_bruise",Vector4(float(face_damage[0]),float(face_damage[1]),float(face_damage[2]),float(face_damage[3])))
	mat.set_shader_parameter("face_blood",Vector4(float(face_damage[4]),float(face_damage[5]),float(face_damage[6]),float(face_damage[7])))

func set_face_identity(id: int) -> void:
	var next: int=NpcFaces.clean_id(id)
	if face_identity==next:
		return
	face_identity=next
	face_profile=NpcFaces.profile(next)
	last_growth.clear()
	refresh_shape_traits()
	if not material_slots.is_empty():
		var mat: ShaderMaterial=material_slots[0]
		mat.set_shader_parameter("beard_style",int(face_profile[7]))
		mat.set_shader_parameter("beard_color",NpcFaces.HAIR_COLORS[int(face_profile[8])])
	if is_instance_valid(head_accessories):
		head_accessories.set_face_identity(next)

func refresh_shape_traits() -> void:
	if not material_slots.is_empty():
		var mat: ShaderMaterial=material_slots[0]
		mat.set_shader_parameter("shape_traits",Traits.for_identity(face_identity,stature))

func set_physique(value: Variant,g: Array,identity: int=-1) -> void:
	if identity>=0:
		set_face_identity(identity)
	var next:=Physique.clean(value,g,identity)
	if next==physique:
		return
	physique=next
	refresh_shape_traits()
	if not material_slots.is_empty():
		var mat: ShaderMaterial=material_slots[0]
		mat.set_shader_parameter("skin_filter",Physique.TONES[int(physique.tone)])
		mat.set_shader_parameter("body_fat",float(physique.fat))
		refresh_muscle_uniforms(true)

func set_physiology(value: Array,wet: float) -> void:
	local_pump=Physique.clean_pump(value)
	set_visual_pump(float(local_pump.max()))
	sweat=clampf(wet,0.0,1.0)
	refresh_muscle_uniforms()

func physique_packet() -> Array:
	return Physique.packet(physique,local_pump,sweat) if not physique.is_empty() else Physique.packet(Physique.clean({},last_growth),local_pump,sweat)

func set_physique_packet(value: Variant,g: Array,identity: int=-1) -> void:
	if value is Array and value.size()==25:
		set_physique(Physique.unpack(value,g,identity),g,identity)
		set_physiology(value.slice(18,24),Physique.numeric(value[24],0,0,1))
	else:
		set_physique({},g,identity)

# Sixteen independent critically damped muscle bellies. Joint/load
# activation is integrated analytically, stable under frame spikes.
# The resulting GPU displacement does not alter bone lengths or grip IK.
func integrate_contraction(dt: float) -> void:
	dt=clampf(dt,0.0,0.10)
	var attack_decay: float=exp(-24.0*dt)
	var release_decay: float=exp(-15.0*dt)
	for i in range(16):
		var target:=clampf(float(muscle_flex[i]),0.0,1.0)
		var x: float=muscle_activation[i]-target
		var v: float=muscle_velocity[i]
		var omega:=24.0 if target>float(muscle_activation[i]) else 15.0
		var k:=v+omega*x
		var decay: float=attack_decay if omega==24.0 else release_decay
		muscle_activation[i]=clampf(target+(x+k*dt)*decay,0.0,1.0)
		muscle_velocity[i]=(v-omega*k*dt)*decay

func wait_tissue() -> void:
	if tissue_task<0:
		return
	WorkerThreadPool.wait_for_task_completion(tissue_task)
	tissue_task=-1

func finish_tissue_frame() -> void:
	# Deferred calls run after the NPC pose callbacks have queued their tasks.
	# No worker touches the scene tree; synchronize before reading tissue.
	if tissue_task>=0:
		wait_tissue()
		refresh_muscle_uniforms()

func _exit_tree() -> void:
	# Every task must be joined, including scene teardown and menu changes.
	wait_tissue()

func refresh_muscle_uniforms(force: bool=false) -> void:
	wait_tissue()
	if material_slots.is_empty() or physique.is_empty() or muscle_flex.size()!=16:
		return
	var now:=Time.get_ticks_msec()
	var interval:=16 # Desktop muscle uniforms update at up to 60 Hz.
	if not force and now-physiology_time<interval:
		return
	physiology_time=now
	var values: Array=[]
	var radius_factor := density_radius()
	for i in range(16):
		# Millimetre-scale GPU displacement; joints remain fixed.
		var group: float=float(physique.groups[i])
		var size:=group*0.015*radius_factor
		var pump_value:=float(local_pump[Physique.SOURCE[i]])
		values.append(size+float(muscle_activation[i])*(0.0015+size*0.20)+pump_value*(0.002+size*0.15))
	var packed: Array=[]
	for i in range(4):
		packed.append(Vector4(values[i*4],values[i*4+1],values[i*4+2],values[i*4+3]))
	packed.append(sweat)
	for i in range(4):
		packed.append(Vector4(muscle_activation[i*4],muscle_activation[i*4+1],muscle_activation[i*4+2],muscle_activation[i*4+3]))
	var left_tissue:=tissue.packed_side(0,physique.groups,radius_factor)
	var right_tissue:=tissue.packed_side(1,physique.groups,radius_factor)
	packed.append(left_tissue)
	packed.append(right_tissue)
	packed.append(joint_bends)
	if not force and packed==last_muscle_uniforms:
		return
	# Preserve the exact uniform values and cadence. Only send channels that changed.
	var prior: Array=last_muscle_uniforms
	var all_channels: bool=force or prior.size()!=packed.size()
	var mat: ShaderMaterial=material_slots[0]
	for i in range(4):
		if all_channels or packed[i]!=prior[i]:
			mat.set_shader_parameter("muscle_%d"%i,packed[i])
		if all_channels or packed[5+i]!=prior[5+i]:
			mat.set_shader_parameter("activation_%d"%i,packed[5+i])
	if all_channels or packed[4]!=prior[4]:
		mat.set_shader_parameter("sweat",sweat)
	if all_channels or packed[11]!=prior[11]:
		mat.set_shader_parameter("joint_bends",joint_bends)
	for i in range(7):
		if all_channels or left_tissue[i]!=prior[9][i]:
			mat.set_shader_parameter("tissue_l%d"%i,left_tissue[i])
		if all_channels or right_tissue[i]!=prior[10][i]:
			mat.set_shader_parameter("tissue_r%d"%i,right_tissue[i])
	last_muscle_uniforms=packed

func set_visual_pump(value: float) -> void:
	var next: float = clampf(value,0.0,1.0)
	if absf(next-visual_pump)<0.004 or material_slots.is_empty():
		return
	visual_pump = next
	(material_slots[0] as ShaderMaterial).set_shader_parameter("pump",visual_pump)

func set_hairstyle(value: int) -> void:
	hairstyle = clampi(value,0,HeadAccessories.STYLE_NAMES.size()-1)
	if is_instance_valid(head_accessories):
		head_accessories.set_hairstyle(hairstyle)
		if int(outfit[2]) in Cosmetics.CAP_HAIR_HIDDEN:
			head_accessories.hair.hide()

func set_outfit(value: Variant) -> void:
	outfit = Cosmetics.clean(value)
	if not loaded:
		return
	var cloth_color: Color = Cosmetics.COLORS[0][int(outfit[0])]
	(material_slots[0] as ShaderMaterial).set_shader_parameter("pants",int(outfit[0]) in Cosmetics.LONG_BOTTOMS)
	(material_slots[0] as ShaderMaterial).set_shader_parameter("pants_pattern",Cosmetics.BOTTOM_PATTERNS[int(outfit[0])])
	(material_slots[0] as ShaderMaterial).set_shader_parameter("pants_color",cloth_color)
	(material_slots[1] as ShaderMaterial).set_shader_parameter("fabric_color",cloth_color)
	(material_slots[1] as ShaderMaterial).set_shader_parameter("pattern",Cosmetics.BOTTOM_PATTERNS[int(outfit[0])])
	(material_slots[2] as ShaderMaterial).set_shader_parameter("fabric_color",Cosmetics.COLORS[1][int(outfit[1])])
	(material_slots[2] as ShaderMaterial).set_shader_parameter("accent",int(outfit[1]) >= 2)
	(material_slots[2] as ShaderMaterial).set_shader_parameter("pattern",Cosmetics.SHOE_PATTERNS[int(outfit[1])])
	cosmetic_head.set_items(int(outfit[2]),int(outfit[3]))
	set_hairstyle(hairstyle)

# Six local channels: lats/back, pecs, delts, biceps, triceps, core.
# Official weights identify limbs; spatial masks split the continuous torso
# and opposite sides of the upper arm. Head and hand proportions stay stable.
# Continuous convex region weights. Full growth always reproduces
# the approved 100 kg control mesh, without procedural bump functions.
func region_mask(row: Array,p: Vector3) -> PackedFloat32Array:
	var out: PackedFloat32Array = PackedFloat32Array([0.0,0.0,0.0,0.0,0.0,0.0])
	for j in range(4):
		var id: int = int(row[6+j])
		var w: float = float(row[10+j])/10000.0
		if w <= 0.0:
			continue
		if id == 0:
			var upper: float = smoothstep(1.02,1.30,p.y)
			var front: float = 1.0-smoothstep(-0.085,0.015,p.z)
			var delt: float = smoothstep(0.13,0.22,absf(p.x))*smoothstep(1.26,1.44,p.y)*0.45
			out[0] += w*upper*(1.0-front)*(1.0-delt)
			out[1] += w*upper*front*(1.0-delt)
			out[2] += w*delt
			out[5] += w*(1.0-upper)*(1.0-delt)
		elif id in [2,8]:
			var shoulder: float = smoothstep(1.24,1.46,p.y)*0.75
			var front: float = 1.0-smoothstep(-0.055,0.025,p.z)
			out[2] += w*shoulder
			out[3] += w*(1.0-shoulder)*front
			out[4] += w*(1.0-shoulder)*(1.0-front)
		elif id in [3,4,9,10]:
			out[3] += w*0.65
			out[4] += w*0.35
		elif id == 1:
			# Neck blends with traps, facial shape stays close to the source.
			out[0] += w*0.55
			out[2] += w*0.45
		else:
			# No leg-specific exercise stat in v0.4: lower body follows core
			# and whole-body conditioning rather than unrelated arm-only work.
			out[5] += w*0.70
			for k in range(5):
				out[k] += w*0.06
	var total: float = 0.0
	for k in range(6):
		total += out[k]
	for k in range(6):
		out[k] /= maxf(total,0.00001)
	return out

func shape_at(a: Vector3,b: Vector3,c: Vector3,t: float) -> Vector3:
	t = clampf(t,0.0,1.0)
	return a.lerp(b,t*2.0) if t <= 0.5 else b.lerp(c,(t-0.5)*2.0)

func channel_for_bone(index: int,g: Array) -> float:
	var mean: float = 0.0
	for value in g:
		mean += float(value)/6.0
	if index == 0:
		return float(g[0])*0.45+float(g[1])*0.35+float(g[5])*0.20
	if index == 1:
		return (float(g[0])+float(g[2]))*0.5
	var segment: int = (index-2)%6
	if segment <= 2:
		return float(g[0])*0.45+float(g[2])*0.55
	return float(g[5])*0.70+mean*0.30

# Broaden the rib cage and shoulder girdle in rest space. Translate each
# entire arm as a unit (including fingers); limb lengths, neck and feet
# remain unchanged. Mesh and bind anchors share the same displacement.
func set_stature(value: float) -> void:
	var next:=clampf(value,0.90,1.10)
	if not is_equal_approx(stature,next):
		stature=next
		radius_density=pow(stature,-1.5)
		last_growth.clear()
		refresh_shape_traits()

# At fixed mass and similar body composition the cross-sectional area
# varies inversely with height; local coordinates are also scaled by height.
# Hence the rest-space radius correction is proportional to height^-1.5.
func density_radius() -> float:
	return radius_density

# Existing 50/75/100 kg morphs stay exact at reference height. Extend flesh
# only beyond the old cap, with bounded displacement and fixed joint centres.
func flesh_at(a: Vector3,b: Vector3,c: Vector3,t: float) -> Vector3:
	if t<=1.0:
		return shape_at(a,b,c,t)
	return c+(c-b).limit_length(0.060)*((t-1.0)*1.8)

func flesh_radial(point: Vector3,bone: int) -> Vector3:
	if bone not in [0,2,3,5,6,8,9,11,12]:
		return Vector3.ZERO
	var a: Vector3=rest_a[bone]
	var axis: Vector3=rest_b[bone]-a
	var t:=clampf((point-a).dot(axis)/maxf(axis.length_squared(),0.000001),0.0,1.0)
	var gate:=smoothstep(0.01,0.18,t)*(1.0-smoothstep(0.80,0.99,t))
	if bone==0:
		gate=smoothstep(0.87,1.06,point.y)*(1.0-smoothstep(1.43,1.55,point.y))
	return (point-a-axis*t)*gate*(density_radius()-1.0)

func set_frame_breadth(value: float) -> void:
	var next: float=clampf(value,-0.045,0.13)
	if is_equal_approx(frame_breadth,next):
		return
	frame_breadth=next
	last_growth.clear()

func frame_offset(point: Vector3,bone: int) -> Vector3:
	if bone==0:
		# Wider upper chest, tapered waist; fade out at neck and pelvis.
		var chest: float=smoothstep(0.94,1.30,point.y)*(1.0-smoothstep(1.43,1.56,point.y))
		var waist: float=0.25*smoothstep(0.84,1.03,point.y)*(1.0-smoothstep(1.13,1.30,point.y))
		var envelope: float=maxf(chest,waist)
		return Vector3(clampf(point.x,-0.24,0.24)*frame_breadth*envelope,0,point.z*frame_breadth*0.46*envelope)
	if bone in [2,3,4] or (bone>=14 and bone<29):
		return Vector3(-0.1916056*frame_breadth,0,0)
	if bone in [8,9,10] or bone>=29:
		return Vector3(0.1916056*frame_breadth,0,0)
	return Vector3.ZERO

func update_bind_anchors(g: Array) -> void:
	for i in range(BONES.size()):
		var t: float = channel_for_bone(i,g)
		rest_a[i] = shape_at(vector_from(shape_anchors[0][i][0]),vector_from(shape_anchors[1][i][0]),vector_from(shape_anchors[2][i][0]),t)
		rest_b[i] = shape_at(vector_from(shape_anchors[0][i][1]),vector_from(shape_anchors[1][i][1]),vector_from(shape_anchors[2][i][1]),t)
		# Central spine/head and leg anchors do not move. The clavicle offset
		# is identical at shoulder, elbow and wrist, so IK reach is preserved.
		if i in [2,3,4,8,9,10]:
			var offset: Vector3=frame_offset(rest_a[i],i)
			rest_a[i]+=offset
			rest_b[i]+=offset
		var rest: Transform3D = Transform3D(basis_along(rest_a[i],rest_b[i],Vector3.BACK),rest_a[i])
		rig.set_bone_rest(i,rest)
		binds.set_bind_pose(i,rest.affine_inverse())
	for i in range(30):
		var side: int = 0 if i < 15 else 1
		var hand_index: int = 4+side*6
		var shift: Vector3 = rest_a[hand_index]-vector_from(shape_anchors[0][hand_index][0])
		var index: int = 14+i
		rest_a[index] = vector_from(finger_data["anchors"][i][0])+shift
		rest_b[index] = vector_from(finger_data["anchors"][i][1])+shift
		var rest: Transform3D = Transform3D(basis_along(rest_a[index],rest_b[index],Vector3.BACK),rest_a[index])
		rig.set_bone_rest(index,rest)
		binds.set_bind_pose(index,rest.affine_inverse())


func cache_rest_frames() -> void:
	rest_frames.clear()
	rest_lengths.resize(rest_a.size())
	for i in range(rest_a.size()):
		rest_frames.append(basis_along(rest_a[i],rest_b[i],Vector3.BACK))
		rest_lengths[i] = rest_a[i].distance_to(rest_b[i])
	palm_frames.clear()
	palm_normals.clear()
	for side in range(2):
		var index: int = 4+side*6
		var palm: Vector3 = vector_from(finger_data["palms"][side])
		palm_frames.append(basis_along(rest_a[index],rest_b[index],palm))
		var direction: Vector3 = (rest_b[index]-rest_a[index]).normalized()
		palm_normals.append((palm-direction*palm.dot(direction)).normalized())

# Alpha is a private displacement envelope (not opacity). Pin the shared
# skin/cloth vertices, then smoothly release two rings of adjacent skin.
# This is decoded once with the immutable mesh data.
func apply_clothing_seam_mask() -> void:
	var covered:=PackedByteArray()
	covered.resize(base_vertices.size())
	for surface in range(1,faces.size()):
		for index in faces[surface]:
			covered[index]=1
	var mask:=PackedFloat32Array()
	mask.resize(base_vertices.size())
	mask.fill(1.0)
	for i in range(covered.size()):
		if covered[i]!=0:
			mask[i]=0.0
	for step in range(2):
		var next:=mask.duplicate()
		var ix: PackedInt32Array=faces[0]
		for k in range(0,ix.size(),3):
			var a:=ix[k]
			var b:=ix[k+1]
			var c:=ix[k+2]
			var low:=minf(mask[a],minf(mask[b],mask[c]))+0.34
			next[a]=minf(next[a],low)
			next[b]=minf(next[b],low)
			next[c]=minf(next[c],low)
		mask=next
	for i in range(tints.size()):
		var tint:=tints[i]
		tint.a=mask[i]
		tints[i]=tint

func skin_tint(p: Vector3) -> Color:
	var warm: float = sin(p.y*11.0+p.x*13.0)*0.018
	var c: Color = Color(0.68+warm,0.42+warm*0.7,0.30+warm*0.5)
	var cheek: float = exp(-pow((absf(p.x)-0.055)/0.032,2.0)-pow((p.y-1.64)/0.045,2.0)) * (1.0-smoothstep(-0.12,-0.07,p.z))
	c = c.lerp(Color("#bd7864"),cheek*0.30)
	# Facial shading is attached to rest-space, not world-space.
	var face: float = smoothstep(1.54,1.59,p.y)
	c = c.lerp(Color(0.63+warm,0.405+warm*0.7,0.315+warm*0.5),face*0.55)
	var front: float = 1.0-smoothstep(-0.125,-0.08,p.z)
	var lip: float = exp(-pow(p.x/0.032,4.0)-pow((p.y-1.607)/0.009,2.0))*front
	c = c.lerp(Color("#995e55"),lip*0.66)
	var eye_shadow: float = exp(-pow((absf(p.x)-0.030)/0.020,2.0)-pow((p.y-1.667)/0.011,2.0))*front
	c = c.lerp(Color("#815b4b"),eye_shadow*0.18)
	var jaw: float = exp(-pow((p.y-1.568)/0.025,2.0))*front*smoothstep(0.012,0.033,absf(p.x))
	c = c.lerp(Color("#8d6858"),jaw*0.17)
	return c

func growth_changed(g: Array) -> bool:
	if last_growth.size() != 6:
		return true
	for i in range(6):
		if absf(float(g[i])-float(last_growth[i])) > 0.002:
			return true
	return false

func update_growth(g: Array) -> void:
	if not loaded or not growth_changed(g):
		return
	last_growth = g.duplicate()
	update_bind_anchors(g)
	cache_rest_frames()
	# Exact keys: no rounding, no reduced mesh quality.
	var key: Array = []
	for k in range(6):
		key.append(clampf(float(g[k]),0.0,Physique.Balance.MAX_GROWTH))
	# Shared meshes are keyed by both training growth and skeletal breadth.
	key.append(frame_breadth)
	key.append(stature)
	key.append(face_identity)
	if shape_cache.has(key):
		shape_cache_order.erase(key)
		shape_cache_order.append(key)
		assign_body_mesh(shape_cache[key] as ArrayMesh)
		return
	var vertices: PackedVector3Array = PackedVector3Array()
	vertices.resize(base_vertices.size())
	var normals: PackedVector3Array = PackedVector3Array()
	normals.resize(base_vertices.size())
	var detail_uv: PackedVector2Array = PackedVector2Array()
	detail_uv.resize(base_vertices.size())
	for i in range(base_vertices.size()):
		var p: Vector3 = base_vertices[i]
		var mask: PackedFloat32Array = masks[i]
		var amount: float = 0.0
		for k in range(6):
			amount += mask[k]*float(key[k])
		vertices[i] = flesh_at(p,mid_vertices[i],full_vertices[i],amount)
		# Keep facial proportions and scalp contact stable at all body weights.
		vertices[i] = vertices[i].lerp(p,face_blends[i])
		if absf(frame_breadth)>0.00001:
			var displacement:=Vector3.ZERO
			for j in range(4):
				var weight: float=bone_weights[i*4+j]
				if weight>0.0:
					displacement+=frame_offset(vertices[i],bone_indices[i*4+j])*weight
			vertices[i]+=displacement*(1.0-face_blends[i])
		if absf(stature-1.0)>0.00001:
			var radial:=Vector3.ZERO
			for j in range(4):
				var weight: float=bone_weights[i*4+j]
				if weight>0.0:
					radial+=flesh_radial(vertices[i],bone_indices[i*4+j])*weight
			vertices[i]+=radial*(1.0-face_blends[i])
		if face_identity>=0 and p.y>1.545 and p.y<1.715:
			vertices[i]+=NpcFaces.sculpt(p,face_profile)-p
		detail_uv[i] = Vector2(p.z,amount)
	for ix in faces:
		for i in range(0,ix.size(),3):
			var a: int = ix[i]
			var b: int = ix[i+1]
			var c: int = ix[i+2]
			# Source OBJ was reflected from +Z front to -Z front:
			# reflected triangle winding is Godot's clockwise convention.
			var n: Vector3 = (vertices[c]-vertices[a]).cross(vertices[b]-vertices[a])
			normals[a] += n
			normals[b] += n
			normals[c] += n
	for i in range(normals.size()):
		normals[i] = normals[i].normalized() if normals[i].length_squared()>0.0000000001 else Vector3.UP
	var mesh: ArrayMesh = ArrayMesh.new()
	for surface in range(faces.size()):
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = tints
		arrays[Mesh.ARRAY_TEX_UV] = rest_uv
		arrays[Mesh.ARRAY_TEX_UV2] = detail_uv
		arrays[Mesh.ARRAY_BONES] = bone_indices
		arrays[Mesh.ARRAY_WEIGHTS] = bone_weights
		arrays[Mesh.ARRAY_INDEX] = faces[surface]
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh_build_count += 1
	shape_cache[key] = mesh
	shape_cache_order.append(key)
	while shape_cache_order.size()>MESH_CACHE_LIMIT:
		var oldest: Array = shape_cache_order.pop_front()
		shape_cache.erase(oldest)
	assign_body_mesh(mesh)

func set_high_geometry(value: bool) -> void:
	if high_geometry==value:
		return
	high_geometry=value
	if is_instance_valid(source_body_mesh):
		assign_body_mesh(source_body_mesh)

func assign_body_mesh(mesh: ArrayMesh) -> void:
	source_body_mesh=mesh
	var chosen: ArrayMesh=Subdivision.refined(mesh) if high_geometry and skin_quality>=3 else mesh
	if body.mesh==chosen:
		return
	body.mesh = chosen
	# All clothing, pump and detail settings remain per-instance.
	for surface in range(chosen.get_surface_count()):
		body.set_surface_override_material(surface,material_slots[surface])

func basis_along(a: Vector3,b: Vector3,reference: Vector3) -> Basis:
	var y: Vector3 = (b-a).normalized()
	if y.length_squared()<0.0001:
		y = Vector3.UP
	var z: Vector3 = reference-y*reference.dot(y)
	if z.length_squared()<0.001:
		z = Vector3.RIGHT-y*Vector3.RIGHT.dot(y)
	z = z.normalized()
	var x: Vector3 = y.cross(z).normalized()
	return Basis(x,y,x.cross(y).normalized())

# All poses use rigid transforms. The rest length is never scaled by animation.
func drive_bone(index: int, a: Vector3, b: Vector3, back: Vector3) -> Transform3D:
	var source: Basis = rest_frames[index]
	var target: Basis = basis_along(a,b,back)
	rig.set_bone_pose_position(index,a)
	rig.set_bone_pose_rotation(index,target.get_rotation_quaternion())
	rig.set_bone_pose_scale(index,Vector3.ONE)
	var deformation: Basis = target*source.transposed()
	return Transform3D(deformation,a-deformation*rest_a[index])

# A sagittal limb must not use the forward/back axis as its twist guide:
# at a horizontal forearm or thigh that reference becomes parallel to the
# bone, and the old basis could suddenly roll by nearly 180 degrees.
func stride_basis(axis: Vector3, lateral: Vector3) -> Basis:
	var y: Vector3 = axis.normalized()
	var x: Vector3 = (-lateral+y*lateral.dot(y)).normalized()
	if x.length_squared()<0.0001:
		return basis_along(Vector3.ZERO,y,Vector3.BACK)
	return Basis(x,y,x.cross(y).normalized())

func stride_limb_rotation(index: int, a: Vector3, b: Vector3, lateral: Vector3) -> Quaternion:
	var rest_axis: Vector3 = rest_b[index]-rest_a[index]
	var neutral: Basis = stride_basis(rest_axis,Vector3.RIGHT)
	return (stride_basis(b-a,lateral)*neutral.transposed()*rest_frames[index]).get_rotation_quaternion()

func drive_stride_limb(index: int, a: Vector3, b: Vector3, lateral: Vector3) -> void:
	rig.set_bone_pose_position(index,a)
	rig.set_bone_pose_rotation(index,stride_limb_rotation(index,a,b,lateral))
	rig.set_bone_pose_scale(index,Vector3.ONE)

func capture_running_return_arms() -> Dictionary:
	var frames: Array = []
	var poles: Array = []
	var rotations: Array = []
	for side in range(2):
		var offset: int = 2+side*6
		var hand: Basis = Basis(rig.get_bone_pose_rotation(offset+2))*rest_frames[offset+2].transposed()*palm_frames[side]
		frames.append(hand.orthonormalized())
		var s: Vector3 = rig.get_bone_pose_position(offset)
		var e: Vector3 = rig.get_bone_pose_position(offset+1)
		var w: Vector3 = rig.get_bone_pose_position(offset+2)
		var line: Vector3 = (w-s).normalized()
		var pole: Vector3 = e-s-line*(e-s).dot(line)
		poles.append(pole.normalized() if pole.length_squared()>0.0004 else Vector3.ZERO)
		rotations.append([rig.get_bone_pose_rotation(offset),rig.get_bone_pose_rotation(offset+1)])
	return {"frames":frames,"poles":poles,"rotations":rotations}

func drive_return_arm(index: int, a: Vector3, b: Vector3, lateral: Vector3, original: Quaternion, weight: float) -> void:
	var axis: Vector3 = (b-a).normalized()
	var source: Basis = Basis(original)
	var transport: Quaternion = Quaternion(source.y,axis) if source.y.dot(axis)>-0.9999 else Quaternion(source.z,PI)
	var carried: Quaternion = transport*original
	rig.set_bone_pose_position(index,a)
	rig.set_bone_pose_rotation(index,carried.slerp(stride_limb_rotation(index,a,b,lateral),weight))
	rig.set_bone_pose_scale(index,Vector3.ONE)

func bone_length(index: int) -> float:
	return rest_lengths[index]

# Project the target before solving either joint. Never stretch a limb to
# satisfy an unreachable controller target; the reported residual is explicit.
func solve_limb(origin: Vector3, goal: Vector3, pole: Vector3, l1: float, l2: float) -> PackedVector3Array:
	var delta: Vector3 = goal-origin
	var raw: float = delta.length()
	var axis: Vector3 = delta/raw if raw > 0.00001 else Vector3.DOWN
	var distance: float = clampf(raw,absf(l1-l2)+0.001,l1+l2-0.001)
	var projection: float = (l1*l1-l2*l2+distance*distance)/(2.0*distance)
	var bend: float = sqrt(maxf(0.0,l1*l1-projection*projection))
	var direction: Vector3 = pole-axis*pole.dot(axis)
	if direction.length_squared() < 0.000001:
		var fallback: Vector3 = Vector3.RIGHT if absf(axis.x)<0.8 else Vector3.FORWARD
		direction = fallback-axis*fallback.dot(axis)
	return PackedVector3Array([origin+axis*projection+direction.normalized()*bend,origin+axis*distance])

func hand_axis(exercise: int,grip: int,back: Vector3,s: Vector3,h: Vector3) -> Vector3:
	if exercise in [2,17,18,19]:
		var turnover: float = smoothstep(h.y-0.09,h.y+0.24,s.y)
		var angle: float = lerpf(0.36,PI-0.30,turnover)
		return Vector3(0,cos(angle),-sin(angle))
	if exercise==20:
		return Vector3(0,0.65 if h.y>1.60 else -0.65,-0.76).normalized()
	if exercise in [0,3,4,10,11,12,13,21]:
		return Vector3(0,0.86,0.51 if exercise==0 and grip==2 else -0.51).normalized()
	if exercise in [1,14,15,16]:
		return Vector3(0,-0.26,-0.97).normalized()
	if exercise == 5:
		return Vector3(0,-0.60,-0.80).normalized()
	if exercise == 6:
		return Vector3(0,0.90,-0.43).normalized()
	return (h-s).normalized()

# The palm reference frame is anatomical, not an arbitrary world-Z axis.
func desired_palm(exercise: int,grip: int,side: float,direction: Vector3) -> Vector3:
	var normal: Vector3 = Vector3(-side,0,0)
	if exercise==20:
		normal = Vector3.FORWARD
	elif exercise in [0,2,3,4,10,11,12,13,17,18,19,21]:
		normal = Vector3(0,direction.z,-direction.y)
		if exercise==0 and grip==2:
			normal = Vector3(0,-direction.z,direction.y)
	elif exercise in [1,5,14,15,16]:
		normal = Vector3.DOWN
	elif exercise==6:
		normal = Vector3(0,0.45,0.89)
	normal = normal-direction*normal.dot(direction)
	if normal.length_squared()<0.0001:
		normal = Vector3.BACK-direction*direction.z
	return normal.normalized()

func drive_hand(index: int,side: int,wrist: Vector3,direction: Vector3,palm: Vector3) -> Transform3D:
	var source_frame: Basis = palm_frames[side]
	var target_frame: Basis = basis_along(wrist,wrist+direction,palm)
	var deformation: Basis = target_frame*source_frame.transposed()
	var rest_frame: Basis = rest_frames[index]
	var t: Transform3D = Transform3D(deformation,wrist-deformation*rest_a[index])
	rig.set_bone_pose_position(index,wrist)
	rig.set_bone_pose_rotation(index,(deformation*rest_frame).get_rotation_quaternion())
	rig.set_bone_pose_scale(index,Vector3.ONE)
	return t

func curl_fingers(side: int,hand_t: Transform3D,exercise: int,contact: float,relaxed: float = 0.14) -> void:
	var amount: float = 0.0
	if exercise in [0,2,3,4,5,10,11,12,13,17,18,19,20,21]:
		amount = 0.76
	elif exercise == 6:
		amount = 0.93
	elif exercise == -1:
		amount = 0.14
	elif exercise == 7:
		amount = 0.03
	amount = lerpf(relaxed,amount,contact)
	var angles: Array = [48.0,65.0,34.0]
	for digit in range(5):
		var chain: Transform3D = hand_t
		for segment in range(3):
			var id: int = side*15+digit*3+segment
			var index: int = 14+id
			var axis: Vector3 = finger_axes[id]
			var angle: float = deg_to_rad(float(angles[segment]))*amount
			if digit == 0:
				angle *= 0.47
			elif exercise==-1 and contact<0.001:
				# Relaxed running fingers curl progressively toward the little finger.
				angle *= lerpf(1.0,0.82+0.095*float(digit),smoothstep(0.30,0.50,relaxed))
			var rotation: Basis = Basis(axis,angle)
			var pivot: Vector3 = rest_a[index]
			chain = chain*Transform3D(rotation,pivot-rotation*pivot)
			var rest_frame: Basis = rest_frames[index]
			rig.set_bone_pose_position(index,chain*pivot)
			rig.set_bone_pose_rotation(index,(chain.basis*rest_frame).get_rotation_quaternion())
			rig.set_bone_pose_scale(index,Vector3.ONE)

func apply_pose(hip: Vector3, shoulder: Vector3, head: Vector3, knees: Array, ankles: Array, hands: Array, g: Array, exercise: int, grip: int, contact: float = 1.0, foot_pitch: Array = [], twist: float = 0.0, gait: Dictionary = {}) -> void:
	if not loaded:
		return
	update_growth(g)
	contact = clampf(contact,0.0,1.0)
	var up: Vector3 = (shoulder-hip).normalized()
	if up.length_squared()<0.001:
		up = Vector3.UP
	var head_direction: Vector3 = (head-shoulder).normalized()
	if head_direction.length_squared()<0.001:
		head_direction = up
	# Keep the torso rigid. Standing keeps the pelvis in place; apparatus
	# poses prioritize the shoulder line so the grip remains reachable.
	if exercise == -1:
		shoulder = hip+up*bone_length(0)
	else:
		var rooted_hip: Vector3 = shoulder-up*bone_length(0)
		var rooted_shoulder: Vector3 = hip+up*bone_length(0)
		hip = hip.lerp(rooted_hip,contact)
		shoulder = rooted_shoulder.lerp(shoulder,contact)
	var right: Vector3 = Vector3.RIGHT.rotated(up,twist+(PI*contact if exercise==6 else 0.0))
	var back: Vector3 = right.cross(up).normalized()
	right = up.cross(back).normalized()
	if exercise==-1 and gait.has("ragdoll_right"):
		right=Vector3(gait["ragdoll_right"]).normalized()
		back=right.cross(up).normalized()
		if back.length_squared()<0.001:
			back=Vector3(gait.get("ragdoll_back",Vector3.BACK)).normalized()
		right=up.cross(back).normalized()
	var return_arms: Dictionary = gait.get("return_arm_state",{})
	var returning: bool = not return_arms.is_empty()
	var return_weight: float = float(gait.get("return_arm_blend",0.0))
	var locomotion: bool = exercise==-1 and not gait.is_empty() and not returning
	var stable_stride: bool = locomotion and bool(gait.get("stride_frame",false))
	var use_gait_arms: bool = locomotion or returning
	var pelvis_right: Vector3 = right
	var pelvis_back: Vector3 = back
	if locomotion:
		pelvis_right = Vector3.RIGHT.rotated(Vector3.UP,float(gait["pelvis_yaw"])).rotated(Vector3.BACK,float(gait["pelvis_roll"]))
		pelvis_back = Vector3.BACK.rotated(Vector3.UP,float(gait["pelvis_yaw"]))
		if gait.has("ragdoll_pelvis"):
			pelvis_right=Vector3(gait["ragdoll_pelvis"]).normalized()
			pelvis_back=pelvis_right.cross(up).normalized()
	var effort: Array=Physique.Balance.exercise_weights(exercise,grip,false) if exercise>=0 else [0.10,0.10,0.10,0.10,0.10,0.10]
	var exertion:=contact*clampf(0.75+external_load*0.35,0.0,1.0) if exercise>=0 else (0.82 if float(gait.get("curl",0.0))>0.8 else clampf(0.12+external_load*0.55,0.12,0.65))
	# The isolated physique studio can request visual co-contraction.
	# Gameplay actors never set this channel; it cannot grant training.
	var studio_flex:=clampf(float(gait.get("physique_flex",0.0)),0.0,1.0)
	if studio_flex>0.0:
		effort=[0.78,0.80,0.90,0.92,0.75,0.78]
		exertion=maxf(exertion,studio_flex)
	if exercise>=0 and gait.has("exercise_drive"):
		var drive: float=clampf(float(gait["exercise_drive"]),0.0,1.0)
		exertion*=lerpf(0.52,1.12,drive)
	for i in range(16):
		muscle_flex[i]=clampf(float(effort[Physique.SOURCE[i]])*exertion*1.65,0.0,1.0)
	var tissue_motion: Array=[]
	var bends:=Vector4.ZERO
	var wrist_goals: Array[Vector3] = []
	var directions: Array[Vector3] = []
	var palms: Array[Vector3] = []
	var radii: Array[float] = []
	var shoulders: Array[Vector3] = []
	var poles: Array[Vector3] = []
	for i in range(2):
		var side: float = -1.0 if i==0 else 1.0
		var x: Vector3 = right*side
		var offset: int = 2+i*6
		var s: Vector3 = shoulder+x*absf(rest_a[offset].x)
		if (stable_stride or returning) and gait.has("shoulder_offsets"):
			s += Vector3(gait["shoulder_offsets"][i])*(return_weight if returning else 1.0)
		var h: Vector3 = hands[i]
		var pole: Vector3 = x*(0.9 if grip==1 or exercise==6 else 0.30)+back*0.7
		if exercise==6:
			# Elbows tuck toward the lower chest, not directly sideways.
			pole = x*0.65+Vector3.BACK*0.60-Vector3.UP*0.40
		elif exercise==0:
			var flare: float = 0.85 if grip==1 else (0.12 if grip==2 else 0.36)
			pole = x*flare+back*(0.62 if grip==2 else 0.43)-up*0.90
		elif exercise in [2,17,18,19]:
			var turnover: float = smoothstep(2.56,2.91,s.y)
			pole = (x*0.30+Vector3.BACK*0.60-Vector3.UP*0.90).lerp(x*0.20+Vector3.BACK*0.95-Vector3.UP*0.22,turnover)
			if exercise==17:
				pole += x*0.30*(1.0-absf(turnover*2.0-1.0))
			elif exercise==19 and i==0:
				pole = x*0.80+Vector3.BACK*0.30
		elif exercise==20:
			pole = Vector3.RIGHT*(-0.55 if i==0 else 0.55)+Vector3.BACK*0.85
		elif exercise==21:
			pole = x*0.40+Vector3.BACK*0.75-Vector3.UP*0.45
		elif exercise in [14,15,16]:
			pole = x*0.08+Vector3.BACK*0.90
		elif exercise==5:
			pole = x*0.10+back*0.95-up*0.35
		elif exercise==1:
			pole = x*0.25+back
		if exercise in [0,1,2,5,6,17,18,19,21] and gait.has("exercise_speed"):
			var motion: float=clampf(float(gait["exercise_speed"])/2.0,-1.0,1.0)
			var mid: float=sin(PI*clampf(float(gait.get("exercise_phase",0.0)),0.0,1.0))
			pole+=x*motion*mid*0.08+back*absf(motion)*mid*0.055
			# Near-limit repetitions subtly recruit shoulder/elbow drive during
			# ascent only. The existing IK still enforces the wrist and arm lengths.
			var strain: float=clampf(float(gait.get("exercise_strain",0.0)),0.0,1.0)
			var ascent: float=clampf(float(gait.get("exercise_ascent",0.0)),0.0,1.0)
			var grind: float=strain*ascent*mid*mid
			if exercise in [0,1,5,6]:
				pole+=x*grind*(0.14 if exercise==6 else 0.10)+back*grind*0.04
		var relaxed_pole: Vector3 = back*0.4+x*0.18
		if use_gait_arms:
			relaxed_pole = gait["arm_poles"][i]
		if returning:
			var original_pole: Vector3 = return_arms["poles"][i]
			if original_pole.length_squared()<0.001:
				original_pole = pole.normalized()
			poles.append(original_pole.lerp(relaxed_pole.normalized(),return_weight))
		else:
			poles.append(relaxed_pole.lerp(pole,contact) if exercise!=-1 else relaxed_pole)
		var relaxed_direction: Vector3 = (h-s).normalized()
		if use_gait_arms:
			relaxed_direction = gait["hand_axes"][i]
		if relaxed_direction.length_squared()<0.001:
			relaxed_direction = -up
		var direction: Vector3 = hand_axis(exercise,grip,back,s,h)
		if direction.length_squared()<0.001:
			direction = relaxed_direction
		# Interpolate complete hand frames rather than vectors that can cancel
		# when the grip points in the opposite direction to the relaxed hand.
		var relaxed_palm: Vector3 = -x
		if use_gait_arms and gait.has("hand_palms"):
			relaxed_palm = gait["hand_palms"][i]
		var relaxed_frame: Basis = basis_along(Vector3.ZERO,relaxed_direction,relaxed_palm)
		var grip_frame: Basis = basis_along(Vector3.ZERO,direction,desired_palm(exercise,grip,side,direction) if exercise!=-1 else -x)
		var hand_contact: float = 0.0 if exercise == 19 and i == 0 else contact
		var frame: Basis = relaxed_frame.slerp(grip_frame,hand_contact)
		if returning:
			var source_frame: Basis = return_arms["frames"][i]
			frame = source_frame.slerp(relaxed_frame,return_weight)
		direction = frame.y
		var palm: Vector3 = frame.z
		var grip_radius: float = 0.0
		if exercise==20:
			grip_radius = 0.075
		elif exercise in [0,2,3,4,10,11,12,13,17,18,19,21]:
			grip_radius = 0.034
		elif exercise == 5:
			grip_radius = 0.035
		elif exercise == 6:
			grip_radius = 0.014
		grip_radius *= hand_contact
		directions.append(direction)
		palms.append(palm)
		radii.append(grip_radius)
		wrist_goals.append(h-direction*bone_length(offset+2)*0.52-palm*grip_radius)
		shoulders.append(s)
		last_shoulder_corrections[i] = 0.0
	# If the grip is just out of reach, translate the entire torso instead
	# of detaching a shoulder. Bound the adjustment; IK clips the remainder.
	var correction: Vector3 = Vector3.ZERO
	if exercise>=0 and exercise!=7:
		for iteration in range(6):
			for i in range(2):
				if exercise == 19 and i == 0:
					continue
				var offset: int = 2+i*6
				var delta: Vector3 = wrist_goals[i]-(shoulders[i]+correction)
				var limit: float = bone_length(offset)+bone_length(offset+1)-0.002
				if delta.length()>limit:
					correction = (correction+delta.normalized()*(delta.length()-limit)).limit_length(0.035*contact)
	hip += correction
	shoulder += correction
	drive_bone(0,hip,shoulder,back)
	var head_back: Vector3 = Vector3.BACK.rotated(Vector3.UP,twist*0.12+float(gait.get("head_yaw",0.0))) if locomotion else back
	if gait.has("ragdoll_back"):
		head_back=Vector3(gait["ragdoll_back"])
	var head_t: Transform3D = drive_bone(1,shoulder,shoulder+head_direction*bone_length(1),head_back)
	if is_instance_valid(head_accessories):
		head_accessories.transform = head_t
	for i in range(2):
		var side: float = -1.0 if i==0 else 1.0
		var x: Vector3 = right*side
		var offset: int = 2+i*6
		var s: Vector3 = shoulders[i]+correction
		last_shoulder_corrections[i] = correction.length()
		var arm: PackedVector3Array = solve_limb(s,wrist_goals[i],poles[i],bone_length(offset),bone_length(offset+1))
		var upper_axis: Vector3=(arm[0]-s).normalized()
		var fore_axis_flex: Vector3=(arm[1]-arm[0]).normalized()
		var bend:=0.5*(1.0-upper_axis.dot(fore_axis_flex))
		var arm_load:=exertion*clampf(maxf(0.38,float(effort[3])*1.75),0.0,1.0)
		muscle_flex[11+i]=smoothstep(0.08,0.82,bend)*arm_load
		muscle_flex[13+i]=(1.0-smoothstep(0.10,0.72,bend))*exertion*clampf(maxf(0.30,float(effort[4])*1.65),0.0,1.0)
		muscle_flex[9+i]=clampf(absf(upper_axis.dot(right))*exertion,0.0,1.0)
		if exercise==19 and i==0:
			for channel in [9,11,13]:
				muscle_flex[channel]*=0.35
		muscle_flex[1]=maxf(muscle_flex[1],exertion*float(effort[0])*smoothstep(0.12,0.7,bend))
		if returning:
			drive_return_arm(offset,s,arm[0],right,return_arms["rotations"][i][0],return_weight)
			drive_return_arm(offset+1,arm[0],arm[1],right,return_arms["rotations"][i][1],return_weight)
		elif stable_stride:
			drive_stride_limb(offset,s,arm[0],right)
			drive_stride_limb(offset+1,arm[0],arm[1],right)
		else:
			drive_bone(offset,s,arm[0],back)
			drive_bone(offset+1,arm[0],arm[1],back)
		if stable_stride or returning:
			# Forearm roll follows the palm; bounded sine avoids PI flips.
			var roll_weight: float = float(gait.get("arm_roll",0.0))*(return_weight if returning else 1.0)
			if roll_weight>0.001:
				var fore_axis: Vector3 = (arm[1]-arm[0]).normalized()
				var rotation: Quaternion = rig.get_bone_pose_rotation(offset+1)
				var neutral: Basis = rest_frames[offset+1]
				var ref_palm: Vector3 = Basis(rotation)*neutral.transposed()*palm_normals[i]
				ref_palm = (ref_palm-fore_axis*ref_palm.dot(fore_axis)).normalized()
				var wanted: Vector3 = (palms[i]-fore_axis*palms[i].dot(fore_axis)).normalized()
				var roll_angle: float = 0.40*fore_axis.dot(ref_palm.cross(wanted))*roll_weight
				rig.set_bone_pose_rotation(offset+1,Quaternion(fore_axis,roll_angle)*rotation)
		var hand_t: Transform3D = drive_hand(offset+2,i,arm[1],directions[i],palms[i])
		var relaxed_curl: float = float(gait["curl"]) if use_gait_arms else 0.14
		if (stable_stride or returning) and gait.has("hand_curls"):
			relaxed_curl = float(gait["hand_curls"][i])
		curl_fingers(i,hand_t,exercise,0.0 if exercise == 19 and i == 0 else contact,relaxed_curl)
		var rest_palm: Vector3 = rest_a[offset+2].lerp(rest_b[offset+2],0.52)
		var source_palm: Vector3 = palm_normals[i]
		last_target_errors[i] = (hand_t*(rest_palm+source_palm*radii[i])).distance_to(hands[i])
		var thigh: Vector3 = hip+pelvis_right*side*absf(rest_a[offset+3].x)
		var ankle: Vector3 = ankles[i]
		# Knee targets specify the bend plane, not an independently movable
		# joint. Bias towards the anatomical forward direction at extension.
		var knee_pole: Vector3 = Vector3(knees[i])-thigh
		var leg_axis: Vector3 = (ankle-thigh).normalized()
		var projected_pole: Vector3 = knee_pole-leg_axis*knee_pole.dot(leg_axis)
		if projected_pole.length_squared()<0.0004:
			knee_pole = -back+x*0.12
		var leg: PackedVector3Array = solve_limb(thigh,ankle,knee_pole,bone_length(offset+3),bone_length(offset+4))
		if stable_stride:
			drive_stride_limb(offset+3,thigh,leg[0],pelvis_right)
			drive_stride_limb(offset+4,leg[0],leg[1],pelvis_right)
		else:
			drive_bone(offset+3,thigh,leg[0],pelvis_back)
			drive_bone(offset+4,leg[0],leg[1],pelvis_back)
		last_foot_errors[i] = leg[1].distance_to(ankle)
		# Preserve the actual shoe's rest frame. Using UP as the reference for
		# a downward-sloping rest bone flipped the shoe around its long axis.
		var neutral: Vector3 = (rest_b[offset+5]-rest_a[offset+5]).normalized()
		var toe_direction: Vector3 = neutral
		var yaw: float = PI*contact if exercise==6 else (float(gait["foot_yaws"][i]) if locomotion else 0.0)
		var foot_yaw := Quaternion(Vector3.UP,yaw)
		var foot_reference: Vector3 = foot_yaw*Vector3.BACK
		neutral = foot_yaw*neutral
		toe_direction = neutral
		if exercise in [0,2,7,17,18,19]:
			toe_direction = neutral.lerp((-up*0.06-back*0.055).normalized(),contact).normalized()
		elif exercise in [3,4,10,11,12,13,14,15,16,20,21]:
			# Point toes along the extended leg, not down from the torso.
			var shin_direction: Vector3 = (leg[1]-leg[0]).normalized()
			toe_direction = neutral.lerp((shin_direction-back*0.12).normalized(),contact).normalized()
		if toe_direction.length_squared()<0.0001:
			toe_direction = neutral
		foot_reference = Quaternion(neutral,toe_direction)*foot_reference
		if foot_pitch.size()==2:
			var roll := Quaternion(foot_yaw*Vector3.RIGHT,float(foot_pitch[i]))
			toe_direction = roll*toe_direction
			foot_reference = roll*foot_reference
		drive_bone(offset+5,leg[1],leg[1]+toe_direction,foot_reference)
		var knee_bend:=0.5*(1.0-(leg[0]-thigh).normalized().dot((leg[1]-leg[0]).normalized()))
		muscle_flex[6]=maxf(muscle_flex[6],knee_bend*exertion*0.85)
		muscle_flex[7]=maxf(muscle_flex[7],knee_bend*exertion*0.65)
		var upper_leg: Vector3=(leg[0]-thigh).normalized()
		var shin: Vector3=(leg[1]-leg[0]).normalized()
		var elbow_angle:=acos(clampf(upper_axis.dot(fore_axis_flex),-1.0,1.0))/PI
		var knee_angle:=acos(clampf(upper_leg.dot(shin),-1.0,1.0))/PI
		bends[i]=elbow_angle
		bends[i+2]=knee_angle
		var elevation:=clampf((upper_axis.dot(up)+1.0)*0.5,0.0,1.0)
		var hip_forward:=clampf(upper_leg.dot(-pelvis_back),-1.0,1.0)
		var ankle_pitch:=clampf(float(foot_pitch[i]),-1.0,1.0) if foot_pitch.size()==2 else 0.0
		var torso_flex:=clampf(up.dot(-Vector3.BACK),-1.0,1.0)
		tissue_motion.append([elbow_angle,elevation,upper_axis.dot(-back),absf(upper_axis.dot(right)),knee_angle,hip_forward,ankle_pitch,torso_flex,clampf(twist*side,-1.0,1.0)])
	joint_bends=bends
	integrate_contraction(contraction_dt)
	var held:=contact if exercise>=0 else clampf(float(gait.get("curl",0.0))*0.4,0.0,0.4)
	# The active fighter uses the same physical axes as a KO, but keeps
	# motor tension. The physical pose already replicates fist curl (0.15 limp).
	var limp:=gait.has("ragdoll_right") and exercise<0 and float(gait.get("curl",0.15))<0.40
	# Prior work is joined before reusing its per-character tissue state.
	wait_tissue()
	if parallel_tissue and is_inside_tree():
		# Snapshot all mutable inputs; motion is a newly allocated local array.
		# No shared resource or Node is read/written on this worker.
		tissue_task=WorkerThreadPool.add_task(tissue.step.bind(contraction_dt,muscle_flex.duplicate(),tissue_motion,local_pump.duplicate(),Physique.SOURCE,held,limp),true,"NPC muscle tissue")
		finish_tissue_frame.call_deferred()
	else:
		tissue.step(contraction_dt,muscle_flex,tissue_motion,local_pump,Physique.SOURCE,held,limp)
	contraction_dt=1.0/60.0
	external_load=0.0
	if tissue_task<0:
		refresh_muscle_uniforms()
