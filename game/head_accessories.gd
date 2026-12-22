extends Node3D
# All positions are in the neutral anatomical mesh space. The head bone
# deformation transforms this entire node, keeping hair and face attached.
const DATA_DIR = "res://assets/body/"
const FacePerformance=preload("res://face_performance.gd")
var performance:=FacePerformance.new()
var driver: Node
var live_skin: ShaderMaterial
var brow_centers:=PackedVector3Array()
var face_elapsed:=0.0
var sent_weights:=Vector4(-1,-1,-1,-1)
var sent_blink:=-1.0
var sent_up:=Vector3.ZERO
const NpcFaces=preload("res://npc_faces.gd")
var face_identity: int=-1
var brows: Array[MeshInstance3D]=[]
const STYLE_NAMES = ["Без волос", "Buzz cut", "Crew cut", "French crop", "Боковой пробор", "Slick back", "Quiff", "Undercut", "Кудри", "Ирокез", "Пучок"]
var hairstyle: int = 2
var hair: MeshInstance3D
static var hair_meshes: Dictionary = {}
static var face_data: Dictionary = {}
static var eye_mesh: SphereMesh
static var groom_field:Texture2D
static var optical_field:Texture2D
var hair_material: ShaderMaterial
var brow_material: ShaderMaterial
var eye_material: ShaderMaterial
var inner_tissue:StandardMaterial3D
var ready_for_style: bool = false

func read_json(path: String) -> Variant:
	var file: FileAccess = FileAccess.open(DATA_DIR+path,FileAccess.READ)
	if file == null:
		return null
	return JSON.parse_string(file.get_as_text())

func vector_from(p: Array) -> Vector3:
	return Vector3(float(p[0]),float(p[1]),float(p[2]))

func _ready() -> void:
	hair_material=ShaderMaterial.new()
	hair_material.shader=preload("res://assets/body/portrait/hair.gdshader")
	brow_material=ShaderMaterial.new()
	brow_material.shader=preload("res://assets/body/portrait/brow.gdshader")
	if not is_instance_valid(groom_field):
		groom_field=preload("res://assets/body/portrait/material_map.gd").read(DATA_DIR+"portrait/groom_field.png",Color(.55,.55,.5))
	hair_material.set_shader_parameter("groom_field",groom_field)
	brow_material.set_shader_parameter("groom_field",groom_field)
	inner_tissue=preload("res://head_insets.gd").build(self)
	eye_material = ShaderMaterial.new()
	eye_material.shader = preload("res://assets/body/eye.gdshader")
	if not is_instance_valid(optical_field):
		optical_field=preload("res://assets/body/portrait/material_map.gd").read(DATA_DIR+"portrait/eye_optics.png",Color(.53,.53,.53))
	eye_material.set_shader_parameter("eye_optics",optical_field)
	hair = MeshInstance3D.new()
	hair.name = "Hair"
	hair.material_override = hair_material
	add_child(hair)
	if face_data.is_empty():
		var parsed: Variant = read_json("face_features.json")
		if parsed is Dictionary:
			face_data = parsed
	var face: Dictionary = face_data
	if not face.is_empty():
		for center in face["eye_centers"]:
			make_eye(vector_from(center),vector_from(face["eye_radius"]))
		for strip in face["brows"]:
			make_brow(strip)
	ready_for_style = true
	set_hairstyle(hairstyle)

func bind_performance(actor: Node, skin: ShaderMaterial) -> void:
	driver=actor if is_instance_valid(actor) and "exercise_motion" in actor else null
	live_skin=skin

func set_complexion(filter: Vector3) -> void:
	if inner_tissue!=null:
		inner_tissue.albedo_color=Color(clampf(filter.x,.30,1.2),clampf(filter.y,.25,1.2),clampf(filter.z,.22,1.2))
	if eye_material!=null:
		eye_material.set_shader_parameter("lid_skin",Vector3(0.44,0.25,0.18)*filter)

func react_to_result(won: bool) -> void:
	performance.react(won)

func _process(dt: float) -> void:
	face_elapsed+=dt
	# Only facial rendering is sampled less often at distance. No world actors,
	# simulation or network state are enabled/disabled by this visual LOD.
	if face_elapsed<0.025 or not ready_for_style:
		return
	var camera:=get_viewport().get_camera_3d()
	if camera!=null and global_position.distance_squared_to(camera.global_position)>81.0 and face_elapsed<0.09:
		return
	var effort:=0.0
	var fatigue:=0.0
	if is_instance_valid(driver):
		fatigue=clampf(float(driver.gait_fatigue_target),0.0,1.0)
		if int(driver.motion_mode)>=0:
			effort=clampf(float(driver.exercise_motion.brace)*0.63+float(driver.exercise_motion.strain_blend)*0.37,0.0,1.0)
			effort*=clampf(float(driver.last_mount),0.0,1.0)
	performance.advance(face_elapsed,effort,fatigue)
	face_elapsed=0.0
	apply_performance()

func apply_performance() -> void:
	var w:=performance.weights
	var eye:=performance.eyes(face_identity)
	eye_material.set_shader_parameter("eye_activity",eye)
	var weights_changed:=not w.is_equal_approx(sent_weights)
	if live_skin!=null:
		if not is_equal_approx(eye.z,sent_blink):
			live_skin.set_shader_parameter("facial_blink",eye.z)
			sent_blink=eye.z
		if weights_changed:
			live_skin.set_shader_parameter("facial_expression",w)
		if w.length_squared()>0.00001 or eye.z>0.0:
			var up:=transform.basis.y.normalized()
			if not up.is_equal_approx(sent_up):
				live_skin.set_shader_parameter("facial_up",up)
				sent_up=up
	if not weights_changed:
		return
	sent_weights=w
	for i in brows.size():
		var origin:=brow_centers[i]
		var side:=signf(origin.x)
		# A descending/inward brow moves over a convex orbital rim. A rigid
		# XY-only translation buried the outer hairs during exertion. Follow
		# the local outward normal, with zero extra lift in neutral.
		var shift_y:=0.0018*w.z-0.0025*w.x-0.0014*w.y+0.0007*w.w
		var forward_fit:=minf(.0040,maxf(0.,-shift_y)*.77+.00135*w.x+.0004*w.w)
		var outward:=Vector3(side*.31,.06,-.95).normalized()
		brows[i].position=origin+Vector3(-side*.0015*w.x,shift_y,0)+outward*forward_fit
		brows[i].rotation.z=side*(0.075*w.x-0.10*w.w-0.04*w.z)

func make_eye(center: Vector3,radii: Vector3) -> void:
	var eye: MeshInstance3D = MeshInstance3D.new()
	if eye_mesh==null:
		eye_mesh = SphereMesh.new()
		eye_mesh.radius = 0.0151
		eye_mesh.height = 0.0302
		eye_mesh.radial_segments = 48
		eye_mesh.rings = 24
	eye.mesh = eye_mesh
	eye.material_override = eye_material
	add_child(eye)
	eye.position = center
	eye.scale = radii*Vector3(1.09,1.0,1.025)/0.0151

func set_face_identity(id: int) -> void:
	if face_identity==id:
		return
	face_identity=NpcFaces.clean_id(id)
	var row: Array=NpcFaces.profile(face_identity)
	if not ready_for_style:
		return
	for brow in brows:
		brow.hide()
		brow.queue_free()
	brows.clear()
	brow_centers.clear()
	sent_weights=Vector4(-1,-1,-1,-1)
	for strip in face_data.get("brows",[]):
		make_brow(strip)
	var tint: Color=NpcFaces.HAIR_COLORS[int(row[8])]
	hair_material.set_shader_parameter("tint_gain",Vector3.ONE if face_identity<0 else Vector3(clampf(tint.r/0.24,0.24,2.6),clampf(tint.g/0.17,0.25,2.5),clampf(tint.b/0.12,0.27,2.4)))
	brow_material.set_shader_parameter("brow_tint",Color("#48332b") if face_identity<0 else tint.darkened(.1))
	eye_material.set_shader_parameter("iris_color",NpcFaces.IRIS_COLORS[int(row[9])])

func make_brow(strip: Array) -> void:
	var vertices: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var indices: PackedInt32Array = PackedInt32Array()
	var row: Array=NpcFaces.profile(face_identity)
	var colors:=PackedColorArray()
	var coords:=PackedVector2Array()
	for i in strip.size():
		var v: Vector3=vector_from(strip[i])
		var along:=float(i>>1)/maxf(1.0,float((strip.size()>>1)-1))
		# Taper each end; a dense middle and irregular, fine ends replace
		# the solid painted rectangular brow in the old player portrait.
		var middle:Vector3=(vector_from(strip[i&~1])+vector_from(strip[(i&~1)+1]))*0.5
		var thick:=0.62+0.83*sin(PI*along)
		coords.append(Vector2(along,float(i%2)))
		v=middle.lerp(v,thick)
		var shade:=clampf(0.76+0.19*sin(float(i)*2.12)+0.13*absf(2.0*along-1.0),0.50,1.0)
		colors.append(Color(shade,shade,0.0 if v.x<0 else 1.0))
		if face_identity>=0:
			v=NpcFaces.sculpt(v,row)
			v.y+=(v.y-1.688)*float(row[5])*0.24
			v.z-=0.0007
		v.z-=0.00115
		vertices.append(v)
		normals.append(Vector3(signf(v.x)*0.41,0.06,-0.91).normalized())
	for i in range(0,vertices.size()-2,2):
		indices.append_array(PackedInt32Array([i,i+2,i+1,i+1,i+2,i+3]) if vertices[0].x<0 else PackedInt32Array([i,i+1,i+2,i+1,i+3,i+2]))
	# Use the brow's own local pivot, not the athlete's feet.
	var center:=Vector3.ZERO
	for point in vertices:
		center+=point
	center/=maxi(vertices.size(),1)
	for i in vertices.size():
		vertices[i]-=center
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = coords
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var brow: MeshInstance3D = MeshInstance3D.new()
	brow.mesh = mesh
	brow.material_override = brow_material
	brow.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	brow.position=center
	add_child(brow)
	brows.append(brow)
	brow_centers.append(center)

func load_hair(style: int) -> ArrayMesh:
	if hair_meshes.has(style):
		return hair_meshes[style] as ArrayMesh
	var file_index: int = floori(float(style-1)/2.0)
	var data: Variant = read_json("hair_%d.json" % file_index)
	if not data is Array or data.size()!=2:
		return null
	var entry: Dictionary = data[(style-1)%2]
	var vertices: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var colors: PackedColorArray = PackedColorArray()
	var indices: PackedInt32Array = PackedInt32Array()
	var source:Array=entry["vertices"]
	var short_cut:Array=data[0]["vertices"] if style==2 else []
	for i in source.size():
		var row:Array=source[i]
		var point:=Vector3(float(row[0]),float(row[1]),float(row[2]))/100000.0
		if style==2 and short_cut.size()==source.size():
			# The everyday crew cut closely follows the crown. Other selectable
			# silhouettes (quiff, undercut, bun...) retain their authored volume.
			var anchor:Array=short_cut[i]
			var cropped:=Vector3(float(anchor[0]),float(anchor[1]),float(anchor[2]))/100000.0
			point=point.lerp(cropped,0.64)
		vertices.append(point)
		var n: Vector3 = Vector3(float(row[3]),float(row[4]),float(row[5]))/10000.0
		normals.append(n.normalized() if n.length_squared()>0.00001 else Vector3.UP)
		var shade: float = float(row[6])/255.0
		var fade: float = float(row[7])/255.0 if row.size()>7 else 0.0
		var dark: Color = Color("#3d2c24")*Color(shade,shade,shade,1.0)
		var scalp: Color = Color("#594235")
		# Use the authored scalp-edge fade as the mask. Vary only the
		# hairline, leaving the crown, styles and selectable bald head alone.
		var hairline:=clampf(fade,0.0,1.0)
		var strands:=0.5+0.5*sin(point.x*730.0+point.z*509.0+point.y*117.0)
		colors.append(dark.lerp(scalp,hairline*(0.65+0.35*strands)))
	for value in entry["indices"]:
		var index: int = int(value)
		if index<0 or index>=vertices.size():
			return null
		indices.append(index)
	preload("res://head_insets.gd").feather_hairline(vertices,normals,colors,indices)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	hair_meshes[style] = mesh
	return mesh

func set_hairstyle(value: int) -> void:
	hairstyle = clampi(value,0,STYLE_NAMES.size()-1)
	if not ready_for_style:
		return
	if hairstyle == 0:
		hair.visible = false
		return
	var mesh: ArrayMesh = load_hair(hairstyle)
	hair.mesh = mesh
	hair.visible = mesh != null
