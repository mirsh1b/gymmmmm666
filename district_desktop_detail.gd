extends RefCounted
# Optional high-quality scenery. All additions are inside existing solid
# footprints, flat on the ground, or above head level. No navigation changes.
const IRON=Color("#44494b")
const CONCRETE=Color("#9c968a")
const WHITE=Color("#ded5bb")
const BRASS=Color("#b28d54")
const BLUE=Color("#3a5b74")
const RED=Color("#884d3a")

static func box(p,pos: Vector3,size: Vector3,color: Color,angle: float=0.0) -> void:
	p.box(pos,size,color,angle,3)

static func beam(p,a: Vector3,b: Vector3,width: float,color: Color) -> void:
	p.branch(a,b,width,color,3)

static func line(p,a: Vector3,b: Vector3,width: float,color: Color) -> void:
	var delta:=b-a
	box(p,(a+b)*0.5,Vector3(width,0.008,delta.length()),color,atan2(delta.x,delta.z))

static func frame(p,x: float,z: float,y: float,w: float,h: float,color: Color) -> void:
	for dx in [-w*0.5,w*0.5]:
		box(p,Vector3(x+dx,y,z),Vector3(0.055,h,0.045),color)
	for dy in [-h*0.5,h*0.5]:
		box(p,Vector3(x,y+dy,z),Vector3(w,0.055,0.045),color)

static func build(p) -> void:
	# Brick courses and metal reinforcement on the existing boxing hall walls.
	for x in [13.27,32.73]:
		for z in range(19,34):
			for row in range(8):
				box(p,Vector3(x,0.18+row*0.28,float(z)+0.4*float(row%2)),Vector3(0.018,0.018,0.95),Color("#704d43"))
		for z in [19.0,23.5,28.0,33.0]:
			box(p,Vector3(x,1.30,z),Vector3(0.18,2.50,0.18),IRON)
	for z in [19.5,26.0,32.5]:
		beam(p,Vector3(13.0,3.8,z),Vector3(23,5.1,z),0.14,IRON)
		beam(p,Vector3(23,5.1,z),Vector3(33.0,3.8,z),0.14,IRON)
		beam(p,Vector3(13,3.8,z),Vector3(33,3.8,z),0.10,IRON)
	# Gym roof trusses are open for the orbit camera, not an invisible ceiling.
	for z in [-14.9,-11.2,-7.3]:
		beam(p,Vector3(-6.4,3.05,z),Vector3(0,4.2,z),0.13,IRON)
		beam(p,Vector3(0,4.2,z),Vector3(6.4,3.05,z),0.13,IRON)
		beam(p,Vector3(-6.4,3.05,z),Vector3(6.4,3.05,z),0.09,IRON)
	for x in [-5.65,5.65]:
		for z in [-14.7,-10.0,-7.5]:
			box(p,Vector3(x,1.2,z),Vector3(0.08,2.25,0.14),IRON)
	for x in [-5.65,5.65]:
		for z in [-12.7,-9.6]:
			box(p,Vector3(x,1.65,z),Vector3(0.035,0.9,1.55),Color("#889aa1"))
	# Gym rubber tile seams and boxing footwork/ring markings.
	for x in range(-5,6):
		line(p,Vector3(float(x),0.028,-15.0),Vector3(float(x),0.028,-11.0),0.016,IRON)
	for z in range(-15,-10):
		line(p,Vector3(-5.8,0.028,float(z)),Vector3(5.8,0.028,float(z)),0.016,IRON)
	for center in [Vector3(23,0.044,25),Vector3(0,0.044,44.5),Vector3(0,0.044,51.5)]:
		for side in [-1,1]:
			var x:=float(side)*2.65
			line(p,center+Vector3(x,0,-2.65),center+Vector3(x,0,2.65),0.045,WHITE)
			line(p,center+Vector3(-2.65,0,x),center+Vector3(2.65,0,x),0.045,WHITE)
			box(p,center+Vector3(x,0.005,x),Vector3(0.40,0.01,0.40),RED if side<0 else BLUE)
		for j in range(24):
			var a:=TAU*float(j)/24.0
			var b:=TAU*float(j+1)/24.0
			line(p,center+Vector3(cos(a),0,sin(a))*0.85,center+Vector3(cos(b),0,sin(b))*0.85,0.035,WHITE)
	# Real flower beds: details remain inside the existing planter collision.
	for z in [21.0,31.0]:
		for x in [-26.0,-18.0]:
			box(p,Vector3(x,0.41,z),Vector3(2.28,0.025,1.27),Color("#594739"))
			for j in range(12):
				var fx: float=x-0.98+float(j%6)*0.38
				var fz: float=z-0.37+floorf(float(j)/6.0)*0.72
				var h:=0.18+float(j%3)*0.055
				beam(p,Vector3(fx,0.42,fz),Vector3(fx,0.42+h,fz),0.025,Color("#57784d"))
				p.leaf(Vector3(fx,0.42+h,fz),Vector3(0.16,0.09,0.16),[Color("#d5a74f"),Color("#c88191"),Color("#d8d0b1")][j%3],3)
	# Plazas paved with individual joints and district compass patterns.
	for x in range(-8,9):
		line(p,Vector3(float(x),0.026,18.5),Vector3(float(x),0.026,35.8),0.012,CONCRETE.darkened(0.30))
	for z in range(19,36):
		line(p,Vector3(-8.8,0.026,float(z)),Vector3(8.8,0.026,float(z)),0.012,CONCRETE.darkened(0.30))
	for j in range(48):
		var a:=TAU*float(j)/48.0
		var b:=TAU*float(j+1)/48.0
		line(p,Vector3(cos(a)*2.2,0.035,27+sin(a)*2.2),Vector3(cos(b)*2.2,0.035,27+sin(b)*2.2),0.075,BRASS)
	# Warehouse shutter detail and faction-specific trim.
	for x in [-22.0,22.0]:
		var color:=RED if x<0 else BLUE
		for dx in [-8.0,0.0,8.0]:
			frame(p,x+dx,54.55,1.35,3.6,2.55,IRON)
			box(p,Vector3(x+dx,2.85,54.53),Vector3(3.65,0.23,0.10),color)
			for j in range(12):
				box(p,Vector3(x+dx,0.20+0.20*j,54.53),Vector3(3.4,0.025,0.045),CONCRETE.darkened(0.25))
		for dx in [-7.0,7.0]:
			for j in range(5):
				box(p,Vector3(x+dx,0.17+float(j)*0.20,49.83),Vector3(2.05,0.035,0.04),IRON)
	# Road markings, drains, curb edges: entirely flush with the ground.
	for z in [-19.0,38.2,57.5]:
		for x in range(-32,33,4):
			for edge in [-1.62,1.62]:
				box(p,Vector3(float(x),0.035,z+edge),Vector3(3.8,0.012,0.08),CONCRETE)
		for x in [-22.0,0.0,23.0]:
			for stripe in range(7):
				box(p,Vector3(x-1.4+0.46*stripe,0.036,z),Vector3(0.23,0.009,2.8),WHITE)
	for x in [-35.5,35.5]:
		for z in range(-26,57,9):
			box(p,Vector3(x+1.4,0.036,float(z)),Vector3(0.38,0.012,0.55),IRON)
			for j in range(5):
				box(p,Vector3(x+1.4,0.044,float(z)-0.20+0.10*j),Vector3(0.33,0.007,0.023),CONCRETE.darkened(0.5))
