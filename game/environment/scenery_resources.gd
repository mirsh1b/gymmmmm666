extends RefCounted
## Every park owns its weather uniforms; never share mutable materials across
## two live worlds. Within that park, a render layer is not a new material.
const Scenery=preload("res://yard_scenery.gdshader")
const Glazing=preload("res://campus_glazing.gdshader")
const DoorLeaf=preload("res://environment/pressed_door_leaf.gd")
const DoorPaint=preload("res://environment/door_enamel.gdshader")
const KINDS={"canopy":1,"leaf":1,"evergreen":1,"cylinder":2,"street_bough":2,"facade":3,"glass":4,"ground":5,"wood":6,"asphalt":7,"lamp":8,"brick":9,"polymer":10,"doorsteel":11}
var materials:Dictionary={}
var meshes:Dictionary={}

func mesh_for(shape:String,layer:int)->PrimitiveMesh:
	var kind: int=-1 if shape=="campus_glass" else int(KINDS.get(shape,0))
	var topology: String=("crown_far" if layer==2 else "crown_near") if shape=="leaf" else (shape if shape in ["canopy","evergreen","cylinder","street_bough","ridged_roof","doorsteel"] else "box")
	var key: String="%s:%d"%[topology,kind]
	if meshes.has(key):return meshes[key]
	if not materials.has(kind):
		var mat:=ShaderMaterial.new()
		mat.shader=Glazing if kind==-1 else (DoorPaint if kind==11 else Scenery)
		if kind!=-1:mat.set_shader_parameter("kind",kind)
		materials[kind]=mat
	var mesh:PrimitiveMesh
	match topology:
		"canopy":
			mesh=preload("res://environment/deciduous_crown.gd").new()
		"doorsteel":
			mesh=DoorLeaf.new()
		"evergreen":
			var cone:=CylinderMesh.new()
			cone.top_radius=.025;cone.bottom_radius=.50;cone.height=1.0;cone.radial_segments=9;cone.rings=1
			mesh=cone
		"crown_far","crown_near":
			var sphere:=SphereMesh.new()
			sphere.radius=.5;sphere.height=1.0
			sphere.radial_segments=8 if layer==2 else 12
			sphere.rings=4 if layer==2 else 6
			mesh=sphere
		"ridged_roof":
			var ridge:=PrismMesh.new()
			ridge.size=Vector3.ONE
			mesh=ridge
		"street_bough":
			# One short straight taper per branch. No hidden concentric rings
			# or end caps at buried branch junctions.
			var bough:=CylinderMesh.new()
			bough.top_radius=.27;bough.bottom_radius=.50;bough.height=1.0
			bough.radial_segments=6;bough.rings=0;bough.cap_top=false;bough.cap_bottom=false
			mesh=bough
		"cylinder":
			var trunk:=CylinderMesh.new()
			trunk.top_radius=.34;trunk.bottom_radius=.5;trunk.height=1.0;trunk.radial_segments=8
			mesh=trunk
		_:
			mesh=BoxMesh.new()
	mesh.material=materials[kind]
	meshes[key]=mesh
	return mesh
