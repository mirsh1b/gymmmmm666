extends SceneTree
const Yard=preload("res://yard.gd")
const S=preload("res://world/tree_belt.gd")
const Facade=preload("res://world/residential_facade.gd")
var checks:=0;var bad:=0
func ck(value:bool,n:String)->void:
	checks+=1
	if not value:bad+=1;printerr("FAIL "+n)
func _initialize()->void:call_deferred("go")
func go()->void:
	var y:=Yard.new();root.add_child(y);var p=y.park;var expected:={}
	for i in 19:
		for z in [-39.,44.]:
			var v:=Vector3(-48+i*5.2,0,z+sin(i*2.7)*1.5)
			if absi(hash(Vector2(v.x,v.z)))%4!=0:
				if v.z>40. and v.z<46.:v=Facade.south_planting(v)
				expected[Vector2(v.x,v.z)]=6.5+fposmod(i*1.7,3.5)
	for i in 13:
		for x in [-45.,45.]:
			var v:=Vector3(x+sin(i),0,-29+i*5.2)
			if absi(hash(Vector2(v.x,v.z)))%4!=0:expected[Vector2(v.x,v.z)]=6.4+fposmod(i*1.3,3.6)
	var seen:={};var total:=0
	ck(p.belt_origins.size()==expected.size() and expected.size()>36 and expected.size()<60,"Only original broadleaf planting locations, not conifers")
	var m:Mesh=p.belt_lods[0].multimesh.mesh;var triangles:=0
	ck(m.get_surface_count()==3,"Real trunk, bough and crown, not a whole-tree impostor")
	for i in 3:
		var arr=m.surface_get_arrays(i);var n:int=arr[Mesh.ARRAY_INDEX].size()/3;triangles+=n
		ck(n>100 and n<900,"Economical genuine source geometry: "+str(n))
		var material:ShaderMaterial=m.surface_get_material(i)
		ck(material==p.specimen_lods[0].get_surface_override_material(i),"Share verified near-tree texture, roughness, normal and exposure")
		ck(y.wildlife.near_wind_materials.has(material) and y.wet_materials.has(material),"Actual weather/wind for all tree parts")
	ck(m.get_aabb().position.y<.0 and m.get_aabb().size.y>4.5 and triangles<1950,"Actual root reaches ground; less than one fifth of near triangles")
	var chunks:=S.placement_chunks(p)
	for b in p.belt_lods:
		var mm:MultiMesh=b.multimesh
		ck(mm.mesh==m and b.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and b.get_child_count()==0,"No per-tree mesh, light or collider")
		var ids:=str(b.name).split("_");var grid:=Vector2i(int(ids[1]),int(ids[2]));var planned:Array=chunks[grid];ck(planned.size()==mm.instance_count,"Renderer receives every transform in this chunk")
		for i in mm.instance_count:
			var t:Transform3D=planned[i]
			if DisplayServer.get_name()!="headless":ck(mm.get_instance_transform(i).is_equal_approx(t),"Actual rendering-server matrix readback")
			ck(mm.custom_aabb.has_point(t.origin+Vector3.UP*2.),"Chunk explicitly encloses its tree before any camera turn")
			var v:=Vector2(t.origin.x,t.origin.z);var key:=Vector2(INF,INF)
			for k in expected:
				if v.distance_to(k)<.00001:key=k;break
			ck(expected.has(key) and not seen.has(key),"Original tree coordinate exactly once "+str(v))
			if expected.has(key):ck(absf(t.basis.y.length()*4.55-float(expected[key]))<.0001,"Exact existing height")
			seen[key]=true;total+=1
	for q in [0,1,2,3,2,0]:
		for weather in [0,1,2]:
			p.set_visuals(q,weather)
			for n in p.belt_lods:ck(n.visible==(q>=2),"LOD active only High and Ultra")
			for n in p.belt_fallback:ck(n.visible==(q<2),"Never render old and new belt together")
	for q in range(4):
		p.set_visuals(q,0)
		for n in p.belt_lods:ck((n.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_ON)==(q==3),"Only Ultra pays multi-surface real alpha shadow")
		for n in p.belt_high_shadows:
			ck(n.visible==(q==2) and n.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY,"Never show shadow proxy in color or double-cast on Ultra")
			ck(n.multimesh.mesh.get_surface_count()==1 and n.multimesh.mesh.surface_get_material(0).get_shader_parameter("pigment")==null,"One truly opaque texture-free High shadow")
	ck(p.obstacles.size()==117 and p.camera_solids.size()==30 and p.lamp_positions.size()==29 and p.specimen_lods.size()==18 and p.specimen_high_shadows.size()==14,"No edge/collision/camera/light change; explicit additional inner trees")
	ck(total==expected.size() and total==seen.size(),"All eligible outer trees replaced")
	print("BELT checks=",checks," errors=",bad," far_deciduous=",total," conifers_unchanged=",64-total," triangles=",total*triangles," spatial_batches=",p.belt_lods.size()," fallback_groups=",p.belt_fallback.size())
	y.free();await process_frame;quit(1 if bad else 0)
