extends SceneTree
## Actual Yard, original surface_at oracle, exact production RNG and source
## transforms/colors before upload. Headless checks do not claim GPU pixels.
const Yard=preload("res://yard.gd")
const District=preload("res://district_map.gd")
const Mask=preload("res://environment/grass_surface_index.gd")
const Landscape=preload("res://desktop_landscape.gd")
class LinearLandscape extends Landscape:
	func make_surface_mask(_park:Node3D)->Mask:return null
# Deliberately malformed visual fixture only for the memory guard; all
# fidelity and benchmark tests below use the genuine Yard.
class OversizedSurface extends Node3D:
	var paths:Array=[]
	var path_bounds:Array[Rect2]=[]
	var path_local:Array[Transform3D]=[]
	var path_half:Array[Vector2]=[]
	var paving_bounds:Array[Rect2]=[Rect2(-6000.,-6000.,12000.,12000.)]
	var road_bounds:Array[Rect2]=[]
	func surface_at(point:Vector3)->String:return "concrete" if paving_bounds[0].has_point(Vector2(point.x,point.z)) else "grass"
var checks:=0
var failures:=0
func _initialize()->void:call_deferred("run")
func ck(ok:bool,msg:String)->void:
	checks+=1
	if not ok:
		failures+=1
		if failures<15:push_error(msg)
func rect_points(points:PackedVector3Array,rect:Rect2)->PackedVector3Array:
	for x in [rect.position.x,rect.get_center().x,rect.end.x]:
		for z in [rect.position.y,rect.get_center().y,rect.end.y]:
			for dx in [-.00001,0.,.00001]:
				for dz in [-.00001,0.,.00001]:points.append(Vector3(x+dx,.008,z+dz))
	return points
func query_points(park)->PackedVector3Array:
	var points:=PackedVector3Array()
	for x in range(-200,201):
		for z in range(-172,201):points.append(Vector3(x*.25,.008,z*.25))
	for rect:Rect2 in [District.COURT,District.HALL]+park.paving_bounds+park.road_bounds+park.path_bounds:points=rect_points(points,rect)
	# Exact original oriented path local edges and both sides of each edge.
	for i in park.path_bounds.size():
		var half:Vector2=park.path_half[i];var world:Transform3D=park.path_local[i].affine_inverse()
		for x in [-half.x,0.,half.x]:
			for z in [-half.y,0.,half.y]:
				for dx in [-.00001,0.,.00001]:
					for dz in [-.00001,0.,.00001]:points.append(world*Vector3(x+dx,.008,z+dz))
	var rng:=RandomNumberGenerator.new();rng.seed=196203
	for i in 20000:points.append(Vector3(rng.randf_range(-66.,66.),rng.randf_range(-.5,1.5),rng.randf_range(-55.,75.)))
	points.append(Vector3(1000001.,0.,0.));points.append(Vector3(NAN,0.,0.));points.append(Vector3(0.,0.,INF))
	return points
# Count actual visited narrow-phase rectangle candidates in the original
# source query (including the fixed court/hall tests). No approximation of
# the new index; compare a conservative count of its cell entries instead.
func linear_visits(park,point:Vector3)->int:
	var xy:=Vector2(point.x,point.z)
	if District.COURT.has_point(xy):return 1
	var visits:=2
	if District.HALL.has_point(xy):return visits
	for i in park.path_bounds.size():
		visits+=1
		if not park.path_bounds[i].has_point(xy):continue
		var local:Vector3=park.path_local[i]*point;var half:Vector2=park.path_half[i]
		if absf(local.x)<=half.x and absf(local.z)<=half.y:return visits
	for rect:Rect2 in park.paving_bounds:
		visits+=1
		if rect.has_point(xy):return visits
	for rect:Rect2 in park.road_bounds:
		visits+=1
		if rect.has_point(xy):return visits
	return visits
func query_witness(park,mask:Mask)->void:
	var points:=query_points(park);var reference:=PackedByteArray();var indexed:=PackedByteArray();var t0:=Time.get_ticks_usec()
	for point in points:reference.append(int(park.surface_at(point)=="grass"))
	var old_us:=Time.get_ticks_usec()-t0;t0=Time.get_ticks_usec()
	for point in points:indexed.append(int(mask.is_grass(point)))
	var new_us:=Time.get_ticks_usec()-t0
	ck(reference==indexed and points.size()>77744,"Every exact grid/rotated-path/cell-edge/random probe matches original physical surface classification")
	var visits:=0;var upper:=0
	for point in points:
		if not point.is_finite() or absf(point.x)>1000000. or absf(point.z)>1000000.:continue
		visits+=linear_visits(park,point);upper+=mask.cells.get(Mask.key(Vector2(point.x,point.z)),[]).size()
	ck(upper<visits,"Indexed conservative candidate upper bound lower than actual original visits")
	print("GRASS_MASK_QUERY points=",points.size()," linear_visits=",visits," indexed_upper=",upper," linear_usec=",old_us," indexed_usec=",new_us," cells=",mask.cells.size())
func exact_groups(a:Dictionary,b:Dictionary)->int:
	ck(a.keys()==b.keys(),"Same exact chunk key insertion order")
	var result:=0;var old_hash:=HashingContext.new();old_hash.start(HashingContext.HASH_SHA256);var new_hash:=HashingContext.new();new_hash.start(HashingContext.HASH_SHA256)
	for key in a:
		if not b.has(key):ck(false,"Missing real grass chunk");continue
		var left:Array=a[key];var right:Array=b[key];result+=left.size()
		ck(left.size()==right.size(),"Same exact tuft count for each chunk")
		# Variant binary preserves the actual Transform3D and Color components,
		# not a rounded reconstruction or only the number of instances.
		var old_bytes:=var_to_bytes([key,left]);var new_bytes:=var_to_bytes([key,right])
		ck(old_bytes==new_bytes,"Bit exact positions/orientations/scales/colors for every tuft in chunk "+str(key))
		old_hash.update(old_bytes);new_hash.update(new_bytes)
	var old_digest:=old_hash.finish().hex_encode();var new_digest:=new_hash.finish().hex_encode()
	ck(old_digest==new_digest and result>1000,"Actual production pre-upload geometry digest unchanged")
	print("GRASS_PLACEMENT_DIGEST tufts=",result," old=",old_digest," new=",new_digest)
	return result
func run()->void:
	var y:=Yard.new();root.add_child(y);var park=y.park
	var authority:Array=[park.obstacles.duplicate(),park.camera_solids.duplicate(),park.path_bounds.duplicate(),park.path_local.duplicate(),park.path_half.duplicate(),park.paving_bounds.duplicate(),park.road_bounds.duplicate(),park.paths.size(),park.render_batches.size()]
	var mask:=Mask.new(park);ck(mask.usable,"Actual complete campus paths/rectangles indexed")
	if not mask.usable:y.queue_free();await process_frame;quit(2);return
	query_witness(park,mask)
	var oversized:=OversizedSurface.new();var rejected:=Mask.new(oversized)
	ck(not rejected.usable and rejected.cells.size()<=Mask.MAX_CELLS and rejected.links<=Mask.MAX_LINKS,"Oversized geometry cannot allocate a giant grid")
	for point in [Vector3(-5000.,0.,5000.),Vector3(9000.,0.,0.)]:ck(rejected.is_grass(point)==(oversized.surface_at(point)=="grass"),"Memory guard retains original oracle result rather than skipping geometry")
	oversized.free()
	# The original oracle loops the actual paths, not their parallel data.
	# An extra unused path record is safe in the original and never indexed.
	park.path_bounds.append(Rect2(36.,30.,2.,2.));park.path_local.append(Transform3D.IDENTITY);park.path_half.append(Vector2(50.,50.))
	var mismatched:=Mask.new(park);ck(not mismatched.usable,"Unused malformed path data cannot create grass exclusions")
	var probe:=Vector3(37.,.008,31.);ck(mismatched.is_grass(probe)==(park.surface_at(probe)=="grass"),"Original safe path-count behavior on excess parallel records")
	park.path_bounds.pop_back();park.path_local.pop_back();park.path_half.pop_back()
	var old:=LinearLandscape.new();var fresh:=Landscape.new();root.add_child(old);root.add_child(fresh)
	var expected:Dictionary={};var got:Dictionary={};var old_us:=0;var new_us:=0
	# Same production sampling function in both arms: the baseline calls the
	# actual original park.surface_at instead of using indexed mask candidates.
	for pass_id in 2:
		var t0:=Time.get_ticks_usec();expected=old.sample_groups(park,null);old_us=Time.get_ticks_usec()-t0
		t0=Time.get_ticks_usec();got=fresh.sample_groups(park,mask);new_us=Time.get_ticks_usec()-t0
		ck(old.sample_queries==fresh.sample_queries and old.sample_queries>=77744,"All original base and edge probes still evaluated in the same RNG stream")
		print("GRASS_SAMPLE pass=",pass_id," queries=",old.sample_queries," linear_usec=",old_us," indexed_usec=",new_us)
		var n:=exact_groups(expected,got);ck(n>1000,"Thousands of actual source tufts")
	var t0:=Time.get_ticks_usec();old.build(park);var full_old:=Time.get_ticks_usec()-t0
	t0=Time.get_ticks_usec();fresh.build(park);var full_new:=Time.get_ticks_usec()-t0
	ck(old.instance_total()==fresh.instance_total() and old.chunks.size()==fresh.chunks.size() and old.chunks.size()==expected.size(),"Full actual MultiMesh build has identical chunk/tuft counts")
	ck(old.sample_queries==fresh.sample_queries,"Actual full build used same number of original sample probes")
	print("GRASS_BUILD queries=",old.sample_queries," tufts=",old.instance_total()," chunks=",old.chunks.size()," linear_usec=",full_old," indexed_usec=",full_new," headless=",DisplayServer.get_name()=="headless")
	var keys:=expected.keys()
	for i in old.chunks.size():
		var a:MultiMeshInstance3D=old.chunks[i];var b:MultiMeshInstance3D=fresh.chunks[i]
		ck(a.name==b.name and a.position==b.position and a.cast_shadow==b.cast_shadow and a.visible==b.visible and a.multimesh.custom_aabb==b.multimesh.custom_aabb and a.multimesh.instance_count==b.multimesh.instance_count and a.multimesh.instance_count==expected[keys[i]].size(),"Same actual chunk placement, AABB, render properties and count")
		if DisplayServer.get_name()!="headless":
			for j in a.multimesh.instance_count:
				var transform:Transform3D=expected[keys[i]][j][0];transform.origin-=a.position
				ck(a.multimesh.get_instance_transform(j).is_equal_approx(transform) and b.multimesh.get_instance_transform(j).is_equal_approx(transform),"Native transform upload matches exact pre-upload source")
				ck(a.multimesh.get_instance_color(j).is_equal_approx(expected[keys[i]][j][1]) and b.multimesh.get_instance_color(j).is_equal_approx(expected[keys[i]][j][1]),"Native color upload matches exact pre-upload source")
	ck(old.chunks[0].multimesh.mesh.surface_get_arrays(0)==fresh.chunks[0].multimesh.mesh.surface_get_arrays(0),"Actual blade mesh geometry/UV/normals unchanged")
	for setting in [[0,0,Vector3.ZERO],[2,1,Vector3(-25,0,20)],[3,2,Vector3(-25,0,20)],[3,0,Vector3(26,0,12)],[1,1,Vector3(26,0,12)]]:
		old.update_detail(setting[0],setting[1],setting[2]);fresh.update_detail(setting[0],setting[1],setting[2])
		for i in old.chunks.size():ck(old.chunks[i].visible==fresh.chunks[i].visible and old.chunks[i].multimesh.visible_instance_count==fresh.chunks[i].multimesh.visible_instance_count,"Same actual LOD and visibility after weather/focus/preset change")
		ck(old.grass_material.get_shader_parameter("weather")==fresh.grass_material.get_shader_parameter("weather"),"Same actual grass weather control")
	ck(authority==[park.obstacles,park.camera_solids,park.path_bounds,park.path_local,park.path_half,park.paving_bounds,park.road_bounds,park.paths.size(),park.render_batches.size()],"No authoritative collision/camera/surface or static scene mutation")
	print("GRASS_SURFACE_INDEX checks=",checks," failures=",failures)
	old.queue_free();fresh.queue_free();y.queue_free();await process_frame;quit(1 if failures else 0)
