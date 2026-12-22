extends RefCounted
## Small signed corrections in neutral MakeHuman metres, not extra volumes
## scaled about a joint. Only immutable packed offsets enter the morph worker.
const Arm = preload("res://athlete_regional_surface.gd")
var relief:=PackedVector3Array()
var hand_pin:=PackedFloat32Array() # signed: negative X hand / positive X hand
var palm_detail:=PackedVector3Array()

static func bell(v:float,c:float,w:float)->float:
	var x:float=(v-c)/w
	return exp(-x*x)

static func band(v:float,a:float,b:float,c:float,d:float)->float:
	return smoothstep(a,b,v)*(1.0-smoothstep(c,d,v))

# Move the crest and its neighbouring groove in opposite directions. A broad
# sloping plane reads through oblique light without an inflated "ball" at its ends.
static func facet(v:float,c:float,w:float,step:float)->float:
	return bell(v,c,w)-bell(v,c+step,w)

static func torso(p:Vector3)->Vector3:
	var x:=absf(p.x);var y:=p.y;var z:=p.z;var s:=signf(p.x)
	if y<0.92 or y>1.515 or x>0.27:return Vector3.ZERO
	var anterior:=1.0-smoothstep(-0.085,-0.020,z)
	var posterior:=smoothstep(0.005,0.065,z)
	var outer:=band(x,0.012,0.047,0.168,0.215)
	# Fan-shaped pectoral fibres converge on the humerus. The medial
	# border is shallow and the lateral shelf blends into the axillary fold.
	var pectoral_fan:=0.0040*facet(y,1.286+0.29*x,0.041,-0.039)+0.0025*facet(y,1.380-0.085*x,0.029,0.041)
	var pec:=outer*band(y,1.235,1.266,1.410,1.448)*pectoral_fan
	var axilla:=band(y,1.30,1.33,1.41,1.45)*facet(x,0.165+0.27*(y-1.355),0.018,0.023)
	# Leave individual abdominal blocks to the existing nutrition/training
	# material. Only vary the underlying wall and the rib-to-iliac transition.
	var flank:=band(y,0.936,0.974,1.191,1.234)*band(x,0.059,0.097,0.164,0.190)
	var iliac:=flank*facet(y,0.960+0.46*x,0.032,0.058)
	var sheath:=band(y,1.012,1.045,1.201,1.240)*facet(x,0.054+0.04*(y-1.12),0.026,0.034)
	# Erector columns stop at the pelvic crest; the central spinous line
	# remains recessed. Upper trapezius is a sloping sheet, not a neck ring.
	var erector:=band(y,0.965,1.012,1.260,1.33)*facet(x,0.032+0.13*(y-1.03),0.021,-0.032)
	var lat:=band(y,1.085,1.14,1.34,1.42)*facet(x,0.117+0.33*(y-1.2),0.034,-0.040)
	var trap:=band(x,0.012,0.035,0.146,0.18)*facet(y,1.486-0.52*x,0.031,-0.032)
	return Vector3(s*(0.0033*iliac+0.0026*lat*posterior),0.0019*trap*posterior,
		-anterior*(pec+0.0025*axilla+0.0014*sheath)+posterior*(0.0038*erector+0.0042*lat+0.0039*trap))

static func neck(p:Vector3)->Vector3:
	var y:=p.y;var x:=absf(p.x)
	var envelope:=band(y,1.442,1.465,1.503,1.535)
	var tract:=facet(x,0.038+0.34*(y-1.46),0.012,-0.018)
	var anterior:=1.0-smoothstep(-0.069,-0.010,p.z)
	return Vector3(signf(p.x)*0.0018,-0.0004,-0.0024)*envelope*tract*anterior

static func arm_surface(p:Vector3,upper:bool)->Vector3:
	var q:=Vector3(absf(p.x),p.y,p.z)
	var start:=Arm.A if upper else Arm.E
	var axis:=Arm.ARM_AX if upper else Arm.FORE_AX
	var t:float=(q-start).dot(axis)/axis.length_squared()
	if t<=0.015 or t>=0.95:return Vector3.ZERO
	var dir:Vector3=(q-start-axis*t).normalized()
	var fwd:Vector3=(Vector3.FORWARD-axis*Vector3.FORWARD.dot(axis)/axis.length_squared()).normalized()
	var ant:=dir.dot(fwd);var outside:=clampf(dir.x,0.0,1.0)
	var w:float
	if upper:
		# Distinct origins for anterior, middle and posterior deltoid meet
		# at one lateral insertion; never add a uniform shoulder cap.
		var cap:=band(t,0.02,0.11,0.32,0.46)*outside
		var heads:=0.0037*facet(ant,0.59,0.27,-0.32)+0.0029*facet(ant,-0.53,0.25,0.30)
		var insertion:=band(t,0.29,0.39,0.49,0.57)*bell(ant,0.03,0.34)*outside
		var belly:=band(t,0.23,0.36,0.69,0.86)
		var bi:=smoothstep(0.12,0.68,ant)*facet(t,0.53-0.06*outside,0.19,0.20)
		var tri:=smoothstep(0.04,0.72,-ant)*facet(t,0.49+0.08*outside,0.18,0.20)
		w=cap*heads-0.0016*insertion+belly*(0.0039*bi+0.0037*tri)
	else:
		var gate:=band(t,0.04,0.19,0.58,0.86)
		var ridge:=facet(ant,0.24-0.65*t,0.39,-0.32)
		w=gate*(0.0035*ridge*(0.32+0.68*outside)+0.0017*facet(t,0.27,0.16,0.21))
	return dir*Vector3(signf(p.x),1,1)*w

# A thenar pad and a shallow central hollow, expressed in the palm plane
# between the real wrist and knuckles. Fingers, wrist rim and contact tips
# keep their neutral surface. This correction never scales with training.
static func palm(p:Vector3)->Vector3:
	var q:=Vector3(absf(p.x),p.y,p.z)
	var along:=Vector3(0.05019,-0.05394,-0.08886).normalized()
	var knuckles:=Vector3(0.02831,-0.03340,0.06001)
	var across:Vector3=(knuckles-along*knuckles.dot(along)).normalized()
	var plane:=along.cross(across).normalized()
	var rel:=q-Arm.W
	var u:=rel.dot(along);var v:=rel.dot(across);var d:=rel.dot(plane)
	var mask:=band(u,0.014,0.034,0.076,0.095)*(1.0-smoothstep(0.025,0.050,absf(v)))
	var field:=0.0011*bell(v,-0.023,0.013)-0.0009*bell(v,0.004,0.018)
	return plane*Vector3(signf(p.x),1,1)*mask*smoothstep(-0.001,0.008,d)*field

func build(verts:PackedVector3Array,bones:PackedInt32Array,weights:PackedFloat32Array,tints:PackedColorArray)->void:
	relief.resize(verts.size());hand_pin.resize(verts.size());palm_detail.resize(verts.size())
	for i in verts.size():
		var p:Vector3=verts[i]
		var skin:=clampf(tints[i].a,0.0,1.0)
		var torso_w:=0.0;var neck_w:=0.0;var upper:=0.0;var fore:=0.0;var hand:=0.0;var palm_w:=0.0
		for j in 4:
			var id:int=bones[i*4+j];var w:float=weights[i*4+j]
			match id:
				0:torso_w+=w
				1:neck_w+=w
				2,8:upper+=w
				3,9:fore+=w
				4,10:hand+=w;palm_w+=w
				_:if id>=14:hand+=w
		hand_pin[i]=signf(p.x)*clampf(hand,0.0,1.0)
		if palm_w>0.0:palm_detail[i]=palm(p)*palm_w
		if skin<=0.0 or p.y>=1.535:continue
		var shift:=Vector3.ZERO
		if torso_w>0.0:shift+=torso(p)*torso_w
		if neck_w>0.0:shift+=neck(p)*neck_w
		if upper>0.0:shift+=arm_surface(p,true)*upper
		if fore>0.0:shift+=arm_surface(p,false)*fore
		relief[i]=shift.limit_length(0.008)*skin
