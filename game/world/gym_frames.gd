extends RefCounted
## Physical-looking stationary fabrications. All anchorage and equipment
## dimensions originate in the existing rack coordinates; no collision bodies.
const B=preload("res://world/bar_hardware.gd")
const Coat=preload("res://environment/gym_powder_coat.gdshader")
const Graphite=Color("#303437")
const Accent=Color("#9b7951")
const Bare=Color("#8a9498")
const White=Color.WHITE
static var models:Dictionary={}
static var finishes:Dictionary={}
static func finish(paint:Color,metal:=0.)->ShaderMaterial:
	var key:=[paint,metal]
	if not finishes.has(key):
		var m:=ShaderMaterial.new();m.shader=Coat;m.set_shader_parameter("paint",paint);m.set_shader_parameter("bare_steel",metal);finishes[key]=m
	return finishes[key]
static func quad(s:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,d:Vector3,n:Vector3,color:=White)->void:
	B.tri(s,a,b,c,color,n);B.tri(s,a,c,d,color,n)
static func vertex_for(h:Vector3,r:float,signs:Vector3,axis:int)->Vector3:
	var v:=(h-Vector3.ONE*r)*signs;v[axis]=h[axis]*signs[axis];return v
static func bevel(size:Vector3,r:float)->ArrayMesh:
	var key:=[size,r]
	if models.has(key):return models[key]
	var s:=SurfaceTool.new();s.begin(Mesh.PRIMITIVE_TRIANGLES);var h:=size*.5;r=minf(r,minf(h.x,minf(h.y,h.z))*.70)
	for fixed in 3:
		var u:=(fixed+1)%3;var v:=(fixed+2)%3
		for sign_value in [-1,1]:
			var sign_vector:=Vector3.ONE;sign_vector[fixed]=sign_value;var norm:=Vector3.ZERO;norm[fixed]=sign_value
			var pp:Array[Vector3]=[]
			for corner in [[-1,-1],[1,-1],[1,1],[-1,1]]:
				sign_vector[u]=corner[0];sign_vector[v]=corner[1];pp.append(vertex_for(h,r,sign_vector,fixed))
			quad(s,pp[0],pp[1],pp[2],pp[3],norm)
	for edge in 3:
		var u:=(edge+1)%3;var v:=(edge+2)%3
		for a in [-1,1]:
			for b in [-1,1]:
				var sg:=Vector3.ONE;sg[u]=a;sg[v]=b;sg[edge]=-1
				var p:=vertex_for(h,r,sg,u);var q:=vertex_for(h,r,sg,v);sg[edge]=1
				var n:=Vector3.ZERO;n[u]=a;n[v]=b
				quad(s,p,q,vertex_for(h,r,sg,v),vertex_for(h,r,sg,u),n.normalized())
	for x in [-1,1]:
		for y in [-1,1]:
			for z in [-1,1]:
				var sign_vector:=Vector3(x,y,z);B.tri(s,vertex_for(h,r,sign_vector,0),vertex_for(h,r,sign_vector,1),vertex_for(h,r,sign_vector,2),White,sign_vector.normalized())
	var model:=B.mesh(s,2);models[key]=model;return model
static func hole_angles()->Array[float]:
	var aa:Array[float]=[]
	for j in 28:aa.append(TAU*j/28.)
	var corner:=atan2(.0575,.041)
	aa.append_array([corner,PI-corner,PI+corner,TAU-corner]);aa.sort();return aa
static func circle(t:float,r:float)->Vector2:return Vector2(cos(t),sin(t))*r
static func rectangle(t:float)->Vector2:
	var direction:=Vector2(cos(t),sin(t));return direction*minf(.041/maxf(absf(direction.x),.0000001),.0575/maxf(absf(direction.y),.0000001))
static func xy(at:Vector2,center:float,z:float)->Vector3:return Vector3(at.x,at.y+center,z)
static func upright()->ArrayMesh:
	if models.has("post"):return models.post
	var s:=SurfaceTool.new();s.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half:=1.08;var first:=-.44;var pitch:=.115;var last:=first+11*pitch;var aa:=hole_angles()
	# Each of the original 12 locations has a real, aligned 26mm through-bore.
	# Front/back contours meet a dark steel wall; no painted-on black squares.
	for side in [-1,1]:
		var z:float=side*.045;var inner_z:float=side*.043;var norm:=Vector3(0,0,side)
		for row in 12:
			var c:float=first+pitch*row
			for j in aa.size():
				var u:float=aa[j];var v:float=aa[(j+1)%aa.size()]
				var a:=xy(rectangle(u),c,z);var b:=xy(rectangle(v),c,z);var cu:=circle(u,.015);var cv:=circle(v,.015);var iu:=circle(u,.013);var iv:=circle(v,.013)
				quad(s,a,b,xy(cv,c,z),xy(cu,c,z),norm)
				var rim_n:Vector3=norm+Vector3(-cos((u+v)*.5),-sin((u+v)*.5),0.)
				if j==aa.size()-1:rim_n=norm+Vector3(-cos((u+TAU)*.5),-sin((u+TAU)*.5),0.)
				quad(s,xy(cu,c,z),xy(cv,c,z),xy(iv,c,inner_z),xy(iu,c,inner_z),rim_n.normalized(),Color(.72,.72,.72))
				if side>0:
					var angle:float=(u+(TAU if j==aa.size()-1 else v))*.5
					quad(s,xy(iu,c,.043),xy(iv,c,.043),xy(iv,c,-.043),xy(iu,c,-.043),Vector3(-cos(angle),-sin(angle),0),Color(.28,.28,.28))
		for span in [[-half,first-pitch*.5],[last+pitch*.5,half]]:
			quad(s,Vector3(-.041,span[0],z),Vector3(.041,span[0],z),Vector3(.041,span[1],z),Vector3(-.041,span[1],z),norm)
	# Genuine 4mm long corner bevels and sealed octagonal end faces.
	var ring:=[Vector2(-.041,-.045),Vector2(.041,-.045),Vector2(.045,-.041),Vector2(.045,.041),Vector2(.041,.045),Vector2(-.041,.045),Vector2(-.045,.041),Vector2(-.045,-.041)]
	for j in ring.size():
		var a:Vector2=ring[j];var b:Vector2=ring[(j+1)%ring.size()];var n:Vector2=(a+b).normalized()
		if j not in [0,4]:quad(s,Vector3(a.x,-half,a.y),Vector3(b.x,-half,b.y),Vector3(b.x,half,b.y),Vector3(a.x,half,a.y),Vector3(n.x,0,n.y))
		for sign_y in [-1,1]:B.tri(s,Vector3(0,half*sign_y,0),Vector3(a.x,half*sign_y,a.y),Vector3(b.x,half*sign_y,b.y),White,Vector3(0,sign_y,0))
	models.post=B.mesh(s,2);return models.post
static func shape(y:Node3D,name_value:String,p:Vector3,model:Mesh,mat:Material)->MeshInstance3D:
	var n:=MeshInstance3D.new();n.name=name_value;n.mesh=model;n.material_override=mat;n.position=p;y.add_child(n,true);return n
static func beam(y:Node3D,p:Vector3,size:Vector3,paint:=Graphite,r:=.004)->MeshInstance3D:
	var n:=shape(y,"GymFabricatedBeam",p,bevel(size,r),finish(paint));n.set_meta("original_frame_envelope",size);return n
static func coat_box(y:Node3D,p:Vector3,size:Vector3,paint:=Graphite)->MeshInstance3D:
	# The dumbbell support rail faces are an established contact envelope.
	# Retain the original BoxMesh and alter only its painted finish.
	var n:MeshInstance3D=y.box_at(p,size,paint);n.material_override=finish(paint);return n
static func lifting_mat(y:Node3D,p:Vector3)->void:
	var n:MeshInstance3D=y.box_at(p+Vector3(0,.012,.12),Vector3(2.55,.025,2.4),Graphite)
	if not finishes.has("lifting-mat"):
		var m:ShaderMaterial=preload("res://environment/hall_rubber.tres").duplicate()
		m.set_shader_parameter("rubber_base",Color("#303333"));m.set_shader_parameter("fleck_color",Color("#626361"));finishes["lifting-mat"]=m
	n.material_override=finishes["lifting-mat"];n.name="GymLiftingMat"
static func pedestal_fasteners(y:Node3D,p:Vector3,points:Array[Vector3])->void:
	if not models.has("bolts"):
		# One shared indexed mesh per complete cage, retaining every real hex head.
		var unit:=SurfaceTool.new();unit.begin(Mesh.PRIMITIVE_TRIANGLES)
		var profile:=[Vector2(0,-.005),Vector2(.018,-.005),Vector2(.018,-.002),Vector2(.012,-.002),Vector2(.012,.008),Vector2(.010,.010),Vector2(0,.010)]
		B.ring(unit,profile,[Color.WHITE],6);var hex:=B.mesh(unit,1)
		var group:=SurfaceTool.new();group.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in points.size():group.append_from(hex,0,Transform3D(Basis(Vector3.UP,float(i%3)*.28),points[i]-p))
		models.bolts=B.mesh(group,1)
	shape(y,"GymPedestalFasteners",p,models.bolts,finish(Bare,1.))
static func squat(y:Node3D,p:Vector3)->void:
	var bolts:Array[Vector3]=[]
	for x:float in [-.86,.86]:
		for z:float in [-.54,.82]:
			shape(y,"GymBoredUpright",p+Vector3(x,1.08,z),upright(),finish(Graphite))
			beam(y,p+Vector3(x,.05,z),Vector3(.25,.10,.36),Graphite,.006)
			for a in [-.083,.083]:
				for b in [-.12,.12]:bolts.append(p+Vector3(x+a,.101,z+b))
		beam(y,p+Vector3(x,.79,.14),Vector3(.10,.085,1.45),Accent,.005)
		beam(y,p+Vector3(x,2.12,.14),Vector3(.12,.12,1.45),Graphite,.005)
	for z in [-.54,.82]:beam(y,p+Vector3(0,2.12,z),Vector3(1.82,.12,.12),Graphite,.005)
	pedestal_fasteners(y,p,bolts)
