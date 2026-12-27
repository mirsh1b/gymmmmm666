extends PrimitiveMesh
## An 84 mm framed leaf with three shallow pressed channels in the front sheet.
## Normalised to the original box; jambs, hinges and handle stay in their sockets.
func _create_mesh_array()->Array:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var xs:Array[float]=[-.5]
	var depth:Array[float]=[0.]
	for center:float in [-.27,0.,.27]:
		for pair:Array in [[-.024,0.],[-.012,1.],[.012,1.],[.024,0.]]:
			xs.append(center+float(pair[0]));depth.append(float(pair[1]))
	xs.append(.5);depth.append(0.)
	var ys:Array[float]=[-.455,-.425,.425,.455]
	var blend:Array[float]=[0.,1.,1.,0.]
	for row in ys.size()-1:
		for col in xs.size()-1:
			var a:=Vector3(xs[col],ys[row],-.5+.08*depth[col]*blend[row])
			var b:=Vector3(xs[col+1],ys[row],-.5+.08*depth[col+1]*blend[row])
			var c:=Vector3(xs[col+1],ys[row+1],-.5+.08*depth[col+1]*blend[row+1])
			var d:=Vector3(xs[col],ys[row+1],-.5+.08*depth[col]*blend[row+1])
			tri(st,a,b,c);tri(st,a,c,d)
	# End margins are flat. Fan the inner row into a single outer edge so
	# neither the caps nor the back carry an unnecessary copy of every rib.
	var bl:=Vector3(-.5,-.5,-.5);var br:=Vector3(.5,-.5,-.5)
	var tl:=Vector3(-.5,.5,-.5);var tr:=Vector3(.5,.5,-.5)
	tri(st,bl,br,Vector3(.5,ys[0],-.5))
	tri(st,tl,Vector3(.5,ys[-1],-.5),tr)
	for col in xs.size()-1:
		tri(st,bl,Vector3(xs[col+1],ys[0],-.5),Vector3(xs[col],ys[0],-.5))
		tri(st,tl,Vector3(xs[col],ys[-1],-.5),Vector3(xs[col+1],ys[-1],-.5))
	var rim:Array[Vector3]=[bl,br]
	for y in ys:rim.append(Vector3(.5,y,-.5))
	rim.append(tr);rim.append(tl)
	for j in range(ys.size()-1,-1,-1):rim.append(Vector3(-.5,ys[j],-.5))
	for i in rim.size():
		var a:=rim[i];var b:=rim[(i+1)%rim.size()]
		var a_back:=a+Vector3.BACK;var b_back:=b+Vector3.BACK
		tri(st,b,a,a_back);tri(st,b,a_back,b_back)
		tri(st,b_back,a_back,Vector3(0,0,.5))
	st.index()
	return st.commit_to_arrays()

static func tri(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3)->void:
	# Godot's front face is clockwise.
	var normal:=(c-a).cross(b-a).normalized()
	for pos:Vector3 in [a,b,c]:
		st.set_normal(normal)
		st.set_uv(Vector2(pos.x+.5,.5-pos.y))
		st.add_vertex(pos)
