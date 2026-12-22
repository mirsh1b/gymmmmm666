extends RefCounted
## One untextured opaque 3D mesh, instanced for every bird and quality level.
## A tapered back, lighter belly, split tail and swept primary feathers remain
## recognizable in glide; the wing-root falloff is encoded in UV.y.
const Feather = preload("res://environment/swallow.gdshader")

static func face(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, colour: Color, flex: bool=false) -> void:
	for v: Vector3 in [a,b,c]:
		st.set_color(colour)
		st.set_uv(Vector2(0.0, smoothstep(0.028,0.165,absf(v.x)) if flex else 0.0))
		st.add_vertex(v)

static func build() -> ArrayMesh:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var back:=Color("#343c46");var belly:=Color("#b2afa0");var primary:=Color("#2b343a")
	var throat:=Vector3(0,0.008,-0.116);var crown:=Vector3(0,0.038,-0.080)
	var keel:=Vector3(0,-0.032,-0.025);var ridge:=Vector3(0,0.030,-0.006)
	var tail:=Vector3(0,0.000,0.108)
	for hand in [-1.0,1.0]:
		var shoulder:=Vector3(0.030*hand,0.005,-0.032)
		var rear:=Vector3(0.021*hand,0.003,0.059)
		var elbow:=Vector3(0.122*hand,0.021,-0.050)
		var tip:=Vector3(0.218*hand,-0.004,0.065)
		var trailing:=Vector3(0.098*hand,0.008,0.040)
		face(st,throat,shoulder,crown,back);face(st,throat,keel,shoulder,belly)
		face(st,crown,shoulder,ridge,back);face(st,ridge,shoulder,rear,back)
		face(st,keel,rear,shoulder,belly);face(st,ridge,rear,tail,back);face(st,rear,keel,tail,belly)
		face(st,shoulder,elbow,trailing,back,true);face(st,elbow,tip,trailing,primary,true)
		face(st,shoulder,trailing,rear,back,true)
		face(st,rear,Vector3(0.049*hand,0.008,0.148),tail,primary)
	st.generate_normals()
	var mesh:=st.commit()
	var mat:=ShaderMaterial.new();mat.shader=Feather
	mesh.surface_set_material(0,mat)
	return mesh
