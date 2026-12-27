extends SceneTree
const A=preload("res://athlete.gd")
const Body=preload("res://body_model.gd")
const D7=preload("res://tools/d7_render_contract.gd")
var failures:=0
func _initialize()->void:call_deferred("_run")
func check(ok:bool,msg:String)->void:
	if not ok:failures+=1;push_error(msg)
func _run()->void:
	var a:=A.new();var b:=A.new();root.add_child(a);root.add_child(b)
	var g:Array=[.6,.6,.6,.6,.6,.6];a.walk(0.,0.,g);b.walk(0.,0.,g)
	var m:Body=a.anatomical_model;var n:Body=b.anatomical_model;var skin:MeshInstance3D=D7.skin(m);var source:Mesh=skin.mesh;var arr:Array=source.surface_get_arrays(0);var v:PackedVector3Array=arr[Mesh.ARRAY_VERTEX];var ix:PackedInt32Array=arr[Mesh.ARRAY_INDEX]
	check(v.size()==19679 and ix.size()/3==35764 and source.get_surface_count()==1,"Exact licensed D7 indexed skin topology")
	check(m.cz_d7_visual.render_meshes.size()==9 and skin.get_blend_shape_count()==71 and m.rig.get_bone_count()==44 and m.cz_d7_visual.render_rig.get_bone_count()==39,"All source surfaces, shape channels, visual and original driver bones")
	var weights:=D7.weight_error(m);check(weights.x<.001 and weights.y==0.,"Actual source normalized skin weights and valid inverse binds")
	for p in v:check(p.is_finite(),"Finite actual source vertices")
	for i in ix:check(i>=0 and i<v.size(),"Valid indexed source triangles")
	var uv:PackedVector2Array=arr[Mesh.ARRAY_TEX_UV];var normal:PackedVector3Array=arr[Mesh.ARRAY_NORMAL];var tangent:PackedFloat32Array=arr[Mesh.ARRAY_TANGENT]
	check(uv.size()==v.size() and normal.size()==v.size() and tangent.size()==v.size()*4,"Every source skin vertex retains authored UV, normal and tangent")
	var original:StandardMaterial3D=source.surface_get_material(0) as StandardMaterial3D
	check(original!=null and original.albedo_texture!=null and original.normal_texture!=null and original.roughness_texture!=null,"Actual licensed PBR maps bound")
	if original!=null and original.albedo_texture!=null and original.normal_texture!=null and original.roughness_texture!=null:
		for tex in [original.albedo_texture,original.normal_texture,original.roughness_texture]:check(tex.get_width()==1024 and tex.get_height()==1024,"Original 1K licensed PBR source maps")
	var before:=D7.vertices(m)
	for level in [0,1,2]:
		m.set_geometry_level(level);m.apply_skin_quality(level,true)
		check(m.geometry_level==level and m.skin_quality==level and skin.mesh==source and D7.vertices(m)==before,"Quality retains exact source geometry without legacy fallback")
	b.walk(0.,0.,[1.2,1.2,1.2,1.2,1.2,1.2]);check(D7.skin(n).mesh==source and D7.vertices(m)==before and D7.vertices(n)!=before,"Shared actual source supports independent shape states")
	check(Body.mesh_build_count==0 and Body.shape_cache.is_empty() and m.body.mesh==null and n.body.mesh==null,"No retired mesh or CPU shape cache")
	a.pose(0,1.,0.,1.,0.,g);check(m.rig.get_bone_count()==44 and m.last_target_errors[0]<.04 and m.joint_bends.x>0.,"Original grip and pose-driven angle remain")
	for node in m.cz_d7_visual.render_meshes:check(node.is_visible_in_tree() and node.skin!=null,"Source surface rendered with skin")
	print("D7 source fixed quality: ",v.size()," skin vertices, ",ix.size()/3," triangles; failures=",failures)
	a.queue_free();b.queue_free();await process_frame;quit(0 if failures==0 else 1)
