extends SceneTree
# Every existing canonical casting retains its true closed cross-section,
# one render surface, the two real readable stamps, bore and width.
const Art=preload("res://stock_iron_mesh.gd")
const Plates=preload("res://plate_load.gd")
const Matte=preload("res://environment/cast_plate_finish.gdshader")
var bad:=0;var checks:=0
func ck(value:bool,label:String)->void:
	checks+=1
	if not value:bad+=1;if bad<=12:push_error(label)
func _initialize()->void:
	for i in Plates.VALUES.size():
		var n:=MeshInstance3D.new();var r:float=Plates.RADII[i];var w:float=Plates.WIDTHS[i];var kg:float=Plates.VALUES[i]
		var color:=Color(Plates.COLORS[i])
		Art.plate(n,r,w,kg,color)
		ck(n.mesh.get_surface_count()==1 and n.mesh.get_faces().size()==48*14*6,"Identical original revolved rings and cached single draw")
		ck(n.mesh.get_aabb().size.is_equal_approx(Vector3(r*2,w,r*2)),"Exact live diameter and width")
		var m:ShaderMaterial=n.mesh.surface_get_material(0)
		ck(m.shader==Matte and m.get_shader_parameter("coating")==color and m.get_shader_parameter("micro").get_image().has_mipmaps(),"Per-nominal shared physical finish with mipmaps")
		ck(n.get_child_count()==2 and n.get_child(0).mesh is TextMesh and n.get_child(1).mesh is TextMesh and n.get_meta("casting_kg")==kg,"Both real marks and correct actual load")
		ck(m.get_shader_parameter("maker_mark")!=null and is_equal_approx(m.get_shader_parameter("radius_m"),r) and m.get_shader_parameter("pendant_axis")==false,"Own cast branding aligned to real face and scale")
		var belt:=MeshInstance3D.new();Art.plate(belt,r,w,kg,color,true)
		var pm:ShaderMaterial=belt.mesh.surface_get_material(0)
		ck(pm!=m and pm.get_shader_parameter("pendant_axis")==true and belt.mesh.get_faces()==n.mesh.get_faces(),"Rotated belt mark without changed geometry or mass");belt.free()
		var a:=n.mesh.surface_get_arrays(0);var vv:PackedVector3Array=a[Mesh.ARRAY_VERTEX];var mask:PackedVector2Array=a[Mesh.ARRAY_TEX_UV]
		var metal:=0;var coat:=0
		for j in vv.size():
			var q:Vector3=vv[j];var rr:=Vector2(q.x,q.z).length()
			ck(rr>=.02499 and rr<=r+.00001 and absf(q.y)<=w*.5+.00001,"Existing 50 mm bore and surface profile")
			if mask[j].x>.5:metal+=1;ck(rr<=.025*1.46+.00001,"Metal belongs only to the actual insert")
			else:coat+=1;ck(rr>=.025*1.46-.00001,"Coating belongs only to the actual body")
		ck(metal>0 and coat>0,"Both real surface zones in the same draw")
		n.free()
	# The whole ink rectangle must stay inside the flat land, even below 65 mm.
	for r:float in [.060,.065,.075,.076,.085,.095,.10,.115,.126,.13,.145,.149,.15,.16,.175,.18,.205,.225,.245,.26,.275,.29]:
		var f:Vector2=Art.plate_finish(Color.WHITE,r,false).get_shader_parameter("maker_fit")
		var lo:float=(f.x-.075*f.y)*r
		var hi:float=Vector2(.36*f.y,f.x+.075*f.y).length()*r
		ck(f.y>.45 and f.y<=1. and lo>=.025*1.46+.00059 and hi<=.76*r*cos(PI/48.)-.00059,"Graphic within original flat land on every bar, EZ and belt size")
	print("CAST_PLATE_PBR checks=",checks," errors=",bad," nominals=",Plates.VALUES.size());quit(1 if bad else 0)
