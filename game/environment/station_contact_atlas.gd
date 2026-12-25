extends RefCounted
## Baked local sky occlusion from existing, fixed station bases. This feeds
## only the outdoor court surface material; no physics objects or draw calls.
## Build from the same MeshInstances that the normal Yard just generated.
const RES:=Vector2i(1280,640)
const APRON:=.26
var footprints:Array[Dictionary]=[]
var bounds:Rect2
var elapsed_us:int
var baked:Image
var texture:ImageTexture
static var cached:Dictionary={}

func collect(nodes:Array,field:Rect2,top:float)->void:
	bounds=field
	for n in nodes:
		if not n is MeshInstance3D or not n.visible or n.mesh==null:continue
		if not (n.mesh is BoxMesh or n.mesh is CylinderMesh):continue
		var m:MeshInstance3D=n
		var bb:AABB=m.transform*m.mesh.get_aabb()
		var rect:=Rect2(Vector2(bb.position.x,bb.position.z),Vector2(bb.size.x,bb.size.z))
		# Floating bars, cross pieces and removable child equipment cannot
		# stamp a mark into the ground. Ignore large panels; bases are narrow.
		if bb.position.y>top+.055 or bb.end.y<top-.03 or not field.encloses(rect):continue
		if rect.size.x>1.10 or rect.size.y>1.10:continue
		var radial:=m.mesh is CylinderMesh and absf(m.transform.basis.y.normalized().y)>.98
		if m.mesh is CylinderMesh and not radial:continue
		var radius:=rect.size*.5
		var stamp:Dictionary={"center":rect.get_center(),"half":radius,
			"kind":int(radial),"shape":m.mesh.get_class(),"ground_y":bb.position.y,"height":bb.size.y}
		footprints.append(stamp)

static func distance(p:Vector2,s:Dictionary)->float:
	var offset:Vector2=p-Vector2(s.center)
	var half:Vector2=s.half
	if int(s.kind)==1:return offset.length()-half.x
	var q:=offset.abs()-half
	return Vector2(maxf(q.x,0.),maxf(q.y,0.)).length()+minf(maxf(q.x,q.y),0.)

static func shade(gap:float)->float:
	if gap>=APRON:return 0.
	if gap<=0.:return 1.
	return .68*(1.-smoothstep(0.,.068,gap))+.32*(1.-smoothstep(.0,APRON,gap))

func make_image()->Image:
	var key:=var_to_str([bounds,footprints,RES])
	if cached.get("key","")==key:
		baked=cached.image;texture=cached.texture;return baked
	var start:=Time.get_ticks_usec()
	var samples:=PackedByteArray();samples.resize(RES.x*RES.y)
	var meters:=bounds.size/Vector2(RES)
	for stamp:Dictionary in footprints:
		var outer:=Rect2(Vector2(stamp.center)-Vector2(stamp.half),Vector2(stamp.half)*2.).grow(APRON)
		var lower:Vector2=(outer.position-bounds.position)/meters
		var upper:Vector2=(outer.end-bounds.position)/meters
		for j in range(maxi(0,floori(lower.y)),mini(RES.y,ceili(upper.y))):
			for i in range(maxi(0,floori(lower.x)),mini(RES.x,ceili(upper.x))):
				var point:=bounds.position+(Vector2(i,j)+Vector2(.5,.5))*meters
				var intensity:=roundi(255.*shade(distance(point,stamp)))
				var idx:=j*RES.x+i
				samples[idx]=maxi(samples[idx],intensity)
	baked=Image.create_from_data(RES.x,RES.y,false,Image.FORMAT_R8,samples)
	baked.generate_mipmaps()
	texture=ImageTexture.create_from_image(baked)
	elapsed_us=Time.get_ticks_usec()-start
	cached={"key":key,"image":baked,"texture":texture}
	return baked

func install(surface:ShaderMaterial)->void:
	if texture==null:make_image()
	surface.set_shader_parameter("station_contact_map",texture)
	surface.set_shader_parameter("station_contact_world_bounds",Vector4(bounds.position.x,bounds.position.y,bounds.size.x,bounds.size.y))
	surface.set_shader_parameter("station_contact_enabled",true)
