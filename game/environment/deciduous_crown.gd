extends PrimitiveMesh
## An original opaque, instanced spray envelope for deciduous crowns, not a
## cut-out card. Open spaces are real sky, including in shadows. No textures
## or transparent sorting. Authored in crown-local metres before instancing.
var distant:=false

func _create_mesh_array()->Array:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lobes:=9 if distant else 14
	for i in lobes:
		var h:=1.0-2.0*(float(i)+.5)/float(lobes)
		var rot:=float(i)*2.39996323+.35
		var r:=sqrt(maxf(.0,1.0-h*h))
		var axis:=Vector3(cos(rot)*r,h,sin(rot)*r)
		var size:=.175+.042*(.5+.5*sin(float(i)*4.37+.41))
		var center:=axis*(.283+.025*sin(1.43*float(i)))
		var dims:=Vector3(size*(1.12+.1*sin(rot)),size*(.84+.13*cos(rot)),size*(1.05-.07*cos(rot)))
		_lobe(st,center,dims,rot,i,5 if distant else 6)
		if not distant:
			# Short, inherited terminal sprays break the edge; never spawn world nodes.
			var tangent:=Vector3(-sin(rot),.38+.09*sin(rot),cos(rot)).normalized()
			_lobe(st,center+axis*size*.70+tangent*size*.51,dims*Vector3(.46,.45,.56),rot+1.01,i+29,4)
	st.index()
	return st.commit_to_arrays()

static func _lobe(st:SurfaceTool,center:Vector3,dims:Vector3,phase:float,salt:int,count:int)->void:
	var upper:Array[Vector3]=[]
	var lower:Array[Vector3]=[]
	for j in count:
		var angle:=TAU*float(j)/float(count)+phase
		var ripple:=.89+.10*sin(angle*3.0+.71*float(salt))
		var y:=.09*sin(2.*angle+.7*float(salt))
		upper.append(Vector3(cos(angle)*ripple,.44+y,sin(angle)*ripple))
		var a:=angle+.35
		lower.append(Vector3(cos(a)*ripple,-.46+y,sin(a)*ripple))
	var top:=Vector3(.09,.97,-.08)
	var bottom:=Vector3(-.06,-.88,.11)
	for j in count:
		var q:=(j+1)%count
		_face(st,center,dims,upper[j],upper[q],top)
		_face(st,center,dims,lower[q],lower[j],bottom)
		_face(st,center,dims,upper[j],lower[j],lower[q])
		_face(st,center,dims,upper[j],lower[q],upper[q])

static func _face(st:SurfaceTool,center:Vector3,dims:Vector3,a:Vector3,b:Vector3,c:Vector3)->void:
	# Align winding to the outward normal (Godot front face is clockwise).
	if (c-a).cross(b-a).dot(a+b+c)<.0:
		var swap:=b;b=c;c=swap
	for p in [a,b,c]:
		var local:Vector3=p
		var pos:=center+local*dims
		var normal:Vector3=(local/dims).normalized()
		st.set_normal((normal*.80+pos.normalized()*.20).normalized())
		st.set_uv(Vector2(.5+pos.x,.5-pos.y))
		st.add_vertex(pos)
