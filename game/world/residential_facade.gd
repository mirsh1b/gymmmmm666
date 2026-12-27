extends RefCounted
## Non-enterable neighbourhood street side. Recessed glazing, sill and balcony
## have actual different depths. The core stays behind the window plane.
const CITY_BLOCKS:=[[-25,-47,0,4,22,10],[3,-46,0,3,18,9],[26,-49,0,4,15,12],
			[-51,-16,PI*.5,3,19,10],[-52,13,PI*.5,4,15,10],[53,-10,-PI*.5,4,23,11],
			[49,16,-PI*.5,3,14,9],[-23,51,PI,3,18,9],[19,55,PI,4,16,10]]
const REVEAL:=.42
const FLOOR:=2.65
const FRAME:=Color("#4a5551")
const FLASHING:=Color("#838980")
# The southern green belt previously ran through the road and zebra crossing.
# Keep the same trees (including their species key), set into a planting verge
# outside the kerb. Leave a continuous, step-free crossing to the sidewalk.
const ROAD_EDGE:=43.55
const CROSSING_HALF:=1.80
const DRIVE_X:=-9.0
const DRIVE_HALF:=1.74
static func south_planting(original:Vector3)->Vector3:
	var x:=original.x
	if absf(x)<CROSSING_HALF+.52:
		x=signf(x if x!=0 else -1.)*(CROSSING_HALF+.95)
	return Vector3(x,original.y,44.08+.085*sin(original.x*1.17))

static func street_edge(park)->void:
	# Two mowable verges and kerbs end either side of the ramp. No new
	# physics, signs or people in the non-playable neighbourhood.
	# A separate 3.48 m vehicle cut falls between two existing tree pits.
	# Nothing entering or leaving the garages needs to cross the zebra.
	for run:Array in [[-51.5,DRIVE_X-DRIVE_HALF],[DRIVE_X+DRIVE_HALF,-CROSSING_HALF],[CROSSING_HALF,51.5]]:
		var span:float=run[1]-run[0]
		var x:float=(run[0]+run[1])*.5
		park.shape("ground",Vector3(x,.026,44.04),Vector3(span,.06,.94),Color("#738064"),0,2)
		park.box(Vector3(x,.062,ROAD_EDGE+.055),Vector3(span,.13,.11),Color("#9a9c90"),0,2)
	park.shape("ground",Vector3(0,.044,45.23),Vector3(103,.09,1.52),Color("#aaa799"),0,2)
	# Both cuts rise to the continuous, priority sidewalk, not vice versa.
	var dz:=1.11
	var rise:=.062
	var tilt:=-atan2(rise,dz)
	for cut:Array in [[0.,CROSSING_HALF],[DRIVE_X,DRIVE_HALF]]:
		var surface:=Transform3D(Basis(Vector3.RIGHT,tilt)*Basis.from_scale(Vector3(float(cut[1])*2.,.030,sqrt(dz*dz+rise*rise))),Vector3(float(cut[0]),.043,44.02))
		park.shape_transform("ground",surface,Color("#aca999"),2)

static func build(park,p:Vector3,angle:float,floors:int,width:float,depth:float,tone:Color)->void:
	var r:=Basis(Vector3.UP,angle)
	var h:=floors*FLOOR
	var front:=depth*.5
	var z:=front-REVEAL*.5
	var windows:=maxi(3,floori(width/2.5))
	var bay:=width/windows
	var opening:=minf(1.38,bay-.62)
	var shadow:=tone.darkened(.16)
	park.shape("apartment_core",p+r*Vector3(0,h*.5,-REVEAL*.5),Vector3(width,h,depth-REVEAL),tone,angle,2)
	# Outer finish returns to the recessed inner leaf between real openings.
	for f in floors:
		var y:=float(f)*FLOOR
		park.shape("rendered_wall",p+r*Vector3(0,y+.42,z),Vector3(width,.84,REVEAL),tone,angle,2)
		park.shape("rendered_wall",p+r*Vector3(0,y+2.39,z),Vector3(width,.52,REVEAL),tone,angle,2)
		for j in windows+1:
			var edge:= j==0 or j==windows
			var x:float=-width*.5+bay*j
			var pier:=bay-opening
			if edge:x+=pier*.25*(1 if j==0 else -1)
			park.shape("rendered_wall",p+r*Vector3(x,y+1.485,z),Vector3(pier*(.5 if edge else 1.),1.29,REVEAL),tone,angle,2)
		for j in windows:
			var x:float=-width*.5+bay*(float(j)+.5)
			var g:=Vector3(x,y+1.485,front-REVEAL+.026)
			var glass:=Color("#586968").lerp(Color("#8c9b9b"),.13*posmod(j*3+f*7+int(absf(p.x)),5))
			park.shape("apartment_glass",p+r*g,Vector3(opening,1.29,.043),glass,angle,2)
			park.box(p+r*(g+Vector3(.095,0,.028)),Vector3(.052,1.29,.05),FRAME,angle,2)
			park.box(p+r*(g+Vector3(0,.35,.028)),Vector3(opening,.052,.05),FRAME,angle,2)
			park.box(p+r*Vector3(x,y+.83,front-.13),Vector3(opening+.13,.075,REVEAL+.19),FLASHING,angle,2)
		if f>0 and (f+int(absf(p.x)))%3!=0:
			var b:=Vector3(-width*.22,y+.15,front+.51)
			park.box(p+r*b,Vector3(3.0,.16,1.17),shadow,angle,2)
			for k in 6:
				park.box(p+r*(b+Vector3(-1.39+.556*k,.52,.50)),Vector3(.048,.89,.05),FRAME,angle,2)
			park.box(p+r*(b+Vector3(0,.96,.50)),Vector3(2.84,.07,.07),FRAME,angle,2)
			for side in [-1,1]:
				park.box(p+r*(b+Vector3(float(side)*1.39,.96,0)),Vector3(.07,.07,1.04),FRAME,angle,2)
	park.box(p+r*Vector3(0,h+.075,0),Vector3(width+.30,.15,depth+.30),FLASHING,angle,2)
	var kind:=posmod(int(absf(p.x)+absf(p.z)),3)
	if kind==0:
		park.box(p+r*Vector3(width*.15,h+.67,0),Vector3(width*.25,1.14,depth*.34),shadow,angle,2)
	else:
		var rise:float=1.36 if kind==1 else 1.98
		park.shape("ridged_roof",p+r*Vector3(0,h+.15+rise*.5,0),Vector3(depth+.48,rise,width+.48),Color("#5f6865") if kind==1 else Color("#7d6258"),angle+PI*.5,2)
		park.box(p+r*Vector3(width*.23,h+rise*.91,depth*.1),Vector3(.61,.95,.79),shadow,angle,2)
