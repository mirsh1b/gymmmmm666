extends RefCounted
# Five symmetric pairs = ten physical plates. Full-size gym bar with an expandable sleeve for the heavy exhibition castings.
const BAR = 20.0
const MAX_TOTAL = 400.0
const Casting=preload("res://iron_casting.gd")
const MAX_PAIRS = 5
const VALUES = [1.25,2.5,5.0,10.0,15.0,20.0,25.0,30.0,35.0,40.0,47.5,50.0]
const RADII = [0.073,0.095,0.128,0.171,0.208,0.240,0.275,0.310,0.365,0.455,0.525,0.600]
const WIDTHS = [0.016,0.021,0.030,0.042,0.055,0.068,0.085,0.105,0.134,0.180,0.225,0.280]
const COLORS = ["#9a9ea3","#414951","#deded7","#367c58","#d3ae3a","#365caa","#c34338","#774d9f","#99643c","#4d787e","#4f5969","#282d34"]
const BAR_LENGTH = 2.42

static func total(stack: Array) -> float:
	var result := BAR
	for value in stack:
		result+=float(value)*2.0
	return result

static func valid(stack: Variant) -> bool:
	if not stack is Array or stack.size()>MAX_PAIRS:
		return false
	for value in stack:
		if not (value is float or value is int) or not VALUES.has(float(value)):
			return false
	return total(stack)<=MAX_TOTAL

static func matches(stack: Variant,weight: float) -> bool:
	return valid(stack) and is_equal_approx(total(stack),weight)

# Exact minimum-plate decomposition for all legacy 2.5 kg increments.
static func for_weight(weight: float) -> Array:
	var target := clampi(roundi((weight-BAR)/2.5),0,roundi((MAX_TOTAL-BAR)/2.5))
	var best: Array = [[]]
	for n in range(1,target+1):
		var choice: Array = []
		var count := 1000
		for i in range(VALUES.size()-1,-1,-1):
			var units := roundi(float(VALUES[i])/1.25)
			if units>n or (n>units and best[n-units].is_empty()):
				continue
			var previous: Array=best[n-units]
			if previous.size()+1<count:
				choice=previous.duplicate()
				choice.append(float(VALUES[i]))
				count=choice.size()
		best.append(choice)
	var result: Array=best[target]
	result.sort()
	result.reverse()
	return result

static func restore(saved: Variant,weight: float) -> Array:
	return saved.duplicate() if matches(saved,weight) else for_weight(weight)

static func can_add(stack: Array,value: float) -> bool:
	return valid(stack) and VALUES.has(value) and stack.size()<MAX_PAIRS and total(stack)+2.0*value<=MAX_TOTAL

static func format_stack(stack: Array) -> String:
	if stack.is_empty():
		return "Пустой гриф"
	var names := PackedStringArray()
	for value in stack:
		names.append(str(value))
	return " + ".join(names)+" кг / сторона"

static func layout(nodes: Array,stack: Array,start:float=.95,scale_cast:float=1.0,adjust_rod:bool=true) -> void:
	var per_side:=floori(float(nodes.size())/2.0)
	var end:=start
	for side in 2:
		var cursor:=start
		for i in per_side:
			var node:MeshInstance3D=nodes[side*per_side+i]
			node.visible=i<stack.size()
			if not node.visible:continue
			var kg:=float(stack[i]);var id:=VALUES.find(kg)
			var width:=float(WIDTHS[id])*scale_cast
			Casting.plate(node,float(RADII[id])*scale_cast,width,kg,Color(COLORS[id]))
			node.position.x=(-1.0 if side==0 else 1.0)*(cursor+width*.5)
			cursor+=width+.004
		end=cursor
	if adjust_rod and not nodes.is_empty():
		var parent:Node=nodes[0].get_parent()
		var rod:=parent.get_child(0) as MeshInstance3D
		if rod and rod.mesh is CylinderMesh:rod.mesh.height=maxf(BAR_LENGTH,2.0*(end+.045))
