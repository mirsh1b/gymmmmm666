extends SceneTree
const Physique = preload("res://anatomical_physique.gd")
const Athlete = preload("res://athlete.gd")
const BodyModel = preload("res://body_model.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func close_to(a: float, b: float) -> bool:
	return absf(a - b) < 0.000001

func _run() -> void:
	var growth: Array = [1.0, 1.0, 1.0, 1.0, 1.0, 1.0]
	var groups: Array = [
		0.20, 0.30, 0.40, 0.50, 0.60, 0.70, 0.80, 0.90,
		1.00, 1.10, 1.20, 1.30, 1.40, 1.50, 1.55, 1.60
	]
	var athlete := Athlete.new()
	root.add_child(athlete)
	athlete.walk(0.0, 0.0, growth)
	var model = athlete.anatomical_model
	check(is_instance_valid(model) and model.loaded, "Anatomical model loads for group-channel test")
	if not is_instance_valid(model) or not model.loaded:
		athlete.queue_free()
		await process_frame
		quit(1)
		return

	model.set_physiology(Physique.zero6(), 0.0)
	model.muscle_flex.fill(0.0)
	model.muscle_activation.fill(0.0)
	model.muscle_velocity.fill(0.0)
	model.set_physique({"tone": 3, "fat": 12.0, "groups": groups}, growth)
	model.update_growth(growth)
	var mesh_before: ArrayMesh = model.body.mesh
	var rig_bones: int = model.rig.get_bone_count()
	var mesh_builds: int = BodyModel.mesh_build_count
	model.refresh_muscle_uniforms(true)
	var material: ShaderMaterial = model.material_slots[0] as ShaderMaterial
	var m0: Vector4 = material.get_shader_parameter("muscle_0")
	var m1: Vector4 = material.get_shader_parameter("muscle_1")
	var m2: Vector4 = material.get_shader_parameter("muscle_2")
	var m3: Vector4 = material.get_shader_parameter("muscle_3")
	var density: float = model.density_radius()
	check(close_to(m0.x, groups[0] * 0.015 * density), "Chest channel reaches the first GPU slot")
	check(close_to(m0.y, groups[1] * 0.015 * density), "Lat channel reaches the second GPU slot")
	check(close_to(m0.z, groups[2] * 0.015 * density), "Trap channel reaches the third GPU slot")
	check(close_to(m0.w, groups[3] * 0.015 * density), "Abdominal channel reaches the fourth GPU slot")
	check(close_to(m1.x, groups[4] * 0.015 * density) and close_to(m1.y, groups[5] * 0.015 * density), "Oblique and glute channels remain independent")
	check(close_to(m1.z, groups[6] * 0.015 * density) and close_to(m1.w, groups[7] * 0.015 * density), "Quad and hamstring channels remain independent")
	check(close_to(m2.x, groups[8] * 0.015 * density), "Calf channel reaches the GPU")
	check(close_to(m2.y, groups[9] * 0.015 * density) and close_to(m2.z, groups[10] * 0.015 * density), "Left and right deltoids are independently driven")
	check(close_to(m2.w, groups[11] * 0.015 * density) and close_to(m3.x, groups[12] * 0.015 * density), "Left and right biceps are independently driven")
	check(close_to(m3.y, groups[13] * 0.015 * density) and close_to(m3.z, groups[14] * 0.015 * density), "Left and right triceps are independently driven")
	check(close_to(m3.w, groups[15] * 0.015 * density), "Forearm channel reaches the GPU")
	check(m2.y < m2.z and m2.w < m3.y, "Asymmetric muscle values survive channel packing")
	check(model.body.mesh == mesh_before, "Stable leg profile retains shared body geometry")
	check(BodyModel.mesh_build_count == mesh_builds, "Muscle profile does not add a mesh build")
	check(model.rig.get_bone_count() == rig_bones, "Muscle profile preserves the existing skeleton")
	check(close_to(Physique.Balance.body_mass(growth), 100.0), "Independent muscle channels do not change body mass")
	if failures>0:
		print("Physique GPU debug density=",density," physique_groups=",model.physique.groups," activation=",model.muscle_activation," pump=",model.local_pump," uniforms=",[m0,m1,m2,m3]," cached=",model.last_muscle_uniforms)
	var default_scale: Variant = material.get_shader_parameter("muscle_scale")
	var default_clay: Variant = material.get_shader_parameter("clay_preview")
	check(default_scale != null and close_to(float(default_scale), 1.55), "In-game muscle scale defaults to approved 1.55")
	check(default_clay == null or not bool(default_clay), "Clay preview is disabled in the game by default")

	var packet: Array = model.physique_packet()
	check(packet.size() == 25, "Sixteen muscle groups remain inside the existing appearance packet")
	check(Physique.unpack(packet, growth) == model.physique, "All muscle channels survive appearance packet roundtrip")

	var updated_groups: Array = groups.duplicate()
	updated_groups[1] = 0.70
	model.set_physique({"tone": 3, "fat": 12.0, "groups": updated_groups}, growth)
	model.refresh_muscle_uniforms(true)
	var updated_m0: Vector4 = material.get_shader_parameter("muscle_0")
	check(close_to(updated_m0.x, m0.x) and updated_m0.y > m0.y, "Changing lats does not inflate the chest channel")
	check(close_to(updated_m0.z, m0.z) and close_to(updated_m0.w, m0.w), "Unchanged torso channels remain unchanged")
	var regional_mesh:ArrayMesh=model.source_body_mesh
	var regional_builds:int=BodyModel.mesh_build_count
	check(regional_mesh!=mesh_before,"Changing lasting back development deforms actual torso")
	# Rectus and oblique groups retain the praised independent shader shape without
	# rebuilding the already updated back mesh.
	var baseline_core: Vector4 = material.get_shader_parameter("muscle_1")
	updated_groups[3] = 1.55
	model.set_physique({"tone": 3, "fat": 12.0, "groups": updated_groups}, growth)
	model.refresh_muscle_uniforms(true)
	var rectus_m0: Vector4 = material.get_shader_parameter("muscle_0")
	var rectus_m1: Vector4 = material.get_shader_parameter("muscle_1")
	check(rectus_m0.w > updated_m0.w and close_to(rectus_m1.x, baseline_core.x), "Rectus growth must not inflate obliques")
	updated_groups[4] = 1.55
	model.set_physique({"tone": 3, "fat": 12.0, "groups": updated_groups}, growth)
	model.refresh_muscle_uniforms(true)
	var oblique_m0: Vector4 = material.get_shader_parameter("muscle_0")
	var oblique_m1: Vector4 = material.get_shader_parameter("muscle_1")
	check(oblique_m1.x > rectus_m1.x and close_to(oblique_m0.w, rectus_m0.w), "Oblique growth must not inflate rectus")
	check(model.source_body_mesh==regional_mesh and BodyModel.mesh_build_count==regional_builds,"Core contour does not rebuild shared geometry")
	check(Physique.unpack(model.physique_packet(), growth) == model.physique, "Core channels survive the appearance packet")
	material.set_shader_parameter("muscle_scale", 1.0)
	material.set_shader_parameter("clay_preview", true)
	check(close_to(float(material.get_shader_parameter("muscle_scale")), 1.0) and bool(material.get_shader_parameter("clay_preview")), "Sculpt preview controls are adjustable per material")
	check(model.source_body_mesh==regional_mesh and model.rig.get_bone_count()==rig_bones,"Sculpt preview controls do not rebuild geometry or skeleton")

	# Compare real mesh vertices, not only GPU uniforms, at fixed torso growth.
	var legs_low: Array=updated_groups.duplicate()
	for i in range(5,9):
		legs_low[i]=0.0
	model.set_physique({"tone":3,"fat":12.0,"groups":legs_low},growth)
	model.update_growth(growth)
	var low: PackedVector3Array=model.source_body_mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var low_mesh: ArrayMesh=model.source_body_mesh
	var legs_high: Array=legs_low.duplicate()
	for i in range(5,9):
		legs_high[i]=1.60
	model.set_physique({"tone":3,"fat":12.0,"groups":legs_high},growth)
	model.update_growth(growth)
	var high: PackedVector3Array=model.source_body_mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var changed_legs: int=0
	for i in range(low.size()):
		var y: float=model.base_vertices[i].y
		var delta: float=low[i].distance_to(high[i])
		if y>1.05:
			check(delta<0.00001,"Leg training must not change upper torso geometry")
		elif y>0.17 and y<0.85 and delta>0.003:
			changed_legs+=1
	check(changed_legs>100,"Trained legs have independent real mesh volume")
	model.set_physique({"tone":3,"fat":12.0,"groups":legs_low},growth)
	model.update_growth(growth)
	check(model.source_body_mesh==low_mesh,"Identical leg profile reuses immutable mesh")
	const Sculpt=preload("res://body_surface_sculpt.gd")
	var right:=Vector3(0.29,1.32,-0.07)
	var left:=Vector3(-right.x,right.y,right.z)
	var r: Vector3=Sculpt.offset(right,8,1.0)
	var l: Vector3=Sculpt.offset(left,2,1.0)
	check(r.length()>0.0001 and (r*Vector3(-1,1,1)).distance_to(l)<0.000001,"Left and right sculpt are mirror symmetric")
	# The correction is a bounded radial subtraction, not a new overall scale.
	var shin_a:=Vector3(0.1553082,0.5164645,-0.0313106)
	var shin_b:=Vector3(0.1999373,0.0736461,-0.0192598)
	var sample: Vector3=shin_a.lerp(shin_b,0.40)+Vector3.BACK*0.06
	var expanded: Vector3=sample+Vector3.BACK*0.05
	var trim: Vector3=Sculpt.trim_bulge(sample,expanded,12,1.0)
	check(trim.dot(Vector3.BACK)<0.0 and trim.length()<0.0251,"Calf correction reduces excess radius without inverting contour")
	check(Sculpt.trim_bulge(sample,expanded,12,0.0)==Vector3.ZERO,"Neutral body never loses calf volume")
	check(Sculpt.trim_bulge(sample,expanded,13,1.0)==Vector3.ZERO,"Foot remains unaffected")
	var mirror:=Vector3(-1,1,1)
	check((trim*mirror).distance_to(Sculpt.trim_bulge(sample*mirror,expanded*mirror,6,1.0))<0.000001,"Calf correction is mirror symmetric")
	var ankle_sample: Vector3=shin_a.lerp(shin_b,0.99)+Vector3.BACK*0.04
	check(Sculpt.trim_bulge(ankle_sample,ankle_sample+Vector3.BACK*0.05,12,1.0).length()<0.000001,"Trim fades completely before ankle joint")
	# Shape corrections operate only on the appearance mesh, not on grip,
	# footwear, or the user's muscle and mass channels.
	var waist_point:=Vector3(0.097,1.104,-0.030)
	var beginner: Vector3=Sculpt.flank_taper(waist_point,0.0)
	check(beginner.x>0.010 and beginner.z==0.0 and beginner.y==0.0,"Starter taper restores lateral width only")
	check(Sculpt.flank_taper(waist_point*mirror,0.0).is_equal_approx(beginner*mirror),"Mirrored waist taper")
	check(Sculpt.flank_taper(waist_point,0.5)==Vector3.ZERO,"Starter correction releases before the middle morph")
	var thigh:=Vector3(0.184,0.676,-0.02)
	check(Sculpt.starter_leg(thigh,0.0).x>0.01 and Sculpt.starter_leg(thigh,0.5)==Vector3.ZERO,"Untrained thigh is not pinched above the knee")
	for point in [shin_b,shin_a,Vector3(0.112,0.950,0.004)]:
		check(Sculpt.starter_leg(point,0.0)==Vector3.ZERO,"Starter silhouette keeps leg landmarks")
	var arm_point:=Vector3(0.28,1.32,-0.060)
	var expanded_arm:=arm_point+Vector3(0.05004,0.0,-0.065)
	var arm_trim: Vector3=Sculpt.trim_bulge(arm_point,expanded_arm,8,1.0)
	check(arm_trim.z>0.0 and arm_trim.length()<=0.0271,"Bounded upper arm shaping")
	check((arm_trim*mirror).is_equal_approx(Sculpt.trim_bulge(arm_point*mirror,expanded_arm*mirror,2,1.0)),"Mirrored upper arms")
	print("Physique group profile failures=", failures)
	athlete.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)
