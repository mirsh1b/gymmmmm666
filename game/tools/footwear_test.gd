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
	var shoe_rig:Skeleton3D=m.shoes.get_node(m.shoes.skeleton) as Skeleton3D
	check(m.d7_ready() and m.body.mesh==null and shoe_rig!=m.rig and shoe_rig.get_bone_count()==2 and m.shoes.skin.get_bind_count()==2,"Both shoes use the active D7 render ankle skeleton, not the retired body")
	for n in 2:
		check(m.shoes.skin.get_bind_bone(n)==n,"Each source shoe binds its D7 ankle index")
	check(mesh==other.shoes.mesh and mesh.get_surface_count()==1,"One cached surface per pair")
	check(shoe_mat==m.material_slots[2] and shoe_mat!=other.shoes.material_override,"Per-athlete footwear material")
	for id in range(Catalog.item_count(1)):
		m.set_outfit([id,id,0,0])
		check(shoe_mat.get_shader_parameter("pattern")==Catalog.SHOE_PATTERNS[id] and shoe_mat.get_shader_parameter("fabric_color")==Catalog.COLORS[1][id],"Shoe pattern and colour %d"%id)
	check(other.outfit==[0,0,0,0],"Outfits do not leak across shared geometry")
	m.set_d7_visible(false)
	check(not m.shoes.is_visible_in_tree() and not m.cz_d7_visual.is_visible_in_tree(),"Hide actual shoes with D7 skin in the internal physique view")
	m.set_d7_visible(true)
	check(m.shoes.is_visible_in_tree() and m.cz_d7_visual.is_visible_in_tree(),"Restore active footwear and model together")
	var data:=mesh.surface_get_arrays(0)
	var points: PackedVector3Array=data[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array=data[Mesh.ARRAY_NORMAL]
	var bones: PackedInt32Array=data[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array=data[Mesh.ARRAY_WEIGHTS]
	var indices: PackedInt32Array=data[Mesh.ARRAY_INDEX]
	var sides: Dictionary={0:PackedVector3Array(),1:PackedVector3Array()}
	var controller:Array[int]=[7,13]
	var min_normal:=1.0
	for i in range(points.size()):
		var bone:=bones[4*i]
		check(bone in sides and weights[4*i]>0.999 and points[i].is_finite(),"Bound to exactly one ankle")
		if bone in sides:sides[bone].append(points[i])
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
				actual=minf(actual,up.dot(vertex-m.rest_a[controller[bone]]))
			max_delta=maxf(max_delta,absf(actual-target))
	check(max_delta<0.00001,"Entire shell follows the existing toe/heel profile")
	var max_depth:=0.0
	var max_alignment:=0.0
	for cm in [167,178,195]:
		a.set_height_cm(cm)
		for mass in [0.0,0.6,1.6]:
			var g: Array=[mass,mass,mass,mass,mass,mass]
			for speed in [0.0,Athlete.WALK_SPEED,Athlete.RUN_SPEED]:
				for frame in range(40):
					a.walk(1.0/45.0,speed,g)
					for bone in sides:
						shoe_rig.force_update_all_bone_transforms()
						var shoe_pose:Transform3D=shoe_rig.global_transform*shoe_rig.get_bone_global_pose(bone)
						var cz=m.cz_d7_visual
						var foot:Transform3D=cz.render_rig.global_transform*cz.render_rig.get_bone_global_pose(cz.source_id("Foot."+["L","R"][bone]))
						max_alignment=maxf(max_alignment,shoe_pose.origin.distance_to(foot.origin))
						var transform: Transform3D=shoe_pose*m.shoes.skin.get_bind_pose(bone)
						var shoe: PackedVector3Array=sides[bone]
						for p in shoe:
							max_depth=maxf(max_depth,-(transform*p).y)
			check(mesh==m.shoes.mesh,"Shared mesh survives height and growth changes")
	check(max_depth<0.009,"Visible footwear respects the locomotion ground-contact tolerance")
	check(max_alignment<.000002,"Actual skinned D7 shoes and visible feet share the same ankle positions")
	print("Shoes: %d points, %d degenerate triangles, min normal %.6f, profile delta %.7f m, gait penetration %.6f m; D7 foot alignment %.9f m; failures=%d" % [points.size(),degenerate,min_normal,max_delta,max_depth,max_alignment,failures])
	a.queue_free()
	b.queue_free()
	await process_frame
	quit(1 if failures>0 else 0)
