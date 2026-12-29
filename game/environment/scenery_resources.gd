extends RefCounted
## Every park owns its weather uniforms; never share mutable materials across
## two live worlds. Within that park, a render layer is not a new material.
const Scenery=preload("res://yard_scenery.gdshader")
const Glazing=preload("res://campus_glazing.gdshader")
const DoorLeaf=preload("res://environment/pressed_door_leaf.gd")
const DoorPaint=preload("res://environment/door_enamel.gdshader")
const KINDS={"retail_tub":13,"retail_carton":14,"retail_oak":15,"retail_back":16,"garden_ovoid":1,"tree_bark":12,"leaf":1,"evergreen":1,"cylinder":2,"street_bough":2,"facade":3,"glass":4,"ground":5,"wood":6,"asphalt":7,"lamp":8,"brick":9,"polymer":10,"doorsteel":11}
const Retail=preload("res://environment/retail_finish.gdshader")
const Bark=preload("res://environment/park_bark.gdshader")
const Foliage=preload("res://environment/park_foliage.gdshader")
const URBAN_PREVIOUS={"rendered_wall":"box","apartment_core":"facade","apartment_glass":"glass"}
var urban_lods:Array=[]
var photographic:Dictionary={}
var materials:Dictionary={}
var meshes:Dictionary={}

func mesh_for(shape:String,layer:int)->PrimitiveMesh:
	if shape=="grocer_board":return mesh_for("retail_oak",layer)
	if shape=="grocer_back":return mesh_for("retail_back",layer)
	if shape.begins_with("grocer_"):return preload("res://environment/grocer_products.gd").mesh_for(shape,meshes)
	var kind: int=-1 if shape=="campus_glass" else int(KINDS.get(shape,0))
	if shape in ["apartment_core","rendered_wall"]:kind=17
	if shape=="apartment_glass":kind=18
	var topology: String=("crown_far" if layer==2 else "crown_near") if shape in ["leaf","garden_ovoid"] else (shape if shape in ["evergreen","cylinder","street_bough","ridged_roof","doorsteel"] else "box")
	if shape=="tree_bark":topology="cylinder"
	if kind in [13,14]:topology=shape
	var key: String="%s:%d"%[topology,kind]
	if meshes.has(key):return meshes[key]
	if not materials.has(kind):
		var mat:=ShaderMaterial.new()
		mat.shader=Glazing if kind==-1 else (DoorPaint if kind==11 else Scenery)
		if kind==-1:
			# Same endpoints for every isolated park and for the dummy QA renderer.
			mat.set_shader_parameter("face_reflectance",.076);mat.set_shader_parameter("grazing_reflectance",.58)
		else:mat.set_shader_parameter("kind",kind)
		if kind in [13,14,15,16]:
			mat.shader=Retail;mat.set_shader_parameter("kind",kind)
			if kind in [13,14]:mat.set_shader_parameter("print_map",preload("res://assets/retail/protein_label.png") if kind==13 else preload("res://assets/retail/footwear_label.png"))
			if kind==15:
				mat.set_shader_parameter("oak_grain",preload("res://assets/retail/oak-color.jpg"));mat.set_shader_parameter("oak_surface",preload("res://assets/retail/oak-surface.jpg"))
		if kind==17:
			mat.shader=preload("res://environment/mineral_residential.gdshader");mat.set_shader_parameter("kind",kind)
			mat.set_shader_parameter("finish",preload("res://assets/urban_finish/mineral-render-base.webp"))
			mat.set_shader_parameter("slope_roughness",preload("res://assets/urban_finish/mineral-render-surface.webp"))
		if kind==18:
			mat.shader=preload("res://environment/apartment_pane.gdshader");mat.set_shader_parameter("kind",kind)
		if kind==12:
			mat.shader=Bark
			mat.set_shader_parameter("pigment",preload("res://assets/park_cc0/bark-color.jpg"));mat.set_shader_parameter("micro",preload("res://assets/park_cc0/bark-surface.jpg"))
		if kind==9:
			mat.set_shader_parameter("brick_color",preload("res://assets/park_real/brick-color.webp"))
			mat.set_shader_parameter("brick_surface",preload("res://assets/park_real/brick-surface.webp"))
		if kind==6:
			mat.set_shader_parameter("oak_color",preload("res://assets/hall_finishes/oak-pigment.jpg"))
			mat.set_shader_parameter("oak_surface",preload("res://assets/hall_finishes/oak-surface.jpg"))
		if kind==7:
			mat.set_shader_parameter("road_color",preload("res://assets/park_cc0/asphalt-color.jpg"));mat.set_shader_parameter("road_surface",preload("res://assets/park_cc0/asphalt-surface.jpg"))
		materials[kind]=mat
	var mesh:PrimitiveMesh
	match topology:
		"retail_tub","retail_carton":
			var product:=preload("res://environment/retail_pack.gd").new();product.carton=kind==14;mesh=product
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

func canopy_for(shape:String,layer:int)->PrimitiveMesh:
	var key:="%s:%d"%[shape,2 if layer==2 else 0]
	if photographic.has(key):return photographic[key]
	var mesh:=preload("res://environment/spray_canopy.gd").new()
	mesh.distant=layer==2
	mesh.pine=shape=="evergreen"
	var material_key:="pine_material" if mesh.pine else "leaf_material"
	if not photographic.has(material_key):
		var mat:=ShaderMaterial.new();mat.shader=Foliage;mat.set_shader_parameter("kind",1)
		mat.set_shader_parameter("spray",preload("res://assets/park_cc0/conifer-spray.webp") if mesh.pine else preload("res://assets/park_cc0/broadleaf-spray.webp"));photographic[material_key]=mat
	mesh.material=photographic[material_key]
	photographic[key]=mesh
	return mesh

func provision_residential(park,mm:MultiMesh,shape:String,layer:int)->void:
	if not URBAN_PREVIOUS.has(shape):return
	var high:=mm.mesh;var before:=mesh_for(URBAN_PREVIOUS[shape],layer)
	if not park.scenery_materials.has(before.material):park.scenery_materials.append(before.material)
	urban_lods.append([mm,before,high])
	mm.mesh=high if park.current_quality>=2 else before
func set_residential_quality(q:int)->void:
	for entry in urban_lods:
		var desired:Mesh=entry[2] if q>=2 else entry[1]
		if entry[0].mesh!=desired:entry[0].mesh=desired
