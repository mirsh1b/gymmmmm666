extends RefCounted
const Nutrition=preload("res://sport_nutrition.gd")
const Wallet=preload("res://economy.gd")
const TYPES=["water","stew","snack","meal"]
const SIZE=[Vector3(.104,.288,.104),Vector3(.105,.118,.105),Vector3(.068,.186,.121),Vector3(.164,.084,.229)]
static func pack(p,id:int,center:Vector3,angle:float=0.)->void:
	p.shape("grocer_"+TYPES[id],center,SIZE[id],Color.WHITE,angle+(PI*.5 if id<2 else 0.))
static func shelf(p,x:float,z:float)->void:
	var mid:=z+.77;var length:=4.57
	p.shape("grocer_back",Vector3(x-.246,1.13,mid),Vector3(.05,1.92,length),Color.WHITE)
	for zz in [-2.26,0.,2.26]:p.box(Vector3(x-.208,1.12,mid+zz),Vector3(.043,1.98,.044),Color("#35403b"))
	for row in 3:
		var y:float=[.42,1.00,1.58][row]
		p.shape("grocer_board",Vector3(x,y,mid),Vector3(.56,.064,length),Color.WHITE)
		p.box(Vector3(x+.278,y+.002,mid),Vector3(.020,.041,length),Color("#604d37"))
		for at in [-2.18,0.,2.18]:p.box(Vector3(x,y-.05,mid+at),Vector3(.47,.043,.039),Color("#454d48"))
		for slot in 7:
			var lane:float=mid-1.91+.635*slot
			var id:int=[0,1,1,2,2,3,3][slot] # One vertical bay per real shelf-edge ticket.
			var size:Vector3=SIZE[id]
			for pair in [-1,1]:
				var dz:float=pair*(.135 if id==3 else .101);var yaw:float=deg_to_rad((slot*5+row)%9-4)
				var c:=Vector3(x+.112,y+.032+size.y*.5,lane+dz)
				pack(p,id,c,yaw)
				if (slot+row)%3!=0:pack(p,id,c+Vector3(-.210,0,.006),-yaw)
				if id in [1,3] and (slot+row+pair)%3==0:pack(p,id,c+Vector3(0,size.y,.003),yaw)
	# Real categories from the shop, no new price table and no extra purchases.
	var data:=[[0,"ВОДА",Wallet.DRINK_PRICE],[1,Nutrition.ITEMS.stew.name,0],[2,Nutrition.ITEMS.snack.name,Nutrition.ITEMS.snack.price],[3,Nutrition.ITEMS.meal.name,Nutrition.ITEMS.meal.price]]
	for r in data:
		var zz:float=mid-1.91+.635*float([0.,1.5,3.5,5.5][int(r[0])])
		var text:String=String(r[1]).to_upper()+"   ·   "+("%d ₽"%int(r[2]) if r[2]>0 else "1 НА КАРЬЕРУ")
		p.box(Vector3(x+.294,1.025,zz),Vector3(.012,.111,.83),Color("#453e32"))
		var label:=Label3D.new();label.name="ShelfTicket%d"%int(r[0]);label.text=text;label.font_size=42;label.pixel_size=.00115
		label.modulate=Color("#f3e5c4");label.outline_size=0;label.rotation.y=PI*.5;label.position=Vector3(x+.304,1.025,zz);label.visibility_range_end=9.;p.add_child(label)
static func fridge(p,far:float,z:float)->void:
	# The old refrigerator was an opaque solid block. Build its carcass around
	# a real cavity and retain its exact footprint. The new shelves stop clear.
	var tone:=Color("#78857d")
	p.box(Vector3(far-.395,1.,z),Vector3(.07,2.,1.57),tone)
	for dz in [-.754,.754]:p.box(Vector3(far,1.,z+dz),Vector3(.86,2.,.062),tone)
	for y in [.08,1.91]:p.box(Vector3(far,y,z),Vector3(.86,.15,1.57),tone)
	for row in 4:
		var top:float=.235+.405*row
		p.box(Vector3(far+.01,top,z),Vector3(.62,.026,1.38),Color("#656d65"))
		for i in 6:
			var c:=Vector3(far+.136,top+.013+SIZE[0].y*.5,z-.53+.21*i)
			pack(p,0,c,-.045*i)
	p.shape("grocer_glass",Vector3(far+.425,1.055,z),Vector3(.012,1.75,1.44),Color.WHITE,0,2)
	for zz in [-.69,0.,.69]:p.box(Vector3(far+.445,1.055,z+zz),Vector3(.046,1.75,.030),Color("#495950"))
	p.box(Vector3(far+.48,.99,z+.09),Vector3(.064,.35,.038),Color("#4f5c55"))
	p.shape("lamp",Vector3(far+.31,1.812,z),Vector3(.035,.022,1.28),Color("#e7f2e7"))
static func checkout(p,x:float,z:float)->void:
	var center:=Vector3(x,1.04,z+.74)
	p.box(center+Vector3(0,.034,0),Vector3(.27,.068,.36),Color("#343935"))
	p.box(center+Vector3(-.035,.16,0),Vector3(.038,.19,.078),Color("#3f4843"))
	p.box(center+Vector3(-.05,.267,0),Vector3(.045,.191,.30),Color("#29302d"))
	p.box(center+Vector3(-.022,.27,0),Vector3(.011,.146,.254),Color("#47736d"))
	var screen:=Label3D.new();screen.name="GrocerTill";screen.text="ЛАВКА  /  03";screen.font_size=42;screen.pixel_size=.0005;screen.outline_size=0;screen.rotation.y=PI*.5;screen.position=center+Vector3(-.014,.269,0);p.add_child(screen)
