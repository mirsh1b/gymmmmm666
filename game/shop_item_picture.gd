extends Control
## Shop illustrations keyed by the actual catalogue ID, including each clothing colour.
const Gear=preload("res://cosmetic_catalog.gd")
const LINE:=Color("#e2ddc7")
const INK:=Color("#213237")
const WARM:=Color("#e3af67")
var item:String

func _ready()->void:
	mouse_filter=MOUSE_FILTER_IGNORE
	size_flags_vertical=SIZE_SHRINK_CENTER
	custom_minimum_size=Vector2(62,60)
	resized.connect(queue_redraw)

func points(coords:Array)->PackedVector2Array:
	var pts:=PackedVector2Array()
	for i in range(0,coords.size(),2):pts.append(Vector2(coords[i],coords[i+1]))
	return pts

func poly(coords:Array,c:Color)->void:
	var pts:=points(coords)
	draw_colored_polygon(pts,c)
	pts.append(pts[0]);draw_polyline(pts,LINE,1.3,true)

func line(coords:Array,c:Color=LINE,width:float=1.6)->void:
	draw_polyline(points(coords),c,width,true)

func _draw()->void:
	var unit:=minf(size.x,size.y)/64.0
	draw_set_transform(size*.5-Vector2(32,32)*unit,0,Vector2.ONE*unit)
	draw_circle(Vector2(32,32),30,Color("#263b3c"),true,-1,true)
	match item:
		"drink":
			poly([25,15,38,15,39,22,44,28,44,49,41,53,24,53,21,49,21,28,25,22],Color("#689fa6"))
			poly([26,10,37,10,37,16,26,16],Color("#b2cacc"))
			poly([21,31,44,31,44,43,21,43],Color("#d2ded7"))
			line([25,37,29,35,34,38,40,36],Color("#32858c"))
		"snack":
			poly([10,42,49,18,53,41,12,48],Color("#cc9956"))
			poly([12,40,48,16,51,36],Color("#edcf99"))
			line([13,42,24,38,29,39,40,35,48,35],Color("#8baf6c"),3)
		"meal","stew":
			poly([9,32,55,32,50,45,43,51,21,51,14,44],Color("#a27656") if item=="stew" else Color("#729394"))
			draw_arc(Vector2(32,33),20,PI,TAU,32,WARM,3,true)
			for x in [22,31,42]:
				draw_circle(Vector2(x,29),3.1,Color("#c59b5e"),true,-1,true)
			line([24,22,22,17,25,13],LINE);line([38,20,36,16,39,11],LINE)
		"protein":
			poly([19,19,44,19,47,24,47,49,44,53,20,53,17,49,17,25],Color("#547778"))
			poly([20,13,44,13,44,19,20,19],Color("#c1c7bb"))
			poly([18,30,46,30,46,44,18,44],Color("#ebd29c"))
			line([28,40,32,33,36,40],INK,3)
		"spark":
			poly([27,11,38,11,38,18,36,22,36,25,43,33,43,48,39,53,25,53,21,48,21,33,29,25,29,20,27,17],Color("#a57757"))
			poly([29,9,37,9,37,14,29,14],Color("#d4c394"))
			line([33,30,28,39,36,37,31,46],Color("#ffe3a2"),2.5)
		"massage":
			poly([10,21,49,15,53,43,14,49],Color("#cba779"))
			line([16,29,42,25],INK);line([17,35,34,32],INK)
			draw_arc(Vector2(42,36),4,0,TAU,20,INK,2,true)
		_:
			var parts:=item.split(":")
			if parts.size()!=2:return
			var category:=int(parts[0]);var id:=int(parts[1]);var color:Color=Gear.COLORS[category][id]
			match category:
				0:
					var hem:=54 if id in Gear.LONG_BOTTOMS else 43
					poly([15,17,48,17,51,hem,35,hem,31,32,27,hem,12,hem],color)
					line([16,22,47,22]);line([32,23,29,29],WARM)
					if Gear.BOTTOM_PATTERNS[id]!=0:line([44,24,46,hem-3],WARM,2)
				1:
					poly([12,26,23,29,28,21,34,26,37,33,50,38,55,43,52,47,12,47,9,42],color)
					line([11,43,25,44,47,44,54,42],LINE,3);line([30,27,26,31,34,30,29,34],WARM)
				2:
					if id==5:
						poly([11,29,27,25,50,26,52,36,29,38,12,37],color);line([14,33,48,30],LINE)
					else:
						poly([10,37,13,27,21,19,34,18,43,25,46,33,55,36,53,39,39,39,29,35,17,38],color)
						line([31,20,35,25,37,32],WARM)
				3:
					if id in [4,5,6]:
						for x in [22,42]:
							draw_circle(Vector2(x,26),6,color,true,-1,true)
							draw_arc(Vector2(x,26),6,0,TAU,20,LINE,1.5,true);line([x+2,29,x+1,45],LINE,3)
					else:
						draw_arc(Vector2(32,32),18,PI,TAU,32,LINE,4,true)
						for x in [15,43]:poly([x-3,31,x+5,29,x+8,45,x-1,47],color)
