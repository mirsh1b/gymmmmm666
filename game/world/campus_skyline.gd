extends RefCounted
## Non-enterable far residential ring. Four independently culled sectors,
## three shared materials/meshes. No movement, light, collision, RNG or weather
## authors: only real static geometry between the original street and the sky.
const CORE=0
const TRIM=1
const PANE=2
const FLOOR:=2.65
const REVEAL:=.32
const SECTORS:=4
const BLOCKS=[
	[0,Vector3(-33,0,-82),0.,8,25.,12.,Color("#b7ad9e"),0],
	[0,Vector3(14,0,-92),0.,7,24.,11.,Color("#aeb6af"),2],
	[1,Vector3(86,0,-29),-PI*.5,7,23.,13.,Color("#c1b6a2"),1],
	[1,Vector3(95,0,24),-PI*.5,8,27.,12.,Color("#a8b2b1"),2],
	[2,Vector3(-28,0,86),PI,8,26.,12.,Color("#b1a99c"),2],
	[2,Vector3(24,0,92),PI,7,23.,10.,Color("#b9b4a1"),0],
	[3,Vector3(-84,0,-20),PI*.5,7,24.,10.,Color("#adb7af"),1],
	[3,Vector3(-95,0,31),PI*.5,8,28.,13.,Color("#bcae9d"),0],
]
const FLASHING:=Color("#7c8481")
const ROOF:=Color("#636e6c")

static func append_piece(parts:Array,kind:int,p:Vector3,angle:float,local:Vector3,size:Vector3,tint:Color)->void:
	var rotation:=Basis(Vector3.UP,angle)
	var transform:=Transform3D(rotation*Basis.from_scale(size),p+rotation*local)
	parts[kind].append([transform,tint])

static func block(parts:Array,spec:Array)->void:
	var p:Vector3=spec[1]
	var angle:float=spec[2]
	var floors:int=spec[3]
	var w:float=spec[4]
	var d:float=spec[5]
	var tone:Color=spec[6]
	var profile:int=spec[7]
	var h:=floors*FLOOR
	var fz:=d*.5
	var bays:=clampi(floori(w/4.2),4,6)
	var bay:=w/bays
	var opening:=minf(2.28,bay*.71)
	# Behind the real front reveals. Windows are single inward-facing planes
	# lifted 18 mm from the core, not coplanar overlays.
	append_piece(parts,CORE,p,angle,Vector3(0,h*.5,-REVEAL*.5),Vector3(w,h,d-REVEAL),tone)
	for floor_number in floors:
		var y:=float(floor_number)*FLOOR
		append_piece(parts,CORE,p,angle,Vector3(0,y+.42,fz-REVEAL*.5),Vector3(w,.84,REVEAL),tone)
		append_piece(parts,CORE,p,angle,Vector3(0,y+2.39,fz-REVEAL*.5),Vector3(w,.52,REVEAL),tone)
		for j in bays:
			var x:float=-w*.5+bay*(float(j)+.5)
			append_piece(parts,PANE,p,angle,Vector3(x,y+1.485,fz-REVEAL+.018),Vector3(opening,1.29,1.),Color("#70858a"))
		if floor_number>0 and floor_number%3==0:
			append_piece(parts,TRIM,p,angle,Vector3(0,y+.10,fz+.05),Vector3(w,.18,.18),FLASHING)
	# Continuous raised masonry pilasters. Their visible face projects
	# 50 mm beyond spandrels; intersecting structure is hidden, never z-fights.
	var pier:=bay-opening
	for j in bays+1:
		var edge:bool=j==0 or j==bays
		var x:float=-w*.5+bay*float(j)
		if edge:x+=pier*.25*(1. if j==0 else -1.)
		append_piece(parts,CORE,p,angle,Vector3(x,h*.5,fz-REVEAL*.5+.025),Vector3(pier*(.5 if edge else 1.),h,REVEAL+.05),tone.darkened(.045))
	# Roofline alternates long stair cores, stepped terraces, and paired
	# utility volumes, no anonymous identical flat blocks.
	append_piece(parts,TRIM,p,angle,Vector3(0,h+.11,0),Vector3(w+.24,.22,d+.24),ROOF)
	if profile==0:
		append_piece(parts,CORE,p,angle,Vector3(-w*.26,h+1.12,-d*.13),Vector3(w*.29,2.02,d*.49),tone.darkened(.07))
		append_piece(parts,TRIM,p,angle,Vector3(-w*.26,h+2.20,-d*.13),Vector3(w*.31,.14,d*.52),FLASHING)
		append_piece(parts,TRIM,p,angle,Vector3(w*.27,h+.53,-d*.19),Vector3(2.2,.60,1.25),ROOF)
	elif profile==1:
		for side:float in [-1.,1.]:
			var x:=side*w*.24
			var height:=1.52 if side<0. else 2.26
			append_piece(parts,CORE,p,angle,Vector3(x,h+.22+height*.5,-d*.12),Vector3(w*.22,height,d*.45),tone.darkened(.06))
			append_piece(parts,TRIM,p,angle,Vector3(x,h+.30+height,-d*.12),Vector3(w*.24,.16,d*.48),FLASHING)
	else:
		var tx:=w*.13
		var dz:=d*.65
		var tw:=w*.63
		append_piece(parts,CORE,p,angle,Vector3(tx,h+1.56,-d*.12),Vector3(tw,2.68,dz),tone)
		append_piece(parts,TRIM,p,angle,Vector3(tx,h+3.00,-d*.12),Vector3(tw+.20,.20,dz+.20),ROOF)
		for j in 3:
			var x:=tx+(float(j)-1.)*tw*.27
			append_piece(parts,PANE,p,angle,Vector3(x,h+1.65,-d*.12+dz*.5+.018),Vector3(1.75,1.24,1.),Color("#70858a"))
		append_piece(parts,TRIM,p,angle,Vector3(-w*.30,h+.64,-d*.14),Vector3(2.5,.80,1.55),FLASHING)

static func entries()->Array:
	var result:Array=[]
	for sector in SECTORS:result.append([[],[],[]])
	for spec:Array in BLOCKS:
		block(result[int(spec[0])],spec)
	return result

static func build(park)->void:
	# Two existing unit box meshes and a unit window quad with the existing
	# per-world apartment-glass shader (same actual wet/night uniforms).
	var core:PrimitiveMesh=park.resource_pool.mesh_for("apartment_core",2)
	var trim:PrimitiveMesh=park.resource_pool.mesh_for("box",2)
	var glass:ShaderMaterial=park.resource_pool.mesh_for("apartment_glass",2).material
	var pane:=QuadMesh.new()
	pane.size=Vector2.ONE
	pane.material=glass
	var low_glass:ShaderMaterial=park.resource_pool.mesh_for("glass",2).material
	var low_pane:=QuadMesh.new()
	low_pane.size=Vector2.ONE
	low_pane.material=low_glass
	var meshes:Array[PrimitiveMesh]=[core,trim,pane]
	var groups:=entries()
	for sector in SECTORS:
		for kind in 3:
			var group:Array=groups[sector][kind]
			if group.is_empty():continue
			var mesh:PrimitiveMesh=meshes[kind]
			var mm:=MultiMesh.new()
			mm.transform_format=MultiMesh.TRANSFORM_3D
			mm.use_colors=true
			mm.mesh=mesh
			# Preserve the existing Low/Medium residential fallback scheme.
			if kind==CORE:park.resource_pool.provision_residential(park,mm,"apartment_core",2)
			elif kind==PANE:
				park.resource_pool.urban_lods.append([mm,low_pane,pane])
				if not park.scenery_materials.has(low_glass):park.scenery_materials.append(low_glass)
				if park.current_quality<2:mm.mesh=low_pane
			mm.instance_count=group.size()
			var bounds:AABB=group[0][0]*mesh.get_aabb()
			for i in group.size():
				var transform:Transform3D=group[i][0]
				mm.set_instance_transform(i,transform)
				mm.set_instance_color(i,group[i][1])
				bounds=bounds.merge(transform*mesh.get_aabb())
			mm.custom_aabb=bounds.grow(.02)
			var node:=MultiMeshInstance3D.new()
			node.name="FarSkyline_%d_%d"%[sector,kind]
			node.multimesh=mm
			node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			park.add_child(node)
			park.render_batches.append(node)
			park.instance_count+=mm.instance_count
			var material:ShaderMaterial=mesh.material
			if not park.scenery_materials.has(material):park.scenery_materials.append(material)
