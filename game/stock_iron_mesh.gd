extends RefCounted
## Render-only iron for the existing equipment. No inventory or gameplay rules.
## Face stamps use the depth buffer and live on the solid inset, not on HUD labels.
static var shapes:Dictionary={}
static var typefaces:Dictionary={}
static var finishes:Dictionary={}

static func finish(color:Color,metal:float,rough:float)->StandardMaterial3D:
	var key:=[color,metal,rough]
	if not finishes.has(key):
		var m:=StandardMaterial3D.new();m.albedo_color=color;m.metallic=metal;m.roughness=rough
		finishes[key]=m
	return finishes[key]

# The bank, carried load and storage pegs share the same casting material.
# Keep the existing coloured mesh, lettering, mass, contact and inset dimensions.
static func plate_finish(color:Color,radius:float,pendant:bool,kg:float=0.,bumper:bool=false)->ShaderMaterial:
	var key:=["bored_casting",color,radius,pendant,kg,bumper]
	if not finishes.has(key):
		var m:=ShaderMaterial.new();m.shader=preload("res://environment/cast_plate_finish.gdshader")
		m.set_shader_parameter("coating",color)
		m.set_shader_parameter("radius_m",radius);m.set_shader_parameter("nominal_kg",kg);m.set_shader_parameter("bumper_style",bumper);m.set_shader_parameter("pendant_axis",pendant)
		# Fit the complete graphic within the flat land on small Scott and belt discs too.
		var inner:float=(.025*1.46+.0006)/radius
		var outer:float=.76*cos(PI/48.)-.0006/radius
		var land:=.5*(inner+outer)
		var a:=.36*.36+.075*.075;var b:=2.*land*.075
		var scale0:=minf(1.,(-b+sqrt(b*b-4.*a*(land*land-outer*outer)))/(2.*a))
		var fit:=minf(scale0,(land-inner)/.075)
		m.set_shader_parameter("maker_fit",Vector2(land,fit))
		m.set_shader_parameter("maker_mark",preload("res://assets/hall/cast_maker_mark.svg"))
		m.set_shader_parameter("micro",preload("res://assets/hall/rubber_micro.png"))
		finishes[key]=m
	return finishes[key]

# Revolve the cross-section with a bevel, recessed face, raised lip and open steel bore.
static func annulus(radius:float,width:float,bore:float,color:Color,pendant:=false,web:=.76,kg:=0.,bumper:=false)->ArrayMesh:
	var key:=[radius,width,bore,color,pendant,web,kg,bumper]
	if shapes.has(key):return shapes[key]
	var h:=width*.5
	# Full-size bumpers have a broad low-relief rubber face and rounded rim.
	# Existing small castings retain exactly their original silhouette.
	var land:=.82 if bumper else .76
	var shoulder:=.89 if bumper else .84
	var rim:=.96 if bumper else .94
	var edge_depth:=.78 if bumper else .73
	var profile:Array[Vector2]=[
		Vector2(bore,-h),Vector2(bore,h),Vector2(bore*1.27,h),Vector2(bore*1.46,h*web),
		Vector2(radius*land,h*web),Vector2(radius*shoulder,h),Vector2(radius*rim,h),
		Vector2(radius,h*edge_depth),Vector2(radius,-h*edge_depth),Vector2(radius*rim,-h),
		Vector2(radius*shoulder,-h),Vector2(radius*land,-h*web),Vector2(bore*1.46,-h*web),
		Vector2(bore*1.27,-h),Vector2(bore,-h)]
	var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in range(profile.size()-1):
		var a:=profile[k];var b:=profile[k+1]
		var normal_2:=Vector2(-(b.y-a.y),b.x-a.x).normalized()
		var steel:=k in [0,1,2,12,13];var edge:=k in [7,10]
		var tone:=Color("#b7c0c2") if steel else (color.darkened(.22) if edge else color)
		# Piecewise-constant surface mask: no extra face, surface or draw call.
		st.set_uv(Vector2(1. if steel else 0.,1. if edge else 0.))
		for j in 48:
			var theta:=float(j)*TAU/48.;var beta:=float(j+1)*TAU/48.
			for pair in [[a,theta],[b,beta],[a,beta],[a,theta],[b,theta],[b,beta]]:
				var c:Vector2=pair[0];var angle:float=pair[1]
				st.set_color(tone);st.set_normal(Vector3(cos(angle)*normal_2.x,normal_2.y,sin(angle)*normal_2.x))
				st.add_vertex(Vector3(cos(angle)*c.x,c.y,sin(angle)*c.x))
	st.index()
	var out:=st.commit()
	out.surface_set_material(0,plate_finish(color,radius,pendant,kg,bumper));shapes[key]=out
	return out

static func stamp(node:MeshInstance3D,side:int,up:Vector3,r:float,h:float,kg:float,ink:Color,at:float=.50,flat_band:Vector2=Vector2.ZERO)->void:
	var name_key:="CastMark%d"%side
	var mark:=node.get_node_or_null(name_key) as MeshInstance3D
	if not mark:
		mark=MeshInstance3D.new();mark.name=name_key;mark.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;node.add_child(mark)
	var value:=str(roundi(kg)) if is_equal_approx(kg,roundf(kg)) else str(kg)
	var word:="%s KG"%value
	if not typefaces.has(word):
		var txt:=TextMesh.new();txt.text=word;txt.font_size=42;txt.curve_step=2.0;txt.pixel_size=.001;txt.depth=.0003
		typefaces[word]=txt
	var glyph:TextMesh=typefaces[word]
	mark.mesh=glyph;mark.material_override=finish(ink,.12,.48)
	var a:=glyph.get_aabb()
	var fit:=r*1.28/maxf(a.size.x,.001)
	var center:=r*at
	if flat_band.y>flat_band.x:
		# Place the WHOLE box of real letters on the flat recessed land, not in the
		# hub hole or beneath the raised rim. Conservatively allow for the 48 facets.
		var low:=flat_band.x+.0006
		var high:=flat_band.y*cos(PI/48.)-.0006
		center=(low+high)*.5
		var lo:=0.;var hi:=fit
		for i in 14:
			var mid:=(lo+hi)*.5
			var half_w:=a.size.x*mid*.5;var half_h:=a.size.y*mid*.5
			if center-half_h>=low and Vector2(half_w,center+half_h).length()<=high:lo=mid
			else:hi=mid
		fit=lo
	var n:=Vector3.UP*float(side)
	var axes:=Basis(up.cross(n),up,n)
	# Keep lettering centered in each inset rather than smearing it across the hub.
	mark.transform=Transform3D(axes.scaled_local(Vector3(fit,fit,1)),n*h+up*center-axes*(a.get_center()*Vector3(fit,fit,1)))

static func plate(node:MeshInstance3D,r:float,w:float,kg:float,color:Color,pendant:bool=false,web:float=.76,bumper:bool=false)->void:
	node.material_override=null;node.mesh=annulus(r,w,.025,color,pendant,web,kg,bumper)
	var up:=Vector3.FORWARD if pendant else Vector3.RIGHT
	var ink:=Color("#233036") if color.get_luminance()>.55 else Color("#f3eee1")
	for side in [-1,1]: stamp(node,side,up,r,w*.5*web+.00017,kg,ink,.5,Vector2(.025*1.46,r*.76))
	node.set_meta("casting_kg",kg)

# Both dimensions fit the original 2..40 kg hand clearance. No pose offsets change.
static func bell_radius(kg:float)->float:
	return lerpf(.043,.1005,pow(clampf((kg-2.)/38.,0.,1.),.62))

static func bell_width(kg:float)->float:
	return .046+.014*sqrt(clampf(kg,1.,60.))

static func bell_head(node:MeshInstance3D,side:int,kg:float)->void:
	if is_equal_approx(float(node.get_meta("casting_kg",-1.)),kg):return
	var r:=bell_radius(kg);var w:=bell_width(kg);var sign_key:=-side
	# A stepped inset and protected, chamfered shoulders; rubber is dark, steel is not.
	var key:="bell_%s"%kg
	if not shapes.has(key):
		var n:=6 if kg<12. else (8 if kg<28. else 10)
		var h:=w*.5
		var rings:Array[Vector2]=[Vector2(0.,h*.91),Vector2(.68*r,h*.91),Vector2(.77*r,h),Vector2(.90*r,h),Vector2(r,.76*h),Vector2(r,-.76*h),Vector2(.90*r,-h),Vector2(.77*r,-h),Vector2(.68*r,-.91*h),Vector2(0.,-.91*h)]
		var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for a in range(rings.size()-1):
			var u:=rings[a];var v:=rings[a+1]
			var rubber:=Color("#48575d") if kg<12. else (Color("#38454d") if kg<28. else Color("#29343b"))
			var col:=Color("#425157") if a in [0,8] else (Color("#819297") if a in [1,7] else rubber)
			var radial:=Vector2(-(v.y-u.y),v.x-u.x).normalized()
			for i in n:
				var t:=TAU*i/n;var e:=TAU*(i+1)/n
				var norm:=Vector3(cos((t+e)/2.)*radial.x,radial.y,sin((t+e)/2.)*radial.x).normalized()
				for edge in [[u,t],[v,e],[u,e],[u,t],[v,t],[v,e]]:
					var rv:Vector2=edge[0];var ang:float=edge[1]
					st.set_color(col);st.set_normal(norm);st.add_vertex(Vector3(cos(ang)*rv.x,rv.y,sin(ang)*rv.x))
		st.index();var mesh:=st.commit();var m:=ShaderMaterial.new();m.shader=preload("res://environment/dumbbell_cast_finish.gdshader");m.set_shader_parameter("micro",preload("res://assets/hall/rubber_micro.png"));m.set_shader_parameter("nominal_kg",kg);m.set_shader_parameter("radius_m",r);m.set_shader_parameter("width_m",w)
		mesh.surface_set_material(0,m);shapes[key]=mesh
	node.mesh=shapes[key];node.material_override=null;node.scale=Vector3.ONE
	node.position.x=side*(.081+w*.5)
	stamp(node,sign_key,Vector3.RIGHT,r*.88,w*.455+.00017,kg,Color("#fff0cf"),0.)
	node.set_meta("casting_kg",kg)
