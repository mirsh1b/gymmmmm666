extends Node3D
# Real indexed body topology, adapted from the CC0 MakeHuman assets.
# Four skin weights per vertex; the existing workout controller drives
# the anatomical joints. Growth changes the mesh, never its skeleton height.
const DATA_DIR = "res://assets/body/"
const BONES = ["torso", "head", "upper_r", "fore_r", "hand_r", "thigh_r", "shin_r", "foot_r", "upper_l", "fore_l", "hand_l", "thigh_l", "shin_l", "foot_l"]
var loaded: bool = false
var rig: Skeleton3D
var body: MeshInstance3D
const Footwear=preload("res://athlete_footwear.gd")
var shoes: MeshInstance3D
const Subdivision=preload("res://physique_subdivision.gd")
const MeshWorkers=preload("res://body_mesh_workers.gd")
const PoseSolver=preload("res://body_pose_solver.gd")
var parallel_pose: bool=false
var pose_task: int=-1
var pose_job: PoseSolver
const Traits=preload("res://physique_traits.gd")
static var shared_skin_maps: Array[Texture2D]=[]
static var shared_skin_microdetail_map: Texture2D
var shared_skin_microdetail: Texture2D
var source_body_mesh: ArrayMesh
var high_geometry:=false
var geometry_level:int=0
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
var physique_growth: Array = []
var last_leg_shape: Array = []
const RegionSurface=preload("res://athlete_regional_surface.gd")
static var regional_surface_atlas:Array=[]
const Planes=preload("res://athlete_modules/anatomical_planes.gd")
static var surface_atlas: Planes
const Thorax=preload("res://athlete_modules/thoracic_envelope.gd")
static var thorax_atlas: Thorax
const SportingLegs=preload("res://athletic_leg_surface.gd")
static var sporting_leg_atlas:Array=[]
var last_upper_shape:Array=[]
var requested_upper_shape:Array=[]
var requested_leg_shape:Array=[]
var shape_revision:int=0
var applied_shape_revision:int=-1
var used_explicit_shape:=false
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
var stride_neutral_transposes: Array[Basis] = []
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
		var skin_row: Array = preload("res://athlete_modules/axillary_skin_transfer.gd").adjust(p,skin_rows[i])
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

# At fixed mass and similar body composition the cross-sectional area
# varies inversely with height; local coordinates are also scaled by height.
# Hence the rest-space radius correction is proportional to height^-1.5.
func density_radius() -> float:
	return radius_density

# Existing 50/75/100 kg morphs stay exact. Heavyweight geometry is generated
# in the worker from region-specific envelopes and actual skin weights.
func flesh_at(a: Vector3,b: Vector3,c: Vector3,t: float) -> Vector3:
	if t<=1.0:
		return shape_at(a,b,c,t)
	return c # See heavy_body_shape.gd and the shared worker.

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
	stride_neutral_transposes.clear()
	rest_lengths.resize(rest_a.size())
	for i in range(rest_a.size()):
		rest_frames.append(basis_along(rest_a[i],rest_b[i],Vector3.BACK))
		# Rest-space stride frames only change with the bind anchors.
		stride_neutral_transposes.append(stride_basis(rest_b[i]-rest_a[i],Vector3.RIGHT).transposed())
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
	# Authored tints above are display colours. Custom spatial shaders consume
	# linear reflectance, unlike an albedo texture marked source_color.
	return c.srgb_to_linear()

# Explicit appearance profiles own lower-body geometry. Legacy callers
# that only supply the six growth stats retain their original silhouette.
func explicit_shape_for(g:Array)->bool:
	if physique_growth.size()!=6 or physique.is_empty():return false
	for i in 6:
		if absf(float(physique_growth[i])-float(g[i]))>0.00001:return false
	return true

func leg_shape_for(g:Array)->Array:
	return requested_leg_shape if explicit_shape_for(g) else []

func growth_changed(g: Array) -> bool:
	if last_growth.size()!=6:return true
	for i in 6:
		if absf(float(g[i])-float(last_growth[i]))>0.002:return true
	var use_profile:=explicit_shape_for(g)
	if use_profile!=used_explicit_shape:return true
	if not use_profile or applied_shape_revision==shape_revision:return false
	if last_leg_shape.size()!=requested_leg_shape.size() or last_upper_shape.size()!=requested_upper_shape.size():return true
	for i in last_leg_shape.size():
		if absf(float(last_leg_shape[i])-float(requested_leg_shape[i]))>0.002:return true
	for i in last_upper_shape.size():
		if absf(float(last_upper_shape[i])-float(requested_upper_shape[i]))>0.004:return true
	applied_shape_revision=shape_revision
	return false

# Capture the read-only numeric inputs on the main thread. The group is
# joined before any bind, mesh cache or resource changes can occur.
func build_morph_vertices(key: Array,threaded: bool) -> Array:
	var job:=MeshWorkers.new()
	job.base_vertices=base_vertices
	job.mid_vertices=mid_vertices
	job.full_vertices=full_vertices
	job.masks=masks
	job.face_blends=face_blends
	job.bone_weights=bone_weights
	job.bone_indices=bone_indices
	job.tints=tints
	job.rest_a=rest_a
	job.rest_b=rest_b
	job.face_profile=face_profile
	job.face_identity=face_identity
	job.frame_breadth=frame_breadth
	job.stature=stature
	job.radius_density=radius_density
	job.key=key
	# Static anatomy is sampled once on the decoded neutral topology, never per pose.
	if surface_atlas==null:
		surface_atlas=Planes.new()
		surface_atlas.build(base_vertices,bone_indices,bone_weights,tints)
	if thorax_atlas==null:
		thorax_atlas=Thorax.new()
		thorax_atlas.build(base_vertices,bone_indices,bone_weights)
	job.chest_mask=thorax_atlas.influence
	job.chest_cage=thorax_atlas.cage
	job.chest_fan=thorax_atlas.fan
	job.relief=surface_atlas.relief
	job.palm_detail=surface_atlas.palm_detail
	job.hand_pin=surface_atlas.hand_pin
	job.hand_shifts=PackedVector3Array([rest_a[4]-vector_from(shape_anchors[0][4][0]),rest_a[10]-vector_from(shape_anchors[0][10][0])])
	if key.size()>=21:
		if regional_surface_atlas.is_empty():
			regional_surface_atlas=RegionSurface.build(base_vertices,bone_indices,bone_weights,tints)
		job.region_offsets=RegionSurface.offsets(regional_surface_atlas,key,base_vertices.size())
		if sporting_leg_atlas.is_empty():sporting_leg_atlas=SportingLegs.build(base_vertices,bone_indices,bone_weights)
		job.leg_atlas=sporting_leg_atlas
	return job.morph(threaded)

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
func stride_basis(axis: Vector3, lateral: Vector3) -> Basis:
	var y: Vector3 = axis.normalized()
	var x: Vector3 = (-lateral+y*lateral.dot(y)).normalized()
	if x.length_squared()<0.0001:
		return basis_along(Vector3.ZERO,y,Vector3.BACK)
	return Basis(x,y,x.cross(y).normalized())
