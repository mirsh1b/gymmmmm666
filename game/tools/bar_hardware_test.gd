extends SceneTree
# Geometry, authoritative selected stacks and actual yard/athlete rigs.
const P=preload("res://plate_load.gd")
const S=preload("res://station_layout.gd")
const Y=preload("res://yard.gd")
const Actor=preload("res://athlete.gd")
var checks:=0;var bad:=0;var counts:={}
func ck(b:bool,m:String)->void:
	checks+=1
	if not b:bad+=1;if bad<10:push_error(m)
func locks(bar:Node3D,stack:Array)->void:
	var pair:=bar.get_node_or_null("WorkingRetainers") as Node3D
	if stack.is_empty():
		ck(not pair or not pair.visible,"bare bar has no floating clamps");return
	ck(pair!=null and pair.visible and pair.get_child_count()==2,"one physical clamp per side")
	if not pair:return
	for i in 2:
		var n:MeshInstance3D=pair.get_child(i);var box:=n.mesh.get_aabb()
		var inner:=absf(n.position.x)-box.size.y*.5;var outer:=absf(n.position.x)+box.size.y*.5
		ck(absf(inner-(float(P.SLEEVE_START_MM+P.used_mm(stack))*.001))<.000005,"clamp inner face at exact selected casting outer face")
		ck(outer<=1.21001 and is_equal_approx(box.size.y,.030),"never beyond 2.42m end, retaining width30mm")
		ck(n.position.x*(2*i-1)>0. and n.position.y==0 and n.position.z==0,"symmetric and centered")
func highest(node:MeshInstance3D,origin:Vector3)->float:
	var f:=node.mesh.get_faces();var a:=node.to_local(origin-Vector3.UP*.060);var b:=node.to_local(origin-Vector3.UP*.003)
	var top:float=-INF
	for i in range(0,f.size(),3):
		var hit=Geometry3D.segment_intersects_triangle(a,b,f[i],f[i+1],f[i+2])
		if hit!=null:top=maxf(top,node.to_global(hit).y)
	return top
func _initialize()->void:call_deferred("run")
func run()->void:
	var yard:=Y.new();root.add_child(yard);await process_frame
	for item in [["rod",preload("res://world/bar_hardware.gd").rod_mesh(.016)],["lock",preload("res://world/bar_hardware.gd").collar_mesh()],["cradle",preload("res://world/bar_hardware.gd").cradle_mesh()]]:
		var m:ArrayMesh=item[1];var a:=m.surface_get_arrays(0);var vv:PackedVector3Array=a[Mesh.ARRAY_VERTEX];var nn:PackedVector3Array=a[Mesh.ARRAY_NORMAL];var ii:PackedInt32Array=a[Mesh.ARRAY_INDEX];var ok:=0;var reversed:=0;var degen:=0
		for i in range(0,ii.size(),3):
			var x:=ii[i];var y:=ii[i+1];var z:=ii[i+2];var cw:Vector3=(vv[z]-vv[x]).cross(vv[y]-vv[x])
			if cw.length_squared()<1e-20:degen+=1;continue
			if cw.dot(nn[x]+nn[y]+nn[z])<0:reversed+=1
			else:ok+=1
		ck(ok>0 and reversed==0 and degen==0, "One-sided visible triangles agree with actual outward/shading normals: "+str(item[0]))
	var rack:Node3D=yard.rack_bars[0];var actual:MeshInstance3D=rack.get_child(0)
	var empty:=0;var loaded:=0;var tested_ends:=0;var smallest:=2.
	var metal_supports:Array=[]
	for n in yard.get_children():
		if not n is MeshInstance3D:continue
		var dof:Vector3=n.global_position-rack.global_position
		if abs(dof.x)>.50 and abs(dof.x)<.80 and absf(dof.z)<.13 and dof.y<.03 and dof.y> -1.32:metal_supports.append(n)
	ck(metal_supports.size()==6,"two actual support assemblies, each has post, base and cradle")
	var max_steel:=0.
	for n:MeshInstance3D in metal_supports:
		var bounds:AABB=n.global_transform*n.mesh.get_aabb()
		max_steel=maxf(max_steel,maxf(absf(bounds.position.x-rack.global_position.x),absf(bounds.end.x-rack.global_position.x)))
		if str(n.name).contains("BenchShaftCradle"):
			var at:=n.global_position+Vector3(.00731,0,.00013)
			var shaft:=highest(actual,at);var saddle:=highest(n,at)
			ck(is_finite(shaft) and is_finite(saddle) and absf(shaft-saddle)<.00015,"triangle contact of bare load-bearing shaft and actual open saddle within 0.15 mm")
	ck(is_equal_approx(actual.mesh.get_aabb().size.y,2.42),"real bare+stock mesh extents preserve 2.42 m")
	for ix in 203:
		var kg:=20.+2.5*ix
		if not P.representable(kg):continue
		var stack:=P.for_weight(kg);yard.set_rack_stack(0,stack)
		ck(yard.rack_stacks[0]==stack and P.total(stack)==kg,"real selected mass unchanged");locks(rack,stack)
		if stack.is_empty():empty+=1;continue
		loaded+=1;var nodes:Array=yard.rack_plates[0]
		for side in 2:
			var first:MeshInstance3D=nodes[side*(nodes.size()/2)];var first_inner:=absf(first.position.x)-first.mesh.get_aabb().size.y*.5
			smallest=minf(smallest,first_inner-max_steel);tested_ends+=1
			ck(first_inner>max_steel+.0249,"all polygons of all support parts strictly outside every plate axial envelope")
			var last:MeshInstance3D=nodes[side*(nodes.size()/2)+stack.size()-1]
			var edge:=absf(last.position.x)+last.mesh.get_aabb().size.y*.5
			var clamp_node:MeshInstance3D=rack.get_node("WorkingRetainers").get_child(side)
			ck(absf(edge-(absf(clamp_node.position.x)-clamp_node.mesh.get_aabb().size.y*.5))<.000005,"actual last mesh aligns actual clamp inner face")
	for stack:Array in [[15.],[10.,5.],[50.,50.,50.,50.,50.,2.5],[]]:
		yard.set_rack_stack(0,stack);locks(rack,stack)
	var actor:=Actor.new();root.add_child(actor)
	ck(actor.bar.get_node_or_null("WorkingRetainers")==null,"don't allocate locks for idle unattached NPC bar")
	var thin:Array=[];thin.resize(26);thin.fill(1.25)
	for cm in [167,178,195]:
		actor.set_height_cm(cm)
		for stack:Array in [[15.],[10.,5.],thin,[50.,50.,50.,50.,50.,2.5],[]]:
			var kg:=P.total(stack)
			for ex in [6,22]:
				if ex==6:actor.set_bench_stack(stack,kg)
				else:actor.set_squat_stack(stack,kg)
				actor.show_weights(ex,kg,Vector3.ZERO,Vector3.ZERO,false);locks(actor.bar,stack)
				var rod:MeshInstance3D=actor.bar.get_child(0)
				var len:=rod.global_transform.basis.y.length()*rod.mesh.get_aabb().size.y
				ck(absf(len-2.42)<.00001,"actual bar length invariant under athlete stature")
	ck(loaded==197 and tested_ends==394 and empty==1,"independent actual enumeration across 198 selectable weights")
	print("BAR_HARDWARE checks=",checks," errors=",bad," feasible=",loaded+empty," old intersections=394/394 measured previously, new guaranteed axial clearance on ",tested_ends," ends. nearest mm=",smallest*1000.," all static supports maximum |x|=",max_steel)
	actor.queue_free();yard.queue_free();await process_frame;quit(1 if bad else 0)
