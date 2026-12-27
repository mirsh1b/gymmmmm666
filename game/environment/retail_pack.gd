extends PrimitiveMesh
## Shelf-size retail stock authored for DVOR. One shared draw mesh per pack type.
## Each profile stores (height, radius), NOT the inverse.
## Metres are applied by the instance transform. Local Y=-.5 is always its base.
var carton:=false
var custom_profile:Array[Vector2]=[]
func _create_mesh_array()->Array:
	var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	if carton:
		# Recessed pinched cardboard around a lift-off telescoping lid.
		var profile:Array[Vector2]=[Vector2(-.50,.461),Vector2(-.47,.485),Vector2(.23,.485),Vector2(.24,.499),Vector2(.455,.499),Vector2(.50,.47)]
		if not custom_profile.is_empty():profile=custom_profile
		for j in profile.size()-1:
			var a:=profile[j];var b:=profile[j+1]
			var low:=_corners(a.x,a.y);var high:=_corners(b.x,b.y)
			for k in 8:
				var next:=(k+1)%8
				var norm:=Vector3((low[k].x+low[next].x)*.5,0,(low[k].z+low[next].z)*.5).normalized()
				var full:=k in [0,2,4,6]
				var u0:=0. if full else .975;var u1:=1. if full else .995
				quad(st,low[k],low[next],high[next],high[k],norm,u0,u1,.5-a.x,.5-b.x)
		var upper:=_corners(profile[-1].x,profile[-1].y);var lower:=_corners(profile[0].x,profile[0].y)
		for k in 8:
			var q:=(k+1)%8
			flat(st,Vector3(0,.5,0),upper[k],upper[q],Vector3.UP)
			flat(st,Vector3(0,-.5,0),lower[q],lower[k],Vector3.DOWN)
	else:
		var profile:Array[Vector2]=[Vector2(-.5,.38),Vector2(-.477,.43),Vector2(-.448,.461),Vector2(-.39,.47),Vector2(.223,.47),Vector2(.276,.459),Vector2(.322,.40),Vector2(.357,.342),Vector2(.38,.343),Vector2(.382,.394),Vector2(.406,.402),Vector2(.467,.402),Vector2(.482,.393),Vector2(.5,.364)]
		var segments:=24
		if not custom_profile.is_empty():profile=custom_profile
		for j in profile.size()-1:
			var a:=profile[j];var b:=profile[j+1]
			for i in segments:
				var u:=float(i)/segments;var v:=float(i+1)/segments;var n0:=Vector3(cos(u*TAU),0,sin(u*TAU));var n1:=Vector3(cos(v*TAU),0,sin(v*TAU))
				var p0:=n0*a.y+Vector3.UP*a.x;var p1:=n1*a.y+Vector3.UP*a.x;var p2:=n1*b.y+Vector3.UP*b.x;var p3:=n0*b.y+Vector3.UP*b.x
				var slope:=(a.y-b.y)/maxf(.001,b.x-a.x)
				var nn0:=(n0+Vector3.UP*slope).normalized();var nn1:=(n1+Vector3.UP*slope).normalized()
				for spec in [[p0,nn0,u,.5-a.x],[p1,nn1,v,.5-a.x],[p2,nn1,v,.5-b.x],[p0,nn0,u,.5-a.x],[p2,nn1,v,.5-b.x],[p3,nn0,u,.5-b.x]]:
					st.set_normal(spec[1]);st.set_uv(Vector2(1.-float(spec[2]),spec[3]));st.add_vertex(spec[0])
		for i in segments:
			var a:=float(i)*TAU/segments;var b:=float(i+1)*TAU/segments
			flat(st,Vector3.UP*.50,Vector3(cos(a)*profile[-1].y,.5,sin(a)*profile[-1].y),Vector3(cos(b)*profile[-1].y,.5,sin(b)*profile[-1].y),Vector3.UP)
			flat(st,Vector3.DOWN*.50,Vector3(cos(b)*profile[0].y,-.5,sin(b)*profile[0].y),Vector3(cos(a)*profile[0].y,-.5,sin(a)*profile[0].y),Vector3.DOWN)
	st.index();return st.commit_to_arrays()
static func _corners(y:float,r:float)->Array[Vector3]:
	var c:=r-.045
	return [Vector3(-r,y,-c),Vector3(-r,y,c),Vector3(-c,y,r),Vector3(c,y,r),Vector3(r,y,c),Vector3(r,y,-c),Vector3(c,y,-r),Vector3(-c,y,-r)]
static func quad(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,d:Vector3,n:Vector3,u:float,v:float,y0:float,y1:float)->void:
	var ord:Array=[0,1,2,0,2,3] if (c-a).cross(b-a).dot(n)>.0 else [0,2,1,0,3,2]
	var p:Array=[a,b,c,d];var uv:Array=[Vector2(u,y0),Vector2(v,y0),Vector2(v,y1),Vector2(u,y1)]
	for ix in ord:st.set_normal(n);st.set_uv(uv[ix]);st.add_vertex(p[ix])
static func flat(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,n:Vector3)->void:
	var pts:Array=[a,b,c] if (c-a).cross(b-a).dot(n)>.0 else [a,c,b]
	for point:Vector3 in pts:st.set_normal(n);st.set_uv(Vector2(.03+point.x*.015,.015+point.z*.018));st.add_vertex(point)
