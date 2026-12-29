extends SceneTree
## Actual scene-side geometry; do not infer hand contact from anchors.
const Yard=preload("res://yard.gd")
const Layout=preload("res://station_layout.gd")
var checks:=0;var bad:=0
func ck(result:bool,label:String)->void:
	checks+=1
	if not result:bad+=1;printerr("FAIL "+label)
func _initialize()->void:call_deferred("go")
func go()->void:
	var y:=Yard.new();root.add_child(y)
	var actual:Dictionary={}
	var rail_sig:Array=[]
	var plates:=0;var hexes:=0;var vertex_count:=0;var triangles:=0
	for n in y.get_children():
		if not n is MeshInstance3D:continue
		if n.mesh is CylinderMesh:
			var m:CylinderMesh=n.mesh
			if not is_equal_approx(m.top_radius,.034) and not is_equal_approx(m.top_radius,.035):continue
			var axis:Vector3=n.transform.basis.y
			if absf(axis.y)>.002:continue
			var a:Vector3=n.position-axis*m.height*.5;var b:Vector3=n.position+axis*m.height*.5
			var wanted:=false
			for i in Layout.CENTERS.size():
				var p:Vector3=Layout.center(i)
				if Layout.station_type(i)==0:
					if a.distance_to(p+Vector3(-1.22,2.65,0))<.0001 and b.distance_to(p+Vector3(1.22,2.65,0))<.0001:
						wanted=true;actual[str(i)]=1
				elif Layout.station_type(i)==5:
					for x:float in [-.35,.35]:
						if a.distance_to(p+Vector3(x,1.2,-.8))<.0001 and b.distance_to(p+Vector3(x,1.2,.9))<.0001:
							wanted=true;actual[str(i)+":"+str(x)]=1
			ck(wanted,"Exact real grip shaft endpoints")
			ck(is_equal_approx(m.top_radius,m.bottom_radius) and n.material_override.get_shader_parameter("grip_surface"),"Actual constant-radius brushed handle")
			rail_sig.append([n.position,n.rotation,m.top_radius,m.bottom_radius,m.height,m.radial_segments,m.get_mesh_arrays()])
		elif str(n.name).begins_with("OutdoorAnchor"):
			ck(n.mesh is ArrayMesh and n.material_override is ShaderMaterial,"Authored hardware mesh and registered metal")
			ck(y.wet_materials.has(n.material_override),"Anchor follows real park weather")
			var dips:bool=n.get_meta("facility_dip_mount")
			var found:=false
			for i in Layout.CENTERS.size():
				if n.position.distance_to(Layout.center(i))<.0001 and Layout.station_type(i)==(5 if dips else 0):found=true;break
			ck(found,"Mounted on existing station")
			if str(n.name).begins_with("OutdoorAnchorPlate"):plates+=1
			else:hexes+=1
			var arrays:Array=n.mesh.surface_get_arrays(0);var vs:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX];var ix:PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
			var max_height:=.088 if dips else .108
			for v in vs:
				var p:Vector3=n.transform*v
				ck(Layout.blocked(p) and p.y>=-.00001 and p.y<=max_height+0.001,"Every actual vertex inside original blocked post envelope / below foot assembly limit")
			for i in range(0,ix.size(),3):
				var a:=vs[ix[i]];var b:=vs[ix[i+1]];var c:=vs[ix[i+2]]
				ck((b-a).cross(c-a).length_squared()>1e-18,"No degenerate hardware triangle")
			vertex_count+=vs.size();triangles+=ix.size()/3
	ck(actual.size()==15 and rail_sig.size()==15,"All five bars and ten dip rails unchanged")
	ck(plates==10 and hexes==10,"Locally batched hardware on all ten stations")
	var h:=HashingContext.new();h.start(HashingContext.HASH_SHA256);h.update(var_to_bytes(rail_sig))
	print("MOUNTS_TEST checks=",checks," errors=",bad," shafts=",actual.size()," rail_mesh_sha=",h.finish().hex_encode()," groups=",plates+hexes," vertices=",vertex_count," triangles=",triangles)
	y.free();await process_frame
	quit(1 if bad else 0)
