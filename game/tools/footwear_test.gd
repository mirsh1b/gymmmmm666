extends SceneTree

const Athlete = preload("res://athlete.gd")
const Body = preload("res://body_model.gd")
const Catalog = preload("res://cosmetic_catalog.gd")
var failures:=0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures+=1
		push_error(message)

func _run() -> void:
	var a:=Athlete.new()
	var b:=Athlete.new()
	root.add_child(a)
	root.add_child(b)
	var m: Body=a.anatomical_model
	var other: Body=b.anatomical_model
	var mesh:=m.shoes.mesh
	var shoe_mat: ShaderMaterial=m.shoes.material_override
	check(m.shoes.skin==m.body.skin and m.shoes.get_node(m.shoes.skeleton)==m.rig,"Both shoes use the existing skeleton")
	check(mesh==other.shoes.mesh and mesh.get_surface_count()==1,"One cached surface per pair")
	check(shoe_mat==m.material_slots[2] and shoe_mat!=other.shoes.material_override,"Per-athlete footwear material")
	for id in range(Catalog.item_count(1)):
		m.set_outfit([id,id,0,0])
		check(shoe_mat.get_shader_parameter("pattern")==Catalog.SHOE_PATTERNS[id] and shoe_mat.get_shader_parameter("fabric_color")==Catalog.COLORS[1][id],"Shoe pattern and colour %d"%id)
	check(other.outfit==[0,0,0,0],"Outfits do not leak across shared geometry")
	m.body.visible=false
	check(not m.shoes.is_visible_in_tree(),"Hide shoes with skin in the internal physique view")
	m.body.visible=true
	var data:=mesh.surface_get_arrays(0)
	var points: PackedVector3Array=data[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array=data[Mesh.ARRAY_NORMAL]
	var bones: PackedInt32Array=data[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array=data[Mesh.ARRAY_WEIGHTS]
	var indices: PackedInt32Array=data[Mesh.ARRAY_INDEX]
	var sides: Dictionary={7:PackedVector3Array(),13:PackedVector3Array()}
	var min_normal:=1.0
	for i in range(points.size()):
		var bone:=bones[4*i]
		check(bone in sides and weights[4*i]>0.999 and points[i].is_finite(),"Bound to exactly one ankle")
		sides[bone].append(points[i])
		min_normal=minf(min_normal,normals[i].length())
	check(min_normal>0.99,"Unit normals across the complete shell")
	var degenerate:=0
	for i in range(0,indices.size(),3):
		var origin:=points[indices[i]]
		if (points[indices[i+1]]-origin).cross(points[indices[i+2]]-origin).length()<0.00000001:
			degenerate+=1
	check(degenerate==0,"Non-degenerate faces")
	var max_delta:=0.0
	for bone in sides:
		var shoe: PackedVector3Array=sides[bone]
		check(not shoe.is_empty(),"Mirrored pair")
		for step in range(-120,121):
			var pitch:=float(step)*0.01
			var up:=Vector3(0,cos(pitch),-sin(pitch))
			var target:=INF
			var actual:=INF
			for p in Athlete.SOLE_PROFILE:
				target=minf(target,up.dot(Vector3(0,p.y,p.x)))
			for vertex in shoe:
				actual=minf(actual,up.dot(vertex-m.rest_a[bone]))
			max_delta=maxf(max_delta,absf(actual-target))
	check(max_delta<0.00001,"Entire shell follows the existing toe/heel profile")
	var max_depth:=0.0
	for cm in [167,178,195]:
		a.set_height_cm(cm)
		for mass in [0.0,0.6,1.6]:
			var g: Array=[mass,mass,mass,mass,mass,mass]
			for speed in [0.0,Athlete.WALK_SPEED,Athlete.RUN_SPEED]:
				for frame in range(40):
					a.walk(1.0/45.0,speed,g)
					for bone in sides:
						var transform: Transform3D=a.global_transform*m.rig.get_bone_pose(bone)*m.binds.get_bind_pose(bone)
						var shoe: PackedVector3Array=sides[bone]
						for p in shoe:
							max_depth=maxf(max_depth,-(transform*p).y)
			check(mesh==m.shoes.mesh,"Shared mesh survives height and growth changes")
	check(max_depth<0.009,"Visible footwear respects the locomotion ground-contact tolerance")
	print("Shoes: %d points, %d degenerate triangles, min normal %.6f, profile delta %.7f m, gait penetration %.6f m; failures=%d" % [points.size(),degenerate,min_normal,max_delta,max_depth,failures])
	a.queue_free()
	b.queue_free()
	await process_frame
	quit(1 if failures>0 else 0)
