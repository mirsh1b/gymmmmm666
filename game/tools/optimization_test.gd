extends SceneTree
const Athlete = preload("res://athlete.gd")
const BodyModel = preload("res://body_model.gd")
const BodySculpt = preload("res://body_surface_sculpt.gd")
var failures: int = 0
func _initialize() -> void:
	call_deferred("_run")
func check(ok: bool, msg: String) -> void:
	if not ok:
		failures += 1
		push_error(msg)
# Array equality can compare nested packed-array Variants by identity.
# Check every numeric coordinate instead: exact equality, no tolerance.
func equal_morph(a: Array,b: Array) -> bool:
	if a.size()!=2 or b.size()!=2:
		return false
	var av: PackedVector3Array=a[0]
	var bv: PackedVector3Array=b[0]
	var au: PackedVector2Array=a[1]
	var bu: PackedVector2Array=b[1]
	if av.size()!=bv.size() or au.size()!=bu.size():
		print("Morph lengths: ",av.size(),"/",bv.size()," UV ",au.size(),"/",bu.size())
		return false
	for i in range(av.size()):
		if av[i]!=bv[i] or not av[i].is_finite() or not bv[i].is_finite():
			print("First vertex mismatch ",i,": ",av[i]," != ",bv[i])
			return false
	for i in range(au.size()):
		if au[i]!=bu[i] or not au[i].is_finite() or not bu[i].is_finite():
			print("First UV mismatch ",i,": ",au[i]," != ",bu[i])
			return false
	return true

# JSON is the save format and parses numeric tokens as floats. Compare
# normalized JSON on both sides, not an int-filled in-memory dictionary.
func checkpoint_matches(actual: Variant,expected: Dictionary) -> bool:
	if not actual is Dictionary:
		return false
	var normalized: Variant=JSON.parse_string(JSON.stringify(expected))
	return JSON.stringify(actual)==JSON.stringify(normalized)

func _run() -> void:
	var start: int = Time.get_ticks_usec()
	var a := Athlete.new()
	root.add_child(a)
	var first_time: int = Time.get_ticks_usec()-start
	start = Time.get_ticks_usec()
	var actors: Array[Athlete] = [a]
	for i in range(5):
		var next := Athlete.new()
		root.add_child(next)
		actors.append(next)
	var cached_time: int = Time.get_ticks_usec()-start
	var m: BodyModel = a.anatomical_model
	var n: BodyModel = actors[1].anatomical_model
	check(m.loaded and n.loaded,"Both bodies loaded")
	check(BodyModel.asset_decode_count==1,"Anatomy decoded more than once")
	check(BodyModel.mesh_build_count==1,"Identical initial mesh rebuilt")
	check(m.body.mesh==n.body.mesh,"Equal growth should share mesh")
	check(m.rig!=n.rig and m.binds!=n.binds,"Mutable skeleton/binds cannot be shared")
	check(m.material_slots[0]!=n.material_slots[0],"Material overrides must be independent")
	check(m.body.get_surface_override_material(0)==m.material_slots[0],"Per-instance material override")
	check(a.parts.is_empty() and not is_instance_valid(a.dip_belt),"Loaded body created hidden fallback geometry")
	check(m.head_accessories.hair.mesh==n.head_accessories.hair.mesh,"Identical hair should share mesh")
	var growth: Array = [0.71,0.3,0.65,0.4,0.2,0.92]
	var neutral: ArrayMesh = n.body.mesh
	var old_anchors: PackedVector3Array = n.rest_a.duplicate()
	a.walk(0.0,0.0,growth)
	check(n.body.mesh==neutral and n.rest_a==old_anchors,"Growth mutated another athlete")
	var changed: ArrayMesh = m.body.mesh
	actors[1].walk(0.0,0.0,growth)
	check(n.body.mesh==changed,"Exact growth cache miss")
	check(BodyModel.mesh_build_count==2,"Mesh unnecessarily rebuilt")
	var arrays: Array = changed.surface_get_arrays(0)
	check(arrays[Mesh.ARRAY_VERTEX].size()==13380 and changed.get_surface_count()==3,"Geometry lost")
	var before: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var detail: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	var max_error: float = 0.0
	# Independent uncached reference built from the authored rest mesh, not
	# the production cache or a second call to build_morph_vertices().
	var reference_atlas := preload("res://athlete_modules/anatomical_planes.gd").new()
	reference_atlas.build(m.base_vertices,m.bone_indices,m.bone_weights,m.tints)
	var wrist_shifts: Array[Vector3] = [
		m.rest_a[4]-m.vector_from(m.shape_anchors[0][4][0]),
		m.rest_a[10]-m.vector_from(m.shape_anchors[0][10][0])]
	var pinned_hands := 0
	var unchanged_regions := 0
	for i in range(before.size()):
		var amount: float = 0.0
		for k in range(6):
			amount += m.masks[i][k]*float(growth[k])
		var p: Vector3 = m.base_vertices[i]
		var development := clampf(amount / 1.6, 0.25, 1.0)
		var sculpt := Vector3.ZERO
		var shaped: Vector3=m.shape_at(p,m.mid_vertices[i],m.full_vertices[i],amount)
		for j in range(4):
			var weight: float = m.bone_weights[i * 4 + j]
			if weight > 0.0:
				sculpt += BodySculpt.offset(p, m.bone_indices[i * 4 + j], development) * weight
				sculpt += BodySculpt.trim_bulge(p,shaped,m.bone_indices[i * 4 + j],amount)*weight
				if m.bone_indices[i*4+j]==0 and amount<0.45:sculpt+=BodySculpt.flank_taper(p,amount)*weight
		var exposed: float = m.tints[i].a if i < m.tints.size() else 1.0
		sculpt *= clampf(exposed, 0.0, 1.0)
		if amount<0.45 and p.y>0.17 and p.y<0.852:sculpt+=BodySculpt.starter_leg(p,amount)
		var legacy: Vector3 = m.shape_at(p, m.mid_vertices[i], m.full_vertices[i], amount) + sculpt
		var plane: Vector3 = reference_atlas.relief[i]*(0.17+0.83*smoothstep(0.0,1.6,amount))
		var unfitted:Vector3=legacy+plane
		var expected:=unfitted
		var torso_owner:=0.0
		for j in 4:
			if m.bone_indices[i*4+j]==0:torso_owner+=m.bone_weights[i*4+j]
		var thorax:Array=preload("res://athlete_modules/thoracic_envelope.gd").coordinates(p,torso_owner)
		if not thorax.is_empty():
			var gain:=1.28*(amount/1.6)-0.28*pow(amount/1.6,2)
			var delta:Vector3=unfitted-p
			var chest:Vector3=p+Vector3(delta.x*0.44,delta.y*0.12,delta.z*0.10)+(Vector3(thorax[1])+Vector3(thorax[2]))*gain
			expected=unfitted.lerp(chest,float(thorax[0])*smoothstep(0.0,0.38,amount))
		expected=expected.lerp(p,m.face_blends[i])
		var pin: float=reference_atlas.hand_pin[i]
		if not is_zero_approx(pin):
			expected=expected.lerp(p+wrist_shifts[0 if pin<0.0 else 1]+reference_atlas.palm_detail[i],absf(pin))
			if absf(pin)>0.999:pinned_hands+=1
		elif plane==Vector3.ZERO and thorax.is_empty():
			unchanged_regions+=1
		expected+=preload("res://npc_faces.gd").facial_planes(p)
		max_error = maxf(max_error, expected.distance_to(before[i]))
		check(absf(detail[i].y-amount)<0.000002,"Local shader growth changed")
	check(pinned_hands>400 and unchanged_regions>1000,"Exact reference covers both new pinned hands and unchanged areas")
	check(max_error<0.000002,"Cached morph changed vertices")
	# Partial uniform updates must yield the same values as a forced full upload.
	m.refresh_muscle_uniforms(true)
	var muscle_mat: ShaderMaterial=m.material_slots[0]
	var channels: Array[String]=["sweat","joint_bends"]
	for i in range(4):
		channels.append("muscle_%d"%i)
		channels.append("activation_%d"%i)
	for i in range(7):
		channels.append("tissue_l%d"%i)
		channels.append("tissue_r%d"%i)
	m.sweat=0.37
	m.physiology_time=Time.get_ticks_msec()-100
	m.refresh_muscle_uniforms()
	var partial: Array=[]
	for channel in channels:
		partial.append(muscle_mat.get_shader_parameter(channel))
	m.refresh_muscle_uniforms(true)
	for i in range(channels.size()):
		check(partial[i]==muscle_mat.get_shader_parameter(channels[i]),"Partial shader update changed "+channels[i])
	check(is_equal_approx(float(muscle_mat.get_shader_parameter("sweat")),0.37),"Sweat change reached renderer")
	m.set_visual_pump(0.8)
	check(float(n.material_slots[0].get_shader_parameter("pump"))==0.0,"Shared mesh leaked pump")
	m.set_outfit([2,0,0,0])
	check(not bool(n.material_slots[0].get_shader_parameter("pants")),"Shared mesh leaked outfit")
	for i in range(15):
		var v: float = float(i)/15.0
		a.walk(0.0,0.0,[v,v,v,v,v,v])
	check(BodyModel.shape_cache.size()<=BodyModel.MESH_CACHE_LIMIT,"Unbounded cache")
	check(n.body.mesh==changed and n.body.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]==before,"Eviction corrupted live mesh")
	# Real vertex input, non-neutral height, breadth and face. Compare both
	# execution modes bit-for-bit, without changing mesh cache or the rig.
	m.set_face_identity(7)
	m.set_stature(1.08)
	m.set_frame_breadth(0.09)
	var key: Array=[0.71,0.3,0.65,0.4,0.2,0.92]
	var serial_start:=Time.get_ticks_usec()
	var serial: Array=m.build_morph_vertices(key,false)
	var serial_usec: int=Time.get_ticks_usec()-serial_start
	var parallel_start:=Time.get_ticks_usec()
	var parallel: Array=m.build_morph_vertices(key,true)
	print("Morph serial usec=",serial_usec," parallel usec=",Time.get_ticks_usec()-parallel_start)
	check(equal_morph(serial,parallel),"Threaded morph must exactly match serial vertex and UV results")
	var heavy_key: Array=[1.6,1.35,1.5,1.1,1.6,1.45]
	check(equal_morph(m.build_morph_vertices(heavy_key,false),m.build_morph_vertices(heavy_key,true)),"Advanced heavy morph must also match worker result")
	var save_path: String=ProjectSettings.globalize_path("user://worker_save_test_%d.json"%OS.get_process_id())
	var save_data: Dictionary={"profiles":[{"name":"Test","records":{"0":12}}],"checkpoint":[{"position":[1,2,3]}]}
	var disk=preload("res://npc_disk_save.gd")
	var task: int=WorkerThreadPool.add_task(disk.write.bind(save_path,save_data.duplicate(true)))
	WorkerThreadPool.wait_for_task_completion(task)
	check(checkpoint_matches(disk.read(save_path),save_data),"Worker checkpoint contents")
	var changed_save: Dictionary=save_data.duplicate(true)
	changed_save.profiles[0].records["0"]=14
	check(disk.write(save_path,changed_save)==OK and checkpoint_matches(disk.read(save_path),changed_save),"Second checkpoint write")
	check(checkpoint_matches(disk.read(save_path+".bak"),save_data),"Previous NPC checkpoint retained")
	var corrupt:=FileAccess.open(save_path,FileAccess.WRITE)
	if corrupt!=null:
		corrupt.store_string("{truncated")
		corrupt.close()
	check(disk.read(save_path)==null and checkpoint_matches(disk.read(save_path+".bak"),save_data),"Corrupt primary does not prevent backup recovery")
	check(disk.write(save_path,changed_save)==OK and checkpoint_matches(disk.read(save_path+".bak"),save_data),"Corrupt primary cannot replace readable backup")
	for suffix in ["",".bak",".tmp",".bak.tmp"]:
		if FileAccess.file_exists(save_path+suffix):
			DirAccess.remove_absolute(save_path+suffix)
	print("Optimization: first actor usec=",first_time," five cached actors usec=",cached_time," assets=",BodyModel.asset_decode_count," max vertex error=",max_error," cache entries=",BodyModel.shape_cache.size()," failures=",failures)
	quit(0 if failures==0 else 1)
