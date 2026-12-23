extends RefCounted
## The 100-kg MakeHuman mesh already has a large pectoral target. Adding the
## heavy/region/normal offsets to its inferior return folds the lower surface
## into the chest. Build a single continuous anterior surface above the neutral
## rib cage instead. Do not edit topology, weights, UVs, or humeral attachment.
var influence:=PackedFloat32Array()
var cage:=PackedVector3Array()
var fan:=PackedVector3Array()

static func band(x:float,a:float,b:float,c:float,d:float)->float:
	return smoothstep(a,b,x)*(1.0-smoothstep(c,d,x))

# The neutral mesh supplies sternum relief and nipple topology. The target is
# a slab angled towards the humerus, not a local ellipsoid around the nipple.
static func coordinates(p:Vector3,owner:float)->Array:
	var x:=absf(p.x);var y:=p.y
	if owner<=0.0 or y<0.895 or y>1.515:return []
	# One circumferential rib-to-pelvis wall, including the axillary side.
	# Front depth follows the neutral MakeHuman cross-sections, not a series
	# of second surfaces stuck on top of the original heavy targets.
	var front:=1.0-smoothstep(-0.080,0.030,p.z)
	var back:=smoothstep(-0.020,0.070,p.z)
	var side:=smoothstep(0.081,0.146,x)
	var w:=owner*band(y,0.895,0.998,1.435,1.515)*maxf(front,maxf(0.88*side,0.36*back))
	if w<0.00001:return []
	var width:=smoothstep(0.0,0.170,x)
	var ribs:=band(y,1.065,1.255,1.405,1.508)
	var abdominal:=band(y,0.925,1.03,1.155,1.285)
	var broad_pec:=band(y,1.219+0.12*x,1.30+0.12*x,1.385+0.04*x,1.461)
	# The sternum is supported by the same rib wall, but the paired pec
	# fans must not read as a single thick slab across the whole chest.
	# Medial transition is broad; there is no vertical slot at the sternum.
	var spread:=(0.61+0.39*smoothstep(0.0,0.077,x))*(1.0-smoothstep(0.121,0.216,x))
	var plate:=broad_pec*spread*front
	# A barrel has a broad subcostal arc, not a row of extruded abdominal
	# blocks. Give the flanks enough supported radius at high body mass
	# that a heavy lifter does not taper into a corset immediately above shorts.
	var iliac:=exp(-pow((y-1.091)/0.101,2))
	var arch_y:=1.180-0.22*x
	var costal:=exp(-pow((y-arch_y)/0.065,2))*(1.0-0.65*smoothstep(0.06,0.16,x))
	var cage_shift:=Vector3(signf(p.x)*width*(0.012+0.012*ribs+0.010*abdominal+0.010*iliac),0.002*ribs,
		-front*((0.010+0.015*ribs)*(1.0-0.44*width)+0.009*abdominal+0.0040*costal)+back*0.012*ribs)
	# Clavicular fibres slope into the upper arm. Sternocostal fibres blend
	# into a planar lower margin instead of ending in a hanging underfold.
	var slope:=1.0-smoothstep(0.022,0.094,absf(y-(1.331+0.17*x)))
	var pec_shift:=Vector3(signf(p.x)*0.0040*plate,0.0025*plate,-(0.015+0.007*slope)*plate)
	# The humeral insertion runs down/out from the clavicle. Shape a
	# broad shallow trough in the trained fan, with a soft anterior
	# axillary fold below; never cut a vertical line into the arm or neck.
	var gate:=band(y,1.278,1.315,1.408,1.454)*front
	var seam_x:=0.170-0.31*(y-1.320)
	var groove:=exp(-pow((x-seam_x)/0.022,2))*gate
	var fold:=exp(-pow((x-(seam_x-0.030))/0.040,2))*gate
	pec_shift.z+=0.0065*groove-0.0025*fold
	pec_shift.x-=signf(p.x)*0.0020*groove
	# Contest E: a full sternocostal fan on a supported rib cage. The upper
	# head sweeps upward; the lower edge turns toward the arm rather than
	# ending in two projecting balls. Gradual width under the axilla.
	var inner:=exp(-pow(x/0.024,2))*band(y,1.240,1.284,1.390,1.455)*front
	var clav_y:=1.380+0.18*x
	var sternal_y:=1.297+0.19*x
	var bundle:=band(x,0.008,0.043,0.128,0.205)*front
	var upper_head:=exp(-pow((y-clav_y)/0.039,2))*bundle
	var costal_head:=exp(-pow((y-sternal_y)/0.041,2))*bundle
	var infer_line:=exp(-pow((y-(1.254+0.20*x))/0.019,2))*bundle
	pec_shift.z+=0.0085*inner-0.0170*upper_head-0.0210*costal_head+0.0058*infer_line+0.0040*groove
	pec_shift.x+=signf(p.x)*0.004*costal_head
	var lat_side:=band(y,1.11,1.215,1.345,1.401)*smoothstep(0.095,0.166,x)*smoothstep(-0.02,0.069,p.z)
	cage_shift.x+=signf(p.x)*0.009*lat_side
	return [w,cage_shift,pec_shift]

func build(vertices:PackedVector3Array,bones:PackedInt32Array,weights:PackedFloat32Array)->void:
	influence.resize(vertices.size());cage.resize(vertices.size());fan.resize(vertices.size())
	for i in vertices.size():
		var p:=vertices[i]
		if p.y<0.895 or p.y>1.515:continue
		var owner:=0.0
		for j in 4:
			if bones[i*4+j]==0:owner+=weights[i*4+j]
		var field:=coordinates(p,owner)
		if not field.is_empty():
			influence[i]=field[0];cage[i]=field[1];fan[i]=field[2]

static func gain(amount:float)->float:
	# Continue through 100/115/130 kg rather than stopping at the baked full mesh.
	var a:=clampf(amount/1.6,0.0,1.0)
	return 1.28*a-0.28*a*a
