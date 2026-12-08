extends Node3D
# Diagnostic internal anatomy view. Each bundle is a genuinely separate
# ellipsoid instance attached to the posed rig, with independent length,
# cross-section and tension. It is not a mesh collision/FEM solver.
const T=preload("res://muscle_tissue.gd")
var model
var volumes: MultiMesh
var renderer: MultiMeshInstance3D

func setup(body_model) -> void:
	model=body_model
	var mesh:=SphereMesh.new()
	mesh.radius=0.5
	mesh.height=1.0
	mesh.radial_segments=24
	mesh.rings=14
	var material:=StandardMaterial3D.new()
	material.vertex_color_use_as_albedo=true
	material.roughness=0.72
	mesh.material=material
	volumes=MultiMesh.new()
	volumes.transform_format=MultiMesh.TRANSFORM_3D
	volumes.use_colors=true
	volumes.mesh=mesh
	volumes.instance_count=T.COUNT
	renderer=MultiMeshInstance3D.new()
	renderer.multimesh=volumes
	add_child(renderer)
	refresh()

func point(bone: int,t: float,offset: Vector3=Vector3.ZERO) -> Vector3:
	return Vector3(model.rest_a[bone]).lerp(Vector3(model.rest_b[bone]),t)+offset

func world_point(bone: int,p: Vector3) -> Vector3:
	# The original rig is flat; use the same bind-to-pose transform as skin.
	var transform: Transform3D=model.rig.get_bone_pose(bone)*model.rig.get_bone_rest(bone).affine_inverse()
	return transform*p

func trunk(s: float,x: float,y: float,z: float) -> Vector3:
	return Vector3(s*x,y,z)

func spec(b: int,side: int) -> Array:
	var s: float=-1.0 if side==0 else 1.0
	var arm:=2+side*6
	var fore:=arm+1
	var thigh:=arm+3
	var shin:=arm+4
	var forward:=Vector3(0,0,-0.025)
	var rear:=Vector3(0,0,0.026)
	# a bone, a position, b bone, b position, cross-section semi-axes.
	# Surface anatomy landmarks approximate the MakeHuman reference frame.
	match b:
		0: return [0,trunk(s,0.025,1.395,-0.075),arm,point(arm,0.15,forward),Vector2(0.035,0.030)]
		1: return [0,trunk(s,0.020,1.245,-0.083),arm,point(arm,0.19,forward),Vector2(0.050,0.036)]
		2: return [0,trunk(s,0.075,1.26,0.086),arm,point(arm,0.12,rear),Vector2(0.045,0.033)]
		3: return [0,trunk(s,0.075,1.035,0.077),arm,point(arm,0.16,rear),Vector2(0.042,0.027)]
		4: return [0,trunk(s,0.018,1.49,0.034),arm,point(arm,0.06,rear),Vector2(0.035,0.025)]
		5: return [0,trunk(s,0.018,1.19,0.088),arm,point(arm,0.06,rear),Vector2(0.035,0.023)]
		6: return [0,trunk(s,0.048,1.235,-0.082),0,trunk(s,0.048,1.105,-0.096),Vector2(0.044,0.025)]
		7: return [0,trunk(s,0.048,1.115,-0.096),0,trunk(s,0.038,0.984,-0.072),Vector2(0.039,0.023)]
		8: return [0,trunk(s,0.148,1.255,-0.034),0,trunk(s,0.115,0.992,-0.033),Vector2(0.035,0.032)]
		9: return [0,trunk(s,0.174,1.31,-0.032),0,trunk(s,0.106,1.18,-0.072),Vector2(0.029,0.021)]
		10: return [0,trunk(s,0.10,0.97,0.060),thigh,point(thigh,0.26,rear),Vector2(0.054,0.047)]
		11: return [thigh,point(thigh,0.06,forward),thigh,point(thigh,0.89,forward),Vector2(0.042,0.039)]
		12: return [thigh,point(thigh,0.12,Vector3(s*0.041,0,-0.009)),thigh,point(thigh,0.88,Vector3(s*0.025,0,-0.017)),Vector2(0.046,0.044)]
		13: return [thigh,point(thigh,0.06,rear),shin,point(shin,0.05,rear),Vector2(0.040,0.036)]
		14: return [shin,point(shin,0.05,Vector3(0,0,0.036)),shin,point(shin,0.64,Vector3(0,0,0.026)),Vector2(0.037,0.036)]
		15: return [shin,point(shin,0.22,rear),shin,point(shin,0.89,rear),Vector2(0.032,0.028)]
		16: return [arm,point(arm,0.0,Vector3(0,0,-0.035)),arm,point(arm,0.46,forward),Vector2(0.041,0.035)]
		17: return [arm,point(arm,0.0,Vector3(s*0.040,0,0)),arm,point(arm,0.49,Vector3(s*0.032,0,0)),Vector2(0.040,0.038)]
		18: return [arm,point(arm,0.0,Vector3(0,0,0.037)),arm,point(arm,0.49,rear),Vector2(0.037,0.032)]
		19: return [arm,point(arm,0.14,Vector3(s*0.014,0,-0.031)),fore,point(fore,0.09,forward),Vector2(0.026,0.025)]
		20: return [arm,point(arm,0.13,Vector3(-s*0.014,0,-0.031)),fore,point(fore,0.09,forward),Vector2(0.025,0.024)]
		21: return [arm,point(arm,0.39,Vector3(-s*0.012,0,-0.010)),fore,point(fore,0.03,forward),Vector2(0.022,0.022)]
		22: return [arm,point(arm,0.09,Vector3(-s*0.014,0,0.031)),fore,point(fore,0.03,rear),Vector2(0.031,0.027)]
		23: return [arm,point(arm,0.15,Vector3(s*0.025,0,0.021)),fore,point(fore,0.02,rear),Vector2(0.026,0.026)]
		24: return [arm,point(arm,0.37,rear),fore,point(fore,0.02,rear),Vector2(0.024,0.024)]
		25: return [fore,point(fore,0.08,forward),fore,point(fore,0.83,forward),Vector2(0.027,0.025)]
		_: return [fore,point(fore,0.06,rear),fore,point(fore,0.80,rear),Vector2(0.025,0.023)]

func refresh() -> void:
	if not is_instance_valid(model) or model.physique.is_empty() or volumes==null:
		return
	for side in range(2):
		for b in range(T.PER_SIDE):
			var i:=side*T.PER_SIDE+b
			var data:=spec(b,side)
			var a:=world_point(int(data[0]),Vector3(data[1]))
			var c:=world_point(int(data[2]),Vector3(data[3]))
			var channel:=T.channel(b,side)
			var growth: float=float(model.physique.groups[channel])
			var bulk:=1.0+growth*0.48*float(model.density_radius())
			var radius: Vector2=Vector2(data[4])*bulk*float(model.tissue.radius[i])
			var length:=maxf(0.012,a.distance_to(c)*0.90*clampf(float(model.tissue.fiber[i])/maxf(float(model.tissue.path_length[i]),0.5),0.60,1.04))
			var basis: Basis=model.basis_along(a,c,Vector3.BACK)
			basis=basis*Basis.from_scale(Vector3(radius.x*2.0,length,radius.y*2.0))
			var center:=a.lerp(c,0.50-0.045*float(model.tissue.activation[i]))
			volumes.set_instance_transform(i,Transform3D(basis,center))
			var tension:=clampf(float(model.tissue.activation[i]),0.0,1.0)
			volumes.set_instance_color(i,Color("#823b35").lerp(Color("#db7761"),tension))
