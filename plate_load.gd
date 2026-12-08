extends RefCounted
# Five symmetric pairs = ten physical plates. Preserve the 300 kg limit.
const BAR = 20.0
const MAX_TOTAL = 300.0
const MAX_PAIRS = 5
const VALUES = [1.25,2.5,5.0,10.0,15.0,20.0,25.0,30.0,35.0,40.0,50.0]
const RADII = [0.065,0.085,0.115,0.15,0.18,0.205,0.225,0.245,0.26,0.275,0.29]
const WIDTHS = [0.014,0.018,0.024,0.033,0.042,0.052,0.060,0.068,0.075,0.081,0.088]
const COLORS = ["#9a9ea3","#414951","#deded7","#367c58","#d3ae3a","#365caa","#c34338","#774d9f","#99643c","#4d787e","#282d34"]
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
	var target := clampi(roundi((weight-BAR)/2.5),0,112)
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

static func layout(nodes: Array,stack: Array) -> void:
	var per_side := floori(float(nodes.size())/2.0)
	for side in range(2):
		var cursor := 0.70
		for i in range(per_side):
			var node: MeshInstance3D=nodes[side*per_side+i]
			node.visible=i<stack.size()
			if node.visible:
				var id := VALUES.find(float(stack[i]))
				var mesh := node.mesh as CylinderMesh
				mesh.top_radius=float(RADII[id])
				mesh.bottom_radius=mesh.top_radius
				mesh.height=float(WIDTHS[id])
				var mat := node.material_override as StandardMaterial3D
				mat.albedo_color=Color(COLORS[id])
				node.position.x=(-1.0 if side==0 else 1.0)*(cursor+mesh.height*0.5)
				cursor+=mesh.height+0.004
