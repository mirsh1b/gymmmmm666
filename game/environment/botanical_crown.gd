extends PrimitiveMesh
## An opaque, instanced spray, not a cut-out tree billboard. Original branches
## provide the large structure. Light passes BETWEEN these smaller sprays.
var conifer:=false
var distant:=false
var vertices:=PackedVector3Array()
var normals:=PackedVector3Array()
var indices:=PackedInt32Array()
var tones:=PackedColorArray()

func point(p:Vector3,n:Vector3,value:float)->int:
	var i:=vertices.size()
	vertices.append(p);normals.append(n.normalized())
	tones.append(Color(value,value,value,1.))
	return i

func tri(a:int,b:int,c:int)->void:
	# Godot front faces are clockwise. Use the authored smooth normals on
	# both faces of drooping needle boughs, including their dark underside.
	var surface:Vector3=(vertices[b]-vertices[a]).cross(vertices[c]-vertices[a])
	if surface.dot(normals[a]+normals[b]+normals[c])>0.:
		indices.append(a);indices.append(c);indices.append(b)
	else:
		indices.append(a);indices.append(b);indices.append(c)

func broadleaf(center:Vector3,extent:Vector3,phase:float,n:int)->void:
	# Two irregular whorls and real gaps between lobes. Mildly drooping outside.
	var low:=point(center-Vector3.UP*extent.y,Vector3.DOWN,.62)
	var start:=vertices.size()
	for t in 2:
		var y:float=[-.43,.31][t]
		for k in n:
			var a:=TAU*float(k)/n+phase
			var edge:=.82+.13*sin(3.*a+phase)+.10*cos(2.*a-1.6*phase)
			var v:=Vector3(cos(a)*edge,y+.15*sin(3.*a+phase),sin(a)*edge)
			var nn:=(v/extent).normalized().lerp(Vector3.UP,.13)
			point(center+v*extent,nn,clampf(.78+.18*y+.09*sin(a*2.7+phase),.62,1.01))
	var top:=point(center+Vector3.UP*extent.y,Vector3.UP,.99)
	for k in n:
		var j:=(k+1)%n
		tri(low,start+j,start+k)
		tri(start+k,start+j,start+n+j);tri(start+k,start+n+j,start+n+k)
		tri(start+n+k,start+n+j,top)

func fir(phase:float)->void:
	# Discrete radial boughs lift from a narrow leader and droop at the tip;
	# unlike a cone there is open air between adjacent whorls.
	for tier in 4:
		var s:=float(tier)/3.
		var count:=6 if distant else 9
		for i in count:
			var a:=float(i)*TAU/count+tier*1.73+phase
			var forward:=Vector3(cos(a),0,sin(a));var across:=Vector3(-sin(a),0,cos(a))
			var reach:=lerpf(.48,.16,s)*(.92+.08*sin(4.6*a))
			var root:=Vector3(0,-.20+.50*s,0);var tip:=root+forward*reach-Vector3.UP*(.20-.06*s)
			var mid:=root.lerp(tip,.68)+Vector3.UP*.026
			var j:=point(root+Vector3.UP*.08,Vector3.UP,.80)
			point(mid+across*reach*.33,Vector3.UP+across*.42,.94)
			point(tip,Vector3.UP+forward*.42,.84)
			point(mid-across*reach*.33,Vector3.UP-across*.42,.93)
			point(mid-Vector3.UP*.065,Vector3.DOWN,.58)
			tri(j,j+2,j+1);tri(j,j+3,j+2);tri(j,j+1,j+4);tri(j+1,j+2,j+4);tri(j+2,j+3,j+4);tri(j+3,j,j+4)
	broadleaf(Vector3(0,.35,0),Vector3(.080,.145,.077),2.1,5)

func _create_mesh_array()->Array:
	vertices.clear();normals.clear();indices.clear();tones.clear()
	if conifer:fir(.36)
	else:
		var lobes:=10 if distant else 17
		for i in lobes:
			# Equal-area distribution, no shared model/world RNG.
			var y:=1.-2.*(i+.5)/lobes
			var radial:=sqrt(1.-y*y);var a:=i*2.399963+.37
			var r:=.30+.038*sin(3.71*i)
			var center:=Vector3(radial*cos(a),y,radial*sin(a))*r
			var e:=.19+.037*sin(i*1.93+.7)
			broadleaf(center,Vector3(e,e*(1.01+.22*cos(a)),e*(1.+.14*sin(a))),a,6 if distant else 8)
		# Interior spray gives depth instead of a sphere's solid outer skin.
		broadleaf(Vector3(.026,-.036,.01),Vector3(.23,.27,.25),1.9,6)
	var arr:=[];arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX]=vertices;arr[Mesh.ARRAY_NORMAL]=normals
	arr[Mesh.ARRAY_COLOR]=tones;arr[Mesh.ARRAY_INDEX]=indices
	return arr
