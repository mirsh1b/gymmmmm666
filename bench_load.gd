extends RefCounted
# Weight is expressed in 1.25 kg units per side. Counts are symmetric.
const SIZES = [25.0,20.0,15.0,10.0,5.0,2.5,1.25]
const UNITS = [20,16,12,8,4,2,1]
const COLORS = ["#c34338","#365caa","#d3ae3a","#367c58","#e0e0d9","#414951","#8d9496"]
const RADII = [0.225,0.225,0.20,0.17,0.13,0.095,0.075]
const WIDTHS = [0.077,0.067,0.054,0.043,0.030,0.022,0.015]
const MAX_WEIGHT: float = 220.0
const SLOTS: int = 10

static func empty() -> Array:
	return [0,0,0,0,0,0,0]

static func total(counts: Array) -> float:
	var units: int = 0
	for i in range(UNITS.size()):
		units += int(counts[i])*int(UNITS[i])
	return 20.0+float(units)*2.5

static func valid(value: Variant) -> bool:
	if not value is Array or value.size()!=SIZES.size():
		return false
	var count: int = 0
	var width: float = 0.0
	for i in range(SIZES.size()):
		var n: Variant = value[i]
		if not (n is int or n is float) or not is_finite(float(n)) or float(n)<0.0 or float(n)>SLOTS or floorf(float(n))!=float(n):
			return false
		count += int(n)
		width += float(n)*(float(WIDTHS[i])+0.004)
	return count<=SLOTS and width<=0.49 and total(value)<=MAX_WEIGHT

static func from_total(weight: float) -> Array:
	var result: Array = empty()
	var remaining: int = roundi((clampf(weight,20.0,MAX_WEIGHT)-20.0)/2.5)
	for i in range(UNITS.size()):
		var units: int = int(UNITS[i])
		result[i] = floori(float(remaining)/float(units))
		remaining -= int(result[i])*units
	return result

static func changed(counts: Array, index: int, delta: int) -> Array:
	if not valid(counts) or index<0 or index>=SIZES.size() or abs(delta)!=1:
		return []
	var result: Array = counts.duplicate()
	result[index] = int(result[index])+delta
	return result if valid(result) else []

static func configure(plates: Array[MeshInstance3D], counts: Array) -> void:
	var stack: Array[int] = []
	for i in range(SIZES.size()):
		for n in range(int(counts[i])):
			stack.append(i)
	for side in range(2):
		var cursor: float = 0.70
		for i in range(SLOTS):
			var plate: MeshInstance3D = plates[side*SLOTS+i]
			plate.visible = i<stack.size()
			if plate.visible:
				var k: int = stack[i]
				var mesh: CylinderMesh = plate.mesh as CylinderMesh
				mesh.top_radius = float(RADII[k])
				mesh.bottom_radius = float(RADII[k])
				mesh.height = float(WIDTHS[k])
				var mat: StandardMaterial3D = plate.material_override as StandardMaterial3D
				mat.albedo_color = Color(COLORS[k])
				plate.position.x = (-1.0 if side==0 else 1.0)*(cursor+mesh.height*0.5)
				cursor += mesh.height+0.004
