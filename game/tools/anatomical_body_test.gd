extends SceneTree
const P=preload("res://anatomical_physique.gd")
const A=preload("res://athlete.gd")
const Body=preload("res://body_model.gd")
const Heavy=preload("res://heavy_body_shape.gd")
var failures:=0
func _initialize() -> void:
	call_deferred("_run")
func check(ok: bool,msg: String) -> void:
	if not ok:
		failures+=1
		push_error(msg)
# Measure actual rest vertices of the torso, not the input coefficient.
func torso_section(model: Body) -> Vector2:
	var vertices: PackedVector3Array=model.body.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var lo:=Vector2(INF,INF)
	var hi:=Vector2(-INF,-INF)
	# Subdivision keeps the original vertices first. Use their actual skin
	# weights to isolate the torso and avoid clipping its outer chest contour
	# with a fixed X limit or accidentally measuring the upper arms.
	var source_count:=mini(vertices.size(),model.base_vertices.size())
	for i in range(source_count):
		var torso_weight:=0.0
		for j in range(4):
			if model.bone_indices[i*4+j]==0:
				torso_weight+=model.bone_weights[i*4+j]
		if torso_weight<0.30:
			continue
		var p: Vector3=vertices[i]
		if p.y<1.20 or p.y>1.36:
			continue
		var point:=Vector2(p.x,p.z)
		lo=lo.min(point)
		hi=hi.max(point)
	return hi-lo

func _run() -> void:
	var g: Array=[0.6,0.3,0.5,0.7,0.4,0.3]
	var p:=P.clean({},g)
	check(p.groups.size()==16 and P.NAMES.size()==16,"Sixteen independent stored groups")
	var before: Array=p.groups.duplicate()
	P.growth_step(p,[3.0,0.0,0.0,4.0,0.0,1.0],0,2,false)
	check(p.groups[11]>before[11] and p.groups[0]==before[0],"Pull dose grows biceps not pecs")
	check(p.groups[11]!=p.groups[12],"Left and right grow independently")
	var pump:=P.zero6()
	P.charge(pump,[1,0,0,1,0,0],4.0)
	check(float(pump[0])>0.0 and float(pump[1])==0.0,"Local pump is selective")
	var charged:=float(pump[0])
	P.decay(pump,65.0)
	check(absf(float(pump[0])-charged*exp(-1.0))<0.00001,"Pump decays gradually")
	var data:=P.packet(p,pump,0.7)
	check(data.size()==25 and P.unpack(data,g)==p,"Network appearance roundtrip")
	var a:=A.new()
	var b:=A.new()
	root.add_child(a)
	root.add_child(b)
	var model: Body=a.anatomical_model
	var other: Body=b.anatomical_model
	a.walk(0.0,0.0,g)
	b.walk(0.0,0.0,g)
	check(model.body.mesh==other.body.mesh,"Appearance shares immutable mesh")
	for surface in range(1,model.faces.size()):
		for index in model.faces[surface]:
			check(model.tints[index].a==0.0,"Skin displacement pinned at clothing")
	model.apply_skin_quality(3,true)
	other.apply_skin_quality(2,true)
	check(Body.shared_skin_maps.size()==3,"Three shared PBR textures")
	for uniform in ["skin_pigment_map","skin_normal_map","skin_surface_map"]:
		var texture: Texture2D=model.material_slots[0].get_shader_parameter(uniform)
		check(is_instance_valid(texture) and texture.get_size()==Vector2(512,512),"PBR texture imported at 512 resolution: "+uniform)
		if is_instance_valid(texture):
			check(texture.get_image().has_mipmaps(),"PBR texture has mipmaps: "+uniform)
			check(texture==other.material_slots[0].get_shader_parameter(uniform),"Texture shared across athletes: "+uniform)
	model.set_high_geometry(true)
	var source_vertex_count: int=model.source_body_mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size()
	var hero_vertex_count: int=model.body.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size()
	check(model.geometry_level==2 and hero_vertex_count>source_vertex_count*8,"Hero body uses two-level anatomical subdivision")
	check(model.body.mesh.get_surface_count()==model.source_body_mesh.get_surface_count(),"High-detail body preserves skin and clothing surfaces")
	var builds:=Body.mesh_build_count
	var old_rig:=model.rig.get_bone_count()
	for tone in range(8):
		p.tone=tone
		p.fat=9.0+tone*2.0
		model.set_physique(p,g)
		check(model.material_slots[0].get_shader_parameter("body_fat")==p.fat,"Saved fat reaches the native body material")
		check(model.physique_packet()[1]==p.fat,"Rendering never alters the saved physiology")
		check(model.material_slots[0].get_shader_parameter("skin_filter")==P.TONES[tone],"Skin tone applied")
	var zero:=P.clean({},[0,0,0,0,0,0]);zero.fat=9.0
	model.set_physique(zero,[0,0,0,0,0,0]);model.set_physiology([1,1,1,1,1,1],1.0)
	check(model.material_slots[0].get_shader_parameter("core_definition")==Vector2.ZERO,"Lean novice and temporary pump do not create abdominal blocks")
	var isolated:=P.clean({"fat":12.0},[1,1,1,1,1,1]);isolated.groups[3]=0.0;isolated.groups[4]=1.20
	model.set_physique(isolated,g)
	check(model.material_slots[0].get_shader_parameter("core_definition")==Vector2(0,1),"Oblique training does not silently train rectus")
	isolated.groups[3]=1.20;isolated.fat=26.0
	model.set_physique(isolated,g)
	var covered:Vector2=model.material_slots[0].get_shader_parameter("core_definition")
	check(covered.x>0.0 and covered.x<0.03 and is_equal_approx(covered.x,covered.y),"Stored fat covers even trained abdominal definition")
	model.set_physiology([0,0,0,0,0,0],0.0)
	for id in [-1,0,17,29]:
		var source:=P.clean({},g,id)
		var packet:=P.packet(source,pump,0.7)
		other.set_physique_packet(packet,g,id)
		check(other.physique_packet()==packet,"Remote/NPC saved packet retained")
		check(other.material_slots[0].get_shader_parameter("body_fat")==source.fat,"Remote/NPC uses the transmitted fat, not a local fallback")
	other.set_physique_packet([],g)
	model.set_physiology(pump,0.7)
	model.refresh_muscle_uniforms(true)
	check(float(other.material_slots[0].get_shader_parameter("sweat"))==0.0,"Sweat is per athlete")
	# A reused model can receive a new profile and an older sender's
	# appearance in one frame, without a subsequent animation tick.
	var skin: ShaderMaterial=model.material_slots[0]
	var dry:=P.clean({},g)
	var wet:=P.packet(dry,[1.0,0.2,0.3,0.4,0.5,0.6],0.85)
	model.set_physique_packet(wet,g)
	check(model.physique_packet()==wet and is_equal_approx(float(skin.get_shader_parameter("sweat")),0.85),"New shape and sweat appear together")
	for legacy in [[],wet.slice(0,24),null]:
		model.set_physique_packet(wet,g)
		var loaded_muscle: Vector4=skin.get_shader_parameter("muscle_0")
		model.set_physique_packet(legacy,g)
		check(model.physique_packet()==P.packet(dry,P.zero6(),0.0),"Legacy snapshot clears pump and sweat")
		check(float(skin.get_shader_parameter("sweat"))==0.0 and float(skin.get_shader_parameter("pump"))==0.0,"Legacy snapshot clears skin immediately")
		var rested_muscle: Vector4=skin.get_shader_parameter("muscle_0")
		check(rested_muscle.y<loaded_muscle.y,"Legacy snapshot clears lat swelling without a pose tick")
	model.set_visual_pump(0.008)
	model.set_visual_pump(0.002)
	model.set_physique_packet([],g)
	check(model.visual_pump==0.0,"Reset bypasses visual pump threshold")
	# Previous steps changed actual permanent upper-body shape as well as color.
	# Hold all groups fixed here to check that transient channels still share geometry.
	var color_only:Dictionary=model.physique.duplicate(true)
	color_only.tone=7;color_only.fat=25.0
	builds=Body.mesh_build_count
	model.set_physique(color_only,g);model.set_physiology(pump,0.4)
	check(Body.mesh_build_count==builds and model.rig.get_bone_count()==old_rig,"No geometry build for color/fat/sweat; unchanged rig")
	a.pose(0,0.0,0.0,1.0,0.0,g)
	var straight:=float(model.muscle_flex[11])
	a.pose(0,1.0,0.0,1.0,0.0,g)
	check(float(model.muscle_flex[11])>straight,"Biceps flex on actual pullup")
	check(model.last_target_errors[0]<0.04 and model.last_target_errors[1]<0.04,"Grip remains stable")
	# Rest-space contour checks for the new base-body sculpt layer.
	const Sculpt=preload("res://body_surface_sculpt.gd")
	var chest_sculpt: Vector3=Sculpt.offset(Vector3(0.105,1.33,-0.08),0,1.0)
	var ab_sculpt: Vector3=Sculpt.offset(Vector3(0.052,1.105,-0.08),0,1.0)
	var back_sculpt: Vector3=Sculpt.offset(Vector3(0.155,1.24,0.08),0,1.0)
	check(chest_sculpt.z< -0.003,"Base sculpt adds a distinct pectoral surface plane")
	check(absf(ab_sculpt.z)<0.0008,"Shared mesh may not carve rectus rows independently of the appearance")
	check(back_sculpt.z>0.002,"Base sculpt refines latissimus surface from the rear")
	check(Sculpt.offset(Vector3(0.5,1.1,0),4,1.0)==Vector3.ZERO,"Base sculpt never changes hands")
	check(Sculpt.offset(Vector3(0.5,0.05,0),7,1.0)==Vector3.ZERO,"Base sculpt never changes feet")
	check(Sculpt.offset(Vector3(0.0,1.66,0),0,1.0)==Vector3.ZERO,"Base sculpt leaves the head and face untouched")
	var maxed: Array=[1.6,1.6,1.6,1.6,1.6,1.6]
	var previous: Array=[1.0,1.0,1.0,1.0,1.0,1.0]
	check(is_equal_approx(P.Balance.body_mass(previous),100.0),"Existing 100 kg saves keep mass")
	check(is_equal_approx(P.Balance.body_mass(maxed),130.0),"New max mass is 130")
	check(P.Balance.muscle_gain(1.0,10)>0.0 and P.Balance.muscle_gain(1.6,10)==0.0,"Progress continues past legacy cap")
	a.set_height_cm(178)
	# Width and depth must both grow through the second authored morph.
	# In particular, too strong a contour taper can invert depth at 85–95 kg.
	var last_section:=Vector2.ZERO
	for index in range(10,21):
		var g_step: float=index*0.05
		a.walk(0.0,0.0,[g_step,g_step,g_step,g_step,g_step,g_step])
		var section:=torso_section(model)
		check(section.x>last_section.x and section.y>last_section.y,"Chest section stays progressive through 75–100 kg")
		last_section=section
	a.walk(0.0,0.0,previous)
	var classic:=torso_section(model)
	var classic_vertices: PackedVector3Array=model.source_body_mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var classic_anchors: PackedVector3Array=model.rest_a.duplicate()
	var mid_heavy: Array=[1.3,1.3,1.3,1.3,1.3,1.3]
	a.walk(0.0,0.0,mid_heavy)
	var intermediate_section:=torso_section(model)
	var intermediate_vertices: PackedVector3Array=model.source_body_mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	a.walk(0.0,0.0,maxed)
	var elite_section:=torso_section(model)
	var elite_vertices: PackedVector3Array=model.source_body_mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	check(is_equal_approx(P.Balance.body_mass(mid_heavy),115.0),"Intermediate stage stays 115 kg")
	check(intermediate_section.x>classic.x and intermediate_section.y>classic.y,"115 kg has a distinct chest section")
	check(elite_section.x>intermediate_section.x and elite_section.y>intermediate_section.y,"130 kg grows past 115 kg")
	check(model.rest_a==classic_anchors,"Heavyweight sculpt keeps bind anchors")
	var changed:=0
	var max_delta:=0.0
	var leg_changed:=0
	var arm_changed:=0
	for i in range(elite_vertices.size()):
		var delta: float=classic_vertices[i].distance_to(elite_vertices[i])
		max_delta=maxf(max_delta,delta)
		# The heavy sculpt is layered over the independent base-surface relief.
		check(elite_vertices[i].is_finite() and delta<0.060,"Finite, bounded heavyweight displacement")
		if delta>0.003:
			changed+=1
			if model.base_vertices[i].y<0.85:
				leg_changed+=1
			if absf(model.base_vertices[i].x)>0.26 and model.base_vertices[i].y>1.0:
				arm_changed+=1
		if model.base_vertices[i].y>1.60:
			check(delta<0.00001,"Face and scalp remain identical")
		check(classic_vertices[i].distance_to(intermediate_vertices[i])<=delta+0.001,"Smooth heavy progression")
	check(changed>500 and leg_changed>100 and arm_changed>100,"Regional growth includes arms, legs and torso")
	for bone in [4,7,10,13,14,29]:
		check(Heavy.offset(Vector3(0.5,1.1,0),Vector3.ZERO,Vector3.ONE,bone,1.6)==Vector3.ZERO,"Hands, fingers and feet remain fixed")
	var pec_surface: Vector3=Heavy.torso(Vector3(0.105,1.33,-0.08),Vector3(0.105,1.33,-0.08))
	var pec_clavicular: Vector3=Heavy.torso(Vector3(0.112,1.397,-0.08),Vector3(0.112,1.397,-0.08))
	var abdominal_surface: Vector3=Heavy.torso(Vector3(0.050,1.105,-0.08),Vector3(0.050,1.105,-0.08))
	var lat_surface: Vector3=Heavy.torso(Vector3(0.155,1.24,0.08),Vector3(0.155,1.24,0.08))
	var scapular_surface: Vector3=Heavy.torso(Vector3(0.112,1.365,0.08),Vector3(0.112,1.365,0.08))
	check(pec_surface.z< -0.02 and pec_clavicular.z<0.0,"Pectoral sternocostal and clavicular bellies have real volume")
	check(abdominal_surface.z< -0.006,"Heavy abdomen retains its broad supporting volume")
	check(lat_surface.z>0.015 and scapular_surface.z>0.0,"Posterior lats and scapular shelf have real volume")
	var upper_axis: Vector3=Heavy.UPPER_B-Heavy.UPPER_A
	var upper_radial:=Vector3(0,0,-0.050)
	var upper_mid:=Heavy.UPPER_A+upper_axis*0.50+upper_radial
	var upper_joint:=Heavy.UPPER_A+upper_axis*0.94+upper_radial
	var upper_mid_belly: float=Heavy.limb(upper_mid,upper_mid,Heavy.UPPER_A,Heavy.UPPER_B,Heavy.FULL_ARM_SHIFT,0).length()
	var upper_joint_belly: float=Heavy.limb(upper_joint,upper_joint,Heavy.UPPER_A,Heavy.UPPER_B,Heavy.FULL_ARM_SHIFT,0).length()
	check(upper_mid_belly>upper_joint_belly+0.006,"Upper-arm muscle belly tapers before the elbow")
	var upper_front:=Heavy.UPPER_A+(Heavy.UPPER_B-Heavy.UPPER_A)*0.48+Vector3(0,0,-0.050)
	var upper_back:=Heavy.UPPER_A+(Heavy.UPPER_B-Heavy.UPPER_A)*0.48+Vector3(0,0,0.050)
	var biceps_head: float=Heavy.limb(upper_front,upper_front,Heavy.UPPER_A,Heavy.UPPER_B,Heavy.FULL_ARM_SHIFT,0).length()
	var triceps_head: float=Heavy.limb(upper_back,upper_back,Heavy.UPPER_A,Heavy.UPPER_B,Heavy.FULL_ARM_SHIFT,0).length()
	check(biceps_head>0.0 and triceps_head>0.0,"Separate anterior biceps and posterior triceps volumes")
	var fore_axis: Vector3=Heavy.FORE_B-Heavy.UPPER_B
	var fore_direction: Vector3=fore_axis.normalized()
	var fore_radial: Vector3=upper_radial-fore_direction*upper_radial.dot(fore_direction)
	var fore_start:=Heavy.UPPER_B+fore_axis*0.04+fore_radial
	var fore_mid:=Heavy.UPPER_B+fore_axis*0.43+fore_radial
	var fore_start_belly: float=Heavy.limb(fore_start,fore_start,Heavy.UPPER_B,Heavy.FORE_B,Heavy.FULL_ARM_SHIFT,1).length()
	var fore_mid_belly: float=Heavy.limb(fore_mid,fore_mid,Heavy.UPPER_B,Heavy.FORE_B,Heavy.FULL_ARM_SHIFT,1).length()
	check(fore_mid_belly>fore_start_belly+0.004,"Forearm volume grows smoothly away from the elbow")
	var thigh_axis: Vector3=(Heavy.KNEE-Heavy.HIP).normalized()
	var thigh_front: Vector3=Vector3.FORWARD-thigh_axis*Vector3.FORWARD.dot(thigh_axis)
	thigh_front=thigh_front.normalized()
	var thigh_center: Vector3=Heavy.HIP+(Heavy.KNEE-Heavy.HIP)*0.46
	var quad_sample: Vector3=thigh_center+thigh_front*0.075
	var ham_sample: Vector3=thigh_center-thigh_front*0.075
	var quad_head: float=Heavy.limb(quad_sample,quad_sample,Heavy.HIP,Heavy.KNEE,0.0,2).length()
	var ham_head: float=Heavy.limb(ham_sample,ham_sample,Heavy.HIP,Heavy.KNEE,0.0,2).length()
	check(quad_head>0.0 and ham_head>0.0,"Anterior quadriceps and posterior hamstrings have distinct volume")
	for ex in [0,1,5,6]:
		for phase in [0.0,0.5,1.0]:
			a.pose(ex,phase,0.0,1.0,60.0 if ex==6 else 0.0,maxed)
			check(model.last_target_errors[0]<0.04 and model.last_target_errors[1]<0.04,"Heavyweight grip stays aligned")
	check(elite_section.x>classic.x and elite_section.y>classic.y,"130 kg mesh gains actual chest width and depth")
	a.set_height_cm(167)
	b.set_height_cm(190)
	a.walk(0.0,0.0,maxed)
	b.walk(0.0,0.0,maxed)
	check(model.density_radius()>other.density_radius(),"Shorter athlete has larger local muscle cross section")
	var short_section:=torso_section(model)
	var tall_section:=torso_section(other)
	check(short_section.x*short_section.y>tall_section.x*tall_section.y,"Actual 167 cm torso is bulkier relative to height than 190 cm")
	print("Torso local sections: 100kg ",classic," 115kg ",intermediate_section," 130kg ",elite_section," 167cm ",short_section," 190cm ",tall_section)
	print("Maximum 100-to-130 kg vertex displacement: ",max_delta)
	check(model.body.mesh!=other.body.mesh,"Mesh cache separates statures")
	check(model.source_body_mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size()==model.base_vertices.size(),"Elite source morph preserves original topology")
	check(model.body.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size()>model.base_vertices.size()*8,"Elite hero mesh retains dense subdivision after morph changes")
	check(model.rig.get_bone_count()==old_rig,"Elite morph preserves skeleton")
	var elite_physique:=P.clean({},maxed)
	check(is_equal_approx(float(elite_physique.groups[0]),1.6),"Elite muscle channels preserved")
	model.set_physique(elite_physique,maxed)
	for i in range(40):
		a.pose(0,1.0,0.0,1.0,30.0,maxed)
	check(model.muscle_activation[11]>0.05 and model.muscle_activation[11]<=1.0,"Loaded muscle contraction")
	model.refresh_muscle_uniforms(true)
	var activation: Vector4=model.material_slots[0].get_shader_parameter("activation_2")
	check(activation.w>0.05,"Contracting biceps drives shader")
	var flexed: float=model.muscle_activation[11]
	for i in range(60):
		a.walk(1.0/60.0,0.0,maxed)
	check(model.muscle_activation[11]<flexed,"Muscle relaxes after loading")
	print("Anatomical body failures: ",failures)
	a.queue_free()
	b.queue_free()
	await process_frame
	quit(0 if failures==0 else 1)
