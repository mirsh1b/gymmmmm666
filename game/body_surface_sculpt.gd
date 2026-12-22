extends RefCounted
# Small rest-space anatomical contour pass layered over the shared base mesh.
# This is deliberately separate from growth morphs: it refines the silhouette
# at every body size without changing bind anchors, rig lengths or save data.
static func bell(v: float,c: float,w: float) -> float:
	var q: float=(v-c)/maxf(w,0.0001)
	return exp(-q*q)

static func torso(p: Vector3,development: float) -> Vector3:
	var x: float=absf(p.x)
	var y: float=p.y
	var z: float=p.z
	var front: float=1.0-smoothstep(-0.070,-0.010,z)
	var rear: float=smoothstep(0.010,0.065,z)
	var trunk: float=1.0-smoothstep(0.185,0.255,x)
	var pec: float=bell(x,0.108,0.082)*bell(y,1.332,0.105)*front*trunk
	var clavicular: float=bell(x,0.112,0.075)*bell(y,1.405-0.16*x,0.040)*front*trunk
	var pec_edge: float=bell(x,0.108,0.086)*bell(y,1.252+0.20*x,0.012)*front
	var sternum: float=bell(x,0.0,0.012)*bell(y,1.335,0.080)*front
	# Individual ab blocks must follow the actual trained rectus and fat
	# (material core_definition), not this shared, group-independent mesh.
	var oblique: float=bell(x,0.151,0.047)*bell(y,1.105,0.105)*trunk
	var serr_axis: float=y+0.55*(x-0.15)
	var serratus: float=bell(x,0.166,0.034)*front*trunk*(bell(serr_axis,1.174,0.017)+0.9*bell(serr_axis,1.218,0.017)+0.7*bell(serr_axis,1.260,0.016))
	var lat: float=bell(x,0.153,0.080)*bell(y,1.235,0.140)*rear*trunk
	var trap: float=bell(x,0.083,0.078)*bell(y,1.425,0.078)*rear
	var scapula: float=bell(x,0.112,0.058)*bell(y,1.365-0.20*x,0.050)*rear
	var erector: float=bell(x,0.037,0.024)*bell(y,1.13,0.135)*rear
	# The lateral ribcage runs into the armpit, not a second sphere. Its
	# broad wing is strongest above the waist and wraps around to the back.
	var side_band:=smoothstep(0.096,0.158,x)*(1.0-smoothstep(0.201,0.237,x))
	var side_lat:=side_band*bell(y,1.255,0.101)*smoothstep(-0.073,0.056,z)
	var clavicle:=bell(y,1.448-0.10*x,0.016)*bell(x,0.107,0.068)*front
	var lower_pec:=bell(x,0.099,0.068)*bell(y,1.281+0.14*x,0.040)*front
	var groove:=bell(x,0.163+0.42*(y-1.34),0.015)*bell(y,1.356,0.065)*front
	var scapular_spine:=bell(y,1.392+0.30*(x-0.11),0.018)*bell(x,0.112,0.067)*rear
	var lateral: float=signf(p.x)
	var depth: float=signf(z)
	var strength: float=development
	return Vector3(
		lateral*strength*(0.0021*pec+0.0035*lat+0.0025*oblique+0.016*side_lat),
		(0.0025*trap+0.0040*clavicle)*strength,
		depth*strength*(0.0058*pec+0.0042*lower_pec-0.0028*groove+0.0045*scapular_spine+0.0030*side_lat+0.0015*clavicular-0.0010*pec_edge-0.0010*sternum+0.0022*serratus+0.0040*lat+0.0030*trap+0.0018*scapula+0.0018*erector))

static func limb(p: Vector3,a: Vector3,b: Vector3,kind: int,development: float) -> Vector3:
	var axis: Vector3=(b-a).normalized()
	var length: float=a.distance_to(b)
	var t: float=clampf((p-a).dot(axis)/maxf(length,0.0001),0.0,1.0)
	var radial: Vector3=p-a-axis*(p-a).dot(axis)
	var radius: float=radial.length()
	if radius<0.0001:
		return Vector3.ZERO
	var direction: Vector3=radial/radius
	var front_axis: Vector3=(Vector3.FORWARD-axis*Vector3.FORWARD.dot(axis)).normalized()
	if front_axis.length_squared()<0.0001:
		front_axis=Vector3.RIGHT
	var front: float=direction.dot(front_axis)
	var side: float=absf(direction.dot(axis.cross(front_axis).normalized()))
	var taper: float=smoothstep(0.10,0.28,t)*(1.0-smoothstep(0.72,0.94,t))
	var belly: float=0.0
	match kind:
		0:
			var biceps: float=bell(t,0.47,0.26)*maxf(front,0.0)*(0.8+0.2*side)
			var triceps: float=bell(t,0.44,0.28)*maxf(-front,0.0)*(0.8+0.2*side)
			var brachialis: float=bell(t,0.62,0.20)*maxf(front,0.0)*side
			# Separate anterior shoulder cap, lateral insertion and posterior head.
			# Whole-limb bulking here would thicken the elbow as well as the shoulder.
			var outer:=maxf(direction.x,0.0)
			var deltoid:=bell(t,0.205,0.175)*(0.65*outer+0.24*maxf(front,0.0)+0.34*maxf(-front,0.0))
			var insertion:=bell(t,0.44,0.095)*outer
			belly=0.0056*biceps+0.0048*triceps+0.0026*brachialis+0.015*deltoid-0.0028*insertion
		1:
			var flexors: float=bell(t,0.44,0.27)*maxf(front,0.0)
			var extensors: float=bell(t,0.46,0.28)*maxf(-front,0.0)
			belly=0.0020*flexors+0.0019*extensors
		2:
			var quads: float=bell(t,0.44,0.30)*maxf(front,0.0)
			var hamstrings: float=bell(t,0.43,0.30)*maxf(-front,0.0)
			var vastus_medialis: float=bell(t,0.68,0.19)*maxf(front,0.0)*(1.0-0.25*side)
			belly=0.0042*quads+0.0025*hamstrings+0.0018*vastus_medialis
		3:
			var gastroc: float=bell(t,0.34,0.25)*maxf(-front,0.0)
			var soleus: float=bell(t,0.57,0.23)*maxf(-front,0.0)
			belly=0.0030*gastroc+0.0016*soleus
	var joint_fade: float=1.0-smoothstep(0.82,1.0,t)
	if kind==0:
		taper=smoothstep(-0.01,0.15,t)*(1.0-smoothstep(0.72,0.94,t))
	if kind in [0,1]:
		belly*=1.0-0.58*smoothstep(0.10,0.85,-direction.x)
	return direction*belly*taper*joint_fade*development

static func offset(p: Vector3,bone: int,development: float) -> Vector3:
	var d:=clampf(development,0.0,1.0)
	if d<=0.0:
		return Vector3.ZERO
	var side: float=-1.0 if p.x<0.0 else 1.0
	var q:=Vector3(absf(p.x),p.y,p.z)
	var mirrored:=Vector3(side,1.0,1.0)
	match bone:
		0:
			if p.y<0.86 or p.y>1.50:
				return Vector3.ZERO
			return torso(p,d)
		2,8:
			return limb(q,Vector3(0.1916056,1.4251211,-0.0218080),Vector3(0.3617634,1.2300166,-0.0195768),0,d)*mirrored
		3,9:
			return limb(q,Vector3(0.3617634,1.2300166,-0.0195768),Vector3(0.4971487,1.1012613,-0.2106007),1,d)*mirrored
		5,11:
			return limb(q,Vector3(0.1117661,0.9503302,0.0038998),Vector3(0.1553082,0.5164645,-0.0313106),2,d)*mirrored
		6,12:
			return limb(q,Vector3(0.1553082,0.5164645,-0.0313106),Vector3(0.1999373,0.0736461,-0.0192598),3,d)*mirrored
		_:
			return Vector3.ZERO

# A second visual shell is added on top of the existing authored arm and
# calf morphs. Limit their radial overlap along the real rest-bone axis,
# preserving the joint ends and the athlete's own shoulder translation.
static func trim_bulge(p: Vector3,shaped: Vector3,bone: int,amount: float) -> Vector3:
	if bone==0:
		return upper_frame(p,shaped,bone,amount)
	if bone not in [2,8,3,9,6,12]:
		return Vector3.ZERO
	var upper: bool=bone in [2,8]
	var forearm: bool=bone in [3,9]
	var mirror: float=-1.0 if p.x<0.0 else 1.0
	var q:=Vector3(absf(p.x),p.y,p.z)
	var c:=Vector3(absf(shaped.x),shaped.y,shaped.z)
	var a:=Vector3(0.1553082,0.5164645,-0.0313106)
	var end:=Vector3(0.1999373,0.0736461,-0.0192598)
	if upper:
		a=Vector3(0.1916056,1.4251211,-0.0218080)
		end=Vector3(0.3617634,1.2300166,-0.0195768)
	elif forearm:
		a=Vector3(0.3617634,1.2300166,-0.0195768)
		end=Vector3(0.4971487,1.1012613,-0.2106007)
	var axis: Vector3=(end-a).normalized()
	var t: float=(q-a).dot(axis)/a.distance_to(end)
	var radial: Vector3=q-a-axis*(q-a).dot(axis)
	if radial.length_squared()<0.000001:
		return Vector3.ZERO
	var direction: Vector3=radial.normalized()
	var delta: Vector3=c-q
	if upper or forearm:
		var g: float=clampf(amount,0.0,1.0)
		delta.x-=lerpf(0.0,0.02677888,g*2.0) if g<=0.5 else lerpf(0.02677888,0.05004384,(g-0.5)*2.0)
	var expanded: float=maxf(0.0,delta.dot(direction)) if amount>0.0 else 0.0
	var gate: float=smoothstep(0.08,0.28,t)*(1.0-smoothstep(0.66,0.94,t))
	var lean_out: float=minf(expanded*(0.39 if forearm else 0.42),0.029)*gate
	if upper:
		lean_out=minf(expanded*0.31,0.027)*gate
		lean_out-=0.004*gate*(1.0-smoothstep(0.0,0.36,amount))
	var trim: Vector3=-direction*lean_out*Vector3(mirror,1.0,1.0)
	if upper and amount>0.50:
		trim+=upper_frame(p,shaped+trim,bone,amount)
	elif forearm and amount>0.50:
		var forearm_gate:=smoothstep(0.02,0.24,t)*(1.0-smoothstep(0.48,0.90,t))
		var breadth:=minf(0.012,expanded*0.23)*clampf((amount-0.50)*2.0,0.0,1.0)
		trim-=direction*Vector3(mirror,1.0,1.0)*breadth*forearm_gate
	return trim

# At the low end of the authored morph the waist loses 50 mm of radius
# over a single 6 cm interval. Redistribute that transition laterally;
# no added front depth, abdominal definition or change to the hip binds.
static func flank_taper(p: Vector3,amount: float) -> Vector3:
	var x:=absf(p.x)
	if p.y<0.985 or p.y>1.205 or x<0.04 or x>0.185 or amount>=0.45:
		return Vector3.ZERO
	var low_hip:=0.147-0.051*smoothstep(1.042,1.097,p.y)
	var gradual:=0.147-0.027*smoothstep(0.990,1.111,p.y)
	var taper: float=(gradual-low_hip)*(1.0-smoothstep(1.098,1.188,p.y))
	var gate:=smoothstep(0.040,0.101,x)*(1.0-smoothstep(0.157,0.185,x))
	var early:=1.0-smoothstep(0.0,0.45,amount)
	return Vector3(signf(p.x)*taper*gate*early,0.0,0.0)

# On the leanest source mesh the thigh is narrower than its knee while
# the shin has a sharp step. A lateral-only correction crosses the shorts
# seam continuously and fades out well before hip, knee and shoe contacts.
static func starter_leg(p: Vector3,amount: float) -> Vector3:
	var x:=absf(p.x)
	if x<0.042 or x>0.275 or amount>=0.45:
		return Vector3.ZERO
	var thigh:=p.y>0.51646
	var centre:=0.15531-(p.y-0.51646)*0.1004
	var gate:=smoothstep(0.523,0.653,p.y)*(1.0-smoothstep(0.717,0.852,p.y)) if thigh else smoothstep(0.17,0.32,p.y)*(1.0-smoothstep(0.35,0.48,p.y))
	var offset:=x-centre
	var early:=1.0-smoothstep(0.0,0.45,amount)
	var rise: float=(0.014 if thigh else 0.0045)*gate*early
	return Vector3(signf(p.x)*signf(offset)*rise*smoothstep(0.0,0.047,absf(offset)),0,0)

# At the dense end of the range the original chest and arm shells meet
# twice, once in the 100 kg morph and again in the heavyweight overlay.
# Ease only the visual radial excess; shoulder binds and joints stay put.
static func upper_frame(p: Vector3,c: Vector3,bone: int,amount: float) -> Vector3:
	if amount<=0.50 or p.y<=1.075 or p.y>=1.53:
		return Vector3.ZERO
	var rise:=clampf((amount-0.50)*2.0,0.0,1.0)
	var gate:=smoothstep(1.075,1.27,p.y)*(1.0-smoothstep(1.375,1.490,p.y))
	if bone==0:
		var depth:=lerpf(0.145,0.090,smoothstep(-0.035,0.035,c.z))
		return -Vector3(c.x*0.125,0.0,c.z*depth)*gate*rise
	if bone!=2 and bone!=8:
		return Vector3.ZERO
	var side:=signf(p.x)
	var a:=Vector3(0.1916056,1.4251211,-0.0218080)
	var axis:=Vector3(0.3617634,1.2300166,-0.0195768)-a
	var q:=Vector3(absf(p.x),p.y,p.z)
	var t: float=(q-a).dot(axis)/axis.length_squared()
	var shifted:=Vector3(absf(c.x)-lerpf(0.02677888,0.05004384,clampf(amount*2.0-1.0,0.0,1.0)),c.y,c.z)-a
	var radial: Vector3=shifted-axis*shifted.dot(axis)/axis.length_squared()
	var envelope:=smoothstep(-0.21,0.25,t)*(1.0-smoothstep(0.58,0.95,t))
	var outer:=smoothstep(0.062,0.124,radial.length())
	return -radial*Vector3(side,1.0,1.0)*rise*0.21*envelope*outer
