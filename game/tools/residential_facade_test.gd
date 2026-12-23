extends SceneTree
# Geometric acceptance (not an FPS benchmark). Probe the actual authored
# boxes along the sightline normal to a road-facing window. Arbitrary rotation
# cannot change the measured inset, no AABB/texture stand-in is used.
const Facade=preload("res://world/residential_facade.gd")
const D=preload("res://district_map.gd")
const Yard=preload("res://yard.gd")
class Probe extends RefCounted:
	var parts:Array=[]
	func shape(kind:String,p:Vector3,sz:Vector3,_value:Color,a:float=0.,layer:int=0)->void:
		parts.append([kind,p,sz,a,layer])
	func box(p:Vector3,sz:Vector3,value:Color,a:float=0.,layer:int=0)->void:shape("box",p,sz,value,a,layer)
var failures:=0
var measurements:=0
func ck(value:bool,msg:String)->void:
	measurements+=1
	if not value:failures+=1;push_error(msg)
func _initialize()->void:call_deferred("_run")
func _run()->void:
	var bays:=0;var buildings:=0;var pitched:=0
	for block in Facade.CITY_BLOCKS:
		var origin:=Vector3(block[0],0,block[1])
		var angle:float=block[2];var floors:int=block[3];var w:float=block[4];var d:float=block[5]
		var inv:=Basis(Vector3.UP,-angle);var probe:=Probe.new()
		Facade.build(probe,origin,angle,floors,w,d,Color("968c7f"))
		var local:Array=[];var panes:Array=[];var core:Array=[]
		for part in probe.parts:
			var p:Vector3=inv*(Vector3(part[1])-origin)
			local.append([part[0],p,part[2]])
			if part[0]=="glass":panes.append(p)
			if part[0]=="facade":core=[p,part[2]]
			if part[0]=="ridged_roof":
				pitched+=1
				ck(p.y>floors*Facade.FLOOR and Vector3(part[2]).y>1.3,"Structural roof has real rise")
			ck(int(part[4])==2,"Background facade must use the existing far-scenery batch")
		ck(core.size()==2,"Each block has a single opaque core")
		ck(is_equal_approx(d*.5-(Vector3(core[0]).z+Vector3(core[1]).z*.5),.42),"Wall face set forward 42 cm from solid core")
		ck(panes.size()==floors*maxi(3,floori(w/2.5)),"No painted or missing window")
		for pane in panes:
			var closest:= -INF
			# Query a point inside the light, away from mullion and transom.
			for part in local:
				if part[0] not in ["box","facade"]:continue
				var p:Vector3=part[1];var half:Vector3=Vector3(part[2])*.5
				if absf(p.x-pane.x+.2)<half.x and absf(p.y-pane.y+.12)<half.y:
					closest=maxf(closest,p.z+half.z)
			# Projecting balcony rails on other floors cannot close the aperture.
			ck(closest<pane.z and d*.5-pane.z>=.39,"Window opens into a physical recess; no coplanar facade over its glass")
			bays+=1
		buildings+=1
	for index in 19:
		var old:=Vector3(-48+index*5.2,0,44+sin(index*2.7)*1.5)
		var planted:=Facade.south_planting(old)
		var trunk_radius:float=(6.5+fposmod(index*1.7,3.5))*.055*.5
		ck(planted.z-trunk_radius>Facade.ROAD_EDGE+.11,"Tree base entirely behind kerb")
		ck(planted.z+trunk_radius<44.47,"Tree base stays off far sidewalk")
		ck(absf(planted.x)-trunk_radius>Facade.CROSSING_HALF,"Zebra crossing and ramp stay clear")
	var y:=Yard.new();root.add_child(y)
	var park=y.park
	var primitives:=0;var vertices:=0;var instances:=0
	for batch in park.render_batches:
		var mm:MultiMesh=batch.multimesh
		var m:=mm.mesh as PrimitiveMesh
		var arrays:Array=m.get_mesh_arrays()
		var ix:PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
		var vs:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
		primitives+=(ix.size() if not ix.is_empty() else vs.size())/3*mm.instance_count
		vertices+=vs.size()*mm.instance_count;instances+=mm.instance_count
	# Hash exact fixed-scene collision flags down to 25cm from playable edge to edge.
	var coll:=PackedByteArray()
	for x in range(int(D.MIN_X*4),int(D.MAX_X*4)+1):
		for z in range(int(D.MIN_Z*4),int(D.MAX_Z*4)+1):
			coll.append(int(park.blocked(Vector3(x*.25,0,z*.25))))
	var digest:=HashingContext.new();digest.start(HashingContext.HASH_SHA256);digest.update(coll)
	var footprint:=digest.finish().hex_encode()
	ck(pitched>0 and pitched<9,"Pitched and flat industrial roofs coexist")
	print("RESIDENTIAL_GEOMETRY buildings=%d recessed_windows=%d pitched_roofs=%d tests=%d failures=%d; park_instances=%d expanded_triangles=%d vertices=%d multimeshes=%d walk_samples=%d blocking_hash=%s"%[buildings,bays,pitched,measurements,failures,instances,primitives,vertices,park.render_batches.size(),coll.size(),footprint])
	y.free();quit(1 if failures>0 else 0)
