extends Node3D
# Desktop architecture: entirely visual. Never writes collision, NPC state or RNG.
const Surface=preload("res://district_architecture.gdshader")
const STEEL=Color("#53595c")
const LIGHT=Color("#c6d6d5")
const PLASTER=Color("#a69d8c")
const BRICK=Color("#935b43")
const BLACK=Color("#303539")
var batches: Dictionary={}
var nodes: Array[MultiMeshInstance3D]=[]
var materials: Array[ShaderMaterial]=[]
var lights: Array[SpotLight3D]=[]
var signs: Array[Label3D]=[]
var count:=0
var quality: int=-1
var last_weather: int=-1
var last_night: float=-1.0

func piece(pos: Vector3,size: Vector3,tint: Color,kind: int=0,angle: float=0.0,round_shape: bool=false) -> void:
	var key: String="%d:%d"%[kind,int(round_shape)]
	if not batches.has(key):
		batches[key]=[]
	var transform:=Transform3D(Basis(Vector3.UP,angle)*Basis.from_scale(size),pos)
	batches[key].append([transform,tint])
	count+=1

func rod(a: Vector3,b: Vector3,width: float,tint: Color) -> void:
	var key: String="2:1"
	if not batches.has(key):
		batches[key]=[]
	var basis:=Basis(Quaternion(Vector3.UP,(b-a).normalized()))*Basis.from_scale(Vector3(width,a.distance_to(b),width))
	batches[key].append([Transform3D(basis,(a+b)*0.5),tint])
	count+=1

func plaque(words: String,pos: Vector3,angle: float,scale_value: float=0.003) -> void:
	var label:=Label3D.new()
	label.text=words
	label.font_size=42
	label.pixel_size=scale_value
	label.outline_size=3
	label.modulate=Color("#e4d7b8")
	add_child(label)
	label.position=pos
	label.rotation.y=angle
	signs.append(label)

func fixture(pos: Vector3,tint: Color,energy: float) -> void:
	piece(pos,Vector3(0.95,0.13,0.32),BLACK,2)
	piece(pos-Vector3(0,0.077,0),Vector3(0.84,0.025,0.25),tint,4)
	var lamp:=SpotLight3D.new()
	add_child(lamp)
	lamp.position=pos-Vector3(0,0.11,0)
	lamp.rotation_degrees.x=-90.0
	lamp.light_color=tint
	lamp.light_energy=energy
	lamp.spot_range=8.0
	lamp.spot_angle=55.0
	lamp.spot_attenuation=1.3
	lamp.shadow_enabled=false
	lights.append(lamp)

func facade(origin: Vector3,angle: float,floors: int) -> void:
	var rot:=Basis(Vector3.UP,angle)
	var h:=float(floors)*2.65
	# Foundation trim and facade seams inside the existing padded building obstacle.
	for side in [-1,1]:
		var sign_side:=float(side)
		piece(origin+rot*Vector3(sign_side*4.52,0.28,0),Vector3(0.08,0.55,6.02),PLASTER.darkened(0.34),0,angle)
		for f in range(floors):
			var y:=float(f)*2.65+1.45
			for z in [-1.85,0.0,1.85]:
				var c:=origin+rot*Vector3(sign_side*4.53,y,float(z))
				piece(c,Vector3(1.25,1.47,0.09),PLASTER.darkened(0.40),0,angle+PI*0.5)
				piece(c+rot*Vector3(sign_side*0.055,0,0),Vector3(1.04,1.25,0.055),Color("#657985"),3,angle+PI*0.5)
				for dz in [-0.56,0.0,0.56]:
					piece(c+rot*Vector3(sign_side*0.088,0,dz),Vector3(0.042,1.32,0.045),LIGHT,2,angle)
				piece(c+rot*Vector3(sign_side*0.092,0.18,0),Vector3(0.042,0.05,1.12),LIGHT,2,angle)
			piece(origin+rot*Vector3(sign_side*4.54,float(f)*2.65+0.1,0),Vector3(0.07,0.10,6.0),PLASTER.darkened(0.22),0,angle)
	# Existing front balcony slabs start at first upper floor; give them usable-looking rails.
	for f in range(1,floors):
		var y:=float(f)*2.65+0.72
		for x in [-1.20,-0.80,-0.40,0.0,0.40,0.80,1.20]:
			piece(origin+rot*Vector3(float(x),y,3.77),Vector3(0.045,1.0,0.045),STEEL,2,angle)
		for side in [-1,1]:
			for z in [3.15,3.45,3.77]:
				piece(origin+rot*Vector3(float(side)*1.24,y,float(z)),Vector3(0.045,1.0,0.045),STEEL,2,angle)
			piece(origin+rot*Vector3(float(side)*1.24,y+0.47,3.45),Vector3(0.07,0.075,0.70),STEEL,2,angle)
		piece(origin+rot*Vector3(0,y+0.47,3.77),Vector3(2.55,0.075,0.075),STEEL,2,angle)
		# Wall-mounted air conditioner with grille; above pedestrian head height.
		var ac:=origin+rot*Vector3(3.35,y+0.34,3.13)
		piece(ac,Vector3(0.76,0.54,0.31),PLASTER,0,angle)
		for j in range(6):
			piece(ac+rot*Vector3(0,-0.17+float(j)*0.067,0.163),Vector3(0.61,0.026,0.015),STEEL,2,angle)
	# Drainpipes, roof ventilation and address plate.
	for x in [-4.25,4.25]:
		piece(origin+rot*Vector3(float(x),h*0.5,3.06),Vector3(0.09,h,0.09),STEEL,2,angle,true)
	piece(origin+Vector3(0,h+0.55,0),Vector3(1.9,0.68,1.3),PLASTER,0,angle)
	piece(origin+rot*Vector3(0,2.38,3.10),Vector3(1.5,0.12,0.20),STEEL,2,angle)
	plaque("ПОДЪЕЗД",origin+rot*Vector3(0,2.22,3.12),angle,0.0025)

func gym() -> void:
	for x in [-6.19,6.19]:
		var side:=signf(x)
		for z in [-14.5,-11.5,-8.5]:
			piece(Vector3(x,1.52,z),Vector3(0.055,1.3,1.9),Color("#7e929b"),3)
			for zz in [-0.96,0.96]:
				piece(Vector3(x-side*0.035,1.52,z+zz),Vector3(0.06,1.39,0.06),STEEL,2)
			for y in [0.85,2.19]:
				piece(Vector3(x-side*0.035,y,z),Vector3(0.06,0.065,1.96),STEEL,2)
		for z in [-14.8,-11.6,-8.1]:
			piece(Vector3(x,2.25,z),Vector3(0.10,0.15,1.3),STEEL,2)
	for z in [-14.4,-10.9,-7.7]:
		rod(Vector3(-6.3,3.1,z),Vector3(0,4.15,z),0.14,STEEL)
		rod(Vector3(0,4.15,z),Vector3(6.3,3.1,z),0.14,STEEL)
		rod(Vector3(-6.3,3.1,z),Vector3(6.3,3.1,z),0.12,STEEL)
		fixture(Vector3(-2.8,3.02,z),LIGHT,1.4)
		fixture(Vector3(2.8,3.02,z),LIGHT,1.4)
	# Interior wall placards and existing dumbbell rack detail, not new obstacles.
	plaque("ЖЕЛЕЗО НЕ ВРЁТ",Vector3(-4.2,2.20,-15.49),0.0)
	plaque("ТЕХНИКА • ДИСЦИПЛИНА",Vector3(4.2,2.20,-15.49),0.0,0.002)
	for x in [-4.8,4.8]:
		for z in [-12.6,-11.6]:
			for dx in [-0.30,0.30]:
				piece(Vector3(x+dx,0.37,z),Vector3(0.24,0.10,0.24),BLACK,5,0.0,true)

func boxing() -> void:
	for x in [13.26,32.74]:
		for z in [19.9,24.5,29.1,32.0]:
			piece(Vector3(x,1.30,z),Vector3(0.025,2.17,2.8),BRICK,1)
			piece(Vector3(x,1.24,z-1.42),Vector3(0.07,2.35,0.12),STEEL,2)
	for z in [20.0,26.0,32.0]:
		rod(Vector3(13,3.8,z),Vector3(23,5.1,z),0.16,STEEL)
		rod(Vector3(23,5.1,z),Vector3(33,3.8,z),0.16,STEEL)
		rod(Vector3(13,3.8,z),Vector3(33,3.8,z),0.12,STEEL)
		for x in [19.0,27.0]:
			fixture(Vector3(x,3.72,z),Color("#e1e9f4"),1.8)
	for x in [16.5,29.5]:
		for z in [21.0,25.0]:
			rod(Vector3(x,1.99,z),Vector3(x,2.60,z),0.055,STEEL)
			for y in [0.78,1.88]:
				piece(Vector3(x,y,z),Vector3(0.492,0.06,0.492),Color("#8d513c"),5,0.0,true)
	plaque("ROUND 01  /  ШКОЛА БОКСА",Vector3(17,2.14,17.73),0.0,0.0023)
	plaque("РАБОТАЙ НОГАМИ",Vector3(29,2.14,17.73),0.0,0.0025)

func park_detail() -> void:
	var rng:=RandomNumberGenerator.new()
	rng.seed=88521
	for x in [-26.0,-18.0]:
		for z in [21.0,31.0]:
			for i in range(22):
				var fx: float=x+rng.randf_range(-1.04,1.04)
				var fz: float=z+rng.randf_range(-0.55,0.55)
				var h:=rng.randf_range(0.14,0.36)
				rod(Vector3(fx,0.41,fz),Vector3(fx,0.41+h,fz),0.019,Color("#4c7448"))
				piece(Vector3(fx,0.41+h,fz),Vector3(0.11,0.065,0.11),[Color("#d3ad45"),Color("#c46d81"),Color("#e1d6b2")][i%3],0,0.0,true)
	# Small inlaid path markings; geometry is flat and does not change movement.
	for x in range(-32,-12):
		for z in [24.66,27.34]:
			piece(Vector3(float(x)+0.5,0.023,z),Vector3(0.95,0.014,0.10),PLASTER,0)
	for z in range(17,36):
		for x in [-23.56,-20.44]:
			piece(Vector3(x,0.023,float(z)+0.5),Vector3(0.10,0.014,0.95),PLASTER,0)

func gang() -> void:
	for x in [-22.0,22.0]:
		var tint:=Color("#985f42") if x<0 else Color("#4c7187")
		for dx in [-8.0,0.0,8.0]:
			for dy in range(13):
				piece(Vector3(x+dx,0.24+float(dy)*0.18,54.55),Vector3(3.40,0.045,0.055),STEEL,2)
			piece(Vector3(x+dx,2.79,54.54),Vector3(3.55,0.19,0.075),tint,2)
			piece(Vector3(x+dx,1.21,54.49),Vector3(0.22,0.15,0.08),STEEL,2)
		plaque("ЗАПАД / 01" if x<0 else "ВОСТОК / 02",Vector3(x,3.08,54.64),PI,0.003)
		for dx in [-7.0,7.0]:
			for dy in [0.23,0.82]:
				piece(Vector3(x+dx,dy,49.83),Vector3(2.05,0.10,0.045),STEEL,2)

func build() -> void:
	for x in [-21.0,21.0]:
		for z in [-12.0,0.0,10.0]:
			facade(Vector3(x,0,z),0.0 if x<0.0 else PI,3+int(absf(z))%3)
	gym()
	boxing()
	park_detail()
	gang()
	for x in [-5.7,5.7]:
		for z in [43.0,53.0]:
			# Additional light mounted on the existing lamp head.
			fixture(Vector3(x,3.72,z),Color("#efd6a4"),0.85)
	flush()

func flush() -> void:
	for key in batches:
		var parts: PackedStringArray=str(key).split(":")
		var mat:=ShaderMaterial.new()
		mat.shader=Surface
		mat.set_shader_parameter("surface_kind",int(parts[0]))
		materials.append(mat)
		var mesh: PrimitiveMesh
		if parts[1]=="1":
			var cylinder:=CylinderMesh.new()
			cylinder.height=1.0
			cylinder.radial_segments=24
			mesh=cylinder
		else:
			mesh=BoxMesh.new()
		mesh.material=mat
		var mm:=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.use_colors=true
		mm.mesh=mesh
		var entries: Array=batches[key]
		mm.instance_count=entries.size()
		for i in range(entries.size()):
			mm.set_instance_transform(i,entries[i][0])
			mm.set_instance_color(i,entries[i][1])
		var node:=MultiMeshInstance3D.new()
		node.multimesh=mm
		add_child(node)
		nodes.append(node)
	batches.clear()

func update_visuals(value: int,mode: int,night: float) -> void:
	if value!=quality:
		quality=value
		visible=value>=2
		for lamp in lights:
			lamp.visible=value==3
	if mode!=last_weather or absf(night-last_night)>0.008:
		last_weather=mode
		last_night=night
		for mat in materials:
			mat.set_shader_parameter("wetness",1.0 if mode==1 else 0.0)
			mat.set_shader_parameter("night",night)
		for lamp in lights:
			lamp.light_energy=0.3+night*1.6
