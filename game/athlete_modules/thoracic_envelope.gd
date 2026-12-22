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
	if owner<=0.0 or y<1.135 or y>1.515 or p.z>0.010:return []
	var front:=1.0-smoothstep(-0.066,0.010,p.z)
	var w:=owner*front*band(y,1.135,1.220,1.442,1.515)
	if w<0.00001:return []
	var s:=signf(p.x)
	var width:=smoothstep(0.0,0.173,x)
	var rib_height:=band(y,1.14,1.24,1.405,1.515)
	var clavicle:=1.435+0.050*x
	var fold:=1.234+0.175*x
	var spread:=smoothstep(0.000,0.043,x)*(1.0-smoothstep(0.125,0.223,x))
	var plate:=spread*band(y,fold-0.037,fold+0.050,clavicle-0.052,clavicle+0.038)
	var diagonal:float=1.0-smoothstep(0.018,0.100,absf(y-(1.331+0.275*x)))
	var cage_shift:=Vector3(s*(0.012+0.010*rib_height)*width,0.0040*rib_height,-(0.009+0.014*rib_height)*(1.0-0.48*width))
	var pec_shift:=Vector3(s*plate*0.005,0.0030*plate,-plate*(0.018+0.010*diagonal))
	return [w,cage_shift,pec_shift]

func build(vertices:PackedVector3Array,bones:PackedInt32Array,weights:PackedFloat32Array)->void:
	influence.resize(vertices.size());cage.resize(vertices.size());fan.resize(vertices.size())
	for i in vertices.size():
		var p:=vertices[i]
		if p.y<1.135 or p.y>1.515 or p.z>0.010:continue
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
