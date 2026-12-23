extends RefCounted
## Shared, metre-scale castings. Face stamps are physical (depth-tested), not floating UI.
static var shapes:Dictionary={}
static var typefaces:Dictionary={}
static var finishes:Dictionary={}

static func finish(color:Color,metal:float,rough:float)->StandardMaterial3D:
	var key:=[color,metal,rough]
	if not finishes.has(key):
		var m:=StandardMaterial3D.new();m.albedo_color=color;m.metallic=metal;m.roughness=rough
		finishes[key]=m
	return finishes[key]

# Revolve the cross-section with a bevel, recessed face, raised lip and open steel bore.
static func annulus(radius:float,width:float,bore:float,color:Color)->ArrayMesh:
	var key:=[radius,width,bore,color]
	if shapes.has(key):return shapes[key]
	var h:=width*.5
	var profile:Array[Vector2]=[
		Vector2(bore,-h),Vector2(bore,h),Vector2(bore*1.27,h),Vector2(bore*1.46,h*.76),
		Vector2(radius*.76,h*.76),Vector2(radius*.84,h),Vector2(radius*.94,h),
		Vector2(radius,h*.73),Vector2(radius,-h*.73),Vector2(radius*.94,-h),
		Vector2(radius*.84,-h),Vector2(radius*.76,-h*.76),Vector2(bore*1.46,-h*.76),
		Vector2(bore*1.27,-h),Vector2(bore,-h)]
	var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in range(profile.size()-1):
		var a:=profile[k];var b:=profile[k+1]
		var normal_2:=Vector2(-(b.y-a.y),b.x-a.x).normalized()
		var tone:=Color("#b7c0c2") if k in [0,1,2,12,13] else (color.darkened(.22) if k in [7,10] else color)
		for j in 48:
			var theta:=float(j)*TAU/48.;var beta:=float(j+1)*TAU/48.
			for pair in [[a,theta],[b,beta],[a,beta],[a,theta],[b,theta],[b,beta]]:
				var c:Vector2=pair[0];var angle:float=pair[1]
				st.set_color(tone);st.set_normal(Vector3(cos(angle)*normal_2.x,normal_2.y,sin(angle)*normal_2.x))
				st.add_vertex(Vector3(cos(angle)*c.x,c.y,sin(angle)*c.x))
	st.index()
	var out:=st.commit()
	var mat:=finish(Color.WHITE,.28,.51);mat.vertex_color_use_as_albedo=true;mat.vertex_color_is_srgb=true
	out.surface_set_material(0,mat);shapes[key]=out
	return out

static func stamp(node:MeshInstance3D,side:int,up:Vector3,r:float,h:float,kg:float,ink:Color,at:float=.50)->void:
	var name_key:="CastMark%d"%side
	var mark:=node.get_node_or_null(name_key) as MeshInstance3D
	if not mark:
		mark=MeshInstance3D.new();mark.name=name_key;mark.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;node.add_child(mark)
	var value:=str(roundi(kg)) if is_equal_approx(kg,roundf(kg)) else str(kg)
	var word:="%s KG"%value
	if not typefaces.has(word):
		var txt:=TextMesh.new();txt.text=word;txt.font_size=42;txt.pixel_size=.001;txt.depth=.0003
		typefaces[word]=txt
	var glyph:TextMesh=typefaces[word]
	mark.mesh=glyph;mark.material_override=finish(ink,.12,.48)
	var a:=glyph.get_aabb()
	var fit:=r*1.28/maxf(a.size.x,.001)
	var n:=Vector3.UP*float(side)
	var axes:=Basis(up.cross(n),up,n)
	# Keep lettering centered in each inset rather than smearing it across the hub.
	mark.transform=Transform3D(axes.scaled_local(Vector3(fit,fit,1)),n*h+up*r*at-axes*(a.get_center()*Vector3(fit,fit,1)))

static func plate(node:MeshInstance3D,r:float,w:float,kg:float,color:Color,pendant:bool=false)->void:
	node.material_override=null;node.mesh=annulus(r,w,.025,color)
	var up:=Vector3.FORWARD if pendant else Vector3.RIGHT
	var ink:=Color("#233036") if color.get_luminance()>.55 else Color("#f3eee1")
	for side in [-1,1]: stamp(node,side,up,r,w*.392+.0007,kg,ink)
	node.set_meta("casting_kg",kg)
