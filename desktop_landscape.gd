extends Node3D
# Decorative native-only grass, chunked for frustum culling. Never adds
# collision or changes NPC/navigation decisions. Separate RNG from the map.
const GrassShader=preload("res://desktop_grass.gdshader")
const CHUNK=6.0
const MAX_DISTANCE=32.0
var chunks: Array[MultiMeshInstance3D]=[]
var grass_material: ShaderMaterial
var built: bool=false
var active_quality: int=-1
var active_weather: int=-1
var last_focus:=Vector3(999,999,999)

func build(park: Node3D) -> void:
	if built:
		return
	built=true
	grass_material=ShaderMaterial.new()
	grass_material.shader=GrassShader
	var mesh:=make_tuft()
	mesh.surface_set_material(0,grass_material)
	var rng:=RandomNumberGenerator.new()
	rng.seed=820174
	# Lawn strips along the original yard and the two green edges of the park.
	# Explicit planting beds avoid the paved central square, training equipment
	# and the gang/arena routes; surface_at and obstacles guard each candidate.
	var beds: Array[Rect2]=[
		Rect2(-12.9,-4.7,5.1,10.7),Rect2(7.7,-4.7,5.1,10.7),
		Rect2(-12.8,9.3,9.0,3.8),Rect2(3.8,9.3,9.0,3.8),
		Rect2(-32.8,18.0,7.0,15.0),Rect2(-18.2,18.0,6.2,15.0),
		Rect2(-30.8,-14.5,2.4,28.0),Rect2(28.4,-14.5,2.4,28.0)
	]
	var groups: Dictionary={}
	for bed in beds:
		for i in range(ceili(bed.get_area()*43.0)):
			var x: float=rng.randf_range(bed.position.x,bed.end.x)
			var z: float=rng.randf_range(bed.position.y,bed.end.y)
			var pos:=Vector3(x,0.008,z)
			if park.surface_at(pos)!="grass" or park.blocked(pos):
				continue
			# Avoid a rim of grass crossing the visible edge of a path.
			var clear: bool=true
			for d in [Vector3(0.14,0,0),Vector3(-0.14,0,0),Vector3(0,0,0.14),Vector3(0,0,-0.14)]:
				if park.surface_at(pos+d)!="grass":
					clear=false
					break
			if not clear:
				continue
			var key:=Vector2i(floori(x/CHUNK),floori(z/CHUNK))
			if not groups.has(key):
				groups[key]=[]
			var height: float=rng.randf_range(0.055,0.16)
			var width: float=rng.randf_range(0.70,1.30)
			var base:=Basis(Vector3.UP,rng.randf_range(0,TAU)).scaled(Vector3(width,height/0.12,width))
			var tint:=Color("#7e9951").lerp(Color("#405c31"),rng.randf())
			if rng.randf()<0.12:
				tint=tint.lerp(Color("#b4a36a"),0.54)
			groups[key].append([Transform3D(base,pos),tint])
	for key in groups:
		var entries: Array=groups[key]
		var mm:=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.use_colors=true
		mm.mesh=mesh
		mm.instance_count=entries.size()
		var center:=Vector3((key.x+0.5)*CHUNK,0,(key.y+0.5)*CHUNK)
		for i in range(entries.size()):
			var transform: Transform3D=entries[i][0]
			transform.origin-=center
			mm.set_instance_transform(i,transform)
			mm.set_instance_color(i,entries[i][1])
		mm.custom_aabb=AABB(Vector3(-CHUNK*0.5-0.3,-0.03,-CHUNK*0.5-0.3),Vector3(CHUNK+0.6,0.35,CHUNK+0.6))
		var node:=MultiMeshInstance3D.new()
		node.name="Grass_%d_%d"%[key.x,key.y]
		node.multimesh=mm
		node.position=center
		# Grass is dense microgeometry, receives shadows but does not cast
		# thousands of tiny additional shadow casters.
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		chunks.append(node)
		node.hide()

func make_tuft() -> ArrayMesh:
	# Five tapering, curved blades, actual triangles instead of billboards.
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for blade in range(5):
		var angle: float=float(blade)*TAU/5.0
		var forward:=Vector3(cos(angle),0,sin(angle))
		var side:=Vector3(-sin(angle),0,cos(angle))
		var h: float=0.11+0.018*cos(float(blade)*2.1)
		var lower: Vector3=forward*0.022
		var middle: Vector3=forward*0.039+Vector3.UP*h*0.52
		var tip: Vector3=forward*0.071+Vector3.UP*h
		for point in [lower-side*0.009,middle+side*0.005,middle-side*0.005,lower-side*0.009,lower+side*0.009,middle+side*0.005,middle-side*0.005,middle+side*0.005,tip]:
			st.set_uv(Vector2(0,point.y/h))
			st.add_vertex(point)
	st.generate_normals()
	return st.commit()

func update_detail(quality: int,mode: int,focus: Vector3) -> void:
	if not built:
		return
	var changed: bool=quality!=active_quality or mode!=active_weather
	if not changed and last_focus.distance_squared_to(focus)<4.0:
		return
	active_quality=quality
	active_weather=mode
	last_focus=focus
	if changed:
		grass_material.set_shader_parameter("weather",float(mode))
		grass_material.set_shader_parameter("wind",0.7 if mode==1 else 0.26)
	for chunk in chunks:
		var distance: float=chunk.position.distance_to(focus)
		var visible_now: bool=quality>=2 and distance<(MAX_DISTANCE if quality==3 else 21.0)
		if chunk.visible!=visible_now:
			chunk.visible=visible_now
		if visible_now:
			var density: float=(1.0 if quality==3 else 0.55)*lerpf(1.0,0.45,smoothstep(12.0,MAX_DISTANCE,distance))
			var count: int=maxi(1,int(float(chunk.multimesh.instance_count)*density))
			if chunk.multimesh.visible_instance_count!=count:
				chunk.multimesh.visible_instance_count=count

func instance_total() -> int:
	var total: int=0
	for chunk in chunks:
		total+=chunk.multimesh.instance_count
	return total
