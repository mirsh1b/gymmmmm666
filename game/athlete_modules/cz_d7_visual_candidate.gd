extends Node3D
## Default render-only licensed D7 derivative for every BodyModel. The
## existing 44 gameplay joints, controls, scores and saves are never written.
const Asset=preload("res://athlete_modules/cz_d7_asset.gd")
const Cosmetics=preload("res://cosmetic_catalog.gd")
const CosmeticProps=preload("res://cosmetic_head.gd")
const Faces=preload("res://npc_faces.gd")
# Match the D7 source's approximately 47% hip level while retaining every
# actual gameplay foot endpoint, overall stature and upper limb contact.
const HIP_VISUAL_DROP_MIN_M:=.105
const HIP_VISUAL_DROP_MAX_M:=.125
const GROUPS=["Chest","Back","Shoulders","Abdomen","Biceps","Triceps","Forearms","Legs"]
const Physique=preload("res://anatomical_physique.gd")
var driver
# The procedural trainer is retained; only its own two render bind slots
# follow the D7 foot targets. The 44-control gameplay skeleton is untouched.
static var bench_shoe_mesh:ArrayMesh
var shoe_rig:Skeleton3D
var shoe_neutral_points:Dictionary={}
var max_visual_ankle_offset:=0.
func setup_visual_shoes()->bool:
	var shoe:MeshInstance3D=driver.shoes
	if not is_instance_valid(shoe) or shoe.mesh==null or shoe.skin==null:return false
	var shoe_original_mesh:Mesh=shoe.mesh
	shoe_rig=Skeleton3D.new();shoe_rig.name="D7VisualShoeRig";add_child(shoe_rig)
	var skin:=Skin.new()
	for n in 2:
		var control:int=[7,13][n];var rest:Transform3D=driver.rig.get_bone_rest(control)
		shoe_rig.add_bone("Trainer"+str(n));shoe_rig.set_bone_rest(n,rest);shoe_rig.set_bone_global_pose(n,driver.rig.get_bone_global_pose(control));skin.add_bind(n,rest.affine_inverse());shoe_neutral_points[control]=PackedVector3Array()
	if bench_shoe_mesh==null:bench_shoe_mesh=ArrayMesh.new()
	var build_mesh:bool=bench_shoe_mesh.get_surface_count()==0
	for surf in shoe_original_mesh.get_surface_count():
		var a:Array=shoe_original_mesh.surface_get_arrays(surf);var v:PackedVector3Array=a[Mesh.ARRAY_VERTEX];var ids:PackedInt32Array=a[Mesh.ARRAY_BONES];var w:PackedFloat32Array=a[Mesh.ARRAY_WEIGHTS]
		if ids.size()!=v.size()*4:return false
		for i in v.size():
			var b:int=ids[i*4]
			if b not in [7,13] or absf(w[i*4]-1.)>.000001:return false
			var points:PackedVector3Array=shoe_neutral_points[b];points.append(driver.rig.get_bone_rest(b).affine_inverse()*v[i]);shoe_neutral_points[b]=points
			ids[i*4]=0 if b==7 else 1
		if build_mesh:
			a[Mesh.ARRAY_BONES]=ids;bench_shoe_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a);bench_shoe_mesh.surface_set_material(surf,shoe_original_mesh.surface_get_material(surf))
	shoe.mesh=bench_shoe_mesh;shoe.skin=skin;shoe.skeleton=shoe.get_path_to(shoe_rig)
	return true
# The base mount has already reached its neutral planted pose at raw
# contact zero. The separate .32s gait-arm blend reuses the previous pointed-toe exercise and
# contact=1, which otherwise points the toes a second time through
# the rubber surface. Remove only that obsolete exercise toe pitch
# from both visible foot and shoe, retaining gait yaw/pitch and the driver.
func visual_foot_driver(control:int)->Transform3D:
	var t:Transform3D=driver.rig.get_bone_global_pose(control)
	var actor=driver.get_parent()
	if not is_instance_valid(actor) or actor.motion_mode!=-1 or actor.return_mode not in [0,2,3,4,10,11,12,13,17,18,19,20,21] or actor.return_source.is_empty() or actor.last_mount>.001:return t
	var side:int=0 if control==7 else 1
	var gait:Dictionary=actor.last_pose.get("gait",{})
	var yaw:float=float(gait.get("foot_yaws",[0.,0.])[side])
	var pitch:float=float(actor.last_pose.get("pitch",[0.,0.])[side])
	var q:=Quaternion(Vector3.UP,yaw)
	var neutral:Vector3=q*driver.rig.get_bone_rest(control).basis.y.normalized()
	var direction:Vector3=Quaternion(q*Vector3.RIGHT,pitch)*neutral
	t.basis=Basis(Quaternion(t.basis.y.normalized(),direction.normalized()))*t.basis
	return t
func update_visual_shoes()->void:
	if not is_instance_valid(shoe_rig):return
	for n in 2:
		var b:int=[7,13][n];var t:Transform3D=visual_foot_driver(b)
		t.origin=visual_leg_points[b];shoe_rig.set_bone_global_pose(n,t)
	shoe_rig.force_update_all_bone_transforms()
var imported:Node3D
var render_rig:Skeleton3D
var render_meshes:Array[MeshInstance3D]=[]
var shape_mesh:MeshInstance3D
var render_rest:Array[Transform3D]=[]
var targets:Array[Transform3D]=[]
var source_children:Array[PackedInt32Array]=[]
var mapping:Dictionary={}
var face_turn:=Transform3D(Basis(Vector3.UP,PI),Vector3.ZERO)
var last_shape:Array=[]
var shape_input_evaluations:=0
# Per-renderer raw input snapshot. No tolerances, no shared mutable profile
# references, and no caching of the time-dependent pose or physiology channels.
var shape_input_cached:=false
var cached_shape_owner:Object
var cached_shape_rig:Skeleton3D
var cached_shape_instance:MeshInstance3D
var cached_shape_source:Mesh
var cached_shape_profile:Dictionary={}
var cached_shape_growth:Array=[]
var cached_shape_profile_growth:Array=[]
var cached_shape_identity:int=-2
var cached_shape_stature:float=-1.
var cached_shape_result:Array=[]
# Each authored biceps flex key peaks at 20 mm. Drive up to 5 mm of local
# contraction using the existing damped, side-specific solver result only.
const BICEPS_FLEX_LIMIT:=0.25
var biceps_keys:=PackedInt32Array([-1,-1])
var last_biceps_weight:=PackedFloat32Array([0.,0.])

var skin_source_material:StandardMaterial3D
const ResidentIris=preload("res://assets/cz_d7/d7_resident_iris.gdshader")
var opaque_eyes:Array[MeshInstance3D]=[]
const PairedEyeFocus=preload("res://athlete_modules/paired_eye_focus.gd")
var paired_eye_focus:PairedEyeFocus # visual-only; allocated only when a real conversational pair exists
var iris_material:ShaderMaterial
# One private, immutable-in-appearance optical shell for both real eyes.
var cornea_material:StandardMaterial3D
var skin_material:ShaderMaterial
const D7SkinShader=preload("res://assets/cz_d7/d7_skin.gdshader")
const CC0Groom=preload("res://athlete_modules/d7_cc0_groom.gd")
var addon_hair:MeshInstance3D
var addon_beard:MeshInstance3D
var addon_moustache:MeshInstance3D
const D7Face=preload("res://athlete_modules/d7_face_variants.gd")
const D7BeardMask=preload("res://assets/cz_d7/D7_beard_mask.png")
var neutral_face_source:ArrayMesh
const D7VeinMask=preload("res://assets/cz_d7/D7_venous_mask.png")
var briefs_materials:Array[StandardMaterial3D]=[]
var briefs_colors:Array[Color]=[]
var hair_nodes:Array[MeshInstance3D]=[]
var groom_source:ArrayMesh
var groom_overrides:Array[Material]=[]
const D7Hair=preload("res://athlete_modules/d7_hair_variants.gd")
var hair_materials:Array[StandardMaterial3D]=[]
var hair_colors:Array[Color]=[]
var props:CosmeticProps
var appearance_key:Array=[]
var held_frames:=0
var consecutive_held:=0
var last_reject_reason:=""
var last_good_targets:Array[Transform3D]=[]
var last_good_legs:Dictionary={}
var last_good_hip:=Vector3.ZERO
var last_good_shoes:Array[Transform3D]=[]
func setup_appearance()->bool:
	var cornea_source:StandardMaterial3D
	var cornea_count:=0
	for m in render_meshes:
		# Separate the clear dielectric shell from the original opaque atlas.
		# The source is alpha=.10, metallic=.5, roughness=1: excessive broad
		# gray scattering over dark pupils. Retain all visibility/depth state
		# and make the tiny private override optical only, never tint-dependent.
		if String(m.name) in ["Eye2_Eye_TransP_0","Eye3_Eye_TransP_0"]:
			if m.mesh.get_surface_count()!=1:return false
			var shell_source:StandardMaterial3D=m.mesh.surface_get_material(0) as StandardMaterial3D
			if shell_source==null or shell_source.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED:return false
			if cornea_material==null:
				cornea_source=shell_source
				cornea_material=shell_source.duplicate(false) as StandardMaterial3D
				cornea_material.metallic=0.0
				cornea_material.roughness=0.18
				cornea_material.metallic_specular=0.40
				# StandardMaterial stores sRGB; .04 is neutral *linear* scatter.
				var clearer:=Color(.04,.04,.04,shell_source.albedo_color.a).linear_to_srgb()
				clearer.a=shell_source.albedo_color.a
				cornea_material.albedo_color=clearer
			elif shell_source!=cornea_source:return false
			m.set_surface_override_material(0,cornea_material)
			cornea_count+=1
			continue
		if String(m.name) in ["Eye2_Eye_0","Eye3_Eye_0"]:opaque_eyes.append(m)
		var is_briefs:bool=String(m.name).contains("briefs")
		var is_hair:bool=String(m.name).begins_with("Groom") or String(m.name).begins_with("Taper crop")
		if is_hair:
			hair_nodes.append(m)
			if String(m.name).begins_with("Groom"):groom_source=m.mesh as ArrayMesh
		if m!=shape_mesh and not is_briefs and not is_hair:continue
		for surface in m.mesh.get_surface_count():
			var original:StandardMaterial3D=m.mesh.surface_get_material(surface) as StandardMaterial3D
			if original==null:return false
			# Shared geometry/textures, private small material state per actor.
			if m==shape_mesh:
				skin_source_material=original
				skin_material=ShaderMaterial.new()
				skin_material.shader=D7SkinShader
				skin_material.set_shader_parameter("skin_albedo_map",original.albedo_texture)
				skin_material.set_shader_parameter("skin_normal_map",original.normal_texture)
				skin_material.set_shader_parameter("skin_roughness_map",original.roughness_texture)
				skin_material.set_shader_parameter("roughness_factor",original.roughness)
				skin_material.set_shader_parameter("roughness_channel",int(original.roughness_texture_channel))
				skin_material.set_shader_parameter("normal_strength",original.normal_scale)
				skin_material.set_shader_parameter("vein_mask",D7VeinMask)
				skin_material.set_shader_parameter("beard_mask",D7BeardMask)
				neutral_face_source=m.mesh as ArrayMesh
				m.set_surface_override_material(surface,skin_material)
				driver.material_slots[0]=skin_material
			else:
				var material:StandardMaterial3D=original.duplicate(false) as StandardMaterial3D
				m.set_surface_override_material(surface,material)
				if is_briefs:briefs_materials.append(material);briefs_colors.append(original.albedo_color)
				elif is_hair:
					hair_materials.append(material);hair_colors.append(original.albedo_color)
					if String(m.name).begins_with("Groom"):groom_overrides.append(material)
	return skin_material!=null and briefs_materials.size()==3 and hair_nodes.size()==2 and opaque_eyes.size()==2 and cornea_count==2 and cornea_material!=null
func apply_appearance()->void:
	if skin_material==null:return
	var tone:int=clampi(int(driver.physique.get("tone",2)),0,Physique.TONES.size()-1)
	var outfit:Array=Cosmetics.clean(driver.visual_outfit())
	var key:Array=[tone,driver.skin_quality,driver.veins_visible,driver.hairstyle,outfit.duplicate(),driver.face_identity,driver.player_face,driver.player_beard,driver.posing_attire,driver.tournament_attire]
	if key==appearance_key:return
	appearance_key=key
	apply_player_face()
	skin_material.set_shader_parameter("beard_style",effective_beard())
	# The exact proof's neutral tone2 is unchanged; the other saved tones
	# use the same old relative complexion filters over licensed D7 maps.
	var t:Vector3=Physique.TONES[tone]/Physique.TONES[2]
	skin_material.set_shader_parameter("skin_filter",t)
	skin_material.set_shader_parameter("detail_level",driver.skin_quality)
	skin_material.set_shader_parameter("veins_enabled",driver.veins_visible)
	update_skin_physiology()
	var bottom:int=int(outfit[0]);var cloth:Color=Cosmetics.COLORS[0][bottom]
	skin_material.set_shader_parameter("pants",bottom in Cosmetics.LONG_BOTTOMS)
	skin_material.set_shader_parameter("pants_color",cloth)
	skin_material.set_shader_parameter("pants_pattern",Cosmetics.BOTTOM_PATTERNS[bottom])
	for n in briefs_materials.size():
		# Keep the original three fitted surfaces and every per-actor material.
		briefs_materials[n].albedo_color=briefs_colors[n] if bottom==0 else cloth*([1.,.70,1.15][n])
	# The licensed knit has no side panels: its woven binding follows both
	# leg openings. Give the two catalog trims distinct physical edges.
	if bottom==4: # Синие шорты · полосы
		briefs_materials[1].albedo_color=Color("#56709a")
		briefs_materials[2].albedo_color=Color("#b8d2ea")
	elif bottom==6: # Белые шорты · кант
		briefs_materials[1].albedo_color=Color("#c6cad1")
		briefs_materials[2].albedo_color=Color("#334862")
	var cap_id:int=int(outfit[2]);var phone_id:int=int(outfit[3])
	# A fitted cap/over-ear headphone cannot share space with long hair cards.
	# Keep the saved choice intact; temporarily compress to the original taper.
	var visual_style:int=effective_hair()
	var external:bool=CC0Groom.HAIR_IDS.has(visual_style)
	var accessory:bool=cap_id>0 or phone_id in [1,2,3,7,8,9]
	var style:int=1 if external and accessory else visual_style
	var active_external:bool=external and not accessory
	for m in hair_nodes:
		var combed:bool=String(m.name).begins_with("Groom")
		m.visible=not active_external and style!=0 and cap_id not in Cosmetics.CAP_HAIR_HIDDEN and (not combed or style>1)
		if combed and groom_source!=null and style>1 and not active_external:
			var styled:=D7Hair.variant(groom_source,style)
			if m.mesh!=styled:
				m.mesh=styled
				for surf:int in m.mesh.get_surface_count():m.set_surface_override_material(surf,groom_overrides[surf])
	apply_cc0_groom(active_external,visual_style)
	apply_resident_irises()
	var hair_tint:Color=Faces.HAIR_COLORS[int(driver.face_profile[8])] if driver.face_identity>=0 else Color.WHITE
	for n in hair_materials.size():
		hair_materials[n].albedo_color=hair_colors[n] if driver.face_identity<0 else hair_colors[n].lerp(hair_tint*.30,.50)
	if (cap_id>0 or phone_id>0) and not is_instance_valid(props):
		props=CosmeticProps.new();props.name="D7FittedHeadwear";add_child(props);driver.cosmetic_head=props
	if is_instance_valid(props):
		props.set_items(cap_id,phone_id)
		update_headwear()
func groom_node(old:MeshInstance3D,id:String,face:int=0,resident_id:int=-1)->MeshInstance3D:
	if id.is_empty():
		if is_instance_valid(old):old.hide()
		return old
	var m:=old
	if not is_instance_valid(m):
		m=MeshInstance3D.new();m.name="FittedCC0Groom";add_child(m)
	var resource:=CC0Groom.mesh_for(id,face,resident_id)
	if resource==null:
		m.hide();return m
	m.mesh=resource;m.material_override=CC0Groom.material_for(id,resident_id);m.show()
	return m
# Existing resident profiles store ten named beard preferences. Map these
# to supported visible geometry/masks; the original preference stays saved.
func effective_beard()->int:
	if driver.face_identity<0:return driver.player_beard
	return [0,1,2,3,4,4,4,3,3,4][int(driver.face_profile[7])]
func effective_hair()->int:
	# Preserve every saved number and bald choice. Selected resident hair
	# silhouettes gain the already-fitted original CC0 hair-card geometry.
	if driver.face_identity<0:return driver.hairstyle
	var style:int=driver.hairstyle
	if style==3 and int(driver.face_identity)%2==0:return 11
	if style==4 and int(driver.face_identity)%2==1:return 12
	if style==5 and int(driver.face_identity)%2==0:return 13
	if style==7 and int(driver.face_identity)%2==1:return 14
	if style==8 and int(driver.face_identity)%2==0:return 15
	return style
func apply_cc0_groom(hair:bool,visual_style:int)->void:
	var beard:int=effective_beard()
	var resident_id:int=driver.face_identity
	addon_hair=groom_node(addon_hair,str(CC0Groom.HAIR_IDS[visual_style]) if hair else "",driver.player_face,resident_id)
	addon_beard=groom_node(addon_beard,"viking_beard" if beard==4 else "",driver.player_face,resident_id)
	addon_moustache=groom_node(addon_moustache,"viking_moustache" if beard in [2,4] else "",driver.player_face,resident_id)
	update_groom_transform()
func update_groom_transform()->void:
	var head:int=source_id("Head")
	if head<0 or head>=targets.size():return
	var t:Transform3D=targets[head]*render_rest[head].affine_inverse()*face_turn
	for m:MeshInstance3D in [addon_hair,addon_beard,addon_moustache]:
		if is_instance_valid(m):m.transform=t
func apply_player_face()->void:
	var style:int=driver.player_face
	var resident:bool=driver.face_identity>=0
	var use_basis:bool=resident or style>=4
	var wanted:ArrayMesh=D7Face.build(neutral_face_source,true) if use_basis else (neutral_face_source if style==0 else D7Face.build(neutral_face_source))
	if wanted==null:return
	if shape_mesh.mesh!=wanted:
		var weights:=PackedFloat32Array()
		for i in D7Face.BASE_COUNT:weights.append(shape_mesh.get_blend_shape_value(i))
		shape_mesh.mesh=wanted
		shape_mesh.set_surface_override_material(0,skin_material)
		for i in D7Face.BASE_COUNT:shape_mesh.set_blend_shape_value(i,weights[i])
	var resident_mix:PackedFloat32Array=D7Face.resident_weights(driver.face_profile if resident else D7Face.player_row(style)) if use_basis else PackedFloat32Array()
	for i in range(D7Face.BASE_COUNT,shape_mesh.get_blend_shape_count()):
		shape_mesh.set_blend_shape_value(i,resident_mix[i-D7Face.BASE_COUNT] if use_basis else (1.0 if i-D7Face.BASE_COUNT==style-1 else 0.0))
func apply_resident_irises()->void:
	if opaque_eyes.size()!=2:return
	if driver.face_identity<0:
		for eye in opaque_eyes:
			if eye.get_surface_override_material(0)!=null:eye.set_surface_override_material(0,null)
		return
	if iris_material==null:
		var original:=opaque_eyes[0].mesh.surface_get_material(0) as StandardMaterial3D
		if original==null or original.albedo_texture==null:return
		iris_material=ShaderMaterial.new()
		iris_material.shader=ResidentIris
		iris_material.set_shader_parameter("eye_atlas",original.albedo_texture)
		iris_material.set_shader_parameter("eye_roughness",original.roughness)
		iris_material.set_shader_parameter("eye_specular",original.metallic_specular)
	iris_material.set_shader_parameter("iris_tint",Faces.IRIS_COLORS[int(driver.face_profile[9])])
	for eye in opaque_eyes:
		if eye.get_surface_override_material(0)!=iris_material:eye.set_surface_override_material(0,iris_material)
func update_skin_physiology()->void:
	if skin_material==null:return
	skin_material.set_shader_parameter("pump",driver.visual_pump)
	skin_material.set_shader_parameter("sweat",driver.sweat)
	var profile:Dictionary=driver.physique
	var growth:Array=driver.render_growth if driver.render_growth.size()==6 else driver.physique_growth
	if growth.size()==6 and not profile.is_empty():
		skin_material.set_shader_parameter("body_fat",float(profile.fat))
		skin_material.set_shader_parameter("body_mass",Physique.Balance.body_mass(growth))

func update_headwear()->void:
	update_groom_transform()
	if not is_instance_valid(props):return
	var head:int=source_id("Head")
	if head<0:return
	# Separate original game accessories, not the retired body/eyes/hair.
	# Fit their neutral head frame to D7's measured broader/deeper scalp,
	# then move rigidly with the actual new visible head.
	var fit:=Transform3D(Basis.from_scale(Vector3(1.13,1.,1.25)),Vector3(0,.005,.060))
	props.transform=targets[head]*render_rest[head].affine_inverse()*fit
func hold_guarded_pose(reason:String)->void:
	held_frames+=1;consecutive_held+=1;last_reject_reason=reason
	if last_good_targets.is_empty():valid=false;return
	# Do not render an invalid target, discard a character, or instantiate
	# another body. Retain the previous verified D7 pose and retry next tick.
	# Every hold is counted, testable and diagnostically visible.
	targets=last_good_targets.duplicate();visual_leg_points=last_good_legs.duplicate();visual_hip_center=last_good_hip
	for i in targets.size():render_rig.set_bone_global_pose(i,face_turn.affine_inverse()*targets[i])
	render_rig.force_update_all_bone_transforms()
	for n in last_good_shoes.size():shoe_rig.set_bone_global_pose(n,last_good_shoes[n])
	shoe_rig.force_update_all_bone_transforms();update_headwear()
	if consecutive_held==1 or consecutive_held%60==0:push_warning("D7 retained last valid pose: "+reason)

var valid:=false
var max_primary_origin_error:=0.
var max_target_basis_error:=0.
var max_visual_leg_origin_error:=0.
var max_support_visual_origin_error:=0.
var max_support_visual_offset:=0.
const FloorHandSupport=preload("res://athlete_modules/cz_d7_floor_hand_support.gd")
var max_leg_driver_offset:=0.
var max_leg_stretch:=0.
var visual_leg_points:Dictionary={}
var visual_hip_center:=Vector3.ZERO
var visual_hip_drop:=HIP_VISUAL_DROP_MIN_M
var max_rest_origin_error:=0.
var max_rest_basis_error:=0.
var max_bind_frame_error:=0.
var max_relative_frame_error:=0.
var min_rest_determinant:=INF
var max_rest_determinant:=0.0
func basis_delta(a:Basis,b:Basis)->float:
	return maxf(maxf(a.x.distance_to(b.x),a.y.distance_to(b.y)),a.z.distance_to(b.z))
func transform_delta(a:Transform3D,b:Transform3D)->float:
	return maxf(a.origin.distance_to(b.origin),basis_delta(a.basis,b.basis))
func collect(n:Node)->void:
	if n is Skeleton3D:render_rig=n
	if n is MeshInstance3D:
		render_meshes.append(n)
		if n.name.begins_with("CZ • anatomical skin"):shape_mesh=n
	for c in n.get_children():collect(c)
func setup(model)->bool:
	driver=model
	var packed:=Asset.scene()
	if packed==null:return false
	imported=packed.instantiate() as Node3D
	if imported==null:return false
	add_child(imported);imported.transform=face_turn;collect(imported)
	if render_rig==null or shape_mesh==null or render_rig.get_bone_count()!=39 or shape_mesh.get_blend_shape_count()!=71 or driver.rig.get_bone_count()!=44:return false
	for side in 2:
		biceps_keys[side]=shape_mesh.find_blend_shape_by_name(["Flex_Biceps_L","Flex_Biceps_R"][side])
		if biceps_keys[side]<0:return false
	for i in render_rig.get_bone_count():
		render_rest.append(face_turn*render_rig.get_bone_global_rest(i));source_children.append(render_rig.get_bone_children(i))
	# The production 44-bone driver already uses an independently posed flat
	# bind skeleton. We need the same for the visual copy: hierarchy TRS under
	# a nonuniformly scaled parent cannot represent an arbitrary child rigid
	# frame (it introduces shear). Preserve all global rest frames and original
	# skin inverse binds; only flatten visual bone parenting.
	for i in render_rig.get_bone_count():render_rig.set_bone_parent(i,-1)
	for i in render_rig.get_bone_count():
		render_rig.set_bone_rest(i,face_turn.affine_inverse()*render_rest[i]);render_rig.reset_bone_pose(i)
	render_rig.force_update_all_bone_transforms()
	# Check the complete rest and inverse-bind invariants, not just joint origins.
	for i in render_rig.get_bone_count():
		var actual:Transform3D=face_turn*render_rig.get_bone_global_rest(i)
		max_rest_origin_error=maxf(max_rest_origin_error,actual.origin.distance_to(render_rest[i].origin))
		max_rest_basis_error=maxf(max_rest_basis_error,basis_delta(actual.basis,render_rest[i].basis))
		min_rest_determinant=minf(min_rest_determinant,actual.basis.determinant())
		max_rest_determinant=maxf(max_rest_determinant,actual.basis.determinant())
	max_relative_frame_error=transform_delta(global_transform.affine_inverse()*render_rig.global_transform,face_turn)
	for m in render_meshes:
		max_relative_frame_error=maxf(max_relative_frame_error,transform_delta(render_rig.global_transform.affine_inverse()*m.global_transform,Transform3D.IDENTITY))
		if m.skin==null:return false
		for j in m.skin.get_bind_count():
			var b:int=m.skin.get_bind_bone(j)
			if b<0:b=render_rig.find_bone(m.skin.get_bind_name(j))
			if b<0:return false
			max_bind_frame_error=maxf(max_bind_frame_error,transform_delta(render_rig.get_bone_global_rest(b)*m.skin.get_bind_pose(j),Transform3D.IDENTITY))
	print("CZ_D7_REST_GUARD origin=",max_rest_origin_error," basis=",max_rest_basis_error," det=",min_rest_determinant,"..",max_rest_determinant," bind=",max_bind_frame_error," relative=",max_relative_frame_error)
	if maxf(maxf(max_rest_origin_error,max_rest_basis_error),maxf(max_bind_frame_error,max_relative_frame_error))>.0005:return false
	targets.resize(render_rest.size())
	# Source faces +Z, game faces -Z. After the rigid yaw the source L is
	# negative X, so match by transformed side, never by label alone.
	for pair in [["L",2,5,14],["R",8,11,29]]:
		var side:String=pair[0];var arm:int=pair[1];var leg:int=pair[2];var finger:int=pair[3]
		for k in range(3):mapping[render_rig.find_bone(["UpperArm","Forearm","Hand"][k]+"."+side)]=arm+k
		for k in range(3):mapping[render_rig.find_bone(["Thigh","Shin","Foot"][k]+"."+side)]=leg+k
		for digit in range(5):
			for seg in range(2):mapping[render_rig.find_bone(["Thumb","Index","Middle","Ring","Little"][digit]+"_0"+str(seg+1)+"."+side)]=finger+digit*3+seg
	if mapping.has(-1) or mapping.size()!=32:return false
	for m in render_meshes:m.custom_aabb=AABB(Vector3(-2,-1,-2),Vector3(4,5,4))
	if not setup_visual_shoes() or not setup_appearance():return false
	valid=true
	update_from_driver()
	if not valid:return false
	# No legacy body surface exists; only source D7 and actual footwear.
	assert(driver.body.mesh==null)
	apply_appearance()
	print("CZ_D7_ACTIVE render_bones=",render_rig.get_bone_count()," player_driver=",driver.rig.get_bone_count()," shapes=",shape_mesh.get_blend_shape_count()," meshes=",render_meshes.size())
	return true
func source_id(n:String)->int:return render_rig.find_bone(n)
func driver_basis(i:int,control:int)->Basis:
	var src:Basis=render_rest[i].basis.orthonormalized()
	var neutral:Basis=driver.rig.get_bone_rest(control).basis.orthonormalized()
	var current:Basis=driver.rig.get_bone_global_pose(control).basis.orthonormalized()
	# Preserve source roll relative to the legacy anatomical rest axes, but
	# force the rendered longitudinal axis to the live gameplay control.
	var aligned:=Basis(Quaternion(src.y.normalized(),neutral.y.normalized()))*src
	return (current*neutral.transposed()*aligned).orthonormalized()
func prepare_visual_legs(up:Vector3)->void:
	# Owner-approved 167cm direction is exact; taller bodies receive a
	# small continuous extra torso proportion, not disproportionately
	# long legs. Actual height, feet, groups and the 44 driver are intact.
	var height_cm:float=driver.stature*178.
	visual_hip_drop=lerpf(HIP_VISUAL_DROP_MIN_M,HIP_VISUAL_DROP_MAX_M,smoothstep(167.,195.,height_cm))
	visual_leg_points.clear()
	max_leg_driver_offset=0.;max_leg_stretch=0.
	visual_hip_center=Vector3.ZERO
	max_visual_ankle_offset=0.
	var actor=driver.get_parent()
	var tuck_active:bool=is_instance_valid(actor) and (actor.motion_mode in [10,12] or (actor.motion_mode==-1 and actor.return_mode in [10,12] and not actor.return_source.is_empty()))
	for control in [5,11]:
		var side:String="L" if control==5 else "R"
		var h0:Vector3=driver.rig.get_bone_global_pose(control).origin
		var k0:Vector3=driver.rig.get_bone_global_pose(control+1).origin
		var ankle:Vector3=driver.rig.get_bone_global_pose(control+2).origin
		# Lower the visual hip with the anatomical torso, not the world, so
		# bench and floor positions retain the intended longitudinal motion.
		# Keep the real ankle/sole target and bend plane; solve a shorter
		# source-proportioned chain rather than scaling the rendered actor.
		var hip:Vector3=h0-up*visual_hip_drop
		var src_thigh:float=render_rest[source_id("Thigh."+side)].origin.distance_to(render_rest[source_id("Shin."+side)].origin)
		var src_shin:float=render_rest[source_id("Shin."+side)].origin.distance_to(render_rest[source_id("Foot."+side)].origin)
		var old_thigh:float=driver.rig.get_bone_rest(control).origin.distance_to(driver.rig.get_bone_rest(control+1).origin)
		var old_shin:float=driver.rig.get_bone_rest(control+1).origin.distance_to(driver.rig.get_bone_rest(control+2).origin)
		var preferred_knee:Vector3=k0
		# Tucked front levers have airborne feet. The legacy folded leg
		# can place its ankle almost in the lowered D7 hip, flipping the
		# two-link plane. Blend the visual endpoint toward source-length
		# forward kinematics only as the actual knee folds deeply. Shoes
		# follow the same visible endpoint, never the hidden old foot.
		if tuck_active:
			var d0:Vector3=(k0-h0).normalized();var d1:Vector3=(ankle-k0).normalized()
			if d0.length_squared()>.9 and d1.length_squared()>.9:
				var fold:float=smoothstep(.70,1.70,d0.angle_to(d1))
				var src_total:float=old_thigh+old_shin-visual_hip_drop
				var l0:float=src_total*src_thigh/(src_thigh+src_shin)
				var fk_knee:Vector3=hip+d0*l0
				var fk_ankle:Vector3=fk_knee+d1*(src_total-l0)
				ankle=ankle.lerp(fk_ankle,fold);preferred_knee=k0.lerp(fk_knee,fold)
				max_visual_ankle_offset=maxf(max_visual_ankle_offset,ankle.distance_to(driver.rig.get_bone_global_pose(control+2).origin))
		# A physical fall/get-up can briefly ask the shorter visual D7 leg
		# to reach farther than its licensed source joints permit. Keep the
		# actual support height and rigid shoe, move only the visible free
		# endpoint minimally in the floor plane instead of stretching skin
		# or retaining a frozen frame. No controller target is changed.
		if is_instance_valid(actor) and actor.motion_mode==actor.MOTION_FALL:
			var reach_limit:float=(src_thigh+src_shin)*1.349-.004
			var reach:Vector3=ankle-hip
			if reach.length()>reach_limit:
				var flat:=Vector2(reach.x,reach.z)
				if absf(reach.y)<reach_limit and flat.length_squared()>.000001:
					var radius:float=sqrt(maxf(0.,reach_limit*reach_limit-reach.y*reach.y))
					var bounded:Vector2=flat.normalized()*radius
					ankle.x=hip.x+bounded.x;ankle.z=hip.z+bounded.y
					# Actual shoe basis/y remains exact; true sole floor height
					# cannot change under a horizontal endpoint adjustment.
					max_visual_ankle_offset=maxf(max_visual_ankle_offset,ankle.distance_to(driver.rig.get_bone_global_pose(control+2).origin))
		var delta:Vector3=ankle-hip
		var distance:float=maxf(delta.length(),.0001)
		var axis:Vector3=delta/distance
		var pole:Vector3=preferred_knee-hip-axis*(preferred_knee-hip).dot(axis)
		if pole.length_squared()<.000001:
			pole=driver.rig.get_bone_global_pose(control).basis.z
			pole-=axis*pole.dot(axis)
		if pole.length_squared()<.000001:
			pole=axis.cross(Vector3.RIGHT)
		pole=pole.normalized()
		var total:float=maxf(old_thigh+old_shin-visual_hip_drop,distance+.004)
		var thigh_length:float=total*src_thigh/(src_thigh+src_shin)
		var shin_length:float=total-thigh_length
		var along:float=(thigh_length*thigh_length-shin_length*shin_length+distance*distance)/(2.*distance)
		var bend:float=sqrt(maxf(0.,thigh_length*thigh_length-along*along))
		var knee:Vector3=hip+axis*along+pole*bend
		visual_leg_points[control]=hip;visual_leg_points[control+1]=knee;visual_leg_points[control+2]=ankle
		visual_hip_center+=hip*.5
		max_leg_driver_offset=maxf(max_leg_driver_offset,maxf(hip.distance_to(h0),knee.distance_to(k0)))
		max_leg_stretch=maxf(max_leg_stretch,maxf(hip.distance_to(knee)/src_thigh,knee.distance_to(ankle)/src_shin))
func primary(i:int,control:int)->Transform3D:
	var current:Transform3D=driver.rig.get_bone_global_pose(control)
	if control in [5,6,11,12]:
		var origin:Vector3=visual_leg_points[control]
		var delta:Vector3=visual_leg_points[control+1]-origin
		var frame:Basis=driver_basis(i,control)
		frame=Basis(Quaternion(frame.y.normalized(),delta.normalized()))*frame
		var child:int=source_children[i][0]
		var source_length:float=render_rest[child].origin.distance_to(render_rest[i].origin)
		frame.y*=clampf(delta.length()/source_length,.67,1.35)
		return Transform3D(frame,origin)
	# Only the two fitted feet: their rest mesh now lies in the same
	# neutral last as the legacy shoes, so use exactly the shoe's rigid
	# control rotation delta. No hidden geometry or independent foot roll.
	if control in [7,13]:
		current=visual_foot_driver(control)
		var shoe_rest:Basis=driver.rig.get_bone_rest(control).basis.orthonormalized()
		var source_frame:Basis=render_rest[i].basis.orthonormalized()
		return Transform3D(current.basis.orthonormalized()*shoe_rest.transposed()*source_frame,visual_leg_points[control])
	var frame:=driver_basis(i,control)
	var children:PackedInt32Array=source_children[i]
	if children.size()>0:
		var child:int=children[0]
		if mapping.has(child) and int(mapping[child])==control+1:
			var src_len:float=render_rest[child].origin.distance_to(render_rest[i].origin)
			var dst_len:float=driver.rig.get_bone_global_pose(control+1).origin.distance_to(current.origin)
			if src_len>.0001:frame.y*=clampf(dst_len/src_len,.67,1.35)
	return Transform3D(frame,current.origin)
# D7's measured settled, flat palm extends 10.7 normalized mm below
# the old floor-statical reference. Align the *entire visual rig* to its
# support plane only while both shoes are safely airborne. This preserves
# every internal skin contact, joint, driver target and gameplay position.
const SettledMat=preload("res://athlete_modules/visual_mat_support.gd")
const SettledDistrict=preload("res://district_map.gd")
const SETTLED_PALM_INSET:=.0110
var settled_palm_lift:=0.
func align_settled_floor_support()->void:
	var actor=driver.get_parent()
	if not is_instance_valid(actor) or actor.motion_mode not in [14,15,16]:settled_palm_lift=0.;return
	for label in ["L","R"]:
		var wrist:Vector3=render_rig.to_global(render_rig.get_bone_global_pose(source_id("Hand."+label)).origin)
		if SettledMat.top_at(wrist)<.045:settled_palm_lift=0.;return
	var shoe_gap:=INF
	for n in 2:
		var tf:Transform3D=shoe_rig.global_transform*shoe_rig.get_bone_global_pose(n)
		for v:Vector3 in shoe_neutral_points[[7,13][n]]:
			var world:Vector3=tf*v;var top:=SettledMat.top_at(world)
			if SettledDistrict.COURT.has_point(Vector2(world.x,world.z)):top=maxf(top,.025)
			shoe_gap=minf(shoe_gap,world.y-top)
	# A planted foot must never be lifted for palm correction. Avoid the
	# existing rapid leg transitions: support only the settled hold, and
	# ramp in/out at a bounded speed. No root/controller position changes.
	var phase:float=float(actor.last_pose.get("gait",{}).get("exercise_phase",0.))
	var desired:=SETTLED_PALM_INSET*smoothstep(.86,.985,phase)*smoothstep(.85,1.,float(actor.last_mount))*smoothstep(.030,.070,shoe_gap) if actor.switch_source.is_empty() else 0.
	settled_palm_lift=move_toward(settled_palm_lift,desired,.12*clampf(driver.contraction_dt,1./120.,.10))
	if shoe_gap<=.030:settled_palm_lift=0.
	position.y=settled_palm_lift

const BarGrip=preload("res://athlete_modules/cz_d7_bar_grip.gd")
func update_from_driver(grip_mode:int=-1,grip_style:int=0,grip_contact:float=0.)->void:
	if not valid:return
	position.y=0.
	driver.rig.force_update_all_bone_transforms()
	var torso:Transform3D=driver.rig.get_bone_global_pose(0)
	var head:Transform3D=driver.rig.get_bone_global_pose(1)
	var up:Vector3=torso.basis.y.normalized()
	prepare_visual_legs(up)
	if max_leg_stretch>1.35 or max_leg_driver_offset>.30 or max_visual_ankle_offset>.25:
		hold_guarded_pose("leg target "+str([max_leg_stretch,max_leg_driver_offset,max_visual_ankle_offset]));return
	var pelvis:=torso.origin-up*(.027+visual_hip_drop)
	var source_pelvis:float=render_rest[source_id("Pelvis")].origin.y
	var source_neck:float=render_rest[source_id("Neck")].origin.y
	var span:float=source_neck-source_pelvis
	var torso_length:float=pelvis.distance_to(head.origin)
	# At settled standing, restore a mild version of the licensed source's
	# cervical curve: neck leans gently forward while the face stays level.
	# This only changes the two visible neck/head transforms, never IK or
	# the 44 controls and never a mounted or social animation.
	var actor=driver.get_parent()
	var neutral_idle:float=0.0
	if is_instance_valid(actor) and actor.motion_mode==-1 and actor.return_source.is_empty():
		neutral_idle=clampf(float(actor.last_pose.get("gait",{}).get("neutral_idle",0.0)),0.,1.)
	var neck_rest_delta:Vector3=render_rest[source_id("Head")].origin-render_rest[source_id("Neck")].origin
	var neck_span:Vector3=head.basis.y.normalized()*neck_rest_delta.length()
	if neutral_idle>0.00001:
		var neutral_span:Vector3=(up*neck_rest_delta.y+torso.basis.z.normalized()*neck_rest_delta.z).normalized()*neck_rest_delta.length()
		neck_span=neck_span.lerp(neutral_span,neutral_idle*0.60).normalized()*neck_rest_delta.length()
	max_primary_origin_error=0.;max_visual_leg_origin_error=0.
	for i in render_rest.size():
		var name:String=render_rig.get_bone_name(i)
		var t:Transform3D
		if mapping.has(i):
			var control:int=mapping[i];t=primary(i,control)
		elif name in ["Pelvis","Spine","Chest","Neck"]:
			var source_t:float=(render_rest[i].origin.y-source_pelvis)/maxf(span,.0001)
			var frame:=driver_basis(i,0);frame.y*=clampf(torso_length/span,.70,1.30)
			if name=="Neck" and neutral_idle>0.00001:
				frame=Basis(Quaternion(frame.y.normalized(),frame.y.normalized().lerp(neck_span.normalized(),neutral_idle*.70).normalized()))*frame
			t=Transform3D(frame,pelvis.lerp(head.origin,source_t))
		elif name=="Head":
			var src_off:float=render_rest[i].origin.distance_to(render_rest[source_id("Neck")].origin)
			t=Transform3D(driver_basis(i,1),head.origin+head.basis.y.normalized()*src_off)
			if neutral_idle>0.00001:
				# Separate head attitude from the natural cervical curve.
				# Keep existing idle gaze yaw and align the face gently level.
				var level:Vector3=t.basis.y.normalized().lerp(Vector3.UP,neutral_idle*.65).normalized()
				t.basis=Basis(Quaternion(t.basis.y.normalized(),level))*t.basis
				t.origin=head.origin+neck_span
		elif name.begins_with("Clavicle"):
			var control:int=2 if name.ends_with(".L") else 8
			var dst:Vector3=driver.rig.get_bone_global_pose(control).origin
			var inner:Vector3=head.origin+(dst-head.origin)*.16
			# A small sternoclavicular rise retains the anatomical collarbone
			# slope without moving the actual shoulder or arm endpoints.
			if neutral_idle>0.00001:inner+=up*(.003*neutral_idle)
			var axis:Vector3=(dst-inner).normalized()
			var frame:=driver_basis(i,0)
			frame=Basis(Quaternion(frame.y.normalized(),axis))*frame
			t=Transform3D(frame,inner)
		else:
			hold_guarded_pose("unmapped visible joint "+name);return
		if not t.is_finite():hold_guarded_pose("nonfinite visible joint "+name);return
		targets[i]=t
	if paired_eye_focus!=null:paired_eye_focus.apply_chain(targets,source_id("Neck"),source_id("Head"))
	var support_changed:Dictionary=FloorHandSupport.apply(targets,render_rig,driver.get_parent(),visual_hip_center)
	max_support_visual_origin_error=0.;max_support_visual_offset=0.
	for i in support_changed:max_support_visual_offset=maxf(max_support_visual_offset,float(support_changed[i]))
	if max_support_visual_offset>.085:
		hold_guarded_pose("mat hand support offset "+str(max_support_visual_offset));return
	var grip_changed:Dictionary=BarGrip.apply(targets,render_rig,driver,driver.stature*178.,grip_mode,grip_style,grip_contact)
	for j in grip_changed:
		# A rigid finger chain can travel farther at its distal endpoint than
		# the floor-support translation; bound the dedicated correction only.
		if float(grip_changed[j])>.14:hold_guarded_pose("bar grip visual offset "+str(grip_changed[j]));return
	support_changed.merge(grip_changed)
	# Set global bone poses in parent-before-child order, in the unturned
	# imported skeleton space. No inverse access to or writes on game rig.
	for i in targets.size():render_rig.set_bone_global_pose(i,face_turn.affine_inverse()*targets[i])
	render_rig.force_update_all_bone_transforms()
	max_target_basis_error=0.
	for i in targets.size():
		var actual_frame:Transform3D=face_turn*render_rig.get_bone_global_pose(i)
		max_target_basis_error=maxf(max_target_basis_error,basis_delta(actual_frame.basis,targets[i].basis))
	for i in mapping:
		var control:int=mapping[i]
		var actual:Vector3=(face_turn*render_rig.get_bone_global_pose(i)).origin
		if control in [5,6,7,11,12,13]:
			max_visual_leg_origin_error=maxf(max_visual_leg_origin_error,actual.distance_to(Vector3(visual_leg_points[control])))
		elif support_changed.has(i):max_support_visual_origin_error=maxf(max_support_visual_origin_error,actual.distance_to(targets[i].origin))
		else:max_primary_origin_error=maxf(max_primary_origin_error,actual.distance_to(driver.rig.get_bone_global_pose(control).origin))
	if max_primary_origin_error>.004 or max_visual_leg_origin_error>.004 or max_support_visual_origin_error>.004 or max_target_basis_error>.001:
		hold_guarded_pose("frame error "+str([max_primary_origin_error,max_visual_leg_origin_error,max_support_visual_origin_error,max_target_basis_error]));return
	update_visual_shoes();update_headwear()
	last_good_targets=targets.duplicate();last_good_legs=visual_leg_points.duplicate();last_good_hip=visual_hip_center
	last_good_shoes.clear()
	for n in 2:last_good_shoes.append(shoe_rig.get_bone_global_pose(n))
	consecutive_held=0
	update_shape()
	update_biceps_flex()
	align_settled_floor_support()

func update_biceps_flex()->void:
	# Called only after committing a valid pose. No tree writes from IK jobs,
	# no pump or lasting growth, and no mesh/parameter lookup per frame.
	# The preacher pad supports both elbows. The authored key crosses extra
	# upholstery triangles here even at low weights; keep the original skin
	# until the supported pose (including a blended exit) has actually ended.
	var actor=driver.get_parent()
	var supported:bool=actor.motion_mode==Physique.Balance.Iron.SCOTT or (actor.motion_mode==-1 and actor.return_mode==Physique.Balance.Iron.SCOTT and not actor.return_source.is_empty())
	if not supported and not actor.switch_source.is_empty():
		supported=int(actor.switch_source.get("gait",{}).get("tool_kind",-1))==Physique.Balance.Iron.SCOTT
	for side in 2:
		var load_value:float=driver.muscle_activation[11+side]
		var weight:float=clampf(load_value,0.,1.)*BICEPS_FLEX_LIMIT if not supported and is_finite(load_value) else 0.
		# Below a five-micrometre displacement return the mesh to exact rest.
		if weight<.00025:weight=0.
		if weight==last_biceps_weight[side] or (weight>0. and absf(weight-last_biceps_weight[side])<.0001):continue
		shape_mesh.set_blend_shape_value(biceps_keys[side],weight)
		last_biceps_weight[side]=weight

func write_shape(key:String,value:float)->void:
	for m in render_meshes:
		for i in m.get_blend_shape_count():
			if String(m.mesh.get_blend_shape_name(i))==key:
				m.set_blend_shape_value(i,value);break
# Only finite canonical inputs may use the fast path. For a malformed or
# partially supplied legacy profile, the old numeric handling still executes
# every time; no cache entry can hide such data or a later correction.
func shape_inputs_cacheable(profile:Dictionary,growth:Array,profile_growth:Array,stature:float)->bool:
	if profile.size()!=3 or not profile.has("tone") or not profile.has("fat") or not profile.has("groups") or not is_finite(stature):return false
	var groups:Variant=profile.groups
	if not groups is Array or groups.size()!=16 or growth.size()!=6 or profile_growth.size() not in [0,6]:return false
	for scalar in [profile.tone,profile.fat]:
		if not (scalar is float or scalar is int) or not is_finite(float(scalar)):return false
	for row:Array in [growth,profile_growth,groups]:
		for value in row:
			if not (value is float or value is int) or not is_finite(float(value)):return false
	return true

func update_shape(force_recompute:bool=false)->void:
	var profile:Dictionary=driver.physique
	var growth:Array=driver.render_growth if driver.render_growth.size()==6 else driver.physique_growth
	if growth.size()!=6 or profile.is_empty():
		shape_input_cached=false
		return
	var profile_growth:Array=driver.physique_growth
	var identity:int=driver.face_identity
	var stature:float=driver.stature
	var source:Mesh=shape_mesh.mesh if is_instance_valid(shape_mesh) else null
	# The original last_shape remains authoritative, including its explicit
	# invalidation. A changed mesh/rig/actor or input always runs the old path.
	if not force_recompute and shape_input_cached and cached_shape_result==last_shape and cached_shape_owner==driver and cached_shape_rig==render_rig and cached_shape_instance==shape_mesh and cached_shape_source==source and cached_shape_identity==identity and cached_shape_stature==stature and cached_shape_profile==profile and cached_shape_growth==growth and cached_shape_profile_growth==profile_growth:return
	shape_input_cached=false
	shape_input_evaluations+=1
	var raw_profile:Dictionary=profile
	if not driver.explicit_shape_for(growth):
		# Render-only fallback for legacy preview callers, not the user-facing
		# old model. Preserve complexion/fat and derive regional values from
		# the actual supplied six growth stats only when no matching explicit
		# body composition was provided.
		profile=Physique.clean({"fat":profile.fat,"tone":profile.tone},growth,driver.face_identity)
	var groups:Array=Physique.region_values(profile)
	var shape:Array=groups.duplicate();shape.append(float(profile.fat));shape.append(Physique.Balance.body_mass(growth));shape.append(driver.stature)
	if source!=null and is_instance_valid(render_rig) and shape_inputs_cacheable(raw_profile,growth,profile_growth,stature):
		shape_input_cached=true;cached_shape_owner=driver;cached_shape_rig=render_rig;cached_shape_instance=shape_mesh;cached_shape_source=source
		cached_shape_identity=identity;cached_shape_stature=stature;cached_shape_profile=raw_profile.duplicate(true)
		cached_shape_growth=growth.duplicate();cached_shape_profile_growth=profile_growth.duplicate();cached_shape_result=shape.duplicate()
	if shape==last_shape:return
	last_shape=shape
	update_skin_physiology()
	for i in GROUPS.size():write_shape(GROUPS[i],clampf(float(groups[i])/1.6,0.,1.))
	# Additional height calibration is a separate lower-limb-only source
	# shape (including garment); original Legs still drives independently.
	var leg_development:float=clampf(float(groups[7])/1.6,0.,1.)
	write_shape("LegsStatureCalibrated",leg_development*(pow(clampf(driver.stature,.90,1.10),-1.5)-1.))
	var arm:float=(float(groups[4])+float(groups[5])+float(groups[6]))/4.8
	write_shape("ArmContinuity",clampf(arm,0.,1.))
	# Provisional geometry calibration for existing production range only.
	# No promise of signed 5–26%/160kg or D7 vein/pose-specific corrections.
	var fat:float=clampf(float(profile.fat),5.,26.)
	var kg:float=Physique.Balance.body_mass(growth)
	for f in range(5,27):write_shape("Low50_Fat%02d"%f,0.)
	# Keep the individually sculpted novice skin at 50 kg. The first F2
	# anchor above it (60 kg) and every heavier body retain their old form.
	# C² endpoints avoid a pop or a new velocity kink on crossing either end.
	var t:=clampf((kg-50.)/10.,0.,1.)
	var developed:=t*t*t*(t*(t*6.-15.)+10.)
	# Briefs share Adipose but have no Low50 keys: both start/end at their
	# authored weights, with exactly the same intermediate blend as the skin.
	write_shape("Adipose",developed*((fat-12.)/14.))
	if developed<1.:
		var lo:int=floori(fat);var hi:int=ceili(fat)
		var novice:=1.-developed
		if lo!=12:write_shape("Low50_Fat%02d"%lo,novice*(1.-(fat-lo)))
		if hi!=lo and hi!=12:write_shape("Low50_Fat%02d"%hi,novice*(fat-lo))
