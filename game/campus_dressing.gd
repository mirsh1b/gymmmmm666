extends RefCounted
# In-world scenery only. Uses the campus MultiMesh batches; moving athletes,
# occupied equipment, weather, event clocks, shop stock and prices stay authoritative.
const INK:=Color("#2d4240")
const ZINC:=Color("#9da8a2")
const CREAM:=Color("#ede3c3")
const WOOD:=Color("#a77c51")
const GREEN:=Color("#2c634d")
const OCHRE:=Color("#c39254")
const BLUE:=Color("#31586c")
const LIGHT:=Color("#f8dda0")

static func print_on(p,value:String,pos:Vector3,angle:float,size:float,tone:Color=CREAM)->void:
	var label:=Label3D.new()
	label.name="CampusLettering_"+str(p.get_child_count());label.text=value
	label.font_size=56;label.pixel_size=size/56.0;label.outline_size=0
	label.modulate=tone;label.position=pos;label.rotation.y=angle
	# Stop drawing small signage once a viewer can't read it, regardless of preset.
	label.visibility_range_end=39.0
	p.add_child(label)

static func slab(p,kind:String,loc:Vector3,size:Vector3,color:Color,rot:=0.0,layer:=0)->void:
	p.shape(kind,loc,size,color,rot,layer)

static func store(p,side:float)->void:
	var mid:=12.0*side
	var base:=Vector3(mid,0,23.18)
	var tint:=GREEN if side<0 else BLUE
	var trim:=OCHRE if side<0 else Color("#81bab7")
	# The broad southern side reads from the gate; doors and service face the central walk.
	p.box(base+Vector3(0,2.52,0),Vector3(6.7,1.08,.12),tint)
	p.box(base+Vector3(0,1.95,.07),Vector3(6.74,.07,.17),trim)
	p.box(base+Vector3(0,3.10,.07),Vector3(6.74,.10,.26),trim)
	print_on(p,"ЛАВКА" if side<0 else "АТЛЕТ",base+Vector3(0,2.68,.084),0,.45)
	print_on(p,"ПРОДУКТЫ   /   03" if side<0 else "СПОРТТОВАРЫ   /   04",base+Vector3(0,2.23,.084),0,.16)
	# Wall-height trim, vent and rain-leader silhouettes; no prop in the aperture.
	for xx in [-3.05,3.05]:
		p.box(base+Vector3(xx,1.00,0),Vector3(.09,1.86,.13),trim,0,1)
	# High front band faces the lane rather than the blind side wall. Projecting
	# blade signs are perpendicular and can be found before players reach the counter.
	var front_x:float=8.5*side
	var outside_x:float=front_x-side*(1.92 if side<0 else 1.34)
	p.box(Vector3(outside_x,2.73,19),Vector3(.12,.48,7.65),tint)
	print_on(p,"ЛАВКА  •  ПРОДУКТЫ" if side<0 else "АТЛЕТ  •  СПОРТТОВАРЫ",Vector3(outside_x-.095*side,2.73,19),-side*PI*.5,.34)
	var blade:=Vector3(front_x-side*1.07,2.02,22.58)
	p.box(blade,Vector3(1.40,.73,.11),trim)
	print_on(p,"03" if side<0 else "04",blade+Vector3(0,0,.065),0,.41,INK)
	var back:=15.65*side
	p.column(Vector3(back,1.63,22.69),Vector3(.11,3.26,.11),ZINC)
	# Goods are behind each real counter. Cool case vs. two contrasting gear displays.
	var far:=14.8*side
	if side<0:
		# Slat edges, front cleats and produce cards break up the two open crates.
		for zz in [16.30,21.70]:
			var edge:=front_x-side*1.26
			for yy in [.20,.45,.69]:
				p.shape("wood",Vector3(edge,yy,zz),Vector3(.06,.05,1.03),Color("#684e35"),0,1)
			for dz in [-.43,.43]:
				p.shape("wood",Vector3(edge-.04*side,.44,zz+dz),Vector3(.055,.75,.064),WOOD,0,1)
			p.box(Vector3(edge-.07*side,.66,zz),Vector3(.045,.15,.39),CREAM,0,1)
		p.box(Vector3(far,1.00,16.10),Vector3(.86,2.0,1.57),Color("#d0d5c7"))
		p.shape("glass",Vector3(far-.446*side,1.1,16.10),Vector3(.045,1.48,1.31),Color("#809e93"))
		for z in [15.8,16.4]:
			p.box(Vector3(far-.49*side,1.08,z),Vector3(.07,.31,.05),ZINC,0,1)
		for y in [.67,1.15,1.55]:
			p.box(Vector3(far-.475*side,y,16.1),Vector3(.045,.03,1.29),CREAM,0,1)
	else:
		var wall:=Vector3(mid,0,15.19)
		p.shape("wood",wall+Vector3(0,1.53,0),Vector3(4.09,1.85,.13),Color("#ad9473"))
		for i in range(3):
			var x:=float(i-1)*1.12
			p.box(wall+Vector3(x,1.48,.13),Vector3(.48,.58,.21),[Color("#bd664d"),BLUE,Color("#676e46")][i])
			p.box(wall+Vector3(x,1.49,.25),Vector3(.38,.095,.035),CREAM)
			p.box(wall+Vector3(x,1.79,.11),Vector3(.16,.045,.18),INK,0,1)
	# Edge lighting uses the same pooled night-light budget as existing lamps.
	p.shape("lamp",base+Vector3(0,3.045,.16),Vector3(5.8,.031,.12),LIGHT)
	p.lamp_positions.append(base+Vector3(0,2.7,.45))

static func hall(p)->void:
	# Two bays of lockers against the solid west wall, with vents, handles and toe plinth.
	# A deep cornice and timber portal distinguish the main hall from the shops.
	p.box(Vector3(2,4.90,-4.75),Vector3(22.40,.81,.27),GREEN)
	p.box(Vector3(2,4.43,-4.60),Vector3(22.46,.11,.41),OCHRE)
	print_on(p,"Д В О Р   /   А Т Л Е Т И К А",Vector3(3.00,4.95,-4.59),0,.55)
	for xx in [-2.15,2.15]:
		for dx in [-.14,.14]:
			p.shape("wood",Vector3(xx+dx,2.01,-4.69),Vector3(.15,4.02,.37),WOOD)
	p.box(Vector3(0,4.15,-4.39),Vector3(4.65,.18,1.35),INK)
	p.shape("lamp",Vector3(0,4.05,-4.00),Vector3(3.95,.04,.16),LIGHT)
	var x:=-8.51
	for z in [-17.2,-16.55,-15.90,-15.25,-14.60]:
		slab(p,"box",Vector3(x,1.03,z),Vector3(.55,1.99,.64),GREEN)
		p.box(Vector3(x+.287,1.06,z),Vector3(.035,1.79,.57),Color("#557362"))
		p.box(Vector3(x+.318,1.05,z+.19),Vector3(.055,.16,.035),ZINC,0,1)
		for v in range(3):p.box(Vector3(x+.311,1.67+.055*v,z),Vector3(.027,.018,.29),INK,0,1)
	p.obstacle(Vector3(x,0,-15.9),Vector2(.58,3.28))
	# North wall centre is a doorway: leave both the eye line and its full movement width open.
	for patch in [[-5.45,5.75],[7.35,8.85]]:
		var xx:float=patch[0];var span:float=patch[1]
		p.box(Vector3(xx,1.12,-19.77),Vector3(span,1.94,.09),Color("#68857b"))
		p.box(Vector3(xx,2.10,-19.70),Vector3(span,.07,.08),OCHRE)
		for yy in [.34,.75]:
			p.box(Vector3(xx,yy,-19.68),Vector3(span,.095,.12),WOOD,0,1)
	p.box(Vector3(6.8,2.84,-19.75),Vector3(7,.94,.13),INK)
	print_on(p,"СИЛОВОЙ ЗАЛ",Vector3(6.8,2.85,-19.66),0,.44)
	# Slim wall-mounted training chart: simple symbols remain legible across the hall.
	p.box(Vector3(-8.76,2.21,-10.65),Vector3(.12,1.54,3.15),INK)
	print_on(p,"01  /  ЖИМ\n02  /  НОГИ",Vector3(-8.67,2.21,-10.65),PI*.5,.26)
	# Rubber skirting, structural steel columns and warmth at eye level.
	for w in [-8.78,12.78]:
		p.box(Vector3(w,.20,-12.5),Vector3(.09,.30,14.55),INK)
		for z in [-18.6,-14.1,-9.6,-6.0]:
			p.box(Vector3(w,2.70,z),Vector3(.16,5.15,.20),Color("#53645f"))
	# Exposed ventilation follows the room, not the lifting lanes.
	p.box(Vector3(-7.24,4.10,-12.35),Vector3(.52,.38,12.6),ZINC)
	for z in [-17.9,-15.15,-12.4,-9.65,-6.9]:
		p.box(Vector3(-7.24,4.10,z),Vector3(.56,.41,.075),INK,0,1)
		p.box(Vector3(-7.24,4.65,z),Vector3(.045,.70,.05),INK,0,1)
	# Club identity on the back wall; the actual event timer lives at the registration desk.
	p.box(Vector3(-4.9,2.88,-19.75),Vector3(3.55,.72,.12),INK)
	print_on(p,"КЛУБ  /  01",Vector3(-4.9,2.90,-19.66),0,.30)
	# Warm acoustic baffles give the roof a readable rhythm without hanging
	# below the unobstructed head and barbell envelope in the usable lanes.
	for xx in [-3.6,.6,4.8,9.0]:
		for zz in [-17.2,-11.8,-6.8]:
			p.shape("wood",Vector3(xx,4.88,zz+.40),Vector3(2.23,.14,.42),WOOD,0,1)
	# Mark rubber free space, never instantiate spare interactive bars or benches.
	for xx in [-5.28,-2.14,7.85,10.96]:
		p.box(Vector3(xx,.036,-12.3),Vector3(.046,.014,10.3),Color("#8f9278"),0,1)

static func wheel(p,c:Vector3)->void:
	# Tiny instanced rods instead of a torus asset or one node per spoke.
	for i in 10:
		var a:=float(i)*TAU/10.;var b:=float(i+1)*TAU/10.
		p.branch(c+Vector3(0,sin(a)*.33,cos(a)*.33),c+Vector3(0,sin(b)*.33,cos(b)*.33),.044,INK)
		if i%2==0:p.branch(c,c+Vector3(0,sin(a)*.32,cos(a)*.32),.012,ZINC,1)

static func bicycle(p,at:Vector3,tone:Color)->void:
	var back:=at+Vector3(0,.35,-.52);var front:=at+Vector3(0,.35,.55)
	var crank:=at+Vector3(0,.32,-.02);var saddle:=at+Vector3(0,.79,-.23);var bar:=at+Vector3(0,.82,.39)
	wheel(p,back);wheel(p,front)
	for ends in [[back,crank],[back,saddle],[crank,saddle],[saddle,bar],[crank,bar],[front,bar]]:
		p.branch(ends[0],ends[1],.047,tone)
	p.branch(bar,bar+Vector3(0,.14,-.045),.04,ZINC)
	p.box(bar+Vector3(0,.15,-.045),Vector3(.46,.045,.07),INK)
	p.box(saddle+Vector3(0,.035,0),Vector3(.15,.06,.27),INK)

static func arrivals(p)->void:
	var cv:=Vector3(-7.40,0,30.30)
	p.shape("ground",cv+Vector3(0,.011,0),Vector3(3.2,.03,2.50),Color("#ada894"),0,2)
	for dx in [-.84,-.10,.64]:
		var f:=cv+Vector3(dx,0,-.57)
		p.branch(f+Vector3(0,.03,0),f+Vector3(0,.69,0),.044,ZINC)
		p.branch(f+Vector3(0,.69,0),f+Vector3(0,.69,.76),.044,ZINC)
		p.branch(f+Vector3(0,.69,.76),f+Vector3(0,.03,.76),.044,ZINC)
	bicycle(p,cv+Vector3(-.69,0,.03),Color("#965b42"))
	bicycle(p,cv+Vector3(.06,0,-.10),Color("#537b7e"))
	p.obstacle(cv,Vector2(2.55,1.72))
	# Compact municipal bins, located alongside planted beds rather than the path.
	for pair in [[Vector3(-15.9,0,24.0),GREEN],[Vector3(-16.55,0,24),Color("#4a6772")],[Vector3(21.3,0,-1.7),INK]]:
		var q:Vector3=pair[0];var tone:Color=pair[1]
		p.shape("polymer",q+Vector3(0,.46,0),Vector3(.52,.84,.50),tone)
		p.box(q+Vector3(0,.89,0),Vector3(.56,.075,.54),ZINC)
		p.box(q+Vector3(0,.72,.253),Vector3(.33,.10,.025),INK)
		p.obstacle(q,Vector2(.54,.54))

static func courts(p)->void:
	# Painted corner marks distinguish the outdoor stations from through circulation.
	for center in [Vector3(-15.8,0,3.5),Vector3(-9,0,6.6),Vector3(7.6,0,6.6)]:
		for sig in [-1,1]:
			for dir in [-1,1]:
				var c:Vector3=center+Vector3(float(sig)*1.93,.041,float(dir)*1.70)
				p.box(c-Vector3(sig*.21,0,0),Vector3(.47,.008,.055),CREAM,0,1)
				p.box(c-Vector3(0,0,dir*.15),Vector3(.055,.008,.34),CREAM,0,1)
	# Informational result wall, never a fake live scoreboard.
	var b:=Vector3(19.72,0,3.75)
	for z in [-1.52,1.52]:
		p.box(b+Vector3(0,1.07,z),Vector3(.11,2.14,.11),INK)
	p.box(b+Vector3(0,1.64,0),Vector3(.13,1.14,3.29),BLUE)
	print_on(p,"СТАРТОВАЯ ЗОНА",b+Vector3(-.08,1.81,0),-PI*.5,.235)
	print_on(p,"I       /       II       /       III",b+Vector3(-.08,1.40,0),-PI*.5,.17)
	p.obstacle(b,Vector2(.16,3.30))
	# The route joins at the main park entry. Existing materials/weather pool handles the lights.
	for q in [Vector3(-3.4,0,20.5),Vector3(3.4,0,20.5)]:
		p.box(q+Vector3(0,.33,0),Vector3(.13,.66,.13),INK)
		p.shape("lamp",q+Vector3(0,.66,0),Vector3(.16,.085,.16),LIGHT)
		p.obstacle(q,Vector2(.16,.16))

static func city(p)->void:
	# The campus is still a single bounded site. Everything here is beyond the fence.
	# Arcaded blocks vary in scale; simple silhouettes and instanced windows cost no NPC/physics nodes.
	for block in [[-25,-47,0,4,22,10],[3,-46,0,3,18,9],[26,-49,0,4,15,12],
			[-51,-16,PI*.5,3,19,10],[-52,13,PI*.5,4,15,10],[53,-10,-PI*.5,4,23,11],
			[49,16,-PI*.5,3,14,9],[-23,51,PI,3,18,9],[19,55,PI,4,16,10]]:
		var pos:=Vector3(block[0],0,block[1]);var angle:float=block[2];var floors:int=block[3];var w:float=block[4];var depth:float=block[5]
		p.building(pos,angle,floors,w,depth,true)
		var rot:=Basis(Vector3.UP,angle);var h:=floors*2.65
		p.box(pos+rot*Vector3(w*.19,h+.80,0),Vector3(w*.28,1.36,depth*.44),Color("#798783"),angle,2)
		for level in range(1,floors):
			var o:=pos+rot*Vector3(-w*.24,2.65*level+.26,depth*.5+.35)
			p.box(o,Vector3(3.0,.13,.8),Color("#a29e8d"),angle,2)
			p.box(o+rot*Vector3(0,.48,.34),Vector3(2.90,.83,.09),Color("#788a84"),angle,2)
	# Neighbourhood road and crossing continue the gate's pedestrian axis.
	p.road(Vector3(0,-.003,41),Vector3(103,.032,5.10),Color("#6a716c"))
	for x in range(-48,49,7):
		if abs(x)>3:p.box(Vector3(x,.022,41),Vector3(2.1,.008,.10),Color("#d2cdad"),0,2)
	for z in range(6):
		p.box(Vector3(0,.025,38.93+z*.82),Vector3(3.1,.012,.34),Color("#d3d4c3"),0,2)
	# Two slender, recognisable street lamps, without adding shadow/light processors.
	for x in [-12,13]:
		p.column(Vector3(x,2.85,44.2),Vector3(.15,5.7,.15),ZINC,2)
		p.box(Vector3(x,5.72,43.4),Vector3(.1,.1,1.64),ZINC,0,2)
		p.shape("lamp",Vector3(x,5.66,42.68),Vector3(.32,.08,.56),LIGHT,0,2)

static func build(p)->void:
	hall(p);store(p,-1);store(p,1);arrivals(p);courts(p);city(p)
