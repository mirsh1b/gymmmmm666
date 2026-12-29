extends RefCounted
## Existing lifting room architecture, real geometry only. Existing map,
## obstacles, station contact surfaces, lights, weather and saves untouched.
const Profile=preload("res://environment/hall_architecture_mesh.gd")
const Coat=preload("res://environment/gym_powder_coat.gdshader")
const Wood=preload("res://world/lifting_room_art.gd")

static func metal(tint:Color,bare:float)->ShaderMaterial:
	var mat:=ShaderMaterial.new()
	mat.shader=Coat
	mat.set_shader_parameter("paint",tint)
	mat.set_shader_parameter("bare_steel",bare)
	return mat

static func batch(park,name:String,part:int,material:ShaderMaterial,origins:Array[Vector3])->void:
	var mesh=Profile.new()
	mesh.part=part
	mesh.material=material
	var mm:=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.use_colors=true
	mm.mesh=mesh
	mm.instance_count=origins.size()
	for i in origins.size():
		mm.set_instance_transform(i,Transform3D(Basis.IDENTITY,origins[i]))
		mm.set_instance_color(i,Color.WHITE)
	var node:=MultiMeshInstance3D.new()
	node.name=name;node.multimesh=mm
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	park.add_child(node)
	park.render_batches.append(node)
	park.instance_count+=mm.instance_count
	# All true dry indoor finishes; never feed outdoor weather into them.

static func origins_for(part:int)->Array[Vector3]:
	var origins:Array[Vector3]=[]
	match part:
		Profile.Part.DUCT:
			origins.append(Vector3(-7.24,4.10,-12.35))
		Profile.Part.FLANGE:
			for z:float in [-17.9,-15.15,-12.4,-9.65,-6.9]:
				origins.append(Vector3(-7.24,4.10,z))
		Profile.Part.HANGER:
			for z:float in [-17.9,-15.15,-12.4,-9.65,-6.9]:
				origins.append(Vector3(-7.24,Profile.HANGER_Y,z))
		Profile.Part.COLUMN:
			for x:float in [-8.78,12.78]:
				for z:float in [-18.6,-14.1,-9.6,-6.0]:
					origins.append(Vector3(x,2.652,z))
		Profile.Part.BAFFLE_BACK,Profile.Part.BAFFLE_WOOD:
			for x:float in [-3.6,.6,4.8,9.0]:
				for z:float in [-17.2,-11.8,-6.8]:
					origins.append(Vector3(x,4.88,z+.40))
	return origins

static func build(park)->void:
	var galvanized:=metal(Color("#9da8a2"),.70)
	var graphite:=metal(Color("#435552"),0.)
	var backing:=metal(Color("#292f2f"),0.)
	var oak:ShaderMaterial=Wood.material(4,Color("#d1b188"))
	batch(park,"HallFoldedVentilation",Profile.Part.DUCT,galvanized,origins_for(Profile.Part.DUCT))
	batch(park,"HallVentilationCollars",Profile.Part.FLANGE,galvanized,origins_for(Profile.Part.FLANGE))
	batch(park,"HallVentilationHangers",Profile.Part.HANGER,graphite,origins_for(Profile.Part.HANGER))
	batch(park,"HallSteelIColumns",Profile.Part.COLUMN,graphite,origins_for(Profile.Part.COLUMN))
	batch(park,"HallAcousticCassette",Profile.Part.BAFFLE_BACK,backing,origins_for(Profile.Part.BAFFLE_BACK))
	batch(park,"HallAcousticTimberSlats",Profile.Part.BAFFLE_WOOD,oak,origins_for(Profile.Part.BAFFLE_WOOD))
