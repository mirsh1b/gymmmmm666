extends RefCounted
const Product=preload("res://environment/retail_pack.gd")
const LabelFinish=preload("res://environment/grocer_finish.gdshader")
const IDS=["water","stew","snack","meal"]
const TEXTURES=[preload("res://assets/grocer_art/water.png"),preload("res://assets/grocer_art/stew.png"),preload("res://assets/grocer_art/snack.png"),preload("res://assets/grocer_art/meal.png")]
static func mesh_for(id:String,cache:Dictionary)->PrimitiveMesh:
	if cache.has(id):return cache[id]
	var mesh:PrimitiveMesh
	if id=="grocer_glass":
		mesh=BoxMesh.new();var glass:=ShaderMaterial.new();glass.shader=preload("res://environment/grocer_glass.gdshader");mesh.material=glass
	else:
		var ix:=IDS.find(id.trim_prefix("grocer_"))
		var p:=Product.new();p.carton=ix>=2;var cast:Array
		match ix:
			0:cast=[[-.50,.36],[-.47,.44],[-.40,.48],[-.36,.45],[-.32,.48],[.05,.48],[.11,.45],[.16,.47],[.23,.46],[.34,.27],[.39,.19],[.405,.22],[.48,.22],[.50,.18]]
			1:cast=[[-.50,.48],[-.47,.499],[-.435,.48],[-.32,.475],[-.28,.486],[-.24,.475],[.24,.475],[.28,.486],[.32,.475],[.445,.48],[.47,.499],[.50,.48]]
			2:cast=[[-.50,.29],[-.465,.40],[-.37,.48],[.16,.47],[.34,.42],[.43,.30],[.46,.36],[.50,.35]]
			_:cast=[[-.50,.39],[-.43,.43],[.29,.48],[.32,.495],[.44,.499],[.50,.48]]
		for q in cast:p.custom_profile.append(Vector2(q[0],q[1]))
		var mat:=ShaderMaterial.new();mat.shader=LabelFinish;mat.set_shader_parameter("item",ix);mat.set_shader_parameter("printed",TEXTURES[ix])
		mesh=p;mesh.material=mat
	cache[id]=mesh;return mesh
