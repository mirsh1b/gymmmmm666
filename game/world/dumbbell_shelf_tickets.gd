extends RefCounted
## Permanent enamel pair tickets, mounted on the OUTER aisle-facing steel lip.
## Derive both mass and location from the actual objects. A pickup never redraws
## a ticket. The entire room's ticketing is two depth-tested static surfaces.
const PAPER:=Color("#e4dabe")
const INK:=Color("#202e33")
const DIGIT_H:=.050
const UNIT_H:=.028
const OUT:=Vector3.LEFT
const LETTER_FRAME:=Basis(Vector3.BACK,Vector3.UP,OUT)

static func build(room:Node3D,pairs:Dictionary,rails:Array[MeshInstance3D])->void:
	var plates:=SurfaceTool.new();plates.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lettering:=SurfaceTool.new();lettering.begin(Mesh.PRIMITIVE_TRIANGLES)
	var legend:=Node3D.new();legend.name="PairShelfTickets";room.add_child(legend)
	var unit:=word("кг");var scale_u:=UNIT_H/unit.get_aabb().size.y
	for kg:float in pairs:
		var pair:Array=pairs[kg]
		var middle:Vector3=(pair[0].position+pair[1].position)*.5
		var lip:MeshInstance3D
		var best:=-INF
		for rail in rails:
			var top:float=rail.position.y+rail.mesh.size.y*.5
			if rail.position.x<middle.x and top<middle.y and top>best:
				lip=rail;best=top
		if not lip:continue
		var face:=Vector3(lip.position.x-lip.mesh.size.x*.5,lip.position.y,middle.z)
		var half_w:=absf(float(pair[0].position.z)-float(pair[1].position.z))*.88
		make_face(plates,face,half_w,lip.mesh.size.y*.45)
		var digits:=word(str(roundi(kg)));var scale_d:=DIGIT_H/digits.get_aabb().size.y
		var wd:=digits.get_aabb().size.x*scale_d;var wu:=unit.get_aabb().size.x*scale_u
		var gap:=.014;var left:=-(wd+gap+wu)*.5
		# Two short witness lines point to the paired positions, without becoming
		# another weight numeral. These remain when the bay itself is empty.
		for sign_value in [-1,1]:
			var x:float=sign_value*absf(float(pair[0].position.z)-middle.z)
			quad(lettering,face+OUT*.00245,x-.018,-.003,x+.018,.003)
		imprint(lettering,digits,face,scale_d,left+wd*.5,0.)
		imprint(lettering,unit,face,scale_u,left+wd+gap+wu*.5,(UNIT_H-DIGIT_H)*.5)
	batch(legend,plates,"Enamel",PAPER,.28,.59)
	batch(legend,lettering,"Legends",INK,.04,.64)

static func word(value:String)->TextMesh:
	var mesh:=TextMesh.new();mesh.text=value;mesh.font_size=64;mesh.pixel_size=.001
	mesh.curve_step=2.;mesh.depth=0.;return mesh

static func imprint(st:SurfaceTool,mesh:TextMesh,face:Vector3,fit:float,u:float,v:float)->void:
	var basis:=LETTER_FRAME.scaled_local(Vector3(fit,fit,1))
	var at:=face+Vector3.BACK*u+Vector3.UP*v+OUT*.00245-basis*mesh.get_aabb().get_center()
	# Keep tick marks and outlined glyphs in the same unindexed triangle
	# stream. Mixing indexed TextMesh input with loose quads would drop ticks.
	var tr:=Transform3D(basis,at)
	var data:=mesh.surface_get_arrays(0)
	var vertices:PackedVector3Array=data[Mesh.ARRAY_VERTEX];var indices:PackedInt32Array=data[Mesh.ARRAY_INDEX]
	# get_faces() rebuilds snapped physics triangles. Preserve the actual font
	# outlines instead, including the thin counters in the Cyrillic unit.
	for i in indices:
		st.set_normal(OUT);st.add_vertex(tr*vertices[i])

static func point(face:Vector3,u:float,v:float)->Vector3:return face+Vector3.BACK*u+Vector3.UP*v

static func triangle(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,normal:Vector3)->void:
	for vertex in [a,b,c]:
		st.set_normal(normal);st.add_vertex(vertex)

static func quad(st:SurfaceTool,face:Vector3,l:float,b:float,r:float,t:float)->void:
	var a:=point(face,l,b);var c:=point(face,r,t)
	triangle(st,a,c,point(face,r,b),OUT);triangle(st,a,point(face,l,t),c,OUT)

static func make_face(st:SurfaceTool,face:Vector3,w:float,h:float)->void:
	var cut:=.0065;var front:=face+OUT*.002
	var corners:=[Vector2(-w+cut,-h),Vector2(w-cut,-h),Vector2(w,-h+cut),Vector2(w,h-cut),Vector2(w-cut,h),Vector2(-w+cut,h),Vector2(-w,h-cut),Vector2(-w,-h+cut)]
	for i in corners.size():
		var p:Vector2=corners[i];var q:Vector2=corners[(i+1)%corners.size()]
		var a:=point(front,p.x,p.y);var b:=point(front,q.x,q.y)
		triangle(st,front,b,a,OUT)
		var side:=OUT.cross(b-a).normalized()*-1.
		triangle(st,a,b,b-OUT*.002,side);triangle(st,a,b-OUT*.002,a-OUT*.002,side)

static func batch(legend:Node3D,st:SurfaceTool,title:String,color:Color,metal:float,rough:float)->void:
	st.index()
	var node:=MeshInstance3D.new();node.name=title;node.mesh=st.commit()
	var mat:=StandardMaterial3D.new();mat.albedo_color=color;mat.metallic=metal;mat.roughness=rough
	node.material_override=mat;node.visibility_range_end=14.
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;legend.add_child(node)
