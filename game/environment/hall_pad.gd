extends RefCounted
# Exact original top/width/length. The eased shoulder and recessed piping stay
# wholly inside the original support box, so motion/contacts are not displaced.
static var prepared:Dictionary={}
static func mesh_for(size:Vector3)->ArrayMesh:
	if prepared.has(size):return prepared[size]
	var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hx:=size.x*.5;var hz:=size.z*.5;var hy:=size.y*.5
	var corner:=minf(.046,minf(hx,hz)*.27)
	var bands:Array=[[.80,-1.,-.7],[.98,-.78,-.2],[1.,-.52,0.],[.994,.16,.0],[.969,.20,.0],[1.,.26,.08],[.975,.67,.40],[.89,.94,.76],[.81,1.,1.]]
	var rings:Array=[];var norms:Array=[]
	for band in bands:
		var pts:Array[Vector3]=[];var ns:Array[Vector3]=[]
		var r:float=corner*band[0];var yy:float=hy*band[1]
		for k in 4:
			var xx:float=1. if k in [0,3] else -1.;var zz:float=1. if k<2 else -1.
			for j in 8:
				var a:float=PI*.5*(k+float(j)/7.);var n:=Vector3(cos(a),0,sin(a))
				pts.append(Vector3(xx*(hx-corner)+n.x*r,yy,zz*(hz-corner)+n.z*r))
				ns.append(n.lerp(Vector3.UP if band[2]>=0. else Vector3.DOWN,absf(float(band[2]))).normalized())
		rings.append(pts);norms.append(ns)
	# Metres, not arbitrary 0..1 UVs: hall_finish samples the original leather
	# every .25 m. A real recessed piping ring separates the two UV charts.
	# Top chart stays planar on the cap and extends geodesically around its
	# shoulder; there is no chart cut, stretched triangle or changed normal
	# at the visible top rim. The isolated lower side has a cylindrical chart.
	var u:Array[float]=[0.]
	var v:Array[float]=[0.]
	for k in 32:
		u.append(u[-1]+rings[2][k].distance_to(rings[2][(k+1)%32]))
	var u_scale:=roundf(u[-1]*4.)/(u[-1]*4.)
	for k in u.size():u[k]*=u_scale
	for j in range(1,rings.size()):
		v.append(v[-1]+rings[j-1][0].distance_to(rings[j][0]))
	var top:Array=[]
	for j in rings.size():
		var uv_ring:Array[Vector2]=[]
		for k in 32:
			uv_ring.append(_xz(rings[-1][k])+_xz(norms[2][k])*(v[-1]-v[j]))
		top.append(uv_ring)
	for j in range(rings.size()-1):
		for k in 32:
			var q:=(k+1)%32
			var uv:Array
			if j>=4: # existing recessed piping; no cut across the upper shoulder
				uv=[top[j][k],top[j][q],top[j+1][q],top[j+1][k]]
			else:
				uv=[Vector2(u[k],v[j]),Vector2(u[k+1],v[j]),Vector2(u[k+1],v[j+1]),Vector2(u[k],v[j+1])]
			_tri(st,[rings[j][k],rings[j][q],rings[j+1][q]],[norms[j][k],norms[j][q],norms[j+1][q]],[uv[0],uv[1],uv[2]])
			_tri(st,[rings[j][k],rings[j+1][q],rings[j+1][k]],[norms[j][k],norms[j+1][q],norms[j+1][k]],[uv[0],uv[2],uv[3]])
	for k in 32:
		var q:=(k+1)%32
		_tri(st,[Vector3.UP*hy,rings[-1][k],rings[-1][q]],[Vector3.UP,Vector3.UP,Vector3.UP],[Vector2.ZERO,top[-1][k],top[-1][q]])
		_tri(st,[Vector3.DOWN*hy,rings[0][q],rings[0][k]],[Vector3.DOWN,Vector3.DOWN,Vector3.DOWN],[Vector2.ZERO,_xz(rings[0][q]),_xz(rings[0][k])])
	st.index();st.generate_tangents()
	# Mikk generates independent tangents on the two indexed UV endpoints
	# of the closed side chart. At this analytic tangent point the direction
	# is +Z on both endpoints. Keep their normal-map frames identical.
	var arrays:=st.commit_to_arrays()
	var points:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	var coords:PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV]
	var tangents:PackedFloat32Array=arrays[Mesh.ARRAY_TANGENT]
	for i in points.size():
		if not (is_zero_approx(coords[i].x) or is_equal_approx(coords[i].x,u[-1])):continue
		for j in range(5):
			if points[i]==rings[j][0] and is_equal_approx(coords[i].y,v[j]):
				tangents[i*4]=0.;tangents[i*4+1]=0.;tangents[i*4+2]=1.
				break
	arrays[Mesh.ARRAY_TANGENT]=tangents
	var m:=ArrayMesh.new();m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	prepared[size]=m;return m
static func _xz(p:Vector3)->Vector2:
	return Vector2(p.x,p.z)
static func _tri(st:SurfaceTool,p:Array,n:Array,uv:Array)->void:
	var face:Vector3=(p[2]-p[0]).cross(p[1]-p[0])
	var order:=[0,1,2] if face.dot(n[0]+n[1]+n[2])>=0. else [0,2,1]
	for i in order:
		st.set_uv(uv[i]);st.set_normal(n[i]);st.add_vertex(p[i])
