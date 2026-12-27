extends SceneTree
# Geometry/material contract. Not Windows visual acceptance.
const Yard=preload("res://yard.gd")
const DoorPaint=preload("res://environment/door_enamel.gdshader")
const PHYSICAL_WIDTH:=1.295
const PHYSICAL_HEIGHT:=2.30
const PHYSICAL_DEPTH:=.084
var failures:=0
var checks:=0
func ck(ok:bool,msg:String)->void:
	checks+=1
	if not ok:
		failures+=1
		if failures<=10:push_error(msg)
func _initialize()->void:call_deferred("run")

func sample_depth(x:float,y:float,positions:PackedVector3Array,ix:PackedInt32Array)->float:
	var closest:=INF
	for i in range(0,ix.size(),3):
		var hit:Variant=Geometry3D.ray_intersects_triangle(Vector3(x,y,-1.),Vector3.BACK,positions[ix[i]],positions[ix[i+1]],positions[ix[i+2]])
		if hit is Vector3:closest=minf(closest,hit.z)
	return closest

func run()->void:
	var yard:=Yard.new();root.add_child(yard)
	var park=yard.park
	var doors:=0;var groups:=0
	var mat:ShaderMaterial
	var mesh:PrimitiveMesh
	for batch in park.render_batches:
		if not str(batch.name).begins_with("Park_doorsteel_2_"):continue
		groups+=1;doors+=batch.multimesh.instance_count;mesh=batch.multimesh.mesh;mat=mesh.material
		ck(batch.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,"Retains existing exterior shadow policy")
	ck(doors==12 and groups==1,"Exactly twelve leaves share one real batch")
	if not mesh:quit(1);return
	ck(mat.shader==DoorPaint and int(mat.get_shader_parameter("kind"))==11,"Enamel only on the stamped leaf")
	ck(park.resource_pool.mesh_for("box",2).material!=mat,"Frames, locks and unrelated boxes unchanged")
	var names:=PackedStringArray()
	for d in mat.shader.get_shader_uniform_list():names.append(str(d.name))
	for n in ["wetness","weather","detail","night","kind"]:ck(n in names,"Compiler exposes "+n)
	for quality in range(4):
		for mode in range(3):
			park.set_visuals(quality,mode)
			ck(is_equal_approx(float(mat.get_shader_parameter("weather")),float(mode)),"Actual batch follows weather")
			ck(is_equal_approx(float(mat.get_shader_parameter("detail")),[0.,.45,1.,1.][quality]),"Actual batch follows quality")
	var a:=mesh.get_mesh_arrays();var v:PackedVector3Array=a[Mesh.ARRAY_VERTEX];var n:PackedVector3Array=a[Mesh.ARRAY_NORMAL];var ix:PackedInt32Array=a[Mesh.ARRAY_INDEX]
	ck(ix.size()/3<=150,"Bounded to 150 triangles per door")
	var lo:=Vector3.INF;var hi:=-Vector3.INF;var edges:Dictionary={};var ids:Dictionary={};var volume:=0.
	for p in v:lo=lo.min(p);hi=hi.max(p)
	ck(lo.is_equal_approx(Vector3.ONE*-.5) and hi.is_equal_approx(Vector3.ONE*.5),"Entire previous box envelope retained")
	for i in range(0,ix.size(),3):
		var va:=v[ix[i]];var vb:=v[ix[i+1]];var vc:=v[ix[i+2]]
		var oriented:=(vc-va).cross(vb-va)
		ck(oriented.length_squared()>1e-14 and oriented.normalized().dot(n[ix[i]])>.999,"Nondegenerate clockwise face with matching normal")
		volume-=va.dot(vb.cross(vc))/6.
		for j in 3:
			var u:=v[ix[i+j]];var w:=v[ix[i+(j+1)%3]]
			if not ids.has(u):ids[u]=ids.size()
			if not ids.has(w):ids[w]=ids.size()
			var ai:int=ids[u];var bi:int=ids[w]
			var key:=Vector2i(mini(ai,bi),maxi(ai,bi))
			var e:Vector2i=edges.get(key,Vector2i.ZERO)
			edges[key]=e+Vector2i(1,1 if ai<bi else -1)
	for e in edges.values():ck(e==Vector2i(2,0),"Welded edge has exactly two opposite incident faces")
	ck(volume>.98 and volume<1.,"Closed positive volume; channels displace rather than overlay the surface")
	for x:float in [-.27,0.,.27]:
		var inner:=sample_depth(x,.017,v,ix)
		var upper:=sample_depth(x,.48,v,ix)
		var lower:=sample_depth(x,-.48,v,ix)
		ck(is_equal_approx((inner+.5)*PHYSICAL_DEPTH,.00672),"Pressed channel has 6.72 mm real depth")
		ck(is_equal_approx(upper,-.5) and is_equal_approx(lower,-.5),"Channel ends before the outer rail")
	for x:float in [-.41,-.135,.135,.41]:ck(is_equal_approx(sample_depth(x,.017,v,ix),-.5),"Flat sheet, including hardware lands, unchanged")
	print("GARAGE_LEAVES doors=",doors," batches=",groups," triangles=",ix.size()/3," vertices=",v.size()," welded_edges=",edges.size()," signed_fraction=",volume," bounds_m=",Vector3(PHYSICAL_WIDTH,PHYSICAL_HEIGHT,PHYSICAL_DEPTH)," checks=",checks," failures=",failures)
	yard.free();quit(1 if failures else 0)
