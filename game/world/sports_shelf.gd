extends RefCounted
## Existing sports counter, shelf positions and real catalogue categories. No new
## purchases, prices, navigable obstructions or brand art; all the goods are visual.
static func build(p,x:float,z:float,side:float)->void:
	var back:=x+.256*side
	p.shape("retail_back",Vector3(back,1.16,z),Vector3(.038,1.93,5.68),Color.WHITE)
	for at in [-2.84,-.92,.92,2.84]:
		var point:=Vector3(back-.037*side,1.16,z+float(at))
		p.box(point,Vector3(.048,2.0,.047),Color("#343935"))
	for row in 3:
		var y:float=[.42,1.0,1.58][row]
		p.shape("retail_oak",Vector3(x,y,z),Vector3(.57,.062,5.65),Color.WHITE)
		p.box(Vector3(x-.284*side,y+.005,z),Vector3(.018,.035,5.66),Color("#423f35"))
		# Steel brackets visibly support the board rather than floating loose.
		for at in [-2.76,-.92,.92,2.76]:
			p.box(Vector3(x,y-.062,z+float(at)),Vector3(.48,.044,.032),Color("#414a47"))
		for slot in 8:
			var lane:=z-2.37+.675*slot
			var shoes:bool=(row==0 and slot<6) or (row==2 and slot>=3)
			var theta:float=deg_to_rad(float((slot*7+row*2)%9)-4.0)
			if shoes:
				var dims:=Vector3(.315,.142,.371)
				var h0:float=y+.031+dims.y*.5
				p.shape("retail_carton",Vector3(x-.047*side,h0,lane),dims,Color.WHITE,theta)
				if (slot+row)%3!=0:
					p.shape("retail_carton",Vector3(x-.044*side,h0+dims.y,lane+.007),dims,Color.WHITE,theta*.6)
			else:
				var dims:=Vector3(.216,.294,.216)
				var h0:float=y+.031+dims.y*.5
				for pair in [-1,1]:
					var dz:float=pair*.133
					p.shape("retail_tub",Vector3(x-.132*side,h0,lane+dz),dims,Color.WHITE,theta+.055*pair)
					# Back stock uses the actual shelf depth. A few front-only facings
					# leave space to see the back panel and read the row.
					if (slot+row)%3!=1:
						p.shape("retail_tub",Vector3(x+.105*side,h0,lane+dz+.005),dims,Color.WHITE,theta-.12*pair)
	# Galvanized overhead track and two short physical display heads.
	p.box(Vector3(x-1.10*side,3.10,z),Vector3(.057,.045,4.76),Color("#39413e"))
	for at in [-1.52,1.52]:
		var eye:=Vector3(x-1.10*side,2.95,z+float(at))
		p.box(eye+Vector3.UP*.074,Vector3(.112,.13,.14),Color("#373d37"))
		p.shape("lamp",eye+Vector3.UP*.006,Vector3(.087,.009,.108),Color("#f3ddb8"))
		var spot:=SpotLight3D.new();spot.name="RetailShelfKey";spot.position=eye
		spot.basis=Basis.looking_at((Vector3(x,1.30,z+float(at))-eye).normalized(),Vector3.UP)
		spot.light_color=Color("#ffe6c3");spot.light_energy=1.38;spot.spot_angle=40.;spot.spot_angle_attenuation=1.3;spot.spot_range=3.45;spot.spot_attenuation=1.10
		spot.shadow_enabled=false;p.add_child(spot);p.retail_spots.append(spot)
