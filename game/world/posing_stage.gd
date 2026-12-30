extends RefCounted
## Ground-level public posing platform. Five reserved stage marks, audience in front.
const CENTER=Vector3(-10.0,0,-28.3)
const ENTRY=CENTER
const SPOTS=[Vector3(-13.8,0,-28.3),Vector3(-11.9,0,-28.3),Vector3(-8.1,0,-28.3),Vector3(-6.2,0,-28.3)]
const AUDIENCE=[Vector3(-12.4,0,-25.1),Vector3(-10,0,-25.1),Vector3(-7.6,0,-25.1)]
const SPACE=Rect2(-15.0,-29.65,10,2.7)
const YAW=PI

static func near(point:Vector3)->bool:
	return absf(point.y)<0.3 and Vector2(point.x-ENTRY.x,point.z-ENTRY.z).length()<=0.65

static func build(park)->void:
	# Level platform: real park floor stays at y=0, no surprise elevated collider.
	var slate:=Color("#343c40")
	var rim:=Color("#ab926c")
	park.surface_box(CENTER-Vector3(0,0.011,0),Vector3(10,0.028,2.7),slate)
	for x in [-4.92,4.92]:park.box(CENTER+Vector3(x,0.009,0),Vector3(0.04,0.012,2.65),rim)
	for z in [-1.33,1.33]:park.box(CENTER+Vector3(0,0.009,z),Vector3(9.9,0.012,0.04),rim)
	for spot in SPOTS+[CENTER]:
		park.box(spot+Vector3(0,0.010,0.46),Vector3(0.95,0.008,0.045),rim)
		for x in [-0.46,0.46]:park.box(spot+Vector3(x,0.010,0.28),Vector3(0.035,0.008,0.38),rim)
	for spot in AUDIENCE:
		park.box(spot+Vector3(0,0.007,0.25),Vector3(0.85,0.006,0.04),Color("#8d907d"))
	var banner:=CENTER+Vector3(0,2.58,-1.47)
	for x in [-4.85,4.85]:
		var post:=CENTER+Vector3(x,1.4,-1.47)
		park.box(post,Vector3(0.10,2.80,0.10),slate)
		park.obstacle(Vector3(post.x,0,post.z),Vector2(0.16,0.16))
		park.camera_solid(post,Vector3(.1,2.8,.1))
	park.box(banner,Vector3(9.8,0.54,.12),Color("#27373a"))
	var sign:=Label3D.new()
	sign.text="ПОЗИНГ  /  СЦЕНА"
	sign.font_size=96
	sign.pixel_size=0.005
	sign.outline_size=3
	sign.modulate=Color("#ffe6b7")
	sign.position=banner+Vector3(0,0,0.08)
	park.add_child(sign)
	var note:=Label3D.new()
	note.text="СВОБОДНЫЙ ПОКАЗ   •   5 АТЛЕТОВ"
	note.font_size=50;note.pixel_size=0.004;note.outline_size=3
	note.modulate=Color("#ede8d3")
	note.position=banner+Vector3(0,-0.20,0.09)
	park.add_child(note)
