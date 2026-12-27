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
	for j in range(rings.size()-1):
		for k in 32:
			var q:=(k+1)%32
			_tri(st,[rings[j][k],rings[j][q],rings[j+1][q]],[norms[j][k],norms[j][q],norms[j+1][q]])
			_tri(st,[rings[j][k],rings[j+1][q],rings[j+1][k]],[norms[j][k],norms[j+1][q],norms[j+1][k]])
	for k in 32:
		var q:=(k+1)%32
		_tri(st,[Vector3.UP*hy,rings[-1][k],rings[-1][q]],[Vector3.UP,Vector3.UP,Vector3.UP])
		_tri(st,[Vector3.DOWN*hy,rings[0][q],rings[0][k]],[Vector3.DOWN,Vector3.DOWN,Vector3.DOWN])
	st.index();st.generate_tangents()
	var m:=st.commit();prepared[size]=m;return m
static func _tri(st:SurfaceTool,p:Array,n:Array)->void:
	var face:Vector3=(p[2]-p[0]).cross(p[1]-p[0])
	var order:=[0,1,2] if face.dot(n[0]+n[1]+n[2])>=0. else [0,2,1]
	for i in order:
		var pos:Vector3=p[i];var no:Vector3=n[i]
		var uv:=Vector2(pos.x,pos.z) if absf(no.y)>.59 else (Vector2(pos.z,pos.y) if absf(no.x)>absf(no.z) else Vector2(pos.x,pos.y))
		st.set_uv(uv);st.set_normal(no);st.add_vertex(pos)
