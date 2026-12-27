extends PrimitiveMesh
## Photographic foliage clusters, real cut-out silhouettes and filtered leaf shadows.
## Every panel follows an upward/outward twig. Fixed seeds: no world RNG mutation.
var distant:=false
var pine:=false
func _create_mesh_array()->Array:
	var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count:=(15 if distant else 30) if not pine else (24 if distant else 36)
	for i in count:
		var s:=(i+.5)/float(count);var a:=i*2.39996323
		var h:=1.0-2.0*s;var ring:=sqrt(maxf(.0,1.0-h*h));var radial:=Vector3(cos(a),0,sin(a))
		var base:=radial*(.075+.065*ring)+Vector3.UP*(h*.22-.05)
		var tip:=radial*(.20+ring*.29)+Vector3.UP*(h*.43+.035)
		if pine:
			base=Vector3.UP*(h*.46);tip=radial*((.54-.37*h)*.63)+Vector3.UP*(h*.46-.115)
		var main:=(tip-base);var side:=(Vector3(-sin(a),.22*sin(a*3.1),cos(a))).normalized()
		var width:=(.188+.038*sin(i*1.7)) if not pine else .145
		var mid:=base+main*.51+Vector3.UP*.04
		var n:=(radial*.54+Vector3.UP*(.60+.21*h)).normalized()
		# Two segments, folded off the plane. No axis-aligned crossed billboards.
		var left0:=base-side*width*.66;var right0:=base+side*width*.66
		var left1:=mid-side*width;var right1:=mid+side*width
		var left2:=tip-side*width*.71;var right2:=tip+side*width*.71
		_quad(st,left0,right0,left1,right1,.999,.52,n)
		_quad(st,left1,right1,left2,right2,.52,.001,n)
	st.index();return st.commit_to_arrays()
static func _quad(st:SurfaceTool,l0:Vector3,r0:Vector3,l1:Vector3,r1:Vector3,v0:float,v1:float,n:Vector3)->void:
	for item in [[l0,Vector2(.001,v0)],[l1,Vector2(.001,v1)],[r1,Vector2(.999,v1)],[l0,Vector2(.001,v0)],[r1,Vector2(.999,v1)],[r0,Vector2(.999,v0)]]:
		st.set_normal(n);st.set_uv(item[1]);st.add_vertex(item[0])
