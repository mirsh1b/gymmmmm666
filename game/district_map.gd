extends RefCounted
# Map coordinates are shared by all peers. No random layout or network state.
# Floating navigation and spectator labels share a dedicated 3D layer.
# Geometry, architectural signs and spectator views keep their normal layers.
const GUIDE_LAYER := 1 << 19
const MIN_X = -38.0
const MAX_X = 38.0
const MIN_Z = -32.0
const MAX_Z = 60.0
const ZONES = {
	"workout": Rect2(-13.7,-6.5,27.4,20.15),
	"gym": Rect2(-7,-16,14,9.5),
	"north_square": Rect2(-16,-29,32,12),
	"peace_park": Rect2(-34,16,24,20),
	"boxing": Rect2(12,16,22,20),
	"central_square": Rect2(-9,18,18,19),
	"west_gang": Rect2(-34,40,25,16),
	"east_gang": Rect2(9,40,25,16),
	"arena": Rect2(-7,40,14,16)
}
const ANCHORS = {
	"workout": Vector3(0,0,6), "gym": Vector3(0,0,-12),
	"north_square": Vector3(0,0,-23), "peace_park": Vector3(-22,0,25),
	"boxing": Vector3(23,0,25), "central_square": Vector3(0,0,27),
	"west_gang": Vector3(-22,0,48), "east_gang": Vector3(22,0,48),
	"arena": Vector3(0,0,48)
}
const SAFE_ZONES = ["workout","gym","north_square","peace_park","central_square"]
const SPORT_ZONES = ["boxing","arena"]
const GANG_ZONES = ["west_gang","east_gang"]
const STONE = Color("#a7a69a")
const DARK = Color("#3d4949")
const STEEL = Color("#46585b")
const WOOD = Color("#986f4e")

static func zone_at(point: Vector3) -> String:
	for id in ZONES:
		if ZONES[id].has_point(Vector2(point.x,point.z)):
			return str(id)
	return "street"

static func zone_kind(point: Vector3) -> String:
	var id := zone_at(point)
	if id in SAFE_ZONES:
		return "safe"
	if id in SPORT_ZONES:
		return "sport"
	if id in GANG_ZONES:
		return "gang"
	return "neutral"

static func surface(p, x: float, z: float, w: float, d: float, color: Color, level: float = 0.008) -> void:
	p.surface_box(Vector3(x,level,z),Vector3(w,0.025,d),color,2)

static func wall(p, x: float, z: float, w: float, d: float, h: float, color: Color) -> void:
	var pos := Vector3(x,0,z)
	p.box(pos+Vector3(0,h*0.5,0),Vector3(w,h,d),color)
	p.box(pos+Vector3(0,h+0.07,0),Vector3(w+0.08,0.14,d+0.08),color.darkened(0.23))
	p.obstacle(pos,Vector2(w,d))
	p.camera_solid(pos+Vector3(0,h*0.5,0),Vector3(w,h+0.14,d))

static func landmark_sign(p, value: String, pos: Vector3, color: Color = Color("#f0e2c7")) -> void:
	var label := Label3D.new()
	label.layers = GUIDE_LAYER
	label.text = value
	label.font_size = 56
	label.pixel_size = 0.006
	label.outline_size = 6
	label.modulate = color
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position = pos
	p.add_child(label)

static func tree(p, x: float, z: float, h: float = 4.5) -> void:
	var pos := Vector3(x,0,z)
	p.tree(pos,h)
	p.obstacle(pos,Vector2(0.4,0.4))

static func build(p) -> void:
	# Two connected north/south spines with transversal streets; no loading portals.
	for x in [-35.5,35.5]:
		p.road(Vector3(float(x),0.008,13.5),Vector3(3.8,0.025,92),DARK)
	for z in [-19.0,15.8,38.2,57.5]:
		p.road(Vector3(0,0.012,float(z)),Vector3(70,0.025,3.4),DARK)
	for x in [-8.0,8.0]:
		surface(p,float(x),37.2,2.2,43.6,STONE,0.018)
	p.path(Vector3(0,-0.002,16.0),Vector3(3.2,0.035,5.0))
	p.path(Vector3(0,-0.002,38.5),Vector3(3.2,0.035,4.0))
	for x in [-22.0,23.0]:
		p.path(Vector3(float(x),-0.002,15.8),Vector3(3.2,0.035,5.0))
		p.path(Vector3(float(x),-0.002,38.2),Vector3(3.2,0.035,5.0))
	for x in range(-32,33,4):
		for z in [-19.0,38.2,57.5]:
			p.box(Vector3(float(x),0.032,float(z)),Vector3(1.7,0.012,0.08),Color("#c6baa0"),0.0,2)
	for x in [-35.5,35.5]:
		for z in range(-27,57,4):
			p.box(Vector3(float(x),0.031,float(z)),Vector3(0.08,0.012,1.7),Color("#c6baa0"),0.0,2)
	gym(p)
	north_square(p)
	peace_park(p)
	boxing(p)
	plaza(p)
	gang(p,-22.0,"ЗАПАДНЫЙ КВАРТАЛ",Color("#81705c"))
	gang(p,22.0,"ВОСТОЧНЫЙ КВАРТАЛ",Color("#586d78"))
	arena(p)
	for x in [-32.0,32.0]:
		for z in [-13.0,-5.0,5.0,11.0]:
			tree(p,float(x),float(z))
	for x in [-21.0,21.0]:
		for z in [-12.0,0.0,10.0]:
			p.building(Vector3(float(x),0,float(z)),0.0 if x<0 else PI,3+int(absf(float(z)))%3,9.0,6.0,false)
			p.obstacle(Vector3(float(x),0,float(z)),Vector2(9.0,6.0))
	# Skyline outside the playable boundary, inexpensive distant meshes.
	for x in range(-40,41,13):
		p.building(Vector3(float(x),0,-40),0.0,4+abs(x)%3,10,7,true)
		p.building(Vector3(float(x),0,68),PI,3+abs(x)%4,10,7,true)
	for z in range(-22,57,13):
		p.building(Vector3(-46,0,float(z)),PI*0.5,4,10,7,true)
		p.building(Vector3(46,0,float(z)),-PI*0.5,5,10,7,true)
	# Visual district perimeter, movement is clamped just inside it.
	for z in [-32.6,60.6]:
		p.fence_run(Vector3(0,0,float(z)),77.2,0.0)
	for x in [-38.6,38.6]:
		p.fence_run(Vector3(float(x),0,14),93.2,PI*0.5)
	for x in [-8.0,8.0]:
		for z in [17.0,36.0,58.0]:
			p.lamp(Vector3(float(x),0,float(z)))

static func iron_wall(p, x: float, z: float, w: float, d: float, h: float) -> void:
	var pos:=Vector3(x,h*0.5,z)
	p.shape("brick",pos,Vector3(w,h,d),Color("#785044"))
	p.box(Vector3(x,0.21,z),Vector3(w+0.08,0.42,d+0.08),Color("#47484a"))
	p.box(Vector3(x,h+0.10,z),Vector3(w+0.12,0.20,d+0.12),Color("#33383b"))
	p.obstacle(Vector3(x,0,z),Vector2(w,d))
	p.camera_solid(pos,Vector3(w,h+0.2,d))

static func gym(p) -> void:
	# IRON: open-front industrial training hall, two playable equipment rows.
	# Keep the central roof open for the orbit camera and both through routes.
	var frame:=Color("#303538")
	var trim:=Color("#a29b8e")
	var glass:=Color("#596d77")
	var concrete:=Color("#64605a")
	surface(p,0,-11.3,13.2,8.8,concrete,-0.01)
	for x in [-6.4,6.4]:
		var side:=float(x)
		iron_wall(p,side,-11.4,0.38,8.6,3.65)
		var inner:=side-signf(side)*0.215
		for z in [-8.9,-11.4,-13.9]:
			var center:=float(z)
			# Deep industrial window frames, with glass backed by the wall.
			p.shape("glass",Vector3(inner,2.55,center),Vector3(0.055,1.43,1.88),glass)
			for dz in [-0.97,0.0,0.97]:
				p.box(Vector3(inner-signf(side)*0.05,2.55,center+float(dz)),Vector3(0.10,1.55,0.065),frame)
			for y in [1.80,2.55,3.30]:
				p.box(Vector3(inner-signf(side)*0.05,float(y),center),Vector3(0.10,0.065,2.02),frame)
			p.box(Vector3(inner-signf(side)*0.08,1.76,center),Vector3(0.22,0.10,2.08),trim)
		for z in [-7.15,-11.4,-15.55]:
			p.box(Vector3(side,2.08,float(z)),Vector3(0.56,4.16,0.40),frame)
		p.box(Vector3(side,3.88,-11.4),Vector3(0.62,0.30,8.8),frame)
	# Rear exit is unchanged at x=-1.8..1.8.
	for x in [-4.25,4.25]:
		iron_wall(p,float(x),-15.75,4.9,0.38,3.65)
		for dx in [-1.25,1.25]:
			var px:=float(x)+float(dx)
			p.shape("glass",Vector3(px,2.55,-15.52),Vector3(1.88,1.43,0.055),glass)
			for ox in [-0.97,0.0,0.97]:
				p.box(Vector3(px+float(ox),2.55,-15.46),Vector3(0.065,1.55,0.10),frame)
			for y in [1.80,2.55,3.30]:
				p.box(Vector3(px,float(y),-15.46),Vector3(2.02,0.065,0.10),frame)
	# Steel lintels, open trusses and suspended warm-white strip lights.
	for z in [-7.0,-11.1,-15.75]:
		var pz:=float(z)
		p.box(Vector3(0,4.03,pz),Vector3(13.2,0.26,0.28),frame)
		p.box(Vector3(0,4.55,pz),Vector3(13.2,0.16,0.18),frame)
		for i in range(8):
			var ax:=-6.4+float(i)*1.6
			var first:=Vector3(ax,4.14,pz)
			var second:=Vector3(ax+0.8,4.49,pz)
			var third:=Vector3(ax+1.6,4.14,pz)
			p.branch(first,second,0.075,frame)
			p.branch(second,third,0.075,frame)
	for z in [-9.0,-13.3]:
		p.box(Vector3(0,4.37,float(z)),Vector3(13.0,0.16,0.22),frame)
	for x in [-3.6,0.0,3.6]:
		for z in [-9.0,-13.3]:
			var fixture:=Vector3(float(x),3.7,float(z))
			# Visible hangers join the fixtures to the transverse overhead supports.
			p.box(Vector3(fixture.x,4.27,fixture.z),Vector3(1.88,0.15,0.17),frame)
			for dx in [-0.62,0.62]:
				p.box(Vector3(fixture.x+float(dx),4.0,fixture.z),Vector3(0.035,0.52,0.035),frame)
			p.box(fixture,Vector3(1.68,0.12,0.20),frame)
			p.shape("lamp",fixture+Vector3(0,-0.075,0),Vector3(1.55,0.035,0.13),Color("#f3e5d0"))
			p.lamp_positions.append(fixture+Vector3(0,-0.18,0))
	# Fixed architectural signage rather than a floating landmark label.
	p.box(Vector3(0,3.48,-6.95),Vector3(5.3,0.76,0.20),frame)
	p.box(Vector3(0,3.13,-6.83),Vector3(5.15,0.035,0.035),Color("#b79b72"))
	var sign_node:=Label3D.new()
	sign_node.text="IRON  /  WORKOUT CLUB"
	sign_node.font_size=64
	sign_node.pixel_size=0.005
	sign_node.outline_size=3
	sign_node.modulate=Color("#eee1ce")
	p.add_child(sign_node)
	sign_node.position=Vector3(0,3.48,-6.82)
	# Recovery benches against the back wall; keep the two station rows clear.
	for x in [-4.9,4.9]:
		p.bench(Vector3(float(x),0,-14.75))
	# Continuous, thin lane markings on the rubber floor.
	for x in [-2.0,1.55,4.0]:
		p.box(Vector3(float(x),0.033,-11.3),Vector3(0.025,0.008,8.1),Color("#6a6560"))
	for z in [-10.65,-14.3]:
		p.box(Vector3(0,0.033,float(z)),Vector3(11.8,0.008,0.025),Color("#6a6560"))
	for x in [-5.95,5.95]:
		p.box(Vector3(float(x),0.035,-11.3),Vector3(0.075,0.009,8.5),Color("#ab926c"))

static func north_square(p) -> void:
	surface(p,0,-23,30,10,STONE)
	for x in [-12.0,12.0]:
		for z in [-26.0,-21.0]:
			tree(p,float(x),float(z),4.6)
		p.bench(Vector3(float(x)*0.65,0,-25.5))
		p.lamp(Vector3(float(x),0,-23))
	landmark_sign(p,"СЕВЕРНЫЙ СКВЕР",Vector3(0,2.7,-27))

static func peace_park(p) -> void:
	surface(p,-22,26,24,20,Color("#718868"))
	p.path(Vector3(-22,-0.002,26),Vector3(3,0.035,20))
	p.path(Vector3(-22,-0.001,26),Vector3(24,0.035,2.6))
	for x in [-31.0,-13.0]:
		for z in [20.0,32.0]:
			tree(p,float(x),float(z),5.0)
			p.bench(Vector3(float(x)*0.82-4,0,float(z)))
	for x in [-28.0,-16.0]:
		p.lamp(Vector3(float(x),0,24))
	# Low garden planters leave the center and cross paths unobstructed.
	for z in [21.0,31.0]:
		for x in [-26.0,-18.0]:
			p.box(Vector3(float(x),0.2,float(z)),Vector3(2.4,0.4,1.4),Color("#858779"))
			p.obstacle(Vector3(float(x),0,float(z)),Vector2(2.4,1.4))
			for i in range(5):
				p.leaf(Vector3(float(x)-0.8+float(i)*0.4,0.62,float(z)),Vector3(0.55,0.55,0.55),Color("#50724d"),1)
	landmark_sign(p,"ПАРК / МИРНАЯ ЗОНА",Vector3(-22,2.7,18))

static func boxing(p) -> void:
	surface(p,23,26,22,20,Color("#7b746a"))
	# Open-roof hall for the existing orbit camera; entrances at both ends.
	for x in [13.0,33.0]:
		wall(p,float(x),26,0.5,17,2.4,Color("#925d4c"))
		for z in [20.0,25.0,30.0]:
			p.box(Vector3(float(x),2.65,float(z)),Vector3(0.8,0.28,1.0),DARK)
	for x in [17.0,29.0]:
		wall(p,float(x),17.5,7.0,0.4,2.4,Color("#925d4c"))
		wall(p,float(x),34.5,7.0,0.4,2.4,Color("#925d4c"))
	landmark_sign(p,"ROUND 01 / БОКС",Vector3(23,3.0,17.7))
	ring(p,23,25,6.0,Color("#476b84"))
	for x in [16.5,29.5]:
		p.bench(Vector3(float(x),0,32))
		for z in [21.0,25.0]:
			var pos := Vector3(float(x),0,float(z))
			p.box(pos+Vector3(0,2.6,0),Vector3(0.12,0.12,1.5),STEEL)
			p.column(pos+Vector3(0,1.35,0),Vector3(0.48,1.25,0.48),Color("#343337"))
			p.obstacle(pos,Vector2(0.65,0.65))

static func ring(p, x: float, z: float, width: float, color: Color) -> void:
	surface(p,x,z,width,width,color,0.025)
	var half := width*0.5
	for dx in [-half,half]:
		for dz in [-half,half]:
			var pos := Vector3(x+float(dx),0,z+float(dz))
			p.box(pos+Vector3(0,0.76,0),Vector3(0.18,1.52,0.18),Color("#d9d4c8"))
			p.obstacle(pos,Vector2(0.18,0.18))
		for h in [0.42,0.85,1.25]:
			p.box(Vector3(x+float(dx),float(h),z),Vector3(0.045,0.045,width),Color("#d9d4c8"))
		p.obstacle(Vector3(x+float(dx),0,z),Vector2(0.07,width))
	# North and south have open 2 m passages so the player can enter without jumping.
	for dz in [-half,half]:
		for dx in [-1.0,1.0]:
			var span := half-1.0
			var px := x+float(dx)*(1.0+span*0.5)
			for h in [0.42,0.85,1.25]:
				p.box(Vector3(px,float(h),z+float(dz)),Vector3(span,0.045,0.045),Color("#d9d4c8"))
			p.obstacle(Vector3(px,0,z+float(dz)),Vector2(span,0.07))

static func plaza(p) -> void:
	surface(p,0,27,18,19,Color("#b3aa97"))
	for x in [-6.0,6.0]:
		for z in [22.0,32.0]:
			p.bench(Vector3(float(x),0,float(z)))
			tree(p,float(x),float(z)+1.5,3.7)
		p.lamp(Vector3(float(x),0,27))
	landmark_sign(p,"ЦЕНТРАЛЬНАЯ ПЛОЩАДЬ",Vector3(0,2.65,20))

static func gang(p, x: float, title: String, color: Color) -> void:
	surface(p,x,48,25,16,Color("#665f59"))
	# Warehouse facade and courtyard; no faction behavior is authored here.
	wall(p,x,55,22,0.55,3.3,color)
	for dx in [-10.8,10.8]:
		wall(p,x+float(dx),50.8,0.45,8,2.45,color)
	for dx in [-8.0,0.0,8.0]:
		p.box(Vector3(x+float(dx),1.35,54.67),Vector3(3.5,2.5,0.08),DARK)
		for i in range(7):
			p.box(Vector3(x+float(dx),0.3+float(i)*0.32,54.60),Vector3(3.45,0.035,0.08),color,0.0,1)
	for dx in [-7.0,7.0]:
		var pos := Vector3(x+float(dx),0,50.5)
		p.box(pos+Vector3(0,0.55,0),Vector3(2.1,1.1,1.3),color.darkened(0.3))
		p.obstacle(pos,Vector2(2.1,1.3))
		p.bench(Vector3(x+float(dx),0,44))
		p.lamp(Vector3(x+float(dx),0,42))
	landmark_sign(p,title,Vector3(x,3.7,54.4),color.lightened(0.65))

static func arena(p) -> void:
	surface(p,0,48,14,16,Color("#77756d"))
	ring(p,0,44.5,6.4,Color("#555d62"))
	ring(p,0,51.5,6.4,Color("#555d62"))
	for x in [-5.7,5.7]:
		for z in [43.0,53.0]:
			p.lamp(Vector3(float(x),0,float(z)))
		p.bench(Vector3(float(x),0,51))
	landmark_sign(p,"АРЕНА / ТУРНИРЫ",Vector3(0,2.8,42))
