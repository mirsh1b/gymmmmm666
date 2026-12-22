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
	if owner<=0.0 or y<0.92 or y>1.515:return []
	# One circumferential rib-to-pelvis wall, including the axillary side.
	# Front depth follows the neutral MakeHuman cross-sections, not a series
	# of second surfaces stuck on top of the original heavy targets.
	var front:=1.0-smoothstep(-0.080,0.030,p.z)
	var back:=smoothstep(-0.020,0.070,p.z)
	var side:=smoothstep(0.081,0.146,x)
	var w:=owner*band(y,0.92,1.016,1.435,1.515)*maxf(front,maxf(0.88*side,0.36*back))
	if w<0.00001:return []
	var width:=smoothstep(0.0,0.170,x)
	var ribs:=band(y,1.065,1.255,1.405,1.508)
	var abdominal:=band(y,0.925,1.03,1.155,1.285)
	var broad_pec:=band(y,1.219+0.12*x,1.30+0.12*x,1.385+0.04*x,1.461)
	# The sternum is supported by the same rib wall. Reducing the fan by
	# only 18% at the midline prevents a deep ramp into the medial cleft.
	var spread:=(0.82+0.18*smoothstep(0.0,0.083,x))*(1.0-smoothstep(0.124,0.213,x))
	var plate:=broad_pec*spread*front
	var cage_shift:=Vector3(signf(p.x)*width*(0.012+0.012*ribs+0.008*abdominal),0.002*ribs,
		-front*((0.010+0.015*ribs)*(1.0-0.44*width)+0.006*abdominal)+back*0.012*ribs)
	# Clavicular fibres slope into the upper arm. Sternocostal fibres blend
	# into a planar lower margin instead of ending in a hanging underfold.
	var slope:=1.0-smoothstep(0.022,0.094,absf(y-(1.331+0.17*x)))
	var pec_shift:=Vector3(signf(p.x)*0.0040*plate,0.0025*plate,-(0.015+0.007*slope)*plate)
	return [w,cage_shift,pec_shift]

func build(vertices:PackedVector3Array,bones:PackedInt32Array,weights:PackedFloat32Array)->void:
	influence.resize(vertices.size());cage.resize(vertices.size());fan.resize(vertices.size())
	for i in vertices.size():
		var p:=vertices[i]
		if p.y<0.92 or p.y>1.515:continue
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
