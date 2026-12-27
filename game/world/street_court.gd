extends RefCounted
## Outside the playable fence. The crossing meets a shared garage court
## between the existing two apartment blocks, not a road ending at a skybox.
## Everything is static and batched. No crowd roots, lights, or physics there.
const Front=preload("res://world/residential_facade.gd")
const BAY:=3.05
const GARAGE_Z:=57.4
const GARAGE_X:=-2.4
const COLORS:=[Color("#575e54"),Color("#7e6358"),Color("#5e7274"),Color("#53645a"),Color("#858274"),Color("#647577")]
static func build(p)->void:
	var width:=BAY*COLORS.size()+.32
	var center:=Vector3(GARAGE_X,0,GARAGE_Z)
	# Connected hardstanding: pedestrian ramp -> paving -> court forecourt.
	p.shape("ground",Vector3(0,.031,48.76),Vector3(3.35,.055,5.62),Color("#aaa799"),0,2)
	p.shape("asphalt",Vector3(Front.DRIVE_X,.026,48.76),Vector3(Front.DRIVE_HALF*2.,.047,5.62),Color("#70756c"),0,2)
	p.shape("asphalt",Vector3(GARAGE_X,.020,53.42),Vector3(width+2.6,.044,4.2),Color("#666e63"),0,2)
	# A planted edge separates both adjacent lawns from the forecourt.
	for side in [-1,1]:
		var x:float=GARAGE_X+side*(width*.5+1.4)
		p.box(Vector3(x,.071,53.37),Vector3(.12,.14,4.30),Color("#9a9c90"),0,2)
	p.shape("brick",center+Vector3(0,1.42,.09),Vector3(width,2.84,4.42),Color("#917f70"),0,2)
	p.box(center+Vector3(0,.12,-2.16),Vector3(width,.24,.14),Color("#747569"),0,2)
	p.box(center+Vector3(0,2.87,.01),Vector3(width+.42,.16,4.69),Color("#525954"),0,2)
	for i in COLORS.size():
		var x:float=BAY*(float(i)-2.5)
		var d:=center+Vector3(x,0,-2.19)
		# Doors sit in steel jambs, below an overhanging corrugated eave.
		p.box(d+Vector3(0,1.33,-.025),Vector3(2.74,2.48,.14),Color("#394640"),0,2)
		for hand in [-1,1]:
			var h:float=float(hand)
			p.shape("doorsteel",d+Vector3(.663*h,1.32,-.115),Vector3(1.295,2.30,.084),COLORS[i],0,2)
			for y in [.47,1.94]:
				p.box(d+Vector3(1.174*h,y,-.177),Vector3(.29,.07,.07),Color("#3e4740"),0,2)
		p.box(d+Vector3(.108,1.13,-.183),Vector3(.055,.20,.060),Color("#b7ad94"),0,2)
	# Existing apartment silhouettes remain on both sides. A garden behind
	# the garages supplies a second, irregular crown depth rather than a wall.
	for spec in [[-18.,62.6,8.0],[-13.,64.2,9.3],[-7.6,62.2,7.1],[-3.4,64.7,9.8],[2.5,62.9,8.4],[7.9,65.8,10.0],[12.5,62.6,7.8]]:
		var origin:=Vector3(spec[0],0,spec[1]);var height:float=spec[2]
		p.column(origin+Vector3.UP*height*.34,Vector3(.32,height*.68,.32),Color("#706452"),2)
		var garden_green:=Color("#4c6650").lerp(Color("#75895b"),fposmod(origin.x*.21,1.))
		crown_branches(p,origin,height,garden_green,false)

static func crown_branches(p,pos:Vector3,height:float,tone:Color,conifer:bool)->void:
	# Branch unions and smaller separated masses complement, rather than
	# replacing the established wind-driven leaf/evergreen mesh and material.
	# Stable tree-local variation doesn't consume the district's layout RNG.
	var phase:=fposmod(pos.x*.63+pos.z*.92,TAU)
	for i in (6 if conifer else 5):
		var a:=phase+float(i)*2.39996
		var variation:=.5+.5*sin(a*3.+phase)
		var span:=height*(.135+.06*variation)
		var y:=height*(.49+.035*float(i))
		var delta:=Vector3(cos(a)*span,0,sin(a)*span)
		var start:=pos+Vector3.UP*(y-height*.15)
		var tip:=pos+delta+Vector3.UP*y
		var axis:=tip-start;var diameter:=height*.022
		var twig:=Basis(Quaternion(Vector3.UP,axis.normalized()))*Basis.from_scale(Vector3(diameter,axis.length(),diameter))
		p.shape_transform("street_bough",Transform3D(twig,(tip+start)*.5),Color("#665640"),2)
		if conifer:
			p.shape("evergreen",pos+delta*.63+Vector3.UP*(y+height*.065),Vector3(height*.29,height*.25,height*.25),tone.darkened(.05+.08*variation),a,2)
		else:
			p.shape("leaf",tip+Vector3.UP*height*.066,Vector3(height*(.27+.045*variation),height*(.25+.07*variation),height*.29),tone.darkened(.05+.10*variation),a,2)
	if not conifer:
		p.shape("leaf",pos+Vector3(.045*height,.85*height,-.025*height),Vector3(height*.34,height*.31,height*.34),tone,phase,2)
