extends RefCounted
# North is negative Z. Site plan in metres; the four public facilities share no interiors.
const GUIDE_LAYER := 1 << 19
const MIN_X := -38.0
const MAX_X := 38.0
const MIN_Z := -32.0
const MAX_Z := 36.0
const HALL := Rect2(-9,-20,22,15)
const COURT := Rect2(-19,-3.3,32,15.3)
const MARKET := Rect2(-15.5,15,7,8)
const SPORTS := Rect2(8.5,15,7,8)
const SEAT_CENTERS := [Vector3(-28,0,1),Vector3(-28,0,9),Vector3(-28,0,20),Vector3(28,0,1),Vector3(28,0,9),Vector3(28,0,20),
	Vector3(-22.8,0,10.6),Vector3(-18.2,0,24),Vector3(-13.2,0,31.1),Vector3(18.2,0,10.6),Vector3(18.2,0,24),Vector3(13.2,0,31.1),
	Vector3(-6.6,0,-17.5),Vector3(6.8,0,-17.5),Vector3(-11.1,0,12.85),Vector3(11.1,0,12.85)]
const GATE := Vector3(0,0,34)
const SHOP_DOORS := {"grocery":Vector3(-8.5,0,19),"sports":Vector3(8.5,0,19)}
const SHOP_POINTS := {"grocery":Vector3(-11.8,0,19),"sports":Vector3(11.8,0,19)}
# An event uses the actual park/hall apparatus, not a second workout facility.
const EVENT_BOARD:=Vector3(17.25,0,4)
const EVENT_ENTRY:=Vector3(15.90,0,4)
const EVENT_WAIT:=[Vector3(18.9,0,0.2),Vector3(18.9,0,2.0),Vector3(18.9,0,6.0),Vector3(18.9,0,7.8)]
const EVENT_STATIONS:={"outdoor":[6,7,14,15,18],"gym":[5,9,16,17]}
const EVENT_SPACE:=Rect2(15.6,-1.2,4.7,10)
const FACILITIES := {"gym":HALL,"workout":COURT,"grocery":MARKET,"sports":SPORTS}
const ZONES := {"gym":HALL,"workout":Rect2(-19.1,-4.75,33.1,18.75),"grocery":MARKET,"sports":SPORTS,"north_square":Rect2(-19,-31.5,38,11),"peace_park":Rect2(-34,13,18,14),"mobility_walk":Rect2(16,13,18,14),"central_square":Rect2(-8,14,16,13),"west_walk":Rect2(-34,27,24,8),"east_walk":Rect2(10,27,24,8),"gate_lawn":Rect2(-10,27,20,8.75)}
const ANCHORS := {"gym":Vector3(1,0,-10.7),"workout":Vector3(0,0,6),"grocery":SHOP_POINTS.grocery,"sports":SHOP_POINTS.sports,"north_square":Vector3(0,0,-24),"peace_park":Vector3(-25,0,20),"mobility_walk":Vector3(25,0,20),"central_square":Vector3(0,0,19),"west_walk":Vector3(-20,0,28),"east_walk":Vector3(20,0,28),"gate_lawn":Vector3(0,0,30)}
const STEEL := Color("#304344")
const BRICK := Color("#aa775e")
const PLINTH := Color("#716b61")
const FLOOR := Color("#e1ceb0")
const GLASS := Color("#73999a")
const HallCeilingArt = preload("res://environment/hall_ceiling_art.gd")

# The treeline, road and housing outside the fence are scenery, not simulation
# cells. One inclusive boundary is shared by movement, handoff and presentation.
static func contains_resident(p: Vector3) -> bool:
	return p.is_finite() and p.x>=MIN_X and p.x<=MAX_X and p.z>=MIN_Z and p.z<=MAX_Z

static func constrain_to_site(p: Vector3) -> Vector3:
	return Vector3(clampf(p.x,MIN_X,MAX_X),p.y,clampf(p.z,MIN_Z,MAX_Z))

static func zone_at(point: Vector3) -> String:
	for id in ZONES:
		if ZONES[id].has_point(Vector2(point.x,point.z)):
			return str(id)
	return "street"

static func zone_kind(_point: Vector3) -> String:
	return "safe"

static func shop_at(point: Vector3) -> String:
	if absf(point.y)>1.0:
		return ""
	for id in SHOP_POINTS:
		var s:Vector3=SHOP_POINTS[id]
		if Vector2(point.x-s.x,point.z-s.z).length()<=1.35:
			return str(id)
	return ""

static func competition_at(p:Vector3)->bool:
	return absf(p.y)<=1.0 and p.x<EVENT_BOARD.x-0.4 and Vector2(p.x-EVENT_ENTRY.x,p.z-EVENT_ENTRY.z).length()<=1.05

static func resident_spawn(id: int) -> Vector3:
	# The ten training regulars enter at clear waiting areas by the gym and
	# court. Other residents enter on the circulation loop, not in an apparatus.
	var slot:=clampi(id,0,29)
	const TRAINING_ENTRIES:=[Vector3(-6.5,0,4.0),Vector3(-6.6,0,11),Vector3(5.4,0,10.5),Vector3(6,0,3.2),Vector3(0,0,-4),
		Vector3(-5.4,0,-10.65),Vector3(-1.6,0,-10.65),Vector3(5.5,0,-10.7),Vector3(5.8,0,-15.5),Vector3(0,0,-17.8)]
	if slot<TRAINING_ENTRIES.size():
		return TRAINING_ENTRIES[slot]
	var resident:=slot-10
	return Vector3(25.0 if resident>=10 else -25.0,0,-4+float(resident%10)*4.0)

static func sheltered_at(point: Vector3) -> bool:
	var xz:=Vector2(point.x,point.z)
	return HALL.has_point(xz) or MARKET.has_point(xz) or SPORTS.has_point(xz)

static func wall(p, x:float,z:float,w:float,d:float,h:float,kind:String,color:Color) -> void:
	var size:=Vector3(w,h,d)
	var c:=Vector3(x,h/2,z)
	p.shape(kind,c,size,color)
	p.obstacle(Vector3(x,0,z),Vector2(w,d))
	p.camera_solid(c,size)

static func roof(p,x:float,z:float,w:float,d:float,h:float,pressed:bool=false) -> void:
	var center:=Vector3(x,h,z)
	var dims:=Vector3(w,0.22,d)
	if pressed:
		HallCeilingArt.roof(p,center)
	else:
		p.box(center,dims,STEEL)
	p.camera_solid(center,dims)
	# Ribbed standing-seam roof, not extra solid columns.
	for i in range(ceili(w/1.05)):
		p.box(Vector3(x-w/2+0.35+float(i),h+0.13,z),Vector3(0.06,0.075,d),Color("#657776"),0,1)

static func plaque(p,value:String,pos:Vector3,angle:float,tone:Color,span:float) -> void:
	var offset:=Vector3(0,0,0.09).rotated(Vector3.UP,angle)
	p.box(pos,Vector3(span,0.56,0.14),tone,angle)
	var label:=Label3D.new()
	label.name="Sign_"+str(p.get_child_count())
	label.text=value
	label.font_size=64
	label.pixel_size=0.0040
	label.outline_size=3
	label.modulate=Color("#fff5db")
	label.position=pos+offset
	label.rotation.y=angle
	p.add_child(label)

static func glazing(p,x:float,z:float,w:float,h:float,angle:float) -> void:
	# Static facade glazing has a low brick sill, a freestanding lintel, and mullions.
	var b:=Basis(Vector3.UP,angle)
	var c:=Vector3(x,0,z)
	var size:=Vector2(w,0.19) if absf(angle)<0.01 else Vector2(0.19,w)
	p.obstacle(c,size)
	p.camera_solid(c+Vector3.UP*h/2,Vector3(size.x,h,size.y))
	p.shape("brick",c+Vector3(0,0.35,0),Vector3(w,0.7,0.24),BRICK,angle)
	p.shape("campus_glass",c+Vector3(0,(h+0.7)/2,0),Vector3(w,h-0.7,0.028),GLASS,angle)
	for i in range(ceili(w/1.8)+1):
		var xoff:float=lerpf(-w/2,w/2,float(i)/ceili(w/1.8))
		p.box(c+b*Vector3(xoff,h/2,0),Vector3(0.10,h,0.22),STEEL,angle)
	for y in [0.72,h*0.68,h]:
		p.box(c+Vector3.UP*float(y),Vector3(w,0.095,0.24),STEEL,angle)

static func light_fixture(p,pos:Vector3,span:float) -> void:
	p.box(pos+Vector3.UP*0.08,Vector3(span+0.15,0.16,0.24),STEEL)
	p.shape("lamp",pos,Vector3(span,0.035,0.16),Color("#fff1c8"))
	p.lamp_positions.append(pos-Vector3.UP*0.16)

static func room_light(p,pos:Vector3,radius:float) -> void:
	var lamp:=OmniLight3D.new()
	# The hall's two existing ceiling-light banks are a useful but very yellow
	# fill under the roof. Preserve their authored positions and do not touch global
	# exposure, sun, exterior lights, the shop luminaires or shadow budgets.
	var lifting_hall:=radius>10.
	lamp.light_color=Color("#fff1e0") if lifting_hall else Color("#ffeaca")
	lamp.light_energy=4.15 if lifting_hall else 1.65
	lamp.omni_attenuation=.78 if lifting_hall else .90
	lamp.omni_range=radius
	lamp.shadow_enabled=false
	lamp.position=pos
	p.add_child(lamp)
	if lifting_hall:p.hall_daylight_lamps.append(lamp)

# Six actual clerestories on the north masonry wall. Keep the two original
# collision/camera boxes across the glazed area: a pane is not a movement exit.
# Visual occluders are authored from these *separate* brick boxes (never a
# full invisible plate across the clear sight line).
static func north_hall_wall(p,x:float,w:float,h:float,openings:Array) -> void:
	var z:=-20.0
	var d:=.34
	var low:=3.10
	var high:=4.09 # The existing structural steel lintel starts at 4.11 m.
	var left:=x-w*.5
	var right:=x+w*.5
	p.obstacle(Vector3(x,0,z),Vector2(w,d))
	p.camera_solid(Vector3(x,h*.5,z),Vector3(w,h,d))
	p.shape("brick",Vector3(x,low*.5,z),Vector3(w,low,d),BRICK)
	p.shape("brick",Vector3(x,(high+h)*.5,z),Vector3(w,h-high,d),BRICK)
	var cursor:=left
	for aperture in openings:
		var cx:float=aperture.x
		var span:float=aperture.y
		var a:=cx-span*.5
		var b:=cx+span*.5
		if a>cursor:p.shape("brick",Vector3((a+cursor)*.5,(low+high)*.5,z),Vector3(a-cursor,high-low,d),BRICK)
		var jamb:=.045
		var rail:=.043
		# A recessed, 28 mm clear pane in an integral perimeter frame. Existing
		# transparent material never writes opaque shadows. No extra light.
		p.shape("campus_glass",Vector3(cx,(low+high)*.5,z+.005),Vector3(span-jamb*2.,high-low-rail*2.,.028),GLASS)
		for edge in [a+jamb*.5,b-jamb*.5]:
			p.box(Vector3(edge,(low+high)*.5,z+.009),Vector3(jamb,high-low,.088),STEEL)
		for level in [low+rail*.5,high-rail*.5]:
			p.box(Vector3(cx,level,z+.009),Vector3(span-jamb*2.,rail,.088),STEEL)
		cursor=b
	if right>cursor:p.shape("brick",Vector3((right+cursor)*.5,(low+high)*.5,z),Vector3(right-cursor,high-low,d),BRICK)

static func hall(p) -> void:
	var h:=5.4
	wall(p,-9,-12.5,0.30,15,h,"brick",BRICK)
	wall(p,13,-12.5,0.30,15,h,"brick",BRICK)
	for span in [[-5.3,7.4],[7.3,11.4]]:
		glazing(p,float(span[0]),-5,float(span[1]),4.1,0)
		var openings: Array=[Vector2(-7.3,2.1),Vector2(-4.4,2.1)] if float(span[0])<0. else [Vector2(3.8,2.1),Vector2(6.7,2.1),Vector2(9.6,2.1),Vector2(11.9,1.65)]
		north_hall_wall(p,float(span[0]),float(span[1]),h,openings)
	for z in [-20.0,-5.0]:
		p.box(Vector3(2,4.76,z),Vector3(22.3,1.30,0.32),STEEL)
		p.camera_solid(Vector3(2,4.76,z),Vector3(22.3,1.30,0.32))
	var fixtures:Array[Vector3]=[]
	for z in [-17.2,-11.8,-6.8]:
		p.box(Vector3(2,5.04,z),Vector3(22.0,0.37,0.23),STEEL)
		for x in [-4.7,2.4,9.3]:
			var pos:=Vector3(float(x),4.78,float(z))
			fixtures.append(pos)
			p.lamp_positions.append(pos-Vector3.UP*0.16)
	HallCeilingArt.fixtures(p,fixtures)
	for x in [-4.0,8.0]:
		room_light(p,Vector3(float(x),4,-12.5),12)
	preload("res://environment/clerestory_keys.gd").attach(p)
	roof(p,2,-12.5,22.7,15.7,h+0.14,true)
	plaque(p,"ЗАЛ  /  01",Vector3(0,4.15,-4.78),0,Color("#27574f"),3.65)

static func planted_border(p,c:Vector3,length:float) -> void:
	# Planting separates lingering and circulation. Low plants keep shops and
	# approaching pedestrians visible; planter edges block feet, never the camera.
	p.shape("wood",c+Vector3.UP*0.17,Vector3(length,0.34,1.34),Color("#8d7453"))
	p.box(c+Vector3.UP*0.35,Vector3(length-0.10,0.08,1.18),Color("#574d3a"))
	p.obstacle(c,Vector2(length,1.34))
	for i in range(ceili(length/0.55)):
		var pos:=c+Vector3(-length*0.5+0.29+i*0.55,0.44,0.18*sin(float(i)*2.1))
		p.leaf(pos,Vector3(0.61,0.50,0.80),[Color("#4b6253"),Color("#63806b"),Color("#73825d")][i%3],1)
		for j in range(3):
			var bloom:=pos+Vector3(0.22*sin(i+j),0.27+0.05*j,0.18*cos(i-j))
			p.round_display(bloom,Vector3(0.12,0.19,0.11),[Color("#a98daa"),Color("#ceae6e"),Color("#c4c6a9")][i%3],1)

static func directory(p,pos:Vector3,angle:float) -> void:
	var rot:=Basis(Vector3.UP,angle)
	var paint:=Color("#245044")
	for dx in [-0.86,0.86]:
		var post:=pos+rot*Vector3(dx,1.18,0)
		p.box(post,Vector3(0.11,2.36,0.13),STEEL,angle)
	p.box(pos+Vector3.UP*1.63,Vector3(1.85,1.30,0.12),paint,angle)
	plaque(p,"ДВОР  /  КАМПУС",pos+rot*Vector3(0,1.93,0.1),angle,paint,1.72)
	var small:=Label3D.new()
	small.text="ЗАЛ  •  ПАРК\nМАГАЗИНЫ\nПОЗИНГ ↑ СЕВЕР"
	small.font_size=44
	small.pixel_size=0.0031
	small.modulate=Color("#ece5c5")
	small.outline_size=0
	small.position=pos+rot*Vector3(0,1.46,0.13)
	small.rotation.y=angle
	p.add_child(small)
	p.obstacle(pos,Vector2(1.9,0.24))

static func shop(p,side:float,id:String) -> void:
	var door:Vector3=SHOP_DOORS[id]
	var cz:=door.z
	var front:=door.x
	var back:=front+7*side
	var mid:=front+3.5*side
	var angle:float=-PI*0.5*side
	var tint:=Color("#667949") if id=="grocery" else Color("#385e70")
	p.surface_box(Vector3(mid,0.010,cz),Vector3(7,0.04,8),Color("#acaa9d"))
	wall(p,back,cz,0.24,8,3.5,"brick",BRICK)
	for z in [cz-4.00,cz+4.00]:
		wall(p,mid,float(z),7,0.24,3.5,"brick",BRICK)
	for z in [cz-2.55,cz+2.55]:
		glazing(p,front,float(z),2.9,3.1,angle)
	p.box(Vector3(front,3.26,cz),Vector3(0.27,0.44,8.2),STEEL)
	roof(p,mid,cz,7.55,8.55,3.57)
	p.box(Vector3(front-side*0.47,3.12,cz),Vector3(1.12,0.16,7.8),tint)
	# Distinct shopfronts are recognizable even before the lettering resolves.
	if id=="grocery":
		for i in range(13):
			var sign_color:=Color("#ac543d") if i%2==0 else Color("#ddd0aa")
			var az:=cz-3.60+i*0.6
			p.box(Vector3(front-side*0.97,2.98,az),Vector3(1.65,0.13,0.60),sign_color)
			p.box(Vector3(front-side*1.76,2.86,az),Vector3(0.07,0.22,0.60),sign_color)
		for z in [cz-2.70,cz+2.70]:
			var bin:=Vector3(front-side*0.80,0,float(z))
			p.shape("wood",bin+Vector3.UP*0.42,Vector3(0.87,0.84,1.05),Color("#9c764c"))
			p.obstacle(bin,Vector2(0.87,1.05))
			for j in range(9):
				var fruit:=bin+Vector3((j%3-1)*0.20,0.91,(floori(j/3.0)-1)*0.23)
				p.round_display(fruit,Vector3(0.20,0.18,0.20),Color("#c0a444") if z<cz else Color("#a94332"))
	else:
		p.box(Vector3(front-side*0.59,3.04,cz),Vector3(1.17,0.10,8.0),Color("#297e81"))
		for z in [cz-3.32,cz+3.32]:
			p.box(Vector3(front-side*0.20,1.45,float(z)),Vector3(0.34,2.9,0.33),Color("#366674"))
			p.shape("lamp",Vector3(front-side*0.39,1.65,float(z)),Vector3(0.045,1.91,0.10),Color("#acd2c7"))
	# Corner blade signs face arriving visitors rather than vanishing edge-on.
	plaque(p,"ЕДА" if id=="grocery" else "СПОРТ",Vector3(front-side*0.70,2.55,cz+4.02),0,tint,1.45)
	var cx:=front+4.9*side
	p.shape("retail_oak" if id=="sports" else "wood",Vector3(cx,0.47,cz),Vector3(0.78,0.94,3.1),Color("#aa896c"))
	p.box(Vector3(cx,0.99,cz),Vector3(0.94,0.10,3.26),Color("#474e4b"))
	p.obstacle(Vector3(cx,0,cz),Vector2(0.94,3.26))
	var shelf_x:=front+6.55*side
	if id=="sports":
		preload("res://world/sports_shelf.gd").build(p,shelf_x,cz,side)
	else:
		preload("res://world/grocer_display.gd").shelf(p,shelf_x,cz)
		preload("res://world/grocer_display.gd").checkout(p,cx,cz)
	for z in [cz-1.70,cz+1.70]:
		light_fixture(p,Vector3(mid,3.16,float(z)),1.9)
	room_light(p,Vector3(mid,2.8,cz),6.5)

static func walk(p,a:Vector2,b:Vector2,width:float) -> void:
	p.campus_path(a,b,width)

static func event_checkin(p)->void:
	var c:=EVENT_SPACE.get_center()
	p.surface_box(Vector3(c.x,0.009,c.y),Vector3(EVENT_SPACE.size.x,0.03,EVENT_SPACE.size.y),Color("#afa998"))
	# Service face opens to the west promenade; spectators wait off the walking line.
	var b:=EVENT_BOARD
	p.shape("wood",b+Vector3(0,.49,0),Vector3(.62,.98,1.8),Color("#77715d"))
	p.box(b+Vector3(0,1.0,0),Vector3(.74,.08,1.95),STEEL)
	p.obstacle(b,Vector2(.74,1.95))
	for z in [-.79,.79]:
		p.box(b+Vector3(.22,1.40,z),Vector3(.08,.84,.08),STEEL)
	plaque(p,"ТУРНИРЫ  /  РЕГИСТРАЦИЯ",b+Vector3(.22,1.84,0),-PI*.5,Color("#306354"),2.7)
	for spot in EVENT_WAIT:
		p.box(spot+Vector3(0,.045,0),Vector3(.83,.01,.055),Color("#d6bd8b"))
	for z in [-.55,8.0]:
		p.box(Vector3(17.55,.032,z),Vector3(2.4,.01,.06),Color("#ae8454"))

static func build(p) -> void:
	# The only live geography builder. No preceding neighbourhood or arena.
	hall(p)
	shop(p,-1,"grocery")
	shop(p,1,"sports")
	event_checkin(p)
	var segments: Array=[
		[Vector2(0,36),Vector2(0,12),3.6],
		[Vector2(0,19),Vector2(-8.5,19),2.8],[Vector2(0,19),Vector2(8.5,19),2.8],
		[Vector2(0,27),Vector2(-20,27),2.8],[Vector2(0,27),Vector2(20,27),2.8],
		[Vector2(-20,27),Vector2(-25,22),2.8],[Vector2(20,27),Vector2(25,22),2.8],
		[Vector2(-25,22),Vector2(-25,-20),2.8],[Vector2(25,22),Vector2(25,-18),2.8],
		[Vector2(-25,-20),Vector2(-20,-24),2.8],[Vector2(25,-18),Vector2(19,-24),2.8],
		[Vector2(-20,-24),Vector2(19,-24),2.8],[Vector2(0,-24),Vector2(0,-20),3.0]]
	for side in [-1,1]:
		var x:float=-20.4 if side<0 else 14.4
		segments.append_array([[Vector2(0,14),Vector2(x,13.8),2.2],[Vector2(x,13.8),Vector2(x,-3.8),2.5],[Vector2(x,-3.8),Vector2(0,-4),2.5]])
	segments.append([Vector2(0,-3.8),Vector2(0,-5.35),3.0])
	for seg in segments:
		walk(p,seg[0],seg[1],seg[2])
	# Community entrance with an actual six-metre aperture; world boundary stays unchanged.
	p.fence_run(Vector3(0,0,-32.6),77.2,0)
	for side in [-1.0,1.0]:
		p.fence_run(Vector3(float(side)*38.6,0,2),69.2,PI*0.5)
		p.fence_run(Vector3(float(side)*20.8,0,36.6),35.6,0)
		p.shape("brick",Vector3(float(side)*3.15,1.05,35.72),Vector3(0.61,2.10,0.61),BRICK)
		p.obstacle(Vector3(float(side)*3.15,0,35.72),Vector2(0.61,0.61))
	plaque(p,"ДВОР",Vector3(-5.4,1.43,35.72),PI,STEEL,2.65)
	for side in [-1.0,1.0]:
		for z in range(-27,35,9):
			for x in [30.5,34.4]:
				var pos:=Vector3(float(side)*x+0.6*sin(z*0.7),0,z+0.6*sin(x))
				p.tree(pos,4.1+fposmod(x+z,2.1))
				p.obstacle(pos,Vector2(0.36,0.36))
		for z in [-19.0,4.0,20.0,31.0]:
			p.lamp(Vector3(float(side)*22.5,0,float(z)))
		for z in [13.0,23.5,32.0]:
			p.lamp(Vector3(float(side)*3.5,0,float(z)))
	# Covered hall, service counters, seated pockets, planting beds: all have usable geometry.
	for x in [-20.8,20.8]:
		for z in [6.5,16.0,32.5]:
			p.tree(Vector3(float(x),0,float(z)),4.8)
			p.obstacle(Vector3(float(x),0,float(z)),Vector2(0.42,0.42))
	for i in range(16):
		p.box(Vector3(-18+i*2,0.034,11.86),Vector3(1.78,0.016,0.08),Color("#edd5a2"))
	# Layers of planting frame the park instead of leaving a fenced empty plane.
	for side in [-1,1]:
		var k:=float(side)
		for pocket in [Vector2(18.2,9.0),Vector2(18.2,22.4),Vector2(13.2,29.5)]:
			planted_border(p,Vector3((-22.8 if k<0 and pocket.y==9 else pocket.x*k),0,pocket.y),3.2 if pocket.y==9 else 4.8)
		for pnt in [Vector2(5.9,23.6),Vector2(8.0,32),Vector2(20.2,19.5),Vector2(13.6,-25.5),Vector2(29,32),Vector2(22.8,-7.2)]:
			var tree_pos:=Vector3(pnt.x*k,0,pnt.y)
			p.tree(tree_pos,4.4+fposmod(pnt.x,2.2))
			p.obstacle(tree_pos,Vector2(0.46,0.46))
	for x in [-6.0,6.0]:
		planted_border(p,Vector3(float(x),0,14.4),2.6)
	directory(p,Vector3(-4.3,0,31),0)
	directory(p,Vector3(4.0,0,15.0),0)
	# Outside the single, bounded campus: a tree belt (not enterable buildings).
	for i in range(19):
		for z in [-39.0,44.0]:
			p.tree(Vector3(-48+i*5.2,0,float(z)+sin(i*2.7)*1.5),6.5+fposmod(i*1.7,3.5),2)
	for i in range(13):
		for x in [-45.0,45.0]:
			p.tree(Vector3(float(x)+sin(i),0,-29+i*5.2),6.4+fposmod(i*1.3,3.6),2)
	for seat_center in SEAT_CENTERS:
		p.bench(seat_center)
	preload("res://campus_dressing.gd").build(p)
