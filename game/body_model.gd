extends "res://athlete_modules/body_geometry.gd"
## Live anatomical model: appearance, skeleton and application of pose jobs.
## Decoded rest geometry, morph inputs and bind-frame helpers are inherited.
const WorkoutSurface = preload("res://athlete_modules/workout_surface.gd")
var workout_surface := WorkoutSurface.new()
const CZLive=preload("res://assets/cz_athlete/playable.gd")
var cz_playable:CZLive
func sync_cz()->void:
	if is_instance_valid(cz_playable):cz_playable.appearance(physique,physique_growth,stature,face_identity,preferred_veins)


func set_workout_fatigue(value: float) -> void:
	if workout_surface.set_fatigue(value) and not material_slots.is_empty():
		workout_surface.upload(material_slots[0], local_pump, face_identity)

func _upload_workout_surface() -> void:
	if not material_slots.is_empty():
		workout_surface.upload(material_slots[0], local_pump, face_identity)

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
	skin_mat.set_shader_parameter("muscle_scale",1.55)
	material_slots.append(skin_mat)
	_upload_workout_surface()
	# The original shorts and skin are adjacent triangles of one indexed
	# body, not separate garments. Use one material across both surfaces:
	# the waistband is a continuous rest-space curve, never a triangle edge.
	material_slots.append(skin_mat)
	var shoe := ShaderMaterial.new()
	shoe.shader = preload("res://assets/body/cosmetic_fabric.gdshader")
	shoe.set_shader_parameter("footwear",true)
	material_slots.append(shoe)
	shoes=MeshInstance3D.new()
	shoes.name="TrainingShoes"
	body.add_child(shoes)
	shoes.mesh=Footwear.mesh(rest_a)
	shoes.skin=binds
	shoes.skeleton=shoes.get_path_to(rig)
	shoes.custom_aabb=body.custom_aabb
	shoes.material_override=shoe
	head_accessories = HeadAccessories.new()
	head_accessories.hairstyle = hairstyle
	add_child(head_accessories)
	head_accessories.bind_performance(get_parent(),skin_mat)
	cosmetic_head = CosmeticHead.new()
	head_accessories.add_child(cosmetic_head)
	loaded = true
	add_to_group("body_visuals")
	apply_skin_quality(preferred_skin_detail,preferred_veins)
	set_injury_blood_visible(preferred_blood_visible)
	update_face_uniforms()
	set_outfit(outfit)
	# The initial explicit profile below builds the neutral mesh once.
	muscle_flex.resize(16)
	muscle_activation.resize(16)
	muscle_velocity.resize(16)
	cz_playable=CZLive.new()
	if not cz_playable.attach_to(self):
		cz_playable.queue_free();cz_playable=null
	set_physique({},[0,0,0,0,0,0])
	if is_instance_valid(cz_playable):
		set_hairstyle(hairstyle);sync_cz()

func apply_skin_quality(detail: int, veins: bool) -> void:
	if material_slots.is_empty():
		return
	var mat: ShaderMaterial = material_slots[0] as ShaderMaterial
	mat.set_shader_parameter("detail_level",clampi(detail,0,3))
	mat.set_shader_parameter("veins_enabled",veins)
	skin_quality=clampi(detail,0,3)
	if is_instance_valid(cz_playable) and cz_playable.ready_for_live:
		cz_playable.skin_quality=skin_quality;sync_cz()
	if skin_quality>0:
		bind_skin_maps(mat)
	if skin_quality>=2:
		bind_skin_microdetail(mat)
		shared_skin_microdetail=shared_skin_microdetail_map
	else:
		shared_skin_microdetail=null
	if is_instance_valid(source_body_mesh):
		assign_body_mesh(source_body_mesh)

# Import once and share across all players/NPCs. Explicit mip generation
# also covers fresh imports where the editor has not detected 3D usage.
static func load_skin_map(path: String,fallback: Color,normal: bool=false) -> Texture2D:
	var texture: Texture2D=load(path) as Texture2D if ResourceLoader.exists(path) else null
	var pixels: Image=texture.get_image() if is_instance_valid(texture) else null
	if pixels==null or pixels.is_empty():
		push_warning("Missing skin PBR texture: "+path)
		pixels=Image.create(4,4,false,Image.FORMAT_RGB8)
		pixels.fill(fallback)
	if pixels.is_compressed():
		if pixels.decompress()!=OK:
			pixels=Image.create(4,4,false,Image.FORMAT_RGB8)
			pixels.fill(fallback)
	if not pixels.has_mipmaps():
		pixels.generate_mipmaps(normal)
	return ImageTexture.create_from_image(pixels)

static func bind_skin_maps(mat: ShaderMaterial) -> void:
	if shared_skin_maps.is_empty():
		shared_skin_maps.append(load_skin_map(DATA_DIR+"skin_pigment.png",Color(0.5,0.5,0.5)))
		shared_skin_maps.append(load_skin_map(DATA_DIR+"skin_normal.png",Color(0.5,0.5,1.0),true))
		shared_skin_maps.append(load_skin_map(DATA_DIR+"skin_surface.png",Color(0.65,1.0,0.5)))
	mat.set_shader_parameter("skin_pigment_map",shared_skin_maps[0])
	mat.set_shader_parameter("skin_normal_map",shared_skin_maps[1])
	mat.set_shader_parameter("skin_surface_map",shared_skin_maps[2])

static func bind_skin_microdetail(mat: ShaderMaterial) -> void:
	if not is_instance_valid(shared_skin_microdetail_map):
		shared_skin_microdetail_map=load(DATA_DIR+"skin_microdetail.tres") as Texture2D
	if is_instance_valid(shared_skin_microdetail_map):
		mat.set_shader_parameter("skin_microdetail_map",shared_skin_microdetail_map)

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
	_upload_workout_surface()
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
		mat.set_shader_parameter("muscle_traits",Traits.muscle_for_identity(face_identity,stature))

func set_physique(value: Variant,g: Array,identity: int=-1) -> void:
	if identity>=0:
		set_face_identity(identity)
	var next:=Physique.clean(value,g,identity)
	physique_growth=g.duplicate()
	if next==physique:
		sync_cz()
		return
	physique=next
	sync_cz()
	var upper:=RegionSurface.coordinates(physique.groups)
	var legs:Array=physique.groups.slice(5,9)
	if upper!=requested_upper_shape or legs!=requested_leg_shape:
		requested_upper_shape=upper;requested_leg_shape=legs
		shape_revision+=1
	# Apply a durable shape immediately, even when the subject is still or
	# received an appearance-only network packet. Fat is a shader channel:
	# editing fat, tan, sweat or pump must never rebuild the body.
	if loaded and g.size()==6 and growth_changed(g):update_growth(g)
	refresh_shape_traits()
	if not material_slots.is_empty():
		var mat: ShaderMaterial=material_slots[0]
		mat.set_shader_parameter("skin_filter",Physique.TONES[int(physique.tone)])
		if is_instance_valid(head_accessories):
			head_accessories.set_complexion(Physique.TONES[int(physique.tone)])
		# Use the actual cleaned appearance; a freshly connected guest and the
		# owner now see the same saved fat and independently trained abdomen.
		mat.set_shader_parameter("body_fat",float(physique.fat))
		mat.set_shader_parameter("core_definition",Physique.core_definition(physique))
		refresh_muscle_uniforms(true)

func set_physiology(value: Array,wet: float) -> void:
	var next_pump: Array=Physique.clean_pump(value)
	var next_sweat: float=clampf(wet,0.0,1.0)
	var first_region_sample := not workout_surface.has_regional_sample
	workout_surface.has_regional_sample = true
	if next_pump==local_pump and next_sweat==sweat:
		if first_region_sample:
			_upload_workout_surface()
		# Pose/tissue updates upload contraction independently. Do not join
		# worker jobs again for an identical idle appearance packet.
		return
	local_pump=next_pump
	set_visual_pump(float(local_pump.max()))
	sweat=next_sweat
	_upload_workout_surface()
	refresh_muscle_uniforms()

func physique_packet() -> Array:
	return Physique.packet(physique,local_pump,sweat) if not physique.is_empty() else Physique.packet(Physique.clean({},last_growth),local_pump,sweat)

func set_physique_packet(value: Variant,g: Array,identity: int=-1) -> void:
	# A packet is a complete appearance snapshot, not an incremental update.
	# Stage its transient state before set_physique uploads the new shape.
	# Legacy snapshots carry neither six-channel pump nor sweat.
	var complete: bool=value is Array and value.size()==25
	var next_pump: Array=Physique.clean_pump(value.slice(18,24)) if complete else Physique.zero6()
	var next_sweat: float=Physique.numeric(value[24],0,0,1) if complete else 0.0
	var changed: bool=next_pump!=local_pump or next_sweat!=sweat or complete!=workout_surface.has_regional_sample
	workout_surface.has_regional_sample = complete
	local_pump=next_pump
	sweat=next_sweat
	if changed:
		_upload_workout_surface()
	set_visual_pump(float(local_pump.max()))
	var previous: Dictionary=physique
	set_physique(Physique.unpack(value,g,identity),g,identity)
	# Shape changes already flushed all channels. Physiology-only packets
	# must reach the material even between two pose updates, including when
	# playback freezes without another pose to trigger a refresh.
	if changed and physique==previous:
		refresh_muscle_uniforms(false,true)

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
	if pose_task>=0:
		WorkerThreadPool.wait_for_task_completion(pose_task)
		pose_task=-1
		pose_job=null
	wait_tissue()

func refresh_muscle_uniforms(force: bool=false,immediate: bool=false) -> void:
	finish_pose_frame()
	wait_tissue()
	if material_slots.is_empty() or physique.is_empty() or muscle_flex.size()!=16:
		return
	var now:=Time.get_ticks_msec()
	var interval:=16 # Desktop muscle uniforms update at up to 60 Hz.
	if not force and not immediate and now-physiology_time<interval:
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
	if material_slots.is_empty() or next==visual_pump or (next>0.0 and absf(next-visual_pump)<0.004):
		return
	visual_pump = next
	(material_slots[0] as ShaderMaterial).set_shader_parameter("pump",visual_pump)

func set_hairstyle(value: int) -> void:
	hairstyle = clampi(value,0,HeadAccessories.STYLE_NAMES.size()-1)
	if is_instance_valid(head_accessories):
		head_accessories.set_hairstyle(hairstyle)
		var covered:bool=int(outfit[2]) in Cosmetics.CAP_HAIR_HIDDEN
		if covered:head_accessories.hair.hide()
		if is_instance_valid(cz_playable):cz_playable.select_groom(hairstyle,covered,head_accessories.hair)

func set_outfit(value: Variant) -> void:
	outfit = Cosmetics.clean(value)
	if not loaded:
		return
	var cloth_color: Color = Cosmetics.COLORS[0][int(outfit[0])]
	(material_slots[0] as ShaderMaterial).set_shader_parameter("pants",int(outfit[0]) in Cosmetics.LONG_BOTTOMS)
	(material_slots[0] as ShaderMaterial).set_shader_parameter("pants_pattern",Cosmetics.BOTTOM_PATTERNS[int(outfit[0])])
	(material_slots[0] as ShaderMaterial).set_shader_parameter("pants_color",cloth_color)
	(material_slots[2] as ShaderMaterial).set_shader_parameter("fabric_color",Cosmetics.COLORS[1][int(outfit[1])])
	(material_slots[2] as ShaderMaterial).set_shader_parameter("accent",int(outfit[1]) >= 2)
	(material_slots[2] as ShaderMaterial).set_shader_parameter("pattern",Cosmetics.SHOE_PATTERNS[int(outfit[1])])
	cosmetic_head.set_items(int(outfit[2]),int(outfit[3]))
	set_hairstyle(hairstyle)

# Broaden the rib cage and shoulder girdle in rest space. Translate each
# entire arm as a unit (including fingers); limb lengths, neck and feet
# remain unchanged. Mesh and bind anchors share the same displacement.
func set_stature(value: float) -> void:
	var next:=clampf(value,0.90,1.10)
	if not is_equal_approx(stature,next):
		stature=next
		sync_cz()
		radius_density=pow(stature,-1.5)
		last_growth.clear()
		refresh_shape_traits()

func update_growth(g: Array) -> void:
	if not loaded or not growth_changed(g):
		return
	finish_pose_frame()
	last_growth = g.duplicate()
	used_explicit_shape=explicit_shape_for(g)
	last_leg_shape=requested_leg_shape if used_explicit_shape else []
	last_upper_shape=requested_upper_shape if used_explicit_shape else []
	applied_shape_revision=shape_revision
	update_bind_anchors(g)
	cache_rest_frames()
	# Authoritative anchors, dimensions, and IK matrices above remain live.
	# Never build, refine, or allocate a second unseen athlete while CZ is active.
	if is_instance_valid(cz_playable) and cz_playable.ready_for_live:return
	# Exact keys: no rounding, no reduced mesh quality.
	var key: Array = []
	for k in range(6):
		key.append(clampf(float(g[k]),0.0,Physique.Balance.MAX_GROWTH))
	# Shared meshes are keyed by both training growth and skeletal breadth.
	key.append(frame_breadth)
	key.append(stature)
	key.append(face_identity)
	key.append_array(last_leg_shape)
	key.append_array(last_upper_shape)
	if shape_cache.has(key):
		shape_cache_order.erase(key)
		shape_cache_order.append(key)
		assign_body_mesh(shape_cache[key] as ArrayMesh)
		return
	var data: Array=build_morph_vertices(key,MeshWorkers.enabled())
	var vertices: PackedVector3Array=data[0]
	var detail_uv: PackedVector2Array=data[1]
	var normals:=PackedVector3Array()
	normals.resize(vertices.size())
	for ix in faces:
		for i in range(0,ix.size(),3):
			var a: int = ix[i]
			var b: int = ix[i+1]
			var c: int = ix[i+2]
			# Source OBJ was reflected from +Z front to -Z front:
			# reflected triangle winding is Godot's clockwise convention.
			var origin: Vector3 = vertices[a]
			var n: Vector3 = (vertices[c]-origin).cross(vertices[b]-origin)
			normals[a] += n
			normals[b] += n
			normals[c] += n
	for i in range(normals.size()):
		normals[i] = normals[i].normalized() if normals[i].length_squared()>0.0000000001 else Vector3.UP
	var mesh: ArrayMesh = ArrayMesh.new()
	# All morphs share the same immutable indexed rest topology.
	mesh.set_meta("dvor_body_topology","anatomy_v1")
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
	# Player and physique studio receive the full Ultra silhouette. NPCs use
	# set_geometry_level() for camera-distance-aware refinement.
	set_geometry_level(2 if value else 0)

func set_geometry_level(value: int) -> void:
	var next:=clampi(value,0,2)
	if geometry_level==next:
		return
	geometry_level=next
	high_geometry=geometry_level>0
	if is_instance_valid(source_body_mesh):
		assign_body_mesh(source_body_mesh)

func assign_body_mesh(mesh: ArrayMesh) -> void:
	source_body_mesh=mesh
	var chosen: ArrayMesh=Subdivision.refined(mesh,geometry_level) if geometry_level>0 and skin_quality>=3 else mesh
	if body.mesh==chosen:
		return
	body.mesh = chosen
	# All clothing, pump and detail settings remain per-instance.
	for surface in range(chosen.get_surface_count()):
		body.set_surface_override_material(surface,material_slots[surface])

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
func stride_limb_rotation(index: int, a: Vector3, b: Vector3, lateral: Vector3) -> Quaternion:
	var rest_axis: Vector3 = rest_b[index]-rest_a[index]
	var neutral: Basis = stride_basis(rest_axis,Vector3.RIGHT)
	return (stride_basis(b-a,lateral)*neutral.transposed()*rest_frames[index]).get_rotation_quaternion()

func drive_stride_limb(index: int, a: Vector3, b: Vector3, lateral: Vector3) -> void:
	rig.set_bone_pose_position(index,a)
	rig.set_bone_pose_rotation(index,stride_limb_rotation(index,a,b,lateral))
	rig.set_bone_pose_scale(index,Vector3.ONE)

func capture_running_return_arms() -> Dictionary:
	finish_pose_frame()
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

func capture_bend_direction(upper_index: int,middle_index: int,lower_index: int) -> Vector3:
	var upper: Vector3=rig.get_bone_global_pose(upper_index).origin
	var middle: Vector3=rig.get_bone_global_pose(middle_index).origin
	var lower: Vector3=rig.get_bone_global_pose(lower_index).origin
	var axis: Vector3=(lower-upper).normalized()
	var bend: Vector3=middle-upper
	return bend-axis*bend.dot(axis)

# One private numeric job per NPC; next actor can prepare targets while
# this one computes the full skeleton and tissue.
func apply_pose(hip: Vector3, shoulder: Vector3, head: Vector3, knees: Array, ankles: Array, hands: Array, g: Array, exercise: int, grip: int, contact: float = 1.0, foot_pitch: Array = [], twist: float = 0.0, gait: Dictionary = {}) -> void:
	if not loaded:
		return
	finish_pose_frame()
	wait_tissue()
	update_growth(g)
	var job:=PoseSolver.new()
	job.rest_a=rest_a
	job.rest_b=rest_b
	job.rest_frames=rest_frames
	job.stride_neutral_transposes=stride_neutral_transposes
	job.rest_lengths=rest_lengths
	job.palm_frames=palm_frames
	job.palm_normals=palm_normals
	job.finger_axes=finger_axes
	# Only the exercise/social arm transport branch reads these rotations.
	if exercise>=0 or bool(gait.get("social_legs",false)):
		job.previous_arm_rotations=[rig.get_bone_pose_rotation(2),rig.get_bone_pose_rotation(3),rig.get_bone_pose_rotation(8),rig.get_bone_pose_rotation(9)]
	# Only muscle-up elbow turnover uses temporal bend history. Avoid six
	# unnecessary global bone reads for legs on every actor and frame.
	if exercise in [2,17,18,19] or int(gait.get("tool_kind",-1)) in [28,29,30,31]:
		job.previous_bend_directions=[capture_bend_direction(2,3,4),capture_bend_direction(8,9,10),Vector3.ZERO,Vector3.ZERO]
	job.external_load=external_load
	job.dt=contraction_dt
	job.pump=local_pump.duplicate()
	contraction_dt=1.0/60.0
	external_load=0.0
	if parallel_pose and is_inside_tree():
		if parallel_tissue:
			job.tissue=tissue
		pose_job=job
		pose_task=WorkerThreadPool.add_task(job.solve.bind(hip,shoulder,head,knees.duplicate(true),ankles.duplicate(true),hands.duplicate(true),exercise,grip,contact,foot_pitch.duplicate(),twist,gait.duplicate(true)),true,"NPC skeleton IK")
		finish_pose_frame.call_deferred()
	else:
		job.solve(hip,shoulder,head,knees,ankles,hands,exercise,grip,contact,foot_pitch,twist,gait)
		commit_pose(job)

func finish_pose_frame() -> void:
	if pose_task<0:
		return
	WorkerThreadPool.wait_for_task_completion(pose_task)
	pose_task=-1
	var job: PoseSolver=pose_job
	pose_job=null
	commit_pose(job)

func commit_pose(job: PoseSolver) -> void:
	# Skeleton3D, accessories and shader writes remain on the main thread.
	for i in range(job.positions.size()):
		rig.set_bone_pose_position(i,job.positions[i])
		rig.set_bone_pose_rotation(i,job.rotations[i])
		rig.set_bone_pose_scale(i,Vector3.ONE)
	if is_instance_valid(cz_playable) and cz_playable.ready_for_live:
		cz_playable.palette.update_from_rig(rig)
	if is_instance_valid(head_accessories):
		head_accessories.transform=job.head_t
	last_target_errors=job.last_target_errors
	last_shoulder_corrections=job.last_shoulder_corrections
	last_foot_errors=job.last_foot_errors
	muscle_flex=job.muscle_flex
	joint_bends=job.joint_bends
	integrate_contraction(job.dt)
	if job.tissue==null:
		if parallel_tissue and is_inside_tree():
			tissue_task=WorkerThreadPool.add_task(tissue.step.bind(job.dt,muscle_flex.duplicate(),job.tissue_motion_result,job.pump,Physique.SOURCE,job.held,job.limp),true,"NPC muscle tissue")
			finish_tissue_frame.call_deferred()
		else:
			tissue.step(job.dt,muscle_flex,job.tissue_motion_result,job.pump,Physique.SOURCE,job.held,job.limp)
	if tissue_task<0:
		refresh_muscle_uniforms()
